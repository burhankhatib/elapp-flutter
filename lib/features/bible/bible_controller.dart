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
class BibleModuleState {
  const BibleModuleState({
    required this.selectedBook,
    this.selectedChapter = 1,
    required this.version,
    this.verses = const [],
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
  final bool isLoadingChapter;
  final bool loadedFromOfflineCache;
  final String searchScope;
  final String searchQuery;
  final List<Map<String, dynamic>> searchResults;
  final bool isSearching;
  final String? errorMessage;

  BibleModuleState copyWith({
    BibleBookMeta? selectedBook,
    int? selectedChapter,
    String? version,
    List<BibleVerseItem>? verses,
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
  @override
  BibleModuleState build() {
    final lang = ref.read(appLanguageProvider);
    final defaultBook = kBibleBooks.firstWhere((b) => b.key == 'John');
    final defaultVersion = lang == AppLanguage.ar ? 'SVD' : 'ESV';
    Future.microtask(() => loadChapter());
    return BibleModuleState(
      selectedBook: defaultBook,
      selectedChapter: 1,
      version: defaultVersion,
    );
  }

  Future<void> selectBookAndChapter(BibleBookMeta book, int chapter) async {
    final safeChapter = chapter.clamp(1, book.chapters);
    state = state.copyWith(
      selectedBook: book,
      selectedChapter: safeChapter,
    );
    await loadChapter();
  }

  Future<void> selectVersion(String version) async {
    if (state.version == version) return;
    state = state.copyWith(version: version);
    await loadChapter();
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
      if (fresh.isNotEmpty) {
        await cache.cacheBibleChapter(
          version: version,
          book: bookKey,
          chapter: chapter,
          verses: fresh,
        );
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
      if (state.verses.isNotEmpty) {
        // Offline resilience: keep cached verses visible without blocking the reader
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

    state = state.copyWith(isSearching: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      final results = await ref.read(elAppApiClientProvider).searchScripture(
            query: cleanQuery,
            language: lang,
            scope: targetScope,
            bibleVersion: state.version,
          );
      state = state.copyWith(
        searchResults: results,
        isSearching: false,
      );
    } catch (err) {
      state = state.copyWith(
        isSearching: false,
        errorMessage: err.toString(),
      );
    }
  }
}

final bibleControllerProvider =
    NotifierProvider<BibleController, BibleModuleState>(BibleController.new);
