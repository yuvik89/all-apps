import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

/// Scans device storage for PDF files.
class PdfScanner {
  /// Common user-facing folders to scan first (fast path).
  static const _commonSubDirs = [
    'Download',
    'Downloads',
    'Documents',
    'DCIM',
    'WhatsApp/Media/WhatsApp Documents',
    'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents',
    'Telegram',
  ];

  /// Ask for the permission needed to read arbitrary files.
  /// On Android 11+ this is "All files access" (MANAGE_EXTERNAL_STORAGE).
  static Future<bool> ensurePermission() async {
    if (!Platform.isAndroid) return true;
    // Try the modern all-files access first.
    if (await Permission.manageExternalStorage.isGranted) return true;
    final manage = await Permission.manageExternalStorage.request();
    if (manage.isGranted) return true;
    // Fall back to legacy storage permission (Android 10 and below).
    final storage = await Permission.storage.request();
    return storage.isGranted;
  }

  static Future<bool> hasPermission() async {
    if (!Platform.isAndroid) return true;
    return await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted;
  }

  /// Returns PDF files found on device storage, newest first.
  static Future<List<File>> scan() async {
    if (!Platform.isAndroid) return [];
    final roots = <Directory>[];
    final ext = Directory('/storage/emulated/0');
    if (await ext.exists()) roots.add(ext);

    final found = <String, File>{};

    // 1) Fast pass over the common folders.
    for (final root in roots) {
      for (final sub in _commonSubDirs) {
        final d = Directory('${root.path}/$sub');
        if (await d.exists()) {
          await _collect(d, found, maxDepth: 4);
        }
      }
    }

    // 2) Broader shallow pass over the whole primary volume.
    for (final root in roots) {
      await _collect(root, found, maxDepth: 3);
    }

    final files = found.values.toList();
    files.sort((a, b) {
      try {
        return b.statSync().modified.compareTo(a.statSync().modified);
      } catch (_) {
        return 0;
      }
    });
    return files;
  }

  static Future<void> _collect(
    Directory dir,
    Map<String, File> out, {
    required int maxDepth,
    int depth = 0,
  }) async {
    if (depth > maxDepth) return;
    // Skip noisy/system folders.
    final base = dir.path.split('/').last;
    if (base.startsWith('.') ||
        base == 'cache' ||
        base == 'Android' && depth > 0 && !dir.path.contains('WhatsApp')) {
      // still allow Android/media paths that we explicitly target
    }
    try {
      await for (final ent in dir.list(followLinks: false)) {
        if (ent is File) {
          if (ent.path.toLowerCase().endsWith('.pdf')) {
            out[ent.path] = ent;
          }
        } else if (ent is Directory) {
          final name = ent.path.split('/').last;
          if (name.startsWith('.')) continue;
          await _collect(ent, out, maxDepth: maxDepth, depth: depth + 1);
        }
      }
    } catch (_) {
      // permission denied on a subtree — ignore and continue
    }
  }
}
