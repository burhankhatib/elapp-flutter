import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_language.dart';

/// Lightweight offline cache for Bible chapters and recent conversation summaries
/// so users can keep reading scripture when offline or on high-latency networks.
class OfflineCacheService {
  const OfflineCacheService(this._prefs);

  final SharedPreferences _prefs;

  static const String _biblePrefix = 'elapp_cache_bible_v1:';
  static const String _historyKey = 'elapp_cache_history_v1';

  String _chapterKey(String version, String book, int chapter) =>
      '$_biblePrefix${version.toUpperCase()}:${book.toLowerCase()}:$chapter';

  Future<void> cacheBibleChapter({
    required String version,
    required String book,
    required int chapter,
    required List<Map<String, dynamic>> verses,
  }) async {
    if (verses.isEmpty) return;
    await _prefs.setString(
      _chapterKey(version, book, chapter),
      jsonEncode(verses),
    );
  }

  List<Map<String, dynamic>>? readCachedBibleChapter({
    required String version,
    required String book,
    required int chapter,
  }) {
    final raw = _prefs.getString(_chapterKey(version, book, chapter));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return null;
  }

  bool isChapterCached({
    required String version,
    required String book,
    required int chapter,
  }) {
    return _prefs.containsKey(_chapterKey(version, book, chapter));
  }

  Future<void> cacheHistoryList(List<Map<String, dynamic>> items) async {
    await _prefs.setString(_historyKey, jsonEncode(items.take(40).toList()));
  }

  List<Map<String, dynamic>> readCachedHistoryList() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> clearPersonalCaches() async {
    await _prefs.remove(_historyKey);
  }
}

final offlineCacheServiceProvider = Provider<OfflineCacheService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return OfflineCacheService(prefs);
});
