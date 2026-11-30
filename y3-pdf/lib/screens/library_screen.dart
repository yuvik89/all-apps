import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../services/format.dart';
import '../services/pdf_scanner.dart';
import '../services/recent_store.dart';
import 'viewer_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  List<PdfEntry> _recents = [];
  List<PdfEntry> _favorites = [];
  List<File> _deviceFiles = [];
  bool _scanning = false;
  bool _scanned = false;

  static const _openChannel = MethodChannel('y3pdf/open');

  @override
  void initState() {
    super.initState();
    _reloadLibrary();
    _setupExternalOpen();
  }

  /// Handle PDFs opened from a file manager / shared from another app.
  Future<void> _setupExternalOpen() async {
    // Files that arrive while the app is already running.
    _openChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFileOpened' && call.arguments is String) {
        await _openPath(call.arguments as String);
      }
    });
    // File that launched the app (cold start).
    try {
      final initial = await _openChannel.invokeMethod<String>('getInitialFile');
      if (initial != null && initial.isNotEmpty) {
        await _openPath(initial);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _reloadLibrary() async {
    final r = await RecentStore.recents();
    final f = await RecentStore.favorites();
    if (!mounted) return;
    setState(() {
      _recents = r;
      _favorites = f;
    });
  }

  Future<void> _openPicker() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final path = res?.files.single.path;
    if (path != null) {
      await _openPath(path);
    }
  }

  Future<void> _openPath(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File not found. It may have moved.')),
        );
      }
      await RecentStore.remove(path);
      _reloadLibrary();
      return;
    }
    final name = path.split('/').last;
    final size = await file.length();
    await RecentStore.touch(path: path, name: name, sizeBytes: size);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ViewerScreen(path: path, title: name)),
    );
    _reloadLibrary();
  }

  Future<void> _scanDevice() async {
    setState(() => _scanning = true);
    final ok = await PdfScanner.ensurePermission();
    if (!ok) {
      if (mounted) {
        setState(() => _scanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Storage permission needed to scan for PDFs.'),
          ),
        );
      }
      return;
    }
    final files = await PdfScanner.scan();
    if (!mounted) return;
    setState(() {
      _deviceFiles = files;
      _scanning = false;
      _scanned = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: const [
            Icon(Icons.picture_as_pdf),
            SizedBox(width: 8),
            Text('Y3-PDF'),
          ],
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Recent', icon: Icon(Icons.history)),
            Tab(text: 'Browse', icon: Icon(Icons.folder_open)),
            Tab(text: 'Favorites', icon: Icon(Icons.star)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildEntryList(_recents, emptyText: 'No recent PDFs yet.\nTap + to open one.'),
          _buildBrowse(),
          _buildEntryList(_favorites, emptyText: 'No favorites yet.\nStar a PDF to keep it here.'),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openPicker,
        icon: const Icon(Icons.add),
        label: const Text('Open PDF'),
      ),
    );
  }

  Widget _buildEntryList(List<PdfEntry> items, {required String emptyText}) {
    if (items.isEmpty) {
      return _empty(emptyText);
    }
    return RefreshIndicator(
      onRefresh: _reloadLibrary,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (_, i) => _entryTile(items[i]),
      ),
    );
  }

  Widget _entryTile(PdfEntry e) {
    return ListTile(
      leading: _thumb(e.path),
      title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (e.sizeBytes > 0) humanSize(e.sizeBytes), timeAgo(e.openedAtMs)]
            .where((s) => s.isNotEmpty)
            .join('  •  '),
      ),
      trailing: IconButton(
        icon: Icon(e.favorite ? Icons.star : Icons.star_border,
            color: e.favorite ? Colors.amber : null),
        onPressed: () async {
          await RecentStore.toggleFavorite(e);
          _reloadLibrary();
        },
      ),
      onTap: () => _openPath(e.path),
      onLongPress: () => _entryMenu(e),
    );
  }

  Widget _buildBrowse() {
    if (_scanning) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Scanning device for PDFs…'),
          ],
        ),
      );
    }
    if (!_scanned) {
      return _empty(
        'Scan your device to list every PDF.',
        action: FilledButton.icon(
          onPressed: _scanDevice,
          icon: const Icon(Icons.search),
          label: const Text('Scan device'),
        ),
      );
    }
    if (_deviceFiles.isEmpty) {
      return _empty('No PDF files found on this device.',
          action: FilledButton.tonalIcon(
            onPressed: _scanDevice,
            icon: const Icon(Icons.refresh),
            label: const Text('Rescan'),
          ));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Text('${_deviceFiles.length} PDFs',
                  style: Theme.of(context).textTheme.labelLarge),
              const Spacer(),
              TextButton.icon(
                onPressed: _scanDevice,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Rescan'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _deviceFiles.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
            itemBuilder: (_, i) {
              final f = _deviceFiles[i];
              final name = f.path.split('/').last;
              int size = 0;
              try {
                size = f.lengthSync();
              } catch (_) {}
              return ListTile(
                leading: _thumb(f.path),
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(humanSize(size)),
                onTap: () => _openPath(f.path),
              );
            },
          ),
        ),
      ],
    );
  }

  /// A small rendered first-page thumbnail.
  Widget _thumb(String path) {
    return SizedBox(
      width: 44,
      height: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Container(
          color: Colors.grey.shade300,
          child: PdfDocumentViewBuilder.file(
            path,
            builder: (context, document) {
              if (document == null) {
                return const Icon(Icons.picture_as_pdf,
                    size: 22, color: Colors.redAccent);
              }
              return PdfPageView(
                document: document,
                pageNumber: 1,
                alignment: Alignment.center,
              );
            },
          ),
        ),
      ),
    );
  }

  void _entryMenu(PdfEntry e) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(e.favorite ? Icons.star : Icons.star_border),
              title: Text(e.favorite ? 'Remove favorite' : 'Add to favorites'),
              onTap: () async {
                Navigator.pop(context);
                await RecentStore.toggleFavorite(e);
                _reloadLibrary();
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Remove from list'),
              onTap: () async {
                Navigator.pop(context);
                await RecentStore.remove(e.path);
                _reloadLibrary();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(String text, {Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.picture_as_pdf_outlined, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
            if (action != null) ...[const SizedBox(height: 20), action],
          ],
        ),
      ),
    );
  }
}
