import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../../core/storage/offline_cache_service.dart';
import '../auth/auth_controller.dart';
import 'bible_books_data.dart';

@immutable
class BibleVerseItem {
  const BibleVerseItem({required this.verse, required this.text});

  final int verse;
  final String text;

  factory BibleVerseItem.fromJson(Map<String, dynamic> json) {
    final v = json['verse'];
    return BibleVerseItem(
      verse: v is int ? v : int.tryParse('$v') ?? 1,
      text: (json['text'] as String?) ?? '',
    );
  }
}

@immutable
class BibleBookmarkItem {
  const BibleBookmarkItem({
    required this.bookKey,
    required this.chapter,
    required this.verse,
    required this.version,
    required this.text,
  });

  final String bookKey;
  final int chapter;
  final int verse;
  final String version;
  final String text;

  String get id => '${bookKey}_${chapter}_$verse';

  factory BibleBookmarkItem.fromJson(Map<String, dynamic> json) {
    final bookRaw =
        (json['bookKey'] as String?) ?? (json['book'] as String?) ?? 'John';
    final ch = json['chapter'];
    final v = json['verse'];
    return BibleBookmarkItem(
      bookKey: bookRaw,
      chapter: ch is int ? ch : int.tryParse('$ch') ?? 1,
      verse: v is int ? v : int.tryParse('$v') ?? 1,
      version: (json['version'] as String?) ?? 'ESV',
      text: (json['text'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'book': bookKey,
        'bookKey': bookKey,
        'chapter': chapter,
        'verse': verse,
        'version': version,
        'text': text,
      };
}

@immutable
class BibleModuleState {
  const BibleModuleState({
    required this.selectedBook,
    this.selectedChapter = 1,
    required this.version,
    this.verses = const [],
    this.bookmarks = const [],
    this.isLoadingChapter = false,
    this.loadedFromOfflineCache = false,
    this.searchScope = 'all',
    this.searchQuery = '',
    this.searchResults = const [],
    this.isSearching = false,
    this.errorMessage,
  });

  final BibleBookMeta selectedBook;
  final int selectedChapter;
  final String version;
  final List<BibleVerseItem> verses;
  final List<BibleBookmarkItem> bookmarks;
  final bool isLoadingChapter;
  final bool loadedFromOfflineCache;
  final String searchScope;
  final String searchQuery;
  final List<Map<String, dynamic>> searchResults;
  final bool isSearching;
  final String? errorMessage;

  bool isBookmarked(int verse) {
    return bookmarks.any(
      (b) =>
          b.bookKey == selectedBook.key &&
          b.chapter == selectedChapter &&
          b.verse == verse,
    );
  }

  BibleModuleState copyWith({
    BibleBookMeta? selectedBook,
    int? selectedChapter,
    String? version,
    List<BibleVerseItem>? verses,
    List<BibleBookmarkItem>? bookmarks,
    bool? isLoadingChapter,
    bool? loadedFromOfflineCache,
    String? searchScope,
    String? searchQuery,
    List<Map<String, dynamic>>? searchResults,
    bool? isSearching,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BibleModuleState(
      selectedBook: selectedBook ?? this.selectedBook,
      selectedChapter: selectedChapter ?? this.selectedChapter,
      version: version ?? this.version,
      verses: verses ?? this.verses,
      bookmarks: bookmarks ?? this.bookmarks,
      isLoadingChapter: isLoadingChapter ?? this.isLoadingChapter,
      loadedFromOfflineCache:
          loadedFromOfflineCache ?? this.loadedFromOfflineCache,
      searchScope: searchScope ?? this.searchScope,
      searchQuery: searchQuery ?? this.searchQuery,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class BibleController extends Notifier<BibleModuleState> {
  static const _bookmarksStorageKey = 'elapp_bible_bookmarks_v1';
  static const _readingPosStorageKey = 'elapp_bible_reading_pos_v1';
  int _chapterLoadEpoch = 0;
  int _searchEpoch = 0;

  @override
  BibleModuleState build() {
    final lang = ref.read(appLanguageProvider);
    final prefs = ref.read(sharedPreferencesProvider);

    BibleBookMeta initialBook = kBibleBooks.firstWhere((b) => b.key == 'John');
    var initialChapter = 1;
    var initialVersion = defaultBibleVersionForLanguage(lang);

    final rawPos = prefs.getString(_readingPosStorageKey);
    if (rawPos != null && rawPos.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPos);
        if (decoded is Map<String, dynamic>) {
          final b = findBibleBookByKey(decoded['book'] as String?);
          if (b != null) {
            initialBook = b;
            final ch = decoded['chapter'];
            initialChapter =
                (ch is int ? ch : int.tryParse('$ch') ?? 1).clamp(1, b.chapters);
          }
          final savedVer = (decoded['version'] as String?)?.trim() ?? '';
          if (savedVer.isNotEmpty && isBibleVersionForLanguage(savedVer, lang)) {
            initialVersion = savedVer == 'NIV' ? 'NIV2011' : savedVer;
          }
        }
      } catch (_) {}
    }

    final initialBookmarks = <BibleBookmarkItem>[];
    final rawBookmarks = prefs.getString(_bookmarksStorageKey);
    if (rawBookmarks != null && rawBookmarks.isNotEmpty) {
      try {
        final list = jsonDecode(rawBookmarks);
        if (list is List) {
          for (final item in list) {
            if (item is Map) {
              initialBookmarks.add(
                BibleBookmarkItem.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      } catch (_) {}
    }

    // Automatically switch Bible translation & re-run active searches whenever user language changes!
    ref.listen<AppLanguage>(appLanguageProvider, (prev, next) {
      if (prev == next) return;
      var chapterReloadNeeded = false;
      if (!isBibleVersionForLanguage(state.version, next)) {
        final targetVersion = defaultBibleVersionForLanguage(next);
        state = state.copyWith(version: targetVersion);
        chapterReloadNeeded = true;
      }
      if (chapterReloadNeeded) {
        unawaited(loadChapter());
      }
      if (state.searchQuery.trim().isNotEmpty) {
        unawaited(runSearch(state.searchQuery));
      }
    });

    // Apply synced remote preferences (preferred version, reading position, bookmarks) on sign-in.
    ref.listen<Map<String, dynamic>?>(syncedPreferencesProvider, (prev, remote) {
      if (remote == null || remote.isEmpty) return;
      _applySyncedRemotePreferences(remote);
    });

    final syncedNow = ref.read(syncedPreferencesProvider);
    if (syncedNow != null && syncedNow.isNotEmpty) {
      Future.microtask(() => _applySyncedRemotePreferences(syncedNow));
    } else {
      Future.microtask(loadChapter);
    }

    return BibleModuleState(
      selectedBook: initialBook,
      selectedChapter: initialChapter,
      version: initialVersion,
      bookmarks: initialBookmarks,
    );
  }

  void _applySyncedRemotePreferences(Map<String, dynamic> remote) {
    final lang = ref.read(appLanguageProvider);
    var nextBook = state.selectedBook;
    var nextChapter = state.selectedChapter;
    var nextVersion = state.version;

    final remotePreferred =
        (remote['preferred_bible_version'] as String?)?.trim() ?? '';
    final normalizedPreferred =
        remotePreferred == 'NIV' ? 'NIV2011' : remotePreferred;

    if (normalizedPreferred.isNotEmpty &&
        isBibleVersionForLanguage(normalizedPreferred, lang)) {
      nextVersion = normalizedPreferred;
    } else if (!isBibleVersionForLanguage(nextVersion, lang)) {
      nextVersion = defaultBibleVersionForLanguage(lang);
    }

    final readingPos = remote['readingPosition'];
    if (readingPos is Map) {
      final foundBook = findBibleBookByKey(readingPos['book'] as String?);
      if (foundBook != null) {
        nextBook = foundBook;
        final rawCh = readingPos['chapter'];
        final parsedCh = rawCh is int ? rawCh : int.tryParse('$rawCh') ?? 1;
        nextChapter = parsedCh.clamp(1, foundBook.chapters);
      }
      final posVersion = (readingPos['version'] as String?)?.trim() ?? '';
      final normPosVer = posVersion == 'NIV' ? 'NIV2011' : posVersion;
      if (normPosVer.isNotEmpty && isBibleVersionForLanguage(normPosVer, lang)) {
        nextVersion = normPosVer;
      }
    }

    var nextBookmarks = state.bookmarks;
    final remoteBookmarks = remote['bookmarks'];
    if (remoteBookmarks is List && remoteBookmarks.isNotEmpty) {
      final parsed = <BibleBookmarkItem>[];
      for (final raw in remoteBookmarks) {
        if (raw is Map) {
          parsed.add(BibleBookmarkItem.fromJson(Map<String, dynamic>.from(raw)));
        }
      }
      if (parsed.isNotEmpty) {
        nextBookmarks = parsed;
        unawaited(_persistLocalBookmarks(parsed));
      }
    }

    final needsReload = nextBook.key != state.selectedBook.key ||
        nextChapter != state.selectedChapter ||
        nextVersion != state.version ||
        state.verses.isEmpty;

    state = state.copyWith(
      selectedBook: nextBook,
      selectedChapter: nextChapter,
      version: nextVersion,
      bookmarks: nextBookmarks,
    );

    if (needsReload) {
      unawaited(loadChapter());
    }
  }

  Future<void> _persistLocalReadingPosition() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _readingPosStorageKey,
      jsonEncode({
        'book': state.selectedBook.key,
        'chapter': state.selectedChapter,
        'version': state.version,
      }),
    );
    if (ref.read(authControllerProvider).isSignedIn) {
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .savePreferences({
              'readingPosition': {
                'book': state.selectedBook.key,
                'chapter': state.selectedChapter,
                'verse': 1,
                'version': state.version,
              },
            })
            .catchError((_) {}),
      );
    }
  }

  Future<void> _persistLocalBookmarks(List<BibleBookmarkItem> items) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _bookmarksStorageKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> toggleBookmark(BibleVerseItem verse) async {
    final existingIdx = state.bookmarks.indexWhere(
      (b) =>
          b.bookKey == state.selectedBook.key &&
          b.chapter == state.selectedChapter &&
          b.verse == verse.verse,
    );
    final updated = [...state.bookmarks];
    if (existingIdx >= 0) {
      updated.removeAt(existingIdx);
    } else {
      updated.insert(
        0,
        BibleBookmarkItem(
          bookKey: state.selectedBook.key,
          chapter: state.selectedChapter,
          verse: verse.verse,
          version: state.version,
          text: verse.text,
        ),
      );
    }
    state = state.copyWith(bookmarks: updated);
    await _persistLocalBookmarks(updated);
    if (ref.read(authControllerProvider).isSignedIn) {
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .savePreferences({
              'bookmarks': updated.map((e) => e.toJson()).toList(),
            })
            .catchError((_) {}),
      );
    }
  }

  Future<void> selectBookAndChapter(BibleBookMeta book, int chapter) async {
    final safeChapter = chapter.clamp(1, book.chapters);
    state = state.copyWith(
      selectedBook: book,
      selectedChapter: safeChapter,
    );
    unawaited(_persistLocalReadingPosition());
    await loadChapter();
  }

  Future<void> selectVersion(String version) async {
    final normalized = version == 'NIV' ? 'NIV2011' : version;
    if (state.version == normalized) return;
    state = state.copyWith(version: normalized);
    unawaited(_persistLocalReadingPosition());
    if (ref.read(authControllerProvider).isSignedIn) {
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .savePreferences({'preferredBibleVersion': normalized})
            .catchError((_) {}),
      );
    }
    await loadChapter();
    if (state.searchQuery.trim().isNotEmpty) {
      unawaited(runSearch(state.searchQuery));
    }
  }

  Future<void> nextChapter() async {
    if (state.selectedChapter < state.selectedBook.chapters) {
      await selectBookAndChapter(state.selectedBook, state.selectedChapter + 1);
    }
  }

  Future<void> previousChapter() async {
    if (state.selectedChapter > 1) {
      await selectBookAndChapter(state.selectedBook, state.selectedChapter - 1);
    }
  }

  Future<void> loadChapter() async {
    final epoch = ++_chapterLoadEpoch;
    final bookKey = state.selectedBook.key;
    final chapter = state.selectedChapter;
    final version = state.version;
    final cache = ref.read(offlineCacheServiceProvider);

    final cachedRaw = cache.readCachedBibleChapter(
      version: version,
      book: bookKey,
      chapter: chapter,
    );

    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      state = state.copyWith(
        verses: cachedRaw.map(BibleVerseItem.fromJson).toList(),
        loadedFromOfflineCache: true,
        isLoadingChapter: false,
        clearError: true,
      );
    } else {
      state = state.copyWith(
        isLoadingChapter: true,
        loadedFromOfflineCache: false,
        clearError: true,
      );
    }

    try {
      final fresh = await ref.read(elAppApiClientProvider).fetchBibleChapter(
            book: bookKey,
            chapter: chapter,
            version: version,
          );
      if (!ref.mounted || epoch != _chapterLoadEpoch) return;
      if (fresh.isNotEmpty) {
        await cache.cacheBibleChapter(
          version: version,
          book: bookKey,
          chapter: chapter,
          verses: fresh,
        );
        if (!ref.mounted || epoch != _chapterLoadEpoch) return;
        state = state.copyWith(
          verses: fresh.map(BibleVerseItem.fromJson).toList(),
          isLoadingChapter: false,
          loadedFromOfflineCache: false,
          clearError: true,
        );
      } else {
        state = state.copyWith(isLoadingChapter: false);
      }
    } catch (err) {
      if (!ref.mounted || epoch != _chapterLoadEpoch) return;
      if (state.verses.isNotEmpty &&
          state.selectedBook.key == bookKey &&
          state.selectedChapter == chapter &&
          state.version == version) {
        state = state.copyWith(
          isLoadingChapter: false,
          loadedFromOfflineCache: true,
        );
      } else {
        state = state.copyWith(
          isLoadingChapter: false,
          errorMessage: err.toString(),
        );
      }
    }
  }

  Future<void> runSearch(String query, {String? scope}) async {
    final cleanQuery = query.trim();
    final targetScope = scope ?? state.searchScope;
    state = state.copyWith(
      searchQuery: cleanQuery,
      searchScope: targetScope,
    );
    if (cleanQuery.isEmpty) {
      state = state.copyWith(searchResults: const [], isSearching: false);
      return;
    }

    final epoch = ++_searchEpoch;
    state = state.copyWith(isSearching: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      final results = await ref.read(elAppApiClientProvider).searchScripture(
            query: cleanQuery,
            language: lang,
            scope: targetScope,
            bibleVersion: state.version,
          );
      if (epoch != _searchEpoch) return;
      state = state.copyWith(
        searchResults: results,
        isSearching: false,
      );
    } catch (err) {
      if (epoch != _searchEpoch) return;
      state = state.copyWith(
        isSearching: false,
        errorMessage: err.toString(),
      );
    }
  }
}

final bibleControllerProvider =
    NotifierProvider<BibleController, BibleModuleState>(BibleController.new);
