import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import 'audio_dock_controller.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  int _section = 0; // 0 = Books, 1 = Articles, 2 = Worship
  List<Map<String, dynamic>> _books = const [];
  List<Map<String, dynamic>> _articles = const [];
  List<Map<String, dynamic>> _albums = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadAll);
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(elAppApiClientProvider);
    try {
      final results = await Future.wait([
        api.fetchLibrarySources().catchError((_) => const <Map<String, dynamic>>[]),
        api.fetchArticles().catchError((_) => const <Map<String, dynamic>>[]),
        api.fetchWorshipAlbums().catchError((_) => const <Map<String, dynamic>>[]),
      ]);
      if (mounted) {
        setState(() {
          _books = results[0];
          _articles = results[1];
          _albums = results[2];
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

  void _openBookReader(Map<String, dynamic> book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BookReaderSheet(book: book),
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

    return Scaffold(
      appBar: AppBar(
        title: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment<int>(
              value: 0,
              icon: const Icon(Icons.local_library_outlined, size: 17),
              label: Text(strings.libraryTab),
            ),
            ButtonSegment<int>(
              value: 1,
              icon: const Icon(Icons.article_outlined, size: 17),
              label: Text(strings.articlesTab),
            ),
            ButtonSegment<int>(
              value: 2,
              icon: const Icon(Icons.music_note_outlined, size: 17),
              label: Text(strings.musicTab),
            ),
          ],
          selected: {_section},
          onSelectionChanged: (v) => setState(() => _section = v.first),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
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
                  0 => _buildBooksGrid(colors, strings),
                  1 => _buildArticlesList(colors, strings),
                  _ => _buildAlbumsGrid(colors, strings),
                },
    );
  }

  Widget _buildBooksGrid(ElAppColors colors, AppStrings strings) {
    if (_books.isEmpty) {
      return Center(
        child: Text(
          strings.isAr ? 'لا توجد كتب متاحة حالياً.' : 'No books available.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.66,
      ),
      itemCount: _books.length,
      itemBuilder: (context, index) {
        final book = _books[index];
        final title = (book['title'] as String?) ?? 'Book';
        final author = (book['author'] as String?) ?? '';
        final coverUrl = (book['cover_url'] as String?) ?? '';

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openBookReader(book),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: AppConfig.resolveUrl(coverUrl),
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: colors.surfaceLow,
                            child: Icon(
                              Icons.menu_book_rounded,
                              size: 38,
                              color: colors.primaryCyan,
                            ),
                          ),
                        )
                      : ColoredBox(
                          color: colors.surfaceLow,
                          child: Icon(
                            Icons.menu_book_rounded,
                            size: 38,
                            color: colors.primaryCyan,
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BidiText(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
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
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildArticlesList(ElAppColors colors, AppStrings strings) {
    if (_articles.isEmpty) {
      return Center(
        child: Text(
          strings.isAr ? 'لا توجد مقالات منشورة.' : 'No published articles yet.',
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
        final excerpt = (article['excerpt'] as String?) ??
            (article['summary'] as String?) ??
            '';
        final category = (article['category'] as String?) ?? '';

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openArticleReader(article),
            child: Padding(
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
          ),
        );
      },
    );
  }

  Widget _buildAlbumsGrid(ElAppColors colors, AppStrings strings) {
    if (_albums.isEmpty) {
      return Center(
        child: Text(
          strings.isAr
              ? 'لا توجد ألبومات ترانيم متاحة حالياً.'
              : 'No worship albums available.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.78,
      ),
      itemCount: _albums.length,
      itemBuilder: (context, index) {
        final album = _albums[index];
        final title = (strings.isAr &&
                (album['title_ar'] as String?)?.isNotEmpty == true)
            ? album['title_ar'] as String
            : ((album['title'] as String?) ?? 'Album');
        final artist = (strings.isAr &&
                (album['artist_name_ar'] as String?)?.isNotEmpty == true)
            ? album['artist_name_ar'] as String
            : ((album['artist_name'] as String?) ?? '');
        final cover = (album['cover_image'] as String?) ?? '';

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openAlbumTracks(album),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: cover.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: AppConfig.resolveUrl(cover),
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: colors.surfaceLow,
                            child: Icon(
                              Icons.album_rounded,
                              size: 40,
                              color: colors.primaryCyan,
                            ),
                          ),
                        )
                      : ColoredBox(
                          color: colors.surfaceLow,
                          child: Icon(
                            Icons.album_rounded,
                            size: 40,
                            color: colors.primaryCyan,
                          ),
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
}

class _BookReaderSheet extends ConsumerStatefulWidget {
  const _BookReaderSheet({required this.book});

  final Map<String, dynamic> book;

  @override
  ConsumerState<_BookReaderSheet> createState() => _BookReaderSheetState();
}

class _BookReaderSheetState extends ConsumerState<_BookReaderSheet> {
  int _page = 1;
  String _content = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPage(1);
  }

  Future<void> _loadPage(int page) async {
    setState(() => _loading = true);
    try {
      final id = (widget.book['id'] as String?) ?? '';
      final data = await ref.read(elAppApiClientProvider).readLibrarySource(
            sourceId: id,
            page: page,
          );
      final text = (data['content'] as String?) ??
          (data['text'] as String?) ??
          (widget.book['description'] as String?) ??
          '';
      if (mounted) {
        setState(() {
          _page = page;
          _content = text;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _content = (widget.book['description'] as String?) ?? '';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final title = (widget.book['title'] as String?) ?? 'Book';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BidiText(
              title,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      child: BidiText(
                        _content,
                        style: TextStyle(
                          fontSize: 15.5,
                          height: 1.7,
                          color: colors.foreground,
                        ),
                      ),
                    ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: _page > 1 ? () => _loadPage(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Prev'),
                ),
                Text('Page $_page'),
                TextButton.icon(
                  onPressed: () => _loadPage(_page + 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Next'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleReaderSheet extends StatelessWidget {
  const _ArticleReaderSheet({required this.article});

  final Map<String, dynamic> article;

  static String _stripHtmlIfNeeded(String raw) {
    if (!raw.contains('<')) return raw;
    return raw
        .replaceAll(RegExp(r'</(p|div|h[1-6]|li|br)>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final title = (article['title'] as String?) ?? 'Article';
    final rawBody = (article['content'] as String?) ??
        (article['body'] as String?) ??
        (article['excerpt'] as String?) ??
        '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ListView(
          children: [
            BidiText(
              title,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 14),
            BidiMarkdown(data: _stripHtmlIfNeeded(rawBody)),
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

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final isAr = ref.watch(appStringsProvider).isAr;
    final title = (isAr &&
            (widget.album['title_ar'] as String?)?.isNotEmpty == true)
        ? widget.album['title_ar'] as String
        : ((widget.album['title'] as String?) ?? 'Album');

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BidiText(
              title,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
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
                      : ListView.builder(
                          itemCount: _songs.length,
                          itemBuilder: (context, index) {
                            final song = _songs[index];
                            final songTitle = (isAr &&
                                    (song['title_ar'] as String?)?.isNotEmpty ==
                                        true)
                                ? song['title_ar'] as String
                                : ((song['title'] as String?) ??
                                    'Track ${index + 1}');
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    colors.primaryCyan.withValues(alpha: 0.14),
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  color: colors.primaryCyan,
                                ),
                              ),
                              title: BidiText(
                                songTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: () {
                                ref
                                    .read(audioDockControllerProvider.notifier)
                                    .playWorshipSong(song);
                                Navigator.of(context).pop();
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
