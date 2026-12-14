import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/l10n/html_content_normalizer.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_models.dart';
import 'audio_dock_controller.dart';
import 'worship_player_sheet.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  int _section = 0; // 0 = Books, 1 = Articles, 2 = Worship
  int _worshipSubTab = 0; // 0 = Albums, 1 = Songs

  List<Map<String, dynamic>> _books = const [];
  List<Map<String, dynamic>> _articles = const [];
  List<Map<String, dynamic>> _albums = const [];
  List<Map<String, dynamic>> _songs = const [];

  final _bookFilterController = TextEditingController();
  final _musicSearchController = TextEditingController();
  Timer? _musicSearchDebounce;
  String _bookFilter = '';
  String _musicQuery = '';
  bool _searchingMusic = false;

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadAll);
  }

  @override
  void dispose() {
    _musicSearchDebounce?.cancel();
    _bookFilterController.dispose();
    _musicSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(elAppApiClientProvider);
    try {
      final results = await Future.wait([
        api
            .fetchLibrarySources()
            .catchError((_) => const <Map<String, dynamic>>[]),
        api.fetchArticles().catchError((_) => const <Map<String, dynamic>>[]),
        api
            .fetchWorshipAlbums(limit: 100)
            .catchError((_) => const <Map<String, dynamic>>[]),
        api
            .searchWorshipCatalog(type: 'songs', limit: 40)
            .catchError((_) => const <String, dynamic>{}),
      ]);
      final rawSongsPayload = results[3] as Map<String, dynamic>;
      final initialSongs = (rawSongsPayload['songs'] is List)
          ? (rawSongsPayload['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      if (mounted) {
        setState(() {
          _books = results[0] as List<Map<String, dynamic>>;
          _articles = results[1] as List<Map<String, dynamic>>;
          _albums = results[2] as List<Map<String, dynamic>>;
          _songs = initialSongs;
          _loading = false;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = err.toString();
          _loading = false;
        });
      }
    }
  }

  void _onMusicQueryChanged(String value) {
    _musicSearchDebounce?.cancel();
    final trimmed = value.trim();
    setState(() {
      _musicQuery = trimmed;
      if (trimmed.isNotEmpty) {
        _searchingMusic = true;
      }
    });

    _musicSearchDebounce = Timer(const Duration(milliseconds: 320), () async {
      final api = ref.read(elAppApiClientProvider);
      try {
        if (trimmed.isEmpty) {
          final catalog =
              await api.searchWorshipCatalog(type: 'songs', limit: 40);
          final songs = (catalog['songs'] is List)
              ? (catalog['songs'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : const <Map<String, dynamic>>[];
          if (mounted && _musicQuery.isEmpty) {
            setState(() {
              _songs = songs;
              _searchingMusic = false;
            });
          }
          return;
        }

        final catalog = await api.searchWorshipCatalog(
          query: trimmed,
          type: 'all',
          limit: 50,
        );
        final songs = (catalog['songs'] is List)
            ? (catalog['songs'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : const <Map<String, dynamic>>[];
        if (mounted && _musicQuery == trimmed) {
          setState(() {
            _songs = songs;
            if (songs.isNotEmpty && _filteredAlbums.isEmpty) {
              _worshipSubTab = 1;
            }
            _searchingMusic = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _searchingMusic = false);
      }
    });
  }

  List<Map<String, dynamic>> get _filteredAlbums {
    if (_musicQuery.isEmpty) return _albums;
    final q = _musicQuery.toLowerCase();
    return _albums.where((album) {
      final t = ((album['title'] as String?) ?? '').toLowerCase();
      final tAr = ((album['title_ar'] as String?) ?? '').toLowerCase();
      final a = ((album['artist_name'] as String?) ?? '').toLowerCase();
      final aAr = ((album['artist_name_ar'] as String?) ?? '').toLowerCase();
      return t.contains(q) ||
          tAr.contains(q) ||
          a.contains(q) ||
          aAr.contains(q);
    }).toList();
  }

  static ({String title, String description}) _localizedBookInfo(
    Map<String, dynamic> book,
    AppLanguage lang,
  ) {
    final fallbackTitle = (book['title'] as String?) ?? 'Book';
    final fallbackDesc = (book['description'] as String?) ?? '';
    final translations = book['translations'];
    if (translations is Map) {
      final entry = translations[lang.code];
      if (entry is Map) {
        final locTitle = (entry['title'] as String?)?.trim() ?? '';
        final locDesc = (entry['description'] as String?)?.trim() ?? '';
        return (
          title:
              (locTitle.isNotEmpty && locTitle != 'N/A') ? locTitle : fallbackTitle,
          description:
              (locDesc.isNotEmpty && locDesc != 'N/A') ? locDesc : fallbackDesc,
        );
      }
    }
    return (title: fallbackTitle, description: fallbackDesc);
  }

  static String _localizeBookCategory(String raw, bool isAr) {
    final trimmed = raw.trim();
    if (!isAr || trimmed.isEmpty) return trimmed;
    return switch (trimmed.toLowerCase()) {
      'apologetics' => 'دفاعيات',
      'theology' => 'لاهوت',
      'systematic theology' => 'لاهوت نظامي',
      'biblical studies' => 'دراسات كتابية',
      'church history' || 'history' => 'تاريخ الكنيسة',
      'comparative' || 'comparative religion' || 'comparative theology' =>
        'لاهوت مقارن',
      'commentary' => 'تفسير الكتاب المقدس',
      'devotional' || 'christian living' => 'حياة روحية',
      'philosophy' => 'فلسفة ولاهوت',
      _ => trimmed,
    };
  }

  void _startChatWithBook(Map<String, dynamic> book) {
    ref
        .read(chatControllerProvider.notifier)
        .startBookChat(ActiveBookContext.fromBookMap(book));
    ref.read(activeTabProvider.notifier).selectTab(0);
  }

  void _openBookDetails(Map<String, dynamic> book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BookDetailsSheet(
        book: book,
        onChatWithBook: () {
          Navigator.of(context).pop();
          _startChatWithBook(book);
        },
        onReadPages: () {
          Navigator.of(context).pop();
          _openBookReader(book);
        },
      ),
    );
  }

  void _openBookReader(Map<String, dynamic> book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BookReaderSheet(
        book: book,
        onChatWithBook: () {
          Navigator.of(context).pop();
          _startChatWithBook(book);
        },
      ),
    );
  }

  void _openArticleReader(Map<String, dynamic> article) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ArticleReaderSheet(article: article),
    );
  }

  void _openAlbumTracks(Map<String, dynamic> album) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _WorshipAlbumTracksSheet(album: album),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(
          strings.navExplore,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: colors.foreground,
          ),
        ),
        actions: [
          IconButton(
            tooltip: isAr ? 'تحديث' : 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: ElTopSegmentedBar<int>(
              selected: _section,
              onChanged: (v) => setState(() => _section = v),
              items: [
                ElSegmentItem<int>(
                  value: 0,
                  icon: Icons.local_library_outlined,
                  label: strings.libraryTab,
                ),
                ElSegmentItem<int>(
                  value: 1,
                  icon: Icons.article_outlined,
                  label: isAr ? 'مقالات' : strings.articlesTab,
                ),
                ElSegmentItem<int>(
                  value: 2,
                  icon: Icons.music_note_outlined,
                  label: strings.musicTab,
                ),
              ],
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      style: TextStyle(color: colors.danger),
                    ),
                  ),
                )
              : switch (_section) {
                  0 => _buildBooksSection(colors, strings),
                  1 => _buildArticlesList(colors, strings),
                  _ => _buildWorshipSection(colors, strings),
                },
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Theological Books Library (with Base64 + Network Cover Support)
  // ---------------------------------------------------------------------------

  Widget _buildBooksSection(ElAppColors colors, AppStrings strings) {
    final lang = strings.language;
    final query = _bookFilter.trim().toLowerCase();
    final filtered = _books.where((book) {
      if (query.isEmpty) return true;
      final loc = _localizedBookInfo(book, lang);
      final rawTitle = ((book['title'] as String?) ?? '').toLowerCase();
      final author = ((book['author'] as String?) ?? '').toLowerCase();
      final category = ((book['category'] as String?) ?? '').toLowerCase();
      return rawTitle.contains(query) ||
          loc.title.toLowerCase().contains(query) ||
          author.contains(query) ||
          category.contains(query);
    }).toList();

    if (_books.isEmpty) {
      return Center(
        child: Text(
          strings.isAr ? 'لا توجد كتب متاحة حالياً.' : 'No books available.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: TextField(
            controller: _bookFilterController,
            onChanged: (v) => setState(() => _bookFilter = v),
            decoration: InputDecoration(
              hintText: strings.isAr
                  ? 'ابحث في المكتبة اللاهوتية (${_books.length} كتاب)...'
                  : 'Search theological library (${_books.length} books)...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _bookFilter.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _bookFilterController.clear();
                        setState(() => _bookFilter = '');
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    strings.isAr
                        ? 'لا توجد كتب مطابقة للبحث.'
                        : 'No matching books found.',
                    style: TextStyle(color: colors.mutedForeground),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.63,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final book = filtered[index];
                    final loc = _localizedBookInfo(book, lang);
                    final author = (book['author'] as String?) ?? '';
                    final rawCategory = (book['category'] as String?) ?? '';
                    final category =
                        _localizeBookCategory(rawCategory, strings.isAr);
                    final coverUrl = (book['cover_url'] as String?) ??
                        (book['cover_image'] as String?) ??
                        (book['coverUrl'] as String?) ??
                        '';
                    final chunkCount = book['chunk_count'] is int
                        ? book['chunk_count'] as int
                        : null;

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openBookDetails(book),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ElBookCoverArtwork(
                                    title: loc.title,
                                    author: author,
                                    category: category,
                                    coverUrl: coverUrl,
                                    pageOrChunkCount: chunkCount,
                                  ),
                                  PositionedDirectional(
                                    top: 8,
                                    end: 8,
                                    child: Material(
                                      color:
                                          Colors.black.withValues(alpha: 0.68),
                                      borderRadius: BorderRadius.circular(999),
                                      child: InkWell(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        onTap: () => _startChatWithBook(book),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4.5,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.forum_rounded,
                                                size: 12,
                                                color: colors.primaryCyan,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                strings.isAr ? 'حاور' : 'Chat',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BidiText(
                                    loc.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    fallbackRtl: strings.isAr,
                                    style: const TextStyle(
                                      fontSize: 13.2,
                                      fontWeight: FontWeight.w800,
                                      height: 1.25,
                                    ),
                                  ),
                                  if (author.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    BidiText(
                                      author,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.2,
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Theological Articles
  // ---------------------------------------------------------------------------

  Widget _buildArticlesList(ElAppColors colors, AppStrings strings) {
    if (_articles.isEmpty) {
      return Center(
        child: Text(
          strings.isAr
              ? 'لا توجد مقالات منشورة.'
              : 'No published articles yet.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: _articles.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final article = _articles[index];
        final title = (article['title'] as String?) ?? 'Article';
        final rawExcerpt = (article['excerpt'] as String?) ??
            (article['summary'] as String?) ??
            '';
        final excerpt = HtmlContentNormalizer.toPlainText(rawExcerpt);
        final category = (article['category'] as String?) ?? '';
        final coverUrl = (article['cover_image'] as String?) ??
            (article['cover_url'] as String?) ??
            '';

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openArticleReader(article),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (coverUrl.trim().isNotEmpty)
                  SizedBox(
                    height: 150,
                    child: ElMediaImage(
                      imageUrl: coverUrl,
                      fit: BoxFit.cover,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (category.isNotEmpty) ...[
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: StatusPill(label: category),
                        ),
                        const SizedBox(height: 10),
                      ],
                      BidiText(
                        title,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (excerpt.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        BidiText(
                          excerpt,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: colors.mutedForeground,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Worship Music Hub (Albums & Songs with Lyrics + 3 Stem Badges)
  // ---------------------------------------------------------------------------

  Widget _buildWorshipSection(ElAppColors colors, AppStrings strings) {
    final isAr = strings.isAr;
    final filteredAlbums = _filteredAlbums;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            controller: _musicSearchController,
            onChanged: _onMusicQueryChanged,
            decoration: InputDecoration(
              hintText: isAr
                  ? 'ابحث عن ترنيمة، مرنم، ألبوم، أو كلمات...'
                  : 'Search hymns, artists, albums, or lyrics...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searchingMusic
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _musicQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _musicSearchController.clear();
                            _onMusicQueryChanged('');
                          },
                        )
                      : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: ElTopSegmentedBar<int>(
            height: 38,
            compact: true,
            selected: _worshipSubTab,
            onChanged: (v) => setState(() => _worshipSubTab = v),
            items: [
              ElSegmentItem<int>(
                value: 0,
                icon: Icons.album_outlined,
                label: isAr ? 'الألبومات' : 'Albums',
                badge: '${filteredAlbums.length}',
              ),
              ElSegmentItem<int>(
                value: 1,
                icon: Icons.queue_music_rounded,
                label: isAr ? 'الترانيم' : 'Songs',
                badge: _songs.isNotEmpty ? '${_songs.length}' : null,
              ),
            ],
          ),
        ),
        Expanded(
          child: _worshipSubTab == 0
              ? _buildAlbumsGrid(filteredAlbums, colors, strings)
              : _buildSongsList(_songs, colors, strings),
        ),
      ],
    );
  }

  Widget _buildAlbumsGrid(
    List<Map<String, dynamic>> albums,
    ElAppColors colors,
    AppStrings strings,
  ) {
    if (albums.isEmpty) {
      return Center(
        child: Text(
          strings.isAr
              ? 'لا توجد ألبومات ترانيم مطابقة.'
              : 'No matching worship albums.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.76,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        final title = (strings.isAr &&
                (album['title_ar'] as String?)?.isNotEmpty == true)
            ? album['title_ar'] as String
            : ((album['title'] as String?) ?? 'Album');
        final artist = (strings.isAr &&
                (album['artist_name_ar'] as String?)?.isNotEmpty == true)
            ? album['artist_name_ar'] as String
            : ((album['artist_name'] as String?) ?? '');
        final cover = (album['cover_image'] as String?) ?? '';
        final songCount = album['song_count'] is int
            ? album['song_count'] as int
            : null;

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openAlbumTracks(album),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ElMediaImage(
                        imageUrl: cover,
                        fit: BoxFit.cover,
                        fallback: ColoredBox(
                          color: colors.surfaceLow,
                          child: Icon(
                            Icons.album_rounded,
                            size: 42,
                            color: colors.primaryCyan,
                          ),
                        ),
                      ),
                      if (songCount != null && songCount > 0)
                        PositionedDirectional(
                          bottom: 8,
                          end: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              strings.isAr
                                  ? '$songCount ترنيمة'
                                  : '$songCount tracks',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BidiText(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (artist.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        BidiText(
                          artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSongsList(
    List<Map<String, dynamic>> rawSongs,
    ElAppColors colors,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    final audio = ref.watch(audioDockControllerProvider);

    if (rawSongs.isEmpty) {
      return Center(
        child: Text(
          isAr ? 'لا توجد ترانيم مطابقة.' : 'No matching worship tracks.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      itemCount: rawSongs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final raw = rawSongs[index];
        final item = WorshipSongItem.fromJson(raw);
        final isActive = audio.currentSong?.id == item.id && !audio.isTts;

        return _WorshipSongTile(
          item: item,
          isActive: isActive,
          isPlaying: isActive && audio.isPlaying,
          isAr: isAr,
          onPlay: ({WorshipTrackMode? mode, bool openLyrics = false}) {
            ref.read(audioDockControllerProvider.notifier).playWorshipSong(
                  raw,
                  queueContext: rawSongs,
                  initialMode: mode,
                );
            if (openLyrics) {
              showWorshipPlayerSheet(
                context,
                initialTab: WorshipPlayerTab.lyrics,
              );
            }
          },
        );
      },
    );
  }
}

class _WorshipSongTile extends StatelessWidget {
  const _WorshipSongTile({
    required this.item,
    required this.isActive,
    required this.isPlaying,
    required this.isAr,
    required this.onPlay,
  });

  final WorshipSongItem item;
  final bool isActive;
  final bool isPlaying;
  final bool isAr;
  final void Function({WorshipTrackMode? mode, bool openLyrics}) onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;

    return Card(
      color: isActive
          ? colors.primaryCyan.withValues(alpha: colors.isDark ? 0.12 : 0.08)
          : colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isActive
              ? colors.primaryCyan.withValues(alpha: 0.45)
              : colors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onPlay(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ElMediaImage(
                      imageUrl: item.rawCover,
                      borderRadius: BorderRadius.circular(12),
                      fallback: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.music_note_rounded,
                          color: colors.primaryCyan,
                        ),
                      ),
                    ),
                    if (isActive)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isPlaying
                              ? Icons.graphic_eq_rounded
                              : Icons.pause_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BidiText(
                      item.displayTitle(isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color:
                            isActive ? colors.primaryCyan : colors.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    BidiText(
                      item.displayArtist(isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.mutedForeground,
                      ),
                    ),
                    if (item.hasLyrics ||
                        item.hasInstrumental ||
                        item.hasVocals) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          if (item.hasLyrics)
                            _MiniStemBadge(
                              label: isAr ? 'كلمات' : 'Lyrics',
                              colors: colors,
                            ),
                          if (item.hasInstrumental)
                            _MiniStemBadge(
                              label: isAr ? 'موسيقى' : 'Instrumental',
                              colors: colors,
                            ),
                          if (item.hasVocals)
                            _MiniStemBadge(
                              label: isAr ? 'صوت' : 'Vocals',
                              colors: colors,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (item.hasLyrics)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isAr ? 'فتح الكلمات' : 'Open lyrics',
                  icon: Icon(
                    Icons.lyrics_outlined,
                    size: 19,
                    color: colors.primaryCyan,
                  ),
                  onPressed: () => onPlay(openLyrics: true),
                ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 19,
                  color: colors.mutedForeground,
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'full':
                      onPlay(mode: WorshipTrackMode.full);
                    case 'instrumental':
                      onPlay(mode: WorshipTrackMode.instrumental);
                    case 'vocals':
                      onPlay(mode: WorshipTrackMode.vocals);
                    case 'lyrics':
                      onPlay(openLyrics: true);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'full',
                    child: Row(
                      children: [
                        const Icon(Icons.library_music_rounded, size: 18),
                        const SizedBox(width: 10),
                        Text(WorshipTrackMode.full.label(isAr)),
                      ],
                    ),
                  ),
                  if (item.hasInstrumental)
                    PopupMenuItem(
                      value: 'instrumental',
                      child: Row(
                        children: [
                          const Icon(Icons.piano_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(WorshipTrackMode.instrumental.label(isAr)),
                        ],
                      ),
                    ),
                  if (item.hasVocals)
                    PopupMenuItem(
                      value: 'vocals',
                      child: Row(
                        children: [
                          const Icon(Icons.mic_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(WorshipTrackMode.vocals.label(isAr)),
                        ],
                      ),
                    ),
                  if (item.hasLyrics)
                    PopupMenuItem(
                      value: 'lyrics',
                      child: Row(
                        children: [
                          const Icon(Icons.lyrics_outlined, size: 18),
                          const SizedBox(width: 10),
                          Text(isAr ? 'عرض الكلمات' : 'View Lyrics'),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStemBadge extends StatelessWidget {
  const _MiniStemBadge({
    required this.label,
    required this.colors,
  });

  final String label;
  final ElAppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: colors.surfaceLow,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

class _BookDetailsSheet extends ConsumerWidget {
  const _BookDetailsSheet({
    required this.book,
    required this.onChatWithBook,
    required this.onReadPages,
  });

  final Map<String, dynamic> book;
  final VoidCallback onChatWithBook;
  final VoidCallback onReadPages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final loc = _ExploreScreenState._localizedBookInfo(book, strings.language);
    final author = (book['author'] as String?) ?? '';
    final rawCategory = (book['category'] as String?) ?? '';
    final category =
        _ExploreScreenState._localizeBookCategory(rawCategory, isAr);
    final coverUrl = (book['cover_url'] as String?) ??
        (book['cover_image'] as String?) ??
        (book['coverUrl'] as String?) ??
        '';
    final chunkCount = book['chunk_count'] is int ? book['chunk_count'] as int : 0;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  height: 138,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ElBookCoverArtwork(
                      title: loc.title,
                      author: author,
                      category: category,
                      coverUrl: coverUrl,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (category.isNotEmpty) ...[
                        StatusPill(label: category),
                        const SizedBox(height: 8),
                      ],
                      BidiText(
                        loc.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: colors.foreground,
                          height: 1.28,
                        ),
                      ),
                      if (author.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        BidiText(
                          author,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                      if (chunkCount > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          isAr
                              ? '$chunkCount مقطع مفهرس للبحث الذكي'
                              : '$chunkCount indexed RAG segments',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.primaryCyan,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (loc.description.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: BidiText(
                    loc.description,
                    style: TextStyle(
                      fontSize: 13.8,
                      height: 1.55,
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElPrimaryButton(
              useGradient: true,
              icon: Icons.forum_rounded,
              label: strings.chatWithBook,
              onPressed: onChatWithBook,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              onPressed: onReadPages,
              icon: const Icon(Icons.auto_stories_outlined, size: 18),
              label: Text(strings.readBookPages),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookReaderSheet extends ConsumerStatefulWidget {
  const _BookReaderSheet({
    required this.book,
    required this.onChatWithBook,
  });

  final Map<String, dynamic> book;
  final VoidCallback onChatWithBook;

  @override
  ConsumerState<_BookReaderSheet> createState() => _BookReaderSheetState();
}

class _BookReaderSheetState extends ConsumerState<_BookReaderSheet> {
  List<Map<String, dynamic>> _chunks = const [];
  int _pageIndex = 0;
  String _fallbackContent = '';
  String _searchQuery = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadChunks();
  }

  Future<void> _loadChunks({String? search}) async {
    setState(() => _loading = true);
    try {
      final id = '${widget.book['id'] ?? ''}';
      final data = await ref.read(elAppApiClientProvider).readLibrarySource(
            sourceId: id,
            search: search,
          );
      final rawChunks = data['chunks'];
      if (rawChunks is List && rawChunks.isNotEmpty) {
        final parsed = rawChunks
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (mounted) {
          setState(() {
            _chunks = parsed;
            _pageIndex = 0;
            _loading = false;
          });
        }
        return;
      }

      final text = (data['content'] as String?) ??
          (data['text'] as String?) ??
          (widget.book['description'] as String?) ??
          '';
      if (mounted) {
        setState(() {
          _chunks = const [];
          _fallbackContent = text;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _chunks = const [];
          _fallbackContent = (widget.book['description'] as String?) ?? '';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final loc =
        _ExploreScreenState._localizedBookInfo(widget.book, strings.language);
    final author = (widget.book['author'] as String?) ?? '';
    final coverUrl = (widget.book['cover_url'] as String?) ?? '';

    final currentText = _chunks.isNotEmpty
        ? ((_chunks[_pageIndex.clamp(0, _chunks.length - 1)]['content']
                as String?) ??
            '')
        : _fallbackContent;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 46,
                  height: 64,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ElBookCoverArtwork(
                      title: loc.title,
                      author: author,
                      coverUrl: coverUrl,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BidiText(
                        loc.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: colors.foreground,
                        ),
                      ),
                      if (author.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        BidiText(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: widget.onChatWithBook,
                  icon: Icon(
                    Icons.forum_rounded,
                    size: 16,
                    color: colors.primaryCyan,
                  ),
                  label: Text(
                    isAr ? 'حاور الكتاب' : 'Chat',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                _searchQuery = v.trim();
                _loadChunks(search: _searchQuery);
              },
              decoration: InputDecoration(
                hintText: isAr
                    ? 'ابحث داخل نص الكتاب...'
                    : 'Search inside book pages...',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      child: BidiMarkdown(
                        data: currentText,
                        fallbackRtl: isAr,
                      ),
                    ),
            ),
            if (_chunks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: _pageIndex > 0
                        ? () => setState(() => _pageIndex -= 1)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: Text(isAr ? 'السابق' : 'Prev'),
                  ),
                  Text(
                    isAr
                        ? 'مقطع ${_pageIndex + 1} من ${_chunks.length}'
                        : 'Page ${_pageIndex + 1} of ${_chunks.length}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextButton.icon(
                    onPressed: _pageIndex < _chunks.length - 1
                        ? () => setState(() => _pageIndex += 1)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: Text(isAr ? 'التالي' : 'Next'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArticleReaderSheet extends ConsumerWidget {
  const _ArticleReaderSheet({required this.article});

  final Map<String, dynamic> article;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final title = (article['title'] as String?) ?? 'Article';
    final rawBody = (article['body_html'] as String?) ??
        (article['content'] as String?) ??
        (article['body'] as String?) ??
        (article['summary'] as String?) ??
        (article['excerpt'] as String?) ??
        '';
    final coverUrl = (article['cover_image'] as String?) ??
        (article['cover_url'] as String?) ??
        '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ListView(
          children: [
            if (coverUrl.trim().isNotEmpty) ...[
              SizedBox(
                height: 180,
                child: ElMediaImage(
                  imageUrl: coverUrl,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              const SizedBox(height: 14),
            ],
            BidiText(
              title,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 14),
            BidiMarkdown(
              data: rawBody,
              fallbackRtl: strings.language.isRtl,
            ),
          ],
        ),
      ),
    );
  }
}

class _WorshipAlbumTracksSheet extends ConsumerStatefulWidget {
  const _WorshipAlbumTracksSheet({required this.album});

  final Map<String, dynamic> album;

  @override
  ConsumerState<_WorshipAlbumTracksSheet> createState() =>
      _WorshipAlbumTracksSheetState();
}

class _WorshipAlbumTracksSheetState
    extends ConsumerState<_WorshipAlbumTracksSheet> {
  List<Map<String, dynamic>> _songs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    final id = '${widget.album['id'] ?? ''}';
    if (id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final songs =
          await ref.read(elAppApiClientProvider).fetchWorshipAlbumSongs(id);
      if (mounted) {
        setState(() {
          _songs = songs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _playAll({bool shuffle = false}) {
    if (_songs.isEmpty) return;
    final items = _songs
        .map((s) => WorshipSongItem.fromJson(s, fallbackAlbum: widget.album))
        .toList();
    ref.read(audioDockControllerProvider.notifier).playWorshipQueue(
          items,
          shuffle: shuffle,
        );
    Navigator.of(context).pop();
    showWorshipPlayerSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final isAr = ref.watch(appStringsProvider).isAr;
    final audio = ref.watch(audioDockControllerProvider);

    final title = (isAr &&
            (widget.album['title_ar'] as String?)?.isNotEmpty == true)
        ? widget.album['title_ar'] as String
        : ((widget.album['title'] as String?) ?? 'Album');
    final artist = (isAr &&
            (widget.album['artist_name_ar'] as String?)?.isNotEmpty == true)
        ? widget.album['artist_name_ar'] as String
        : ((widget.album['artist_name'] as String?) ?? '');
    final cover = (widget.album['cover_image'] as String?) ?? '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.84,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 76,
                  height: 76,
                  child: ElMediaImage(
                    imageUrl: cover,
                    borderRadius: BorderRadius.circular(16),
                    fallback: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.album_rounded,
                        size: 36,
                        color: colors.primaryCyan,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BidiText(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18.5,
                          fontWeight: FontWeight.w900,
                          color: colors.foreground,
                        ),
                      ),
                      if (artist.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        BidiText(
                          artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: colors.primaryCyan,
                          ),
                        ),
                      ],
                      if (!_loading && _songs.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          isAr
                              ? '${_songs.length} ترنيمة'
                              : '${_songs.length} tracks',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (!_loading && _songs.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElPrimaryButton(
                      useGradient: true,
                      icon: Icons.play_arrow_rounded,
                      label: isAr ? 'تشغيل الألبوم' : 'Play All',
                      onPressed: () => _playAll(shuffle: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      onPressed: () => _playAll(shuffle: true),
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: Text(isAr ? 'عشوائي' : 'Shuffle'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _songs.isEmpty
                      ? Center(
                          child: Text(
                            isAr ? 'لا توجد ترانيم.' : 'No tracks found.',
                            style: TextStyle(color: colors.mutedForeground),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _songs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final rawSong = _songs[index];
                            final item = WorshipSongItem.fromJson(
                              rawSong,
                              fallbackAlbum: widget.album,
                            );
                            final isActive =
                                audio.currentSong?.id == item.id &&
                                    !audio.isTts;

                            return _WorshipSongTile(
                              item: item,
                              isActive: isActive,
                              isPlaying: isActive && audio.isPlaying,
                              isAr: isAr,
                              onPlay: ({
                                WorshipTrackMode? mode,
                                bool openLyrics = false,
                              }) {
                                ref
                                    .read(audioDockControllerProvider.notifier)
                                    .playWorshipSong(
                                      rawSong,
                                      queueContext: _songs,
                                      fallbackAlbum: widget.album,
                                      initialMode: mode,
                                    );
                                Navigator.of(context).pop();
                                showWorshipPlayerSheet(
                                  context,
                                  initialTab: openLyrics
                                      ? WorshipPlayerTab.lyrics
                                      : WorshipPlayerTab.player,
                                );
                              },
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
