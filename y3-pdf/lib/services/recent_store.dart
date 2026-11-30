import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// A single entry in the library (recent or favorite).
class PdfEntry {
  final String path;
  final String name;
  final int sizeBytes;
  final int openedAtMs;
  final bool favorite;

  PdfEntry({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.openedAtMs,
    this.favorite = false,
  });

  PdfEntry copyWith({int? openedAtMs, bool? favorite}) => PdfEntry(
        path: path,
        name: name,
        sizeBytes: sizeBytes,
        openedAtMs: openedAtMs ?? this.openedAtMs,
        favorite: favorite ?? this.favorite,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'size': sizeBytes,
        'opened': openedAtMs,
        'fav': favorite,
      };

  factory PdfEntry.fromJson(Map<String, dynamic> j) => PdfEntry(
        path: j['path'] as String,
        name: j['name'] as String,
        sizeBytes: (j['size'] as num?)?.toInt() ?? 0,
        openedAtMs: (j['opened'] as num?)?.toInt() ?? 0,
        favorite: j['fav'] as bool? ?? false,
      );
}

/// Persists recents + favorites in SharedPreferences.
class RecentStore {
  static const _key = 'y3pdf_entries_v1';
  static const _maxRecents = 60;

  static Future<List<PdfEntry>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => PdfEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<PdfEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(entries.map((e) => e.toJson()).toList());
    await prefs.setString(_key, raw);
  }

  /// Record that a file was just opened (adds or moves to top).
  static Future<void> touch({
    required String path,
    required String name,
    required int sizeBytes,
  }) async {
    final entries = await _load();
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = entries.indexWhere((e) => e.path == path);
    if (idx >= 0) {
      entries[idx] = entries[idx].copyWith(openedAtMs: now);
    } else {
      entries.insert(
        0,
        PdfEntry(path: path, name: name, sizeBytes: sizeBytes, openedAtMs: now),
      );
    }
    // Trim non-favorite recents beyond the cap.
    entries.sort((a, b) => b.openedAtMs.compareTo(a.openedAtMs));
    final favs = entries.where((e) => e.favorite).toList();
    final recents = entries.where((e) => !e.favorite).take(_maxRecents).toList();
    await _save([...favs, ...recents]);
  }

  static Future<List<PdfEntry>> recents() async {
    final entries = await _load();
    entries.sort((a, b) => b.openedAtMs.compareTo(a.openedAtMs));
    return entries;
  }

  static Future<List<PdfEntry>> favorites() async {
    final entries = await _load();
    final favs = entries.where((e) => e.favorite).toList();
    favs.sort((a, b) => b.openedAtMs.compareTo(a.openedAtMs));
    return favs;
  }

  static Future<bool> toggleFavorite(PdfEntry entry) async {
    final entries = await _load();
    final idx = entries.indexWhere((e) => e.path == entry.path);
    bool nowFav;
    if (idx >= 0) {
      nowFav = !entries[idx].favorite;
      entries[idx] = entries[idx].copyWith(favorite: nowFav);
    } else {
      nowFav = true;
      entries.insert(0, entry.copyWith(favorite: true));
    }
    await _save(entries);
    return nowFav;
  }

  static Future<bool> isFavorite(String path) async {
    final entries = await _load();
    final idx = entries.indexWhere((e) => e.path == path);
    return idx >= 0 && entries[idx].favorite;
  }

  static Future<void> remove(String path) async {
    final entries = await _load();
    entries.removeWhere((e) => e.path == path);
    await _save(entries);
  }
}
