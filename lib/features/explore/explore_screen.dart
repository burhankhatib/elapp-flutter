import 'dart:async';

import 'package:flutter/services.dart';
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
import 'worship_library_controller.dart';
import 'worship_player_sheet.dart';

enum _BookSortOrder {
  featured,
  titleAsc,
  mostSegments;

  String label(bool isAr) => switch (this) {
        _BookSortOrder.featured => isAr ? 'المقترحة' : 'Featured',
        _BookSortOrder.titleAsc => isAr ? 'الأبجدي (أ - ي)' : 'Title (A → Z)',
        _BookSortOrder.mostSegments =>
          isAr ? 'الأغزر محتوى' : 'Most Indexed Pages',
      };
}

enum _AlbumSortOrder {
  mostPopular,
  mostLiked,
  featured,
  newest,
  mostTracks,
  titleAsc,
  titleDesc,
  artistAsc;

  String? get apiSortValue => switch (this) {
        _AlbumSortOrder.mostPopular => 'most_popular',
        _AlbumSortOrder.mostLiked => 'most_liked',
        _AlbumSortOrder.newest => 'newest',
        _AlbumSortOrder.titleAsc => 'title_asc',
        _AlbumSortOrder.artistAsc => 'artist_asc',
        _ => null,
      };

  String label(bool isAr) => switch (this) {
        _AlbumSortOrder.mostPopular =>
          isAr ? 'الأكثر شعبية 🔥' : 'Most Popular 🔥',
        _AlbumSortOrder.mostLiked => isAr ? 'الأكثر إعجاباً' : 'Most Liked',
        _AlbumSortOrder.featured => isAr ? 'المقترحة' : 'Featured',
        _AlbumSortOrder.newest => isAr ? 'الأحدث إصداراً' : 'Newest Release',
        _AlbumSortOrder.mostTracks => isAr ? 'الأكثر ترانيم' : 'Most Tracks',
        _AlbumSortOrder.titleAsc => isAr ? 'الأبجدي (أ - ي)' : 'Title (A → Z)',
        _AlbumSortOrder.titleDesc => isAr ? 'الأبجدي (ي - أ)' : 'Title (Z → A)',
        _AlbumSortOrder.artistAsc => isAr ? 'حسب المرنم' : 'By Artist (A → Z)',
      };
}

enum _SongSortOrder {
  mostPopular,
  trending,
  mostPlayed,
  mostLiked,
  mostSaved,
  newest,
  featured,
  titleAsc,
  titleDesc,
  artistAsc,
  shortest,
  longest;

  String? get apiSortValue => switch (this) {
        _SongSortOrder.mostPopular => 'most_popular',
        _SongSortOrder.trending => 'trending',
        _SongSortOrder.mostPlayed => 'most_played',
        _SongSortOrder.mostLiked => 'most_liked',
        _SongSortOrder.mostSaved => 'most_saved',
        _SongSortOrder.newest => 'newest',
        _SongSortOrder.titleAsc => 'title_asc',
        _SongSortOrder.artistAsc => 'artist_asc',
        _SongSortOrder.shortest => 'shortest',
        _SongSortOrder.longest => 'longest',
        _ => null,
      };

  String label(bool isAr) => switch (this) {
        _SongSortOrder.mostPopular =>
          isAr ? 'الأكثر شعبية 🔥' : 'Most Popular 🔥',
        _SongSortOrder.trending => isAr ? 'الرائجة الآن ⚡' : 'Trending Now ⚡',
        _SongSortOrder.mostPlayed => isAr ? 'الأكثر استماعاً' : 'Most Played',
        _SongSortOrder.mostLiked => isAr ? 'الأكثر إعجاباً' : 'Most Liked',
        _SongSortOrder.mostSaved => isAr ? 'الأكثر حفظاً' : 'Most Saved',
        _SongSortOrder.newest => isAr ? 'الأحدث' : 'Newest',
        _SongSortOrder.featured => isAr ? 'المقترحة' : 'Featured',
        _SongSortOrder.titleAsc => isAr ? 'الأبجدي (أ - ي)' : 'Title (A → Z)',
        _SongSortOrder.titleDesc => isAr ? 'الأبجدي (ي - أ)' : 'Title (Z → A)',
        _SongSortOrder.artistAsc => isAr ? 'حسب المرنم' : 'By Artist (A → Z)',
        _SongSortOrder.shortest => isAr ? 'الأقصر مدة' : 'Shortest First',
        _SongSortOrder.longest => isAr ? 'الأطول مدة' : 'Longest First',
      };
}

enum _ArtistSortOrder {
  mostPopular,
  mostSongs,
  mostAlbums,
  nameAsc;

  String label(bool isAr) => switch (this) {
        _ArtistSortOrder.mostPopular =>
          isAr ? 'الأكثر شعبية 🔥' : 'Most Popular 🔥',
        _ArtistSortOrder.mostSongs => isAr ? 'الأكثر ترانيم' : 'Most Songs',
        _ArtistSortOrder.mostAlbums => isAr ? 'الأكثر ألبومات' : 'Most Albums',
        _ArtistSortOrder.nameAsc => isAr ? 'الأبجدي (أ - ي)' : 'Name (A → Z)',
      };
}

class _WorshipGenreOption {
  const _WorshipGenreOption({
    required this.id,
    required this.labelAr,
    required this.labelEn,
  });

  final String id;
  final String labelAr;
  final String labelEn;

  String label(bool isAr) => isAr ? labelAr : labelEn;
}

const List<_WorshipGenreOption> _kWorshipGenreOptions = [
  _WorshipGenreOption(
    id: 'praise',
    labelAr: 'تسبيح وحمد',
    labelEn: 'Praise & Adoration',
  ),
  _WorshipGenreOption(
    id: 'quiet_prayer',
    labelAr: 'صلاة وتأمل',
    labelEn: 'Prayer & Quiet',
  ),
  _WorshipGenreOption(
    id: 'comfort_peace',
    labelAr: 'تعزية وسلام',
    labelEn: 'Comfort & Peace',
  ),
  _WorshipGenreOption(
    id: 'grace_forgiveness',
    labelAr: 'توبة ونعمة',
    labelEn: 'Grace & Forgiveness',
  ),
  _WorshipGenreOption(
    id: 'cross_redemption',
    labelAr: 'الصليب والفداء',
    labelEn: 'Cross & Redemption',
  ),
  _WorshipGenreOption(
    id: 'psalms',
    labelAr: 'مزامير',
    labelEn: 'Psalms',
  ),
  _WorshipGenreOption(
    id: 'resurrection',
    labelAr: 'القيامة والنصرة',
    labelEn: 'Resurrection',
  ),
  _WorshipGenreOption(
    id: 'christmas',
    labelAr: 'الميلاد',
    labelEn: 'Nativity',
  ),
];

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({
    super.key,
    this.initialSection = 0,
    this.worshipOnlyMode = false,
  });

  final int initialSection;
  final bool worshipOnlyMode;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  static const int _songsPageSize = 80;

  late int _section; // 0 = Books, 1 = Articles, 2 = Worship
  int _worshipSubTab = 0; // 0 = Albums, 1 = Songs, 2 = Artists, 3 = My Music

  List<Map<String, dynamic>> _books = const [];
  List<Map<String, dynamic>> _articles = const [];
  List<Map<String, dynamic>> _albums = const [];
  List<Map<String, dynamic>> _songs = const [];
  List<Map<String, dynamic>> _artists = const [];

  final _bookFilterController = TextEditingController();
  final _articleFilterController = TextEditingController();
  final _musicSearchController = TextEditingController();
  Timer? _musicSearchDebounce;

  // Books & Articles filter/sort state
  String _bookFilter = '';
  String? _selectedBookCategory;
  _BookSortOrder _bookSort = _BookSortOrder.featured;
  String _articleFilter = '';

  // Worship Music filter & sort state
  String _musicQuery = '';
  bool _searchingMusic = false;
  bool _hasMoreSongs = false;
  bool _loadingMoreSongs = false;
  Map<String, dynamic>? _selectedArtistFilter;
  String? _selectedGenreId;
  bool _onlyLikedSongs = false;
  bool _onlyWithLyrics = false;
  bool _onlyWithInstrumental = false;
  bool _onlyWithVocals = false;
  bool _onlyWithChords = false;
  _AlbumSortOrder _albumSort = _AlbumSortOrder.mostPopular;
  _SongSortOrder _songSort = _SongSortOrder.mostPopular;
  _ArtistSortOrder _artistSort = _ArtistSortOrder.mostPopular;

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _section = widget.worshipOnlyMode ? 2 : widget.initialSection;
    Future.microtask(_loadAll);
  }

  @override
  void dispose() {
    _musicSearchDebounce?.cancel();
    _bookFilterController.dispose();
    _articleFilterController.dispose();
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
        if (widget.worshipOnlyMode)
          Future.value(const <Map<String, dynamic>>[])
        else
          api
              .fetchLibrarySources()
              .catchError((_) => const <Map<String, dynamic>>[]),
        if (widget.worshipOnlyMode)
          Future.value(const <Map<String, dynamic>>[])
        else
          api.fetchArticles().catchError((_) => const <Map<String, dynamic>>[]),
        api
            .fetchWorshipAlbums(
              limit: 120,
              sort: _albumSort.apiSortValue,
            )
            .catchError((_) => const <Map<String, dynamic>>[]),
        api
            .searchWorshipCatalog(
              type: 'songs',
              limit: _songsPageSize,
              sort: _songSort.apiSortValue,
              genre: _selectedGenreId,
              onlyInstrumental: _onlyWithInstrumental,
              onlyVocals: _onlyWithVocals,
              onlyLyrics: _onlyWithLyrics,
              onlyChords: _onlyWithChords,
            )
            .catchError((_) => const <String, dynamic>{}),
        api
            .searchWorshipCatalog(
              type: 'artists',
              limit: 100,
              sort: 'most_popular',
            )
            .catchError((_) => const <String, dynamic>{}),
      ]);
      final rawSongsPayload = results[3] as Map<String, dynamic>;
      final initialSongs = (rawSongsPayload['songs'] is List)
          ? (rawSongsPayload['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      final rawArtistsPayload = results[4] as Map<String, dynamic>;
      final initialArtists = (rawArtistsPayload['artists'] is List)
          ? (rawArtistsPayload['artists'] as List)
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
          _artists = initialArtists;
          _hasMoreSongs = rawSongsPayload['hasMoreSongs'] == true ||
              initialSongs.length >= _songsPageSize;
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

  Future<void> _refreshSongsFromApi({bool loadMore = false}) async {
    final api = ref.read(elAppApiClientProvider);
    final offset = loadMore ? _songs.length : 0;
    final artistId = _selectedArtistFilter?['id']?.toString();
    if (loadMore) {
      if (_loadingMoreSongs || !_hasMoreSongs) return;
      setState(() => _loadingMoreSongs = true);
    } else {
      setState(() => _searchingMusic = true);
    }

    try {
      final catalog = await api.searchWorshipCatalog(
        query: _musicQuery,
        type: _musicQuery.isEmpty ? 'songs' : 'all',
        limit: _songsPageSize,
        offset: offset,
        artistId: artistId,
        genre: _selectedGenreId,
        sort: _songSort.apiSortValue,
        onlyInstrumental: _onlyWithInstrumental,
        onlyVocals: _onlyWithVocals,
        onlyLyrics: _onlyWithLyrics,
        onlyChords: _onlyWithChords,
      );
      final fetched = (catalog['songs'] is List)
          ? (catalog['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        if (loadMore) {
          final existingIds = _songs.map((s) => '${s['id']}').toSet();
          final merged = [
            ..._songs,
            ...fetched.where((s) => existingIds.add('${s['id']}')),
          ];
          _songs = merged;
        } else {
          _songs = fetched;
          if (_musicQuery.isNotEmpty &&
              fetched.isNotEmpty &&
              _filteredAndSortedAlbums(ref.read(appStringsProvider).isAr)
                  .isEmpty &&
              _worshipSubTab == 0) {
            _worshipSubTab = 1;
          }
        }
        _hasMoreSongs = catalog['hasMoreSongs'] == true ||
            fetched.length >= _songsPageSize;
        _searchingMusic = false;
        _loadingMoreSongs = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchingMusic = false;
        _loadingMoreSongs = false;
      });
    }
  }

  void _onMusicQueryChanged(String value) {
    _musicSearchDebounce?.cancel();
    final trimmed = value.trim();
    setState(() {
      _musicQuery = trimmed;
      _searchingMusic = true;
    });

    _musicSearchDebounce = Timer(const Duration(milliseconds: 280), () {
      _refreshSongsFromApi(loadMore: false);
    });
  }

  void _setArtistFilter(Map<String, dynamic>? artist) {
    setState(() {
      _selectedArtistFilter = artist;
    });
    _refreshSongsFromApi(loadMore: false);
  }

  bool get _hasActiveSongFilters =>
      _selectedArtistFilter != null ||
      _selectedGenreId != null ||
      _onlyLikedSongs ||
      _onlyWithLyrics ||
      _onlyWithInstrumental ||
      _onlyWithVocals ||
      _onlyWithChords;

  void _resetAllMusicFilters() {
    final needsServerRefresh = _selectedArtistFilter != null ||
        _selectedGenreId != null ||
        _onlyWithLyrics ||
        _onlyWithInstrumental ||
        _onlyWithVocals ||
        _onlyWithChords ||
        _songSort != _SongSortOrder.mostPopular;
    setState(() {
      _selectedArtistFilter = null;
      _selectedGenreId = null;
      _onlyLikedSongs = false;
      _onlyWithLyrics = false;
      _onlyWithInstrumental = false;
      _onlyWithVocals = false;
      _onlyWithChords = false;
      _songSort = _SongSortOrder.mostPopular;
      _albumSort = _AlbumSortOrder.mostPopular;
    });
    if (needsServerRefresh) {
      _refreshSongsFromApi(loadMore: false);
    }
  }

  static String _artistDisplayName(Map<String, dynamic> artist, bool isAr) {
    final ar = (artist['name_ar'] as String?)?.trim() ?? '';
    final en = (artist['name'] as String?)?.trim() ?? '';
    if (isAr && ar.isNotEmpty) return ar;
    return en.isNotEmpty ? en : ar;
  }

  static String _albumDisplayTitle(Map<String, dynamic> album, bool isAr) {
    final ar = (album['title_ar'] as String?)?.trim() ?? '';
    final en = (album['title'] as String?)?.trim() ?? '';
    if (isAr && ar.isNotEmpty) return ar;
    return en.isNotEmpty ? en : (ar.isNotEmpty ? ar : 'Album');
  }

  static String _albumDisplayArtist(Map<String, dynamic> album, bool isAr) {
    final ar = (album['artist_name_ar'] as String?)?.trim() ?? '';
    final en = (album['artist_name'] as String?)?.trim() ?? '';
    if (isAr && ar.isNotEmpty) return ar;
    return en.isNotEmpty ? en : ar;
  }

  List<Map<String, dynamic>> _filteredAndSortedAlbums(bool isAr) {
    final selectedArtistId = _selectedArtistFilter?['id']?.toString() ?? '';
    final q = _musicQuery.toLowerCase();

    final list = _albums.where((album) {
      if (selectedArtistId.isNotEmpty) {
        final primaryId = '${album['artist_id'] ?? ''}';
        final contributors = album['contributor_artist_ids'] is List
            ? (album['contributor_artist_ids'] as List)
                .map((e) => '$e')
                .toList()
            : const <String>[];
        if (primaryId != selectedArtistId &&
            !contributors.contains(selectedArtistId)) {
          return false;
        }
      }
      if (q.isEmpty) return true;
      final t = ((album['title'] as String?) ?? '').toLowerCase();
      final tAr = ((album['title_ar'] as String?) ?? '').toLowerCase();
      final a = ((album['artist_name'] as String?) ?? '').toLowerCase();
      final aAr = ((album['artist_name_ar'] as String?) ?? '').toLowerCase();
      return t.contains(q) ||
          tAr.contains(q) ||
          a.contains(q) ||
          aAr.contains(q);
    }).toList();

    switch (_albumSort) {
      case _AlbumSortOrder.mostPopular:
        list.sort((a, b) {
          final pa = (a['popularity_score'] as num?)?.toInt() ??
              ((a['total_likes'] as num?)?.toInt() ?? 0) * 10 +
                  ((a['total_plays'] as num?)?.toInt() ?? 0) * 3;
          final pb = (b['popularity_score'] as num?)?.toInt() ??
              ((b['total_likes'] as num?)?.toInt() ?? 0) * 10 +
                  ((b['total_plays'] as num?)?.toInt() ?? 0) * 3;
          if (pb != pa) return pb.compareTo(pa);
          final ca = (a['song_count'] as num?)?.toInt() ?? 0;
          final cb = (b['song_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      case _AlbumSortOrder.mostLiked:
        list.sort((a, b) {
          final la = (a['total_likes'] as num?)?.toInt() ?? 0;
          final lb = (b['total_likes'] as num?)?.toInt() ?? 0;
          if (lb != la) return lb.compareTo(la);
          final pa = (a['total_plays'] as num?)?.toInt() ?? 0;
          final pb = (b['total_plays'] as num?)?.toInt() ?? 0;
          return pb.compareTo(pa);
        });
      case _AlbumSortOrder.featured:
        break;
      case _AlbumSortOrder.newest:
        list.sort((a, b) {
          final da = (a['release_date'] as String?) ?? '';
          final db = (b['release_date'] as String?) ?? '';
          return db.compareTo(da);
        });
      case _AlbumSortOrder.mostTracks:
        list.sort((a, b) {
          final ca = (a['song_count'] as num?)?.toInt() ?? 0;
          final cb = (b['song_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      case _AlbumSortOrder.titleAsc:
        list.sort(
          (a, b) => _albumDisplayTitle(a, isAr)
              .toLowerCase()
              .compareTo(_albumDisplayTitle(b, isAr).toLowerCase()),
        );
      case _AlbumSortOrder.titleDesc:
        list.sort(
          (a, b) => _albumDisplayTitle(b, isAr)
              .toLowerCase()
              .compareTo(_albumDisplayTitle(a, isAr).toLowerCase()),
        );
      case _AlbumSortOrder.artistAsc:
        list.sort(
          (a, b) => _albumDisplayArtist(a, isAr)
              .toLowerCase()
              .compareTo(_albumDisplayArtist(b, isAr).toLowerCase()),
        );
    }
    return list;
  }

  List<({Map<String, dynamic> raw, WorshipSongItem item})>
      _filteredAndSortedSongs(
    bool isAr,
    WorshipLibraryState libState,
    Map<String, SongLiveStats> liveStats,
  ) {
    final selectedArtistId = _selectedArtistFilter?['id']?.toString() ?? '';

    int effPlays(WorshipSongItem s) => liveStats[s.id]?.playCount ?? s.playCount;
    int effLikes(WorshipSongItem s) => liveStats[s.id]?.likeCount ?? s.likeCount;
    int effSaves(WorshipSongItem s) => liveStats[s.id]?.saveCount ?? s.saveCount;
    int effScore(WorshipSongItem s) {
      final live = liveStats[s.id];
      if (live != null) return live.popularityScore;
      if (s.popularityScore > 0) return s.popularityScore;
      return (s.likeCount * 10) + (s.saveCount * 8) + (s.playCount * 3);
    }

    final paired = <({Map<String, dynamic> raw, WorshipSongItem item})>[];
    for (final raw in _songs) {
      final item = WorshipSongItem.fromJson(raw);
      if (selectedArtistId.isNotEmpty &&
          (item.artistId ?? '') != selectedArtistId) {
        continue;
      }
      if (_selectedGenreId != null &&
          item.genres.isNotEmpty &&
          !item.genres.contains(_selectedGenreId)) {
        continue;
      }
      if (_onlyLikedSongs && !libState.isLiked(item.id)) continue;
      if (_onlyWithLyrics && !item.hasLyrics) continue;
      if (_onlyWithInstrumental && !item.hasInstrumental) continue;
      if (_onlyWithVocals && !item.hasVocals) continue;
      if (_onlyWithChords && !item.hasChords) continue;
      paired.add((raw: raw, item: item));
    }

    switch (_songSort) {
      case _SongSortOrder.mostPopular:
        if (_musicQuery.isEmpty) {
          paired.sort((a, b) => effScore(b.item).compareTo(effScore(a.item)));
        }
      case _SongSortOrder.trending:
      case _SongSortOrder.newest:
      case _SongSortOrder.featured:
        break;
      case _SongSortOrder.mostPlayed:
        paired.sort((a, b) {
          final diff = effPlays(b.item).compareTo(effPlays(a.item));
          return diff != 0
              ? diff
              : effScore(b.item).compareTo(effScore(a.item));
        });
      case _SongSortOrder.mostLiked:
        paired.sort((a, b) {
          final diff = effLikes(b.item).compareTo(effLikes(a.item));
          return diff != 0
              ? diff
              : effScore(b.item).compareTo(effScore(a.item));
        });
      case _SongSortOrder.mostSaved:
        paired.sort((a, b) {
          final diff = effSaves(b.item).compareTo(effSaves(a.item));
          return diff != 0
              ? diff
              : effScore(b.item).compareTo(effScore(a.item));
        });
      case _SongSortOrder.titleAsc:
        paired.sort(
          (a, b) => a.item
              .displayTitle(isAr)
              .toLowerCase()
              .compareTo(b.item.displayTitle(isAr).toLowerCase()),
        );
      case _SongSortOrder.titleDesc:
        paired.sort(
          (a, b) => b.item
              .displayTitle(isAr)
              .toLowerCase()
              .compareTo(a.item.displayTitle(isAr).toLowerCase()),
        );
      case _SongSortOrder.artistAsc:
        paired.sort(
          (a, b) => a.item
              .displayArtist(isAr)
              .toLowerCase()
              .compareTo(b.item.displayArtist(isAr).toLowerCase()),
        );
      case _SongSortOrder.shortest:
        paired.sort((a, b) {
          final da = a.item.durationSeconds ?? 999999;
          final db = b.item.durationSeconds ?? 999999;
          return da.compareTo(db);
        });
      case _SongSortOrder.longest:
        paired.sort((a, b) {
          final da = a.item.durationSeconds ?? 0;
          final db = b.item.durationSeconds ?? 0;
          return db.compareTo(da);
        });
    }
    return paired;
  }

  List<Map<String, dynamic>> _filteredAndSortedArtists(bool isAr) {
    final q = _musicQuery.toLowerCase();
    final list = _artists.where((artist) {
      if (q.isEmpty) return true;
      final en = ((artist['name'] as String?) ?? '').toLowerCase();
      final ar = ((artist['name_ar'] as String?) ?? '').toLowerCase();
      return en.contains(q) || ar.contains(q);
    }).toList();

    switch (_artistSort) {
      case _ArtistSortOrder.mostPopular:
        list.sort((a, b) {
          final pa = (a['popularity_score'] as num?)?.toInt() ??
              ((a['total_likes'] as num?)?.toInt() ?? 0) * 10 +
                  ((a['total_plays'] as num?)?.toInt() ?? 0) * 3;
          final pb = (b['popularity_score'] as num?)?.toInt() ??
              ((b['total_likes'] as num?)?.toInt() ?? 0) * 10 +
                  ((b['total_plays'] as num?)?.toInt() ?? 0) * 3;
          if (pb != pa) return pb.compareTo(pa);
          final ca = (a['song_count'] as num?)?.toInt() ?? 0;
          final cb = (b['song_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      case _ArtistSortOrder.mostSongs:
        list.sort((a, b) {
          final ca = (a['song_count'] as num?)?.toInt() ?? 0;
          final cb = (b['song_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      case _ArtistSortOrder.mostAlbums:
        list.sort((a, b) {
          final ca = (a['album_count'] as num?)?.toInt() ?? 0;
          final cb = (b['album_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      case _ArtistSortOrder.nameAsc:
        list.sort(
          (a, b) => _artistDisplayName(a, isAr)
              .toLowerCase()
              .compareTo(_artistDisplayName(b, isAr).toLowerCase()),
        );
    }
    return list;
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
          title: (locTitle.isNotEmpty && locTitle != 'N/A')
              ? locTitle
              : fallbackTitle,
          description: (locDesc.isNotEmpty && locDesc != 'N/A')
              ? locDesc
              : fallbackDesc,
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
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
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

  void _openArtistShowcase(Map<String, dynamic> artist) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _WorshipArtistShowcaseSheet(
        artist: artist,
        allAlbums: _albums,
        onOpenAlbum: (album) => _openAlbumTracks(album),
      ),
    );
  }

  void _openArtistFilterPicker(bool isAr) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ArtistFilterPickerSheet(
        artists: _artists,
        selectedArtistId: _selectedArtistFilter?['id']?.toString(),
        isAr: isAr,
        onSelect: (artist) => _setArtistFilter(artist),
      ),
    );
  }

  void _openMusicSortPicker(bool isAr) {
    final colors = context.elColors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'ترتيب العرض والشعبية' : 'Sort & Popularity Order',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_worshipSubTab == 0)
                          for (final opt in _AlbumSortOrder.values)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                _albumSort == opt
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: _albumSort == opt
                                    ? colors.primaryCyan
                                    : colors.mutedForeground,
                              ),
                              title: Text(
                                opt.label(isAr),
                                style: TextStyle(
                                  fontWeight: _albumSort == opt
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                              onTap: () {
                                setState(() => _albumSort = opt);
                                Navigator.of(ctx).pop();
                              },
                            )
                        else if (_worshipSubTab == 1)
                          for (final opt in _SongSortOrder.values)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                _songSort == opt
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: _songSort == opt
                                    ? colors.primaryCyan
                                    : colors.mutedForeground,
                              ),
                              title: Text(
                                opt.label(isAr),
                                style: TextStyle(
                                  fontWeight: _songSort == opt
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                              onTap: () {
                                final changed = _songSort != opt;
                                setState(() => _songSort = opt);
                                Navigator.of(ctx).pop();
                                if (changed && opt.apiSortValue != null) {
                                  _refreshSongsFromApi(loadMore: false);
                                }
                              },
                            )
                        else
                          for (final opt in _ArtistSortOrder.values)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                _artistSort == opt
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: _artistSort == opt
                                    ? colors.primaryCyan
                                    : colors.mutedForeground,
                              ),
                              title: Text(
                                opt.label(isAr),
                                style: TextStyle(
                                  fontWeight: _artistSort == opt
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                              onTap: () {
                                setState(() => _artistSort = opt);
                                Navigator.of(ctx).pop();
                              },
                            ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final audioState = ref.watch(audioDockControllerProvider);
    final isMusicPlaying = !audioState.isTts && audioState.isPlaying;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(
          widget.worshipOnlyMode
              ? (isAr ? 'استوديو الترانيم' : 'Worship Music')
              : strings.navExplore,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: colors.foreground,
          ),
        ),
        actions: [
          if (widget.worshipOnlyMode) ...[
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: colors.primaryCyan.withValues(alpha: 0.16),
                foregroundColor: colors.primaryCyan,
              ),
              onPressed: () => ref
                  .read(audioDockControllerProvider.notifier)
                  .playOrToggleDedicatedMusic(toggleIfAlreadyPlaying: true),
              icon: Icon(
                isMusicPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 18,
              ),
              label: Text(
                isMusicPlaying
                    ? (isAr ? 'إيقاف' : 'Pause')
                    : (isAr ? 'تشغيل' : 'Play'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 4),
            if (audioState.currentSong != null)
              IconButton(
                tooltip: isAr ? 'مشغل الاستوديو' : 'Open Player',
                icon: Icon(
                  Icons.tune_rounded,
                  color: colors.primaryCyan,
                ),
                onPressed: () => showWorshipPlayerSheet(context),
              ),
          ],
          IconButton(
            tooltip: isAr ? 'تحديث' : 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
        bottom: widget.worshipOnlyMode
            ? null
            : PreferredSize(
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
  // 1. Theological Books Library (Category Filters, Sorting & Chat with Book)
  // ---------------------------------------------------------------------------

  Widget _buildBooksSection(ElAppColors colors, AppStrings strings) {
    final lang = strings.language;
    final isAr = strings.isAr;
    final query = _bookFilter.trim().toLowerCase();

    final categories = <String>[];
    for (final b in _books) {
      final cat = ((b['category'] as String?) ?? '').trim();
      if (cat.isNotEmpty && !categories.contains(cat)) {
        categories.add(cat);
      }
    }

    final filtered = _books.where((book) {
      final rawCat = ((book['category'] as String?) ?? '').trim();
      if (_selectedBookCategory != null && rawCat != _selectedBookCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      final loc = _localizedBookInfo(book, lang);
      final rawTitle = ((book['title'] as String?) ?? '').toLowerCase();
      final author = ((book['author'] as String?) ?? '').toLowerCase();
      return rawTitle.contains(query) ||
          loc.title.toLowerCase().contains(query) ||
          author.contains(query) ||
          rawCat.toLowerCase().contains(query);
    }).toList();

    switch (_bookSort) {
      case _BookSortOrder.featured:
        break;
      case _BookSortOrder.titleAsc:
        filtered.sort(
          (a, b) => _localizedBookInfo(a, lang)
              .title
              .toLowerCase()
              .compareTo(_localizedBookInfo(b, lang).title.toLowerCase()),
        );
      case _BookSortOrder.mostSegments:
        filtered.sort((a, b) {
          final ca = (a['chunk_count'] as num?)?.toInt() ?? 0;
          final cb = (b['chunk_count'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
    }

    if (_books.isEmpty) {
      return Center(
        child: Text(
          isAr ? 'لا توجد كتب متاحة حالياً.' : 'No books available.',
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
              hintText: isAr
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              PopupMenuButton<_BookSortOrder>(
                initialValue: _bookSort,
                onSelected: (next) => setState(() => _bookSort = next),
                itemBuilder: (_) => [
                  for (final s in _BookSortOrder.values)
                    PopupMenuItem(
                      value: s,
                      child: Text(s.label(isAr)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: StatusPill(
                    label: _bookSort.label(isAr),
                    icon: Icons.swap_vert_rounded,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(isAr ? 'الكل' : 'All'),
                  selected: _selectedBookCategory == null,
                  onSelected: (_) =>
                      setState(() => _selectedBookCategory = null),
                ),
              ),
              for (final cat in categories)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(_localizeBookCategory(cat, isAr)),
                    selected: _selectedBookCategory == cat,
                    onSelected: (_) => setState(
                      () => _selectedBookCategory =
                          _selectedBookCategory == cat ? null : cat,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    isAr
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
                    final category = _localizeBookCategory(rawCategory, isAr);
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
                                                isAr ? 'حاور' : 'Chat',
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
                                    fallbackRtl: isAr,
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
  // 2. Theological Articles (with live search)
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

    final q = _articleFilter.trim().toLowerCase();
    final filtered = _articles.where((article) {
      if (q.isEmpty) return true;
      final title = ((article['title'] as String?) ?? '').toLowerCase();
      final summary = ((article['summary'] as String?) ??
              (article['excerpt'] as String?) ??
              '')
          .toLowerCase();
      return title.contains(q) || summary.contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: TextField(
            controller: _articleFilterController,
            onChanged: (v) => setState(() => _articleFilter = v),
            decoration: InputDecoration(
              hintText: strings.isAr
                  ? 'ابحث في المقالات اللاهوتية...'
                  : 'Search theological articles...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _articleFilter.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _articleFilterController.clear();
                        setState(() => _articleFilter = '');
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
                        ? 'لا توجد مقالات مطابقة.'
                        : 'No matching articles.',
                    style: TextStyle(color: colors.mutedForeground),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final article = filtered[index];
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
                                      alignment:
                                          AlignmentDirectional.centerStart,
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
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Worship Music Hub (Filtering, Ordering, Artists, Liked Songs & Playlists)
  // ---------------------------------------------------------------------------

  Widget _buildWorshipSection(ElAppColors colors, AppStrings strings) {
    final isAr = strings.isAr;
    final libState = ref.watch(worshipLibraryControllerProvider);
    final liveStats = ref.watch(liveSongStatsProvider);
    final filteredAlbums = _filteredAndSortedAlbums(isAr);
    final filteredSongs = _filteredAndSortedSongs(isAr, libState, liveStats);
    final filteredArtists = _filteredAndSortedArtists(isAr);

    final activeSortLabel = switch (_worshipSubTab) {
      0 => _albumSort.label(isAr),
      1 => _songSort.label(isAr),
      _ => _artistSort.label(isAr),
    };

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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: ElTopSegmentedBar<int>(
            height: 38,
            compact: true,
            selected: _worshipSubTab,
            onChanged: (v) => setState(() => _worshipSubTab = v),
            items: [
              ElSegmentItem<int>(
                value: 0,
                icon: Icons.album_outlined,
                label: isAr ? 'ألبومات' : 'Albums',
                badge: '${filteredAlbums.length}',
              ),
              ElSegmentItem<int>(
                value: 1,
                icon: Icons.queue_music_rounded,
                label: isAr ? 'ترانيم' : 'Songs',
                badge: filteredSongs.isNotEmpty
                    ? '${filteredSongs.length}'
                    : null,
              ),
              ElSegmentItem<int>(
                value: 2,
                icon: Icons.mic_external_on_rounded,
                label: strings.artistsTab,
              ),
              ElSegmentItem<int>(
                value: 3,
                icon: Icons.favorite_border_rounded,
                label: strings.myMusicTab,
                badge: libState.likedSongs.isNotEmpty
                    ? '${libState.likedSongs.length}'
                    : null,
              ),
            ],
          ),
        ),
        if (_worshipSubTab != 3)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                StatusPill(
                  label: activeSortLabel,
                  icon: Icons.swap_vert_rounded,
                  onTap: () => _openMusicSortPicker(isAr),
                ),
                if (_worshipSubTab == 0 || _worshipSubTab == 1) ...[
                  const SizedBox(width: 6),
                  StatusPill(
                    label: _selectedArtistFilter != null
                        ? _artistDisplayName(_selectedArtistFilter!, isAr)
                        : strings.allArtists,
                    icon: _selectedArtistFilter != null
                        ? Icons.close_rounded
                        : Icons.person_search_rounded,
                    color: _selectedArtistFilter != null
                        ? colors.primaryCyan
                        : null,
                    onTap: () {
                      if (_selectedArtistFilter != null) {
                        _setArtistFilter(null);
                      } else {
                        _openArtistFilterPicker(isAr);
                      }
                    },
                  ),
                ],
                if (_worshipSubTab == 1) ...[
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? '❤️ المفضلة' : '❤️ Liked'),
                    selected: _onlyLikedSongs,
                    onSelected: (v) => setState(() => _onlyLikedSongs = v),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? 'كلمات' : 'Lyrics'),
                    selected: _onlyWithLyrics,
                    onSelected: (v) {
                      setState(() => _onlyWithLyrics = v);
                      _refreshSongsFromApi(loadMore: false);
                    },
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? 'موسيقى فقط' : 'Instrumental'),
                    selected: _onlyWithInstrumental,
                    onSelected: (v) {
                      setState(() => _onlyWithInstrumental = v);
                      _refreshSongsFromApi(loadMore: false);
                    },
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? 'صوت فقط' : 'Vocals'),
                    selected: _onlyWithVocals,
                    onSelected: (v) {
                      setState(() => _onlyWithVocals = v);
                      _refreshSongsFromApi(loadMore: false);
                    },
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? 'كوردات' : 'Chords'),
                    selected: _onlyWithChords,
                    onSelected: (v) {
                      setState(() => _onlyWithChords = v);
                      _refreshSongsFromApi(loadMore: false);
                    },
                  ),
                  if (_hasActiveSongFilters) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _resetAllMusicFilters,
                      child: Text(isAr ? 'إعادة ضبط' : 'Reset'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        if (_worshipSubTab == 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(isAr ? 'كل الأجواء' : 'All Moods'),
                    selected: _selectedGenreId == null,
                    onSelected: (_) {
                      if (_selectedGenreId == null) return;
                      setState(() => _selectedGenreId = null);
                      _refreshSongsFromApi(loadMore: false);
                    },
                  ),
                ),
                for (final genre in _kWorshipGenreOptions)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(genre.label(isAr)),
                      selected: _selectedGenreId == genre.id,
                      onSelected: (_) {
                        setState(() {
                          _selectedGenreId =
                              _selectedGenreId == genre.id ? null : genre.id;
                        });
                        _refreshSongsFromApi(loadMore: false);
                      },
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: switch (_worshipSubTab) {
            0 => _buildAlbumsGrid(filteredAlbums, colors, strings),
            1 => _buildSongsList(filteredSongs, colors, strings),
            2 => _buildArtistsGrid(filteredArtists, colors, strings),
            _ => _buildMyMusicSection(libState, colors, strings),
          },
        ),
      ],
    );
  }

  Widget _buildAlbumsGrid(
    List<Map<String, dynamic>> albums,
    ElAppColors colors,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    if (albums.isEmpty) {
      return Center(
        child: Text(
          isAr
              ? 'لا توجد ألبومات ترانيم مطابقة.'
              : 'No matching worship albums.',
          style: TextStyle(color: colors.mutedForeground),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.76,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        final title = _albumDisplayTitle(album, isAr);
        final artist = _albumDisplayArtist(album, isAr);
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
                              isAr ? '$songCount ترنيمة' : '$songCount tracks',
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
    List<({Map<String, dynamic> raw, WorshipSongItem item})> pairedSongs,
    ElAppColors colors,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    final audio = ref.watch(audioDockControllerProvider);
    final libState = ref.watch(worshipLibraryControllerProvider);

    if (pairedSongs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isAr ? 'لا توجد ترانيم مطابقة.' : 'No matching worship tracks.',
              style: TextStyle(color: colors.mutedForeground),
            ),
            if (_hasActiveSongFilters) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _resetAllMusicFilters,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: Text(isAr ? 'إلغاء الفلاتر' : 'Clear Filters'),
              ),
            ],
          ],
        ),
      );
    }

    final allItems = pairedSongs.map((p) => p.item).toList();
    final allRaw = pairedSongs.map((p) => p.raw).toList();
    final showLoadMore = _hasMoreSongs && !_onlyLikedSongs;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(
            children: [
              Text(
                isAr
                    ? '${pairedSongs.length} ترنيمة'
                    : '${pairedSongs.length} songs',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.mutedForeground,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .playWorshipQueue(allItems, shuffle: false);
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(isAr ? 'تشغيل الكل' : 'Play All'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .playWorshipQueue(allItems, shuffle: true);
                },
                icon: const Icon(Icons.shuffle_rounded, size: 16),
                label: Text(isAr ? 'عشوائي' : 'Shuffle'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            itemCount: pairedSongs.length + (showLoadMore ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index == pairedSongs.length) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: OutlinedButton.icon(
                      onPressed: _loadingMoreSongs
                          ? null
                          : () => _refreshSongsFromApi(loadMore: true),
                      icon: _loadingMoreSongs
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.expand_more_rounded),
                      label: Text(
                        isAr ? 'تحميل المزيد من الترانيم' : 'Load More Songs',
                      ),
                    ),
                  ),
                );
              }

              final entry = pairedSongs[index];
              final item = entry.item;
              final isActive =
                  audio.currentSong?.id == item.id && !audio.isTts;

              return _WorshipSongTile(
                item: item,
                isActive: isActive,
                isPlaying: isActive && audio.isPlaying,
                isLiked: libState.isLiked(item.id),
                isAr: isAr,
                onToggleLike: () {
                  HapticFeedback.lightImpact();
                  ref
                      .read(worshipLibraryControllerProvider.notifier)
                      .toggleLike(item);
                },
                onAddToPlaylist: () =>
                    showAddToWorshipPlaylistSheet(context, songs: [item]),
                onPlayNext: () {
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .playNextInQueue(item);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      duration: const Duration(seconds: 2),
                      content: Text(
                        isAr ? 'ستُشغَّل تالياً' : 'Playing next in queue',
                      ),
                    ),
                  );
                },
                onAddToQueue: () {
                  ref.read(audioDockControllerProvider.notifier).addToQueue(item);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      duration: const Duration(seconds: 2),
                      content: Text(
                        isAr ? 'تمت الإضافة لقائمة التشغيل' : 'Added to queue',
                      ),
                    ),
                  );
                },
                onPlay: ({WorshipTrackMode? mode, bool openLyrics = false}) {
                  ref.read(audioDockControllerProvider.notifier).playWorshipSong(
                        entry.raw,
                        queueContext: allRaw,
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
          ),
        ),
      ],
    );
  }

  Widget _buildArtistsGrid(
    List<Map<String, dynamic>> artists,
    ElAppColors colors,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    if (artists.isEmpty) {
      return Center(
        child: Text(
          isAr ? 'لا يوجد مرنمون مطابقون.' : 'No matching worship artists.',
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
        childAspectRatio: 0.92,
      ),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        final name = _artistDisplayName(artist, isAr);
        final img = (artist['profile_image'] as String?) ??
            (artist['cover_image'] as String?) ??
            '';
        final songCount = (artist['song_count'] as num?)?.toInt() ?? 0;
        final albumCount = (artist['album_count'] as num?)?.toInt() ?? 0;

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openArtistShowcase(artist),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 78,
                    height: 78,
                    child: ClipOval(
                      child: ElMediaImage(
                        imageUrl: img,
                        fit: BoxFit.cover,
                        fallback: ColoredBox(
                          color: colors.surfaceLow,
                          child: Icon(
                            Icons.mic_external_on_rounded,
                            size: 34,
                            color: colors.primaryCyan,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  BidiText(
                    name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isAr
                        ? '$songCount ترنيمة • $albumCount ألبوم'
                        : '$songCount songs • $albumCount albums',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMyMusicSection(
    WorshipLibraryState libState,
    ElAppColors colors,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    final liked = libState.likedSongs;
    final recent = libState.recentlyPlayed;
    final playlists = libState.customPlaylists;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        // 1. Liked Songs Hero Card
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showWorshipPlaylistDetailSheet(
              context,
              playlistId: kLikedSongsPlaylistId,
            ),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFFEC4899).withValues(alpha: 0.22),
                    colors.primaryCyan.withValues(alpha: 0.16),
                  ],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.likedSongsTitle,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isAr
                              ? '${liked.length} ترنيمة محفوظة ومتزامنة'
                              : '${liked.length} saved & cloud-synced hymns',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (liked.isNotEmpty)
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: colors.primaryCyan,
                        foregroundColor: colors.primaryForeground,
                      ),
                      onPressed: () {
                        ref
                            .read(audioDockControllerProvider.notifier)
                            .playWorshipQueue(liked);
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                    )
                  else
                    const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        ),

        // 2. Recently Played Horizontal Strip
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            strings.recentlyPlayedTitle,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 146,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = recent[index];
                return SizedBox(
                  width: 112,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      ref
                          .read(audioDockControllerProvider.notifier)
                          .playWorshipQueue(recent, startIndex: index);
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 112,
                          height: 98,
                          child: ElMediaImage(
                            imageUrl: item.rawCover,
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        const SizedBox(height: 6),
                        BidiText(
                          item.displayTitle(isAr),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        BidiText(
                          item.displayArtist(isAr),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.mutedForeground,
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

        // 3. Custom Synced Playlists Section
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                strings.playlistsTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => showCreateWorshipPlaylistDialog(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(strings.newPlaylist),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (playlists.isEmpty)
          GlassPanel(
            blurSigma: 0,
            backgroundColor: colors.card,
            child: Column(
              children: [
                Icon(
                  Icons.library_music_outlined,
                  size: 36,
                  color: colors.primaryCyan,
                ),
                const SizedBox(height: 8),
                Text(
                  isAr
                      ? 'أنشئ قوائم تشغيل خاصة لترانيمك المفضلة وتزامنها تلقائياً مع حسابك على الويب والموبايل.'
                      : 'Create custom worship playlists synced across your web and mobile EL App account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.mutedForeground,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                ElPrimaryButton(
                  fullWidth: false,
                  useGradient: true,
                  icon: Icons.add_rounded,
                  label: strings.newPlaylist,
                  onPressed: () =>
                      showCreateWorshipPlaylistDialog(context, ref),
                ),
              ],
            ),
          )
        else
          for (final pl in playlists)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: SizedBox(
                    width: 52,
                    height: 52,
                    child: ElMediaImage(
                      imageUrl: pl.effectiveCover,
                      borderRadius: BorderRadius.circular(12),
                      fallback: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.queue_music_rounded,
                          color: colors.primaryCyan,
                        ),
                      ),
                    ),
                  ),
                  title: BidiText(
                    pl.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    isAr
                        ? '${pl.songs.length} ترنيمة'
                        : '${pl.songs.length} tracks',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.mutedForeground,
                    ),
                  ),
                  trailing: pl.songs.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.play_circle_fill_rounded,
                            color: colors.primaryCyan,
                            size: 30,
                          ),
                          onPressed: () {
                            ref
                                .read(audioDockControllerProvider.notifier)
                                .playWorshipQueue(pl.songs);
                          },
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: () => showWorshipPlaylistDetailSheet(
                    context,
                    playlistId: pl.id,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _ArtistFilterPickerSheet extends StatefulWidget {
  const _ArtistFilterPickerSheet({
    required this.artists,
    required this.selectedArtistId,
    required this.isAr,
    required this.onSelect,
  });

  final List<Map<String, dynamic>> artists;
  final String? selectedArtistId;
  final bool isAr;
  final void Function(Map<String, dynamic>? artist) onSelect;

  @override
  State<_ArtistFilterPickerSheet> createState() =>
      _ArtistFilterPickerSheetState();
}

class _ArtistFilterPickerSheetState extends State<_ArtistFilterPickerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final q = _search.trim().toLowerCase();
    final filtered = widget.artists.where((a) {
      if (q.isEmpty) return true;
      final en = ((a['name'] as String?) ?? '').toLowerCase();
      final ar = ((a['name_ar'] as String?) ?? '').toLowerCase();
      return en.contains(q) || ar.contains(q);
    }).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.74,
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 14,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.isAr ? 'تصفية حسب المرنم' : 'Filter by Artist',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w900,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText:
                    widget.isAr ? 'ابحث عن مرنم أو فريق...' : 'Search artist...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length + 1,
                itemBuilder: (context, idx) {
                  if (idx == 0) {
                    final allSelected = widget.selectedArtistId == null;
                    return ListTile(
                      selected: allSelected,
                      leading: const Icon(Icons.people_outline_rounded),
                      title: Text(
                        widget.isAr ? 'كل المرنمين' : 'All Artists',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onTap: () {
                        widget.onSelect(null);
                        Navigator.of(context).pop();
                      },
                    );
                  }
                  final artist = filtered[idx - 1];
                  final id = '${artist['id'] ?? ''}';
                  final selected = id == widget.selectedArtistId;
                  final name =
                      _ExploreScreenState._artistDisplayName(artist, widget.isAr);
                  final count = (artist['song_count'] as num?)?.toInt() ?? 0;

                  return ListTile(
                    selected: selected,
                    leading: SizedBox(
                      width: 36,
                      height: 36,
                      child: ClipOval(
                        child: ElMediaImage(
                          imageUrl: (artist['profile_image'] as String?) ?? '',
                          fallback: ColoredBox(
                            color: colors.surfaceLow,
                            child: Icon(
                              Icons.mic_rounded,
                              size: 18,
                              color: colors.primaryCyan,
                            ),
                          ),
                        ),
                      ),
                    ),
                    title: BidiText(
                      name,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    trailing: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.mutedForeground,
                      ),
                    ),
                    onTap: () {
                      widget.onSelect(artist);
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

class _WorshipArtistShowcaseSheet extends ConsumerStatefulWidget {
  const _WorshipArtistShowcaseSheet({
    required this.artist,
    required this.allAlbums,
    required this.onOpenAlbum,
  });

  final Map<String, dynamic> artist;
  final List<Map<String, dynamic>> allAlbums;
  final void Function(Map<String, dynamic> album) onOpenAlbum;

  @override
  ConsumerState<_WorshipArtistShowcaseSheet> createState() =>
      _WorshipArtistShowcaseSheetState();
}

class _WorshipArtistShowcaseSheetState
    extends ConsumerState<_WorshipArtistShowcaseSheet> {
  List<Map<String, dynamic>> _songs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadArtistSongs();
  }

  Future<void> _loadArtistSongs() async {
    final artistId = '${widget.artist['id'] ?? ''}';
    try {
      final catalog = await ref
          .read(elAppApiClientProvider)
          .searchWorshipCatalog(type: 'songs', artistId: artistId, limit: 120);
      final list = (catalog['songs'] is List)
          ? (catalog['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _songs = list;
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
    final audio = ref.watch(audioDockControllerProvider);
    final libState = ref.watch(worshipLibraryControllerProvider);

    final artistId = '${widget.artist['id'] ?? ''}';
    final name = _ExploreScreenState._artistDisplayName(widget.artist, isAr);
    final img = (widget.artist['profile_image'] as String?) ??
        (widget.artist['cover_image'] as String?) ??
        '';
    final bio = isAr
        ? ((widget.artist['bio_ar'] as String?) ??
            (widget.artist['bio'] as String?) ??
            '')
        : ((widget.artist['bio'] as String?) ??
            (widget.artist['bio_ar'] as String?) ??
            '');

    final artistAlbums = widget.allAlbums.where((a) {
      final primary = '${a['artist_id'] ?? ''}';
      final contribs = a['contributor_artist_ids'] is List
          ? (a['contributor_artist_ids'] as List).map((e) => '$e').toList()
          : const <String>[];
      return primary == artistId || contribs.contains(artistId);
    }).toList();

    final songItems = _songs.map(WorshipSongItem.fromJson).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: ClipOval(
                    child: ElMediaImage(
                      imageUrl: img,
                      fallback: ColoredBox(
                        color: colors.surfaceLow,
                        child: Icon(
                          Icons.mic_external_on_rounded,
                          size: 34,
                          color: colors.primaryCyan,
                        ),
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
                        name,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: colors.foreground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAr
                            ? '${_songs.length} ترنيمة • ${artistAlbums.length} ألبوم'
                            : '${_songs.length} songs • ${artistAlbums.length} albums',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.primaryCyan,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (bio.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              BidiText(
                bio.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.mutedForeground,
                  height: 1.4,
                ),
              ),
            ],
            if (!_loading && songItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElPrimaryButton(
                      useGradient: true,
                      icon: Icons.play_arrow_rounded,
                      label: isAr ? 'تشغيل الكل' : 'Play All',
                      onPressed: () {
                        ref
                            .read(audioDockControllerProvider.notifier)
                            .playWorshipQueue(songItems);
                        Navigator.of(context).pop();
                        showWorshipPlayerSheet(context);
                      },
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
                      onPressed: () {
                        ref
                            .read(audioDockControllerProvider.notifier)
                            .playWorshipQueue(songItems, shuffle: true);
                        Navigator.of(context).pop();
                        showWorshipPlayerSheet(context);
                      },
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: Text(isAr ? 'عشوائي' : 'Shuffle'),
                    ),
                  ),
                ],
              ),
            ],
            if (artistAlbums.isNotEmpty) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 118,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: artistAlbums.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final alb = artistAlbums[idx];
                    final albTitle =
                        _ExploreScreenState._albumDisplayTitle(alb, isAr);
                    return SizedBox(
                      width: 96,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onOpenAlbum(alb);
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 96,
                              height: 86,
                              child: ElMediaImage(
                                imageUrl:
                                    (alb['cover_image'] as String?) ?? '',
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            const SizedBox(height: 5),
                            BidiText(
                              albTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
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
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      itemCount: _songs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final raw = _songs[index];
                        final item = songItems[index];
                        final isActive =
                            audio.currentSong?.id == item.id && !audio.isTts;
                        return _WorshipSongTile(
                          item: item,
                          isActive: isActive,
                          isPlaying: isActive && audio.isPlaying,
                          isLiked: libState.isLiked(item.id),
                          isAr: isAr,
                          onToggleLike: () => ref
                              .read(worshipLibraryControllerProvider.notifier)
                              .toggleLike(item),
                          onAddToPlaylist: () => showAddToWorshipPlaylistSheet(
                            context,
                            songs: [item],
                          ),
                          onPlayNext: () => ref
                              .read(audioDockControllerProvider.notifier)
                              .playNextInQueue(item),
                          onAddToQueue: () => ref
                              .read(audioDockControllerProvider.notifier)
                              .addToQueue(item),
                          onPlay: ({
                            WorshipTrackMode? mode,
                            bool openLyrics = false,
                          }) {
                            ref
                                .read(audioDockControllerProvider.notifier)
                                .playWorshipSong(
                                  raw,
                                  queueContext: _songs,
                                  initialMode: mode,
                                );
                            if (openLyrics) {
                              Navigator.of(context).pop();
                              showWorshipPlayerSheet(
                                context,
                                initialTab: WorshipPlayerTab.lyrics,
                              );
                            }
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

class _WorshipSongTile extends ConsumerWidget {
  const _WorshipSongTile({
    required this.item,
    required this.isActive,
    required this.isPlaying,
    required this.isLiked,
    required this.isAr,
    required this.onPlay,
    this.onToggleLike,
    this.onAddToPlaylist,
    this.onPlayNext,
    this.onAddToQueue,
  });

  final WorshipSongItem item;
  final bool isActive;
  final bool isPlaying;
  final bool isLiked;
  final bool isAr;
  final void Function({WorshipTrackMode? mode, bool openLyrics}) onPlay;
  final VoidCallback? onToggleLike;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback? onPlayNext;
  final VoidCallback? onAddToQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final live = ref.watch(
      liveSongStatsProvider.select((statsMap) => statsMap[item.id]),
    );
    final plays = live?.playCount ?? item.playCount;
    final likes = live?.likeCount ?? item.likeCount;
    final saves = live?.saveCount ?? item.saveCount;
    final hasAnalyticsBadges = plays > 0 || likes > 0 || saves > 0;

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
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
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
                        fontSize: 14.2,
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
                    if (hasAnalyticsBadges ||
                        item.hasLyrics ||
                        item.hasInstrumental ||
                        item.hasVocals) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          if (plays > 0)
                            _MiniStemBadge(
                              label: '▶ $plays',
                              colors: colors,
                              accentColor: colors.primaryCyan,
                            ),
                          if (likes > 0)
                            _MiniStemBadge(
                              label: '♥ $likes',
                              colors: colors,
                              accentColor: const Color(0xFFEC4899),
                            ),
                          if (saves > 0)
                            _MiniStemBadge(
                              label: '★ $saves',
                              colors: colors,
                              accentColor: const Color(0xFFF59E0B),
                            ),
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
              if (onToggleLike != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isAr ? 'المفضلة' : 'Like',
                  icon: Icon(
                    isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 19,
                    color: isLiked
                        ? const Color(0xFFEC4899)
                        : colors.mutedForeground,
                  ),
                  onPressed: onToggleLike,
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
                    case 'mix':
                      onPlay(mode: WorshipTrackMode.mix);
                    case 'lyrics':
                      onPlay(openLyrics: true);
                    case 'song_radio':
                      ref
                          .read(audioDockControllerProvider.notifier)
                          .startSongRadio(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(
                            isAr
                                ? 'بدأ راديو الترنيمة المستمر ∞'
                                : 'Started Continuous Song Radio ∞',
                          ),
                        ),
                      );
                    case 'play_next':
                      onPlayNext?.call();
                    case 'add_queue':
                      onAddToQueue?.call();
                    case 'add_playlist':
                      onAddToPlaylist?.call();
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
                  if (item.hasMix)
                    PopupMenuItem(
                      value: 'mix',
                      child: Row(
                        children: [
                          const Icon(Icons.tune_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(
                            isAr
                                ? 'مكس (صوت وموسيقى)'
                                : 'Mix (Vocals & Music)',
                          ),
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
                  PopupMenuItem(
                    value: 'song_radio',
                    child: Row(
                      children: [
                        Icon(
                          Icons.all_inclusive_rounded,
                          size: 18,
                          color: colors.primaryCyan,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          isAr ? 'راديو الترنيمة ∞' : 'Start Song Radio ∞',
                        ),
                      ],
                    ),
                  ),
                  if (onPlayNext != null)
                    PopupMenuItem(
                      value: 'play_next',
                      child: Row(
                        children: [
                          const Icon(Icons.playlist_play_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(isAr ? 'تشغيل تالياً' : 'Play Next'),
                        ],
                      ),
                    ),
                  if (onAddToQueue != null)
                    PopupMenuItem(
                      value: 'add_queue',
                      child: Row(
                        children: [
                          const Icon(Icons.queue_music_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(isAr ? 'إضافة لقائمة الانتظار' : 'Add to Queue'),
                        ],
                      ),
                    ),
                  if (onAddToPlaylist != null)
                    PopupMenuItem(
                      value: 'add_playlist',
                      child: Row(
                        children: [
                          const Icon(Icons.playlist_add_rounded, size: 18),
                          const SizedBox(width: 10),
                          Text(
                            isAr ? 'إضافة إلى قائمة تشغيل' : 'Add to Playlist',
                          ),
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
    this.accentColor,
  });

  final String label;
  final ElAppColors colors;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final fg = accentColor ?? colors.mutedForeground;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: accentColor != null
            ? accentColor!.withValues(alpha: 0.11)
            : colors.surfaceLow,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.28)
              : colors.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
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
    final chunkCount =
        book['chunk_count'] is int ? book['chunk_count'] as int : 0;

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

  List<WorshipSongItem> get _parsedItems => _songs
      .map((s) => WorshipSongItem.fromJson(s, fallbackAlbum: widget.album))
      .toList();

  void _playAll({bool shuffle = false}) {
    if (_songs.isEmpty) return;
    ref.read(audioDockControllerProvider.notifier).playWorshipQueue(
          _parsedItems,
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
    final libState = ref.watch(worshipLibraryControllerProvider);

    final title = _ExploreScreenState._albumDisplayTitle(widget.album, isAr);
    final artist = _ExploreScreenState._albumDisplayArtist(widget.album, isAr);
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
                if (!_loading && _songs.isNotEmpty)
                  IconButton(
                    tooltip: isAr
                        ? 'إضافة الألبوم إلى قائمة تشغيل'
                        : 'Add album to playlist',
                    icon: Icon(
                      Icons.playlist_add_rounded,
                      color: colors.primaryCyan,
                    ),
                    onPressed: () => showAddToWorshipPlaylistSheet(
                      context,
                      songs: _parsedItems,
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
                              isLiked: libState.isLiked(item.id),
                              isAr: isAr,
                              onToggleLike: () => ref
                                  .read(
                                      worshipLibraryControllerProvider.notifier)
                                  .toggleLike(item),
                              onAddToPlaylist: () =>
                                  showAddToWorshipPlaylistSheet(
                                context,
                                songs: [item],
                              ),
                              onPlayNext: () => ref
                                  .read(audioDockControllerProvider.notifier)
                                  .playNextInQueue(item),
                              onAddToQueue: () => ref
                                  .read(audioDockControllerProvider.notifier)
                                  .addToQueue(item),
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
