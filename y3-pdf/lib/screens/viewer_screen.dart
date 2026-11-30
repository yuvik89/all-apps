import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../services/recent_store.dart';

class ViewerScreen extends StatefulWidget {
  final String path;
  final String title;
  const ViewerScreen({super.key, required this.path, required this.title});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final _controller = PdfViewerController();
  // Created only after the document is ready — constructing it earlier throws
  // (the controller has no document yet).
  PdfTextSearcher? _searcher;
  final _searchFocus = FocusNode();
  final _searchField = TextEditingController();

  PdfDocument? _document;
  bool _ready = false;
  bool _searching = false;
  bool _isFav = false;
  int _page = 1;
  int _pages = 0;
  String? _lastTriedPassword;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerUpdate);
    RecentStore.isFavorite(widget.path).then((v) {
      if (mounted) setState(() => _isFav = v);
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerUpdate);
    _searcher?.removeListener(_onSearchUpdate);
    _searcher?.dispose();
    _searchField.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onControllerUpdate() {
    if (!_controller.isReady) return;
    final p = _controller.pageNumber ?? 1;
    if (p != _page) setState(() => _page = p);
  }

  void _onSearchUpdate() {
    if (mounted) setState(() {});
  }

  /// Called by pdfrx when the PDF is encrypted. Returning null stops retrying.
  Future<String?> _askPassword() async {
    if (!mounted) return null;
    final ctrl = TextEditingController();
    final wrongAgain = _lastTriedPassword != null;
    final pwd = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Password required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              wrongAgain
                  ? 'Wrong password. This PDF is protected — try again.'
                  : 'This PDF is password-protected. Enter its password to open it.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => Navigator.pop(context, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    _lastTriedPassword = pwd;
    return (pwd == null || pwd.isEmpty) ? null : pwd;
  }

  Widget _errorView(Object error) {
    final msg = error.toString().toLowerCase();
    final isPassword = msg.contains('password') || msg.contains('encrypt');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isPassword ? Icons.lock_outline : Icons.error_outline,
                size: 56, color: Colors.white70),
            const SizedBox(height: 16),
            Text(
              isPassword
                  ? 'This PDF is password-protected and\nno (or a wrong) password was entered.'
                  : 'Could not open this PDF.\nThe file may be damaged or unsupported.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              children: [
                if (isPassword)
                  FilledButton.icon(
                    onPressed: () {
                      _lastTriedPassword = null;
                      // Rebuild the viewer to retry with a fresh password prompt.
                      Navigator.of(context).pushReplacement(MaterialPageRoute(
                        builder: (_) =>
                            ViewerScreen(path: widget.path, title: widget.title),
                      ));
                    },
                    icon: const Icon(Icons.key),
                    label: const Text('Enter password'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white70),
                  label: const Text('Back',
                      style: TextStyle(color: Colors.white70)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---- search ----
  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (_searching) {
      _searchFocus.requestFocus();
    } else {
      _searchField.clear();
      _searcher?.resetTextSearch();
    }
  }

  void _runSearch(String q) {
    if (q.trim().isEmpty) {
      _searcher?.resetTextSearch();
      return;
    }
    _searcher?.startTextSearch(q, caseInsensitive: true);
  }

  // ---- share / print ----
  Future<void> _share() async {
    await Share.shareXFiles([XFile(widget.path)], text: widget.title);
  }

  Future<void> _print() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: widget.title,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Print failed: $e')));
      }
    }
  }

  Future<void> _toggleFav() async {
    final file = File(widget.path);
    int size = 0;
    try {
      size = await file.length();
    } catch (_) {}
    final nowFav = await RecentStore.toggleFavorite(PdfEntry(
      path: widget.path,
      name: widget.title,
      sizeBytes: size,
      openedAtMs: DateTime.now().millisecondsSinceEpoch,
      favorite: _isFav,
    ));
    if (mounted) setState(() => _isFav = nowFav);
  }

  // ---- navigation helpers ----
  Future<void> _jumpToPageDialog() async {
    final ctrl = TextEditingController(text: '$_page');
    final n = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(hintText: '1 – $_pages'),
          onSubmitted: (v) => Navigator.pop(context, int.tryParse(v)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(ctrl.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (n != null && n >= 1 && n <= _pages) {
      _controller.goToPage(pageNumber: n);
    }
  }

  void _openThumbnails() {
    if (_document == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ThumbnailGrid(
        document: _document!,
        current: _page,
        onTap: (p) {
          Navigator.pop(context);
          _controller.goToPage(pageNumber: p);
        },
      ),
    );
  }

  Future<void> _openOutline() async {
    if (_document == null) return;
    final outline = await _document!.loadOutline();
    if (!mounted) return;
    if (outline.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This PDF has no table of contents.')),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, scroll) => _OutlineList(
          nodes: outline,
          scrollController: scroll,
          onTap: (dest) {
            Navigator.pop(context);
            if (dest != null) _controller.goToDest(dest);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade900,
      appBar: _searching ? _searchAppBar() : _mainAppBar(),
      body: Stack(
        children: [
          PdfViewer.file(
            widget.path,
            controller: _controller,
            passwordProvider: _askPassword,
            params: PdfViewerParams(
              textSelectionParams: const PdfTextSelectionParams(enabled: true),
              backgroundColor: Colors.grey.shade900,
              pagePaintCallbacks: [
                if (_searcher != null) _searcher!.pageTextMatchPaintCallback,
              ],
              onViewerReady: (document, controller) {
                _searcher ??= PdfTextSearcher(controller)
                  ..addListener(_onSearchUpdate);
                setState(() {
                  _document = document;
                  _ready = true;
                  _pages = controller.pageCount;
                  _page = controller.pageNumber ?? 1;
                });
              },
              loadingBannerBuilder: (context, bytes, total) => Center(
                child: CircularProgressIndicator(
                  value: total != null && total > 0 ? bytes / total : null,
                ),
              ),
              errorBannerBuilder: (context, error, stack, docRef) =>
                  _errorView(error),
            ),
          ),
          if (_ready) _bottomBar(),
        ],
      ),
    );
  }

  PreferredSizeWidget _mainAppBar() {
    return AppBar(
      title: Text(widget.title,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Search',
          icon: const Icon(Icons.search),
          onPressed: _toggleSearch,
        ),
        IconButton(
          tooltip: _isFav ? 'Unfavorite' : 'Favorite',
          icon: Icon(_isFav ? Icons.star : Icons.star_border,
              color: _isFav ? Colors.amber : null),
          onPressed: _toggleFav,
        ),
        PopupMenuButton<String>(
          onSelected: (v) {
            switch (v) {
              case 'thumbs':
                _openThumbnails();
                break;
              case 'outline':
                _openOutline();
                break;
              case 'jump':
                _jumpToPageDialog();
                break;
              case 'share':
                _share();
                break;
              case 'print':
                _print();
                break;
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
                value: 'thumbs',
                child: ListTile(
                    leading: Icon(Icons.grid_view), title: Text('Thumbnails'))),
            PopupMenuItem(
                value: 'outline',
                child: ListTile(
                    leading: Icon(Icons.toc), title: Text('Contents'))),
            PopupMenuItem(
                value: 'jump',
                child: ListTile(
                    leading: Icon(Icons.find_in_page),
                    title: Text('Go to page'))),
            PopupMenuDivider(),
            PopupMenuItem(
                value: 'share',
                child: ListTile(
                    leading: Icon(Icons.share), title: Text('Share'))),
            PopupMenuItem(
                value: 'print',
                child: ListTile(
                    leading: Icon(Icons.print), title: Text('Print'))),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget _searchAppBar() {
    final searcher = _searcher;
    final matchCount = searcher?.matches.length ?? 0;
    final current = searcher?.currentIndex;
    return AppBar(
      leading: IconButton(
          icon: const Icon(Icons.arrow_back), onPressed: _toggleSearch),
      title: TextField(
        controller: _searchField,
        focusNode: _searchFocus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: 'Search in document…',
          border: InputBorder.none,
        ),
        onSubmitted: _runSearch,
        onChanged: (v) {
          if (v.isEmpty) searcher?.resetTextSearch();
        },
      ),
      bottom: (searcher?.isSearching ?? false)
          ? const PreferredSize(
              preferredSize: Size.fromHeight(2),
              child: LinearProgressIndicator(minHeight: 2))
          : null,
      actions: [
        if (matchCount > 0)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('${(current ?? 0) + 1}/$matchCount'),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_up),
          onPressed: matchCount > 0 ? () => searcher?.goToPrevMatch() : null,
        ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: matchCount > 0 ? () => searcher?.goToNextMatch() : null,
        ),
      ],
    );
  }

  Widget _bottomBar() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                color: Colors.white,
                icon: const Icon(Icons.zoom_out),
                onPressed: () => _controller.zoomDown(),
              ),
              InkWell(
                onTap: _jumpToPageDialog,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text('$_page / $_pages',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              IconButton(
                color: Colors.white,
                icon: const Icon(Icons.zoom_in),
                onPressed: () => _controller.zoomUp(),
              ),
              IconButton(
                color: Colors.white,
                icon: const Icon(Icons.grid_view),
                onPressed: _openThumbnails,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Thumbnail grid ----------
class _ThumbnailGrid extends StatelessWidget {
  final PdfDocument document;
  final int current;
  final ValueChanged<int> onTap;
  const _ThumbnailGrid({
    required this.document,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final count = document.pages.length;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Pages', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: GridView.builder(
              controller: scroll,
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 0.7,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: count,
              itemBuilder: (_, i) {
                final pageNo = i + 1;
                final selected = pageNo == current;
                return InkWell(
                  onTap: () => onTap(pageNo),
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey.shade400,
                              width: selected ? 2.5 : 1,
                            ),
                          ),
                          child: PdfPageView(
                            document: document,
                            pageNumber: pageNo,
                            alignment: Alignment.center,
                          ),
                        ),
                      ),
                      Text('$pageNo',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.bold : FontWeight.normal)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Outline (table of contents) ----------
class _OutlineList extends StatelessWidget {
  final List<PdfOutlineNode> nodes;
  final ScrollController scrollController;
  final ValueChanged<PdfDest?> onTap;
  const _OutlineList({
    required this.nodes,
    required this.scrollController,
    required this.onTap,
  });

  List<Widget> _flatten(List<PdfOutlineNode> nodes, int depth) {
    final out = <Widget>[];
    for (final n in nodes) {
      out.add(ListTile(
        contentPadding: EdgeInsets.only(left: 16.0 + depth * 16, right: 16),
        title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        dense: true,
        onTap: () => onTap(n.dest),
      ));
      if (n.children.isNotEmpty) {
        out.addAll(_flatten(n.children, depth + 1));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      children: [
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Contents',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        ..._flatten(nodes, 0),
      ],
    );
  }
}
