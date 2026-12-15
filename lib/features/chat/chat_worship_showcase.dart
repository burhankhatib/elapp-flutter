import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_media_image.dart';
import '../auth/auth_controller.dart';
import '../explore/audio_dock_controller.dart';
import '../explore/worship_library_controller.dart';
import '../explore/worship_player_sheet.dart';
import 'chat_models.dart';

/// Native playable Worship Music Studio Card rendered directly inside AI Chat
/// whenever `searchWorshipMusic` returns songs, albums, artists, genres, or
/// popularity charts (or when opening historical messages containing `[worship-songs:...]`).
class ChatWorshipMusicShowcase extends ConsumerStatefulWidget {
  const ChatWorshipMusicShowcase({
    super.key,
    this.payload,
    this.embeddedSongIds = const [],
  });

  final ChatWorshipPayload? payload;
  final List<String> embeddedSongIds;

  @override
  ConsumerState<ChatWorshipMusicShowcase> createState() =>
      _ChatWorshipMusicShowcaseState();
}

class _ChatWorshipMusicShowcaseState
    extends ConsumerState<ChatWorshipMusicShowcase> {
  List<Map<String, dynamic>> _hydratedSongs = const [];
  bool _loadingIds = false;
  bool _showAllTracks = false;
  Map<String, dynamic>? _activeAlbum;
  List<Map<String, dynamic>> _activeAlbumSongs = const [];
  bool _loadingAlbum = false;

  @override
  void initState() {
    super.initState();
    _maybeHydrateSongIds();
  }

  @override
  void didUpdateWidget(covariant ChatWorshipMusicShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.payload == null &&
        widget.embeddedSongIds.join(',') !=
            oldWidget.embeddedSongIds.join(',')) {
      _maybeHydrateSongIds();
    }
  }

  Future<void> _maybeHydrateSongIds() async {
    if (widget.payload != null && widget.payload!.hasContent) return;
    if (widget.embeddedSongIds.isEmpty || _loadingIds) return;
    setState(() => _loadingIds = true);
    try {
      final fetched = await ref
          .read(elAppApiClientProvider)
          .fetchWorshipSongsByIds(widget.embeddedSongIds);
      if (mounted) {
        setState(() {
          _hydratedSongs = fetched;
          _loadingIds = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingIds = false);
      }
    }
  }

  Future<void> _selectAlbum(Map<String, dynamic> album) async {
    final id = '${album['id'] ?? ''}'.trim();
    if (id.isEmpty) return;
    setState(() {
      _activeAlbum = album;
      _activeAlbumSongs = const [];
      _loadingAlbum = true;
    });
    try {
      final songs =
          await ref.read(elAppApiClientProvider).fetchWorshipAlbumSongs(id);
      if (mounted) {
        setState(() {
          _activeAlbumSongs = songs;
          _loadingAlbum = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingAlbum = false);
      }
    }
  }

  WorshipTrackMode get _preferredMode =>
      WorshipTrackMode.fromName(widget.payload?.trackPreference);

  WorshipPlayerTab get _preferredTab => switch (widget.payload?.viewPreference) {
        'lyrics' => WorshipPlayerTab.lyrics,
        'chords' => WorshipPlayerTab.chords,
        _ => WorshipPlayerTab.player,
      };

  String _headerTitle(bool isAr) {
    final type = widget.payload?.requestType ?? 'song';
    return switch (type) {
      'artist' => isAr ? 'استوديو المرنم • ال أپ' : 'Artist Worship Showcase',
      'album' => isAr ? 'ألبوم الترانيم الكامل' : 'Worship Album Tracklist',
      'popular_chart' =>
        isAr ? 'الترانيم الأكثر شعبية 🔥' : 'Top Popular Worship Hymns 🔥',
      'topic_genre' => isAr ? 'مختارات الترانيم' : 'Curated Worship Mix',
      'lyrics' => isAr ? 'الترنيمة والكلمات' : 'Worship Hymn & Lyrics',
      'chords' => isAr ? 'الترنيمة والكوردات' : 'Worship Hymn & Chords',
      _ => isAr ? 'استوديو الترانيم • ال أپ' : 'EL App Worship Studio',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final isAr = ref.watch(appStringsProvider).isAr;
    final audio = ref.watch(audioDockControllerProvider);
    final libState = ref.watch(worshipLibraryControllerProvider);
    final liveStats = ref.watch(liveSongStatsProvider);

    final rawSongs = _activeAlbum != null
        ? _activeAlbumSongs
        : (widget.payload != null && widget.payload!.songs.isNotEmpty
            ? widget.payload!.songs
            : _hydratedSongs);
    final rawAlbums = widget.payload?.albums ?? const [];

    if (_loadingIds && rawSongs.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: colors.surfaceLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.primaryCyan.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primaryCyan,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isAr
                    ? 'جاري تحميل الترانيم والموسيقى...'
                    : 'Loading worship tracks...',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.foreground,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (rawSongs.isEmpty && rawAlbums.isEmpty && _activeAlbum == null) {
      return const SizedBox.shrink();
    }

    final parsedItems = rawSongs
        .map((s) => WorshipSongItem.fromJson(s, fallbackAlbum: _activeAlbum))
        .where((s) => s.songUrl.isNotEmpty)
        .toList();

    final featured = parsedItems.isNotEmpty ? parsedItems.first : null;
    final visibleList = _showAllTracks
        ? parsedItems
        : parsedItems.take(5).toList();

    void playTrackAt(
      int index, {
      WorshipTrackMode? mode,
      WorshipPlayerTab? openSheetTab,
    }) {
      if (parsedItems.isEmpty) return;
      final clamped = index.clamp(0, parsedItems.length - 1);
      HapticFeedback.lightImpact();
      ref.read(audioDockControllerProvider.notifier).playWorshipItem(
            parsedItems[clamped],
            queue: parsedItems,
            index: clamped,
            mode: mode ?? _preferredMode,
            source: 'ai_chat',
          );
      final targetTab = openSheetTab ??
          (_preferredTab != WorshipPlayerTab.player ? _preferredTab : null);
      if (targetTab != null) {
        showWorshipPlayerSheet(context, initialTab: targetTab);
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primaryCyan.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Studio Header + Play All / Shuffle / Save Playlist
          Row(
            children: [
              Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: colors.primaryCyan,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _activeAlbum != null
                      ? ((isAr
                              ? (_activeAlbum!['title_ar'] as String?)
                              : (_activeAlbum!['title'] as String?)) ??
                          (_activeAlbum!['title'] as String?) ??
                          _headerTitle(isAr))
                      : _headerTitle(isAr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: colors.foreground,
                  ),
                ),
              ),
              if (_activeAlbum != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => setState(() {
                    _activeAlbum = null;
                    _activeAlbumSongs = const [];
                  }),
                  icon: const Icon(Icons.arrow_back_rounded, size: 15),
                  label: Text(
                    isAr ? 'رجوع' : 'Back',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              if (parsedItems.isNotEmpty) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.primaryCyan,
                    foregroundColor: colors.primaryForeground,
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    ref
                        .read(audioDockControllerProvider.notifier)
                        .playWorshipQueue(
                          parsedItems,
                          mode: _preferredMode,
                          source: 'ai_chat',
                        );
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: Text(
                    isAr
                        ? 'تشغيل (${parsedItems.length})'
                        : 'Play (${parsedItems.length})',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isAr ? 'حفظ كقائمة تشغيل' : 'Save as playlist',
                  icon: Icon(
                    Icons.playlist_add_rounded,
                    size: 19,
                    color: colors.primaryCyan,
                  ),
                  onPressed: () => showAddToWorshipPlaylistSheet(
                    context,
                    songs: parsedItems,
                  ),
                ),
              ],
            ],
          ),

          // 2. Horizontal Related Albums Strip (when AI matched albums!)
          if (_activeAlbum == null && rawAlbums.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: rawAlbums.length.clamp(0, 8),
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final alb = rawAlbums[idx];
                  final albTitle = (isAr
                          ? (alb['title_ar'] as String?)
                          : (alb['title'] as String?)) ??
                      (alb['title'] as String?) ??
                      (alb['title_ar'] as String?) ??
                      'Album';
                  final albArtist = (isAr
                          ? (alb['artist_name_ar'] as String?)
                          : (alb['artist_name'] as String?)) ??
                      (alb['artist_name'] as String?) ??
                      '';
                  final count = (alb['song_count'] as num?)?.toInt();

                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _selectAlbum(alb),
                    child: Container(
                      width: 176,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        children: [
                          ElMediaImage(
                            imageUrl: (alb['cover_image'] as String?) ?? '',
                            width: 46,
                            height: 46,
                            borderRadius: BorderRadius.circular(9),
                            fallback: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.surfaceHigh,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                Icons.album_rounded,
                                size: 22,
                                color: colors.primaryCyan,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BidiText(
                                  albTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  count != null && count > 0
                                      ? (isAr
                                          ? '$count ترنيمة • $albArtist'
                                          : '$count tracks • $albArtist')
                                      : albArtist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colors.mutedForeground,
                                  ),
                                ),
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

          if (_loadingAlbum) ...[
            const SizedBox(height: 16),
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ] else if (featured != null) ...[
            const SizedBox(height: 10),
            // 3. Featured Top Track Hero with Quick 3-Stem + Lyrics + Chords Buttons
            Builder(
              builder: (context) {
                final isFeaturedActive =
                    !audio.isTts && audio.currentSong?.id == featured.id;
                final isFeaturedPlaying = isFeaturedActive && audio.isPlaying;
                final liked = libState.isLiked(featured.id);
                final plays = featured.effectivePlayCount(liveStats);
                final likes = featured.effectiveLikeCount(liveStats);

                return Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isFeaturedActive
                          ? colors.primaryCyan
                          : colors.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () {
                              if (isFeaturedActive) {
                                ref
                                    .read(audioDockControllerProvider.notifier)
                                    .togglePlayPause();
                              } else {
                                playTrackAt(0);
                              }
                            },
                            child: SizedBox(
                              width: 54,
                              height: 54,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ElMediaImage(
                                    imageUrl: featured.rawCover,
                                    borderRadius: BorderRadius.circular(12),
                                    fallback: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: colors.brandGradient,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.music_note_rounded,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.35),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isFeaturedPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BidiText(
                                  featured.displayTitle(isAr),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: colors.foreground,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                BidiText(
                                  featured.displayArtist(isAr),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primaryCyan,
                                  ),
                                ),
                                if (plays > 0 || likes > 0) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if (plays > 0) '▶ $plays',
                                      if (likes > 0) '♥ $likes',
                                    ].join('  •  '),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 20,
                              color: liked
                                  ? const Color(0xFFEC4899)
                                  : colors.mutedForeground,
                            ),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(
                                      worshipLibraryControllerProvider.notifier)
                                  .toggleLike(featured);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final m in featured.availableModes)
                              Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(end: 6),
                                child: _QuickActionChip(
                                  icon: m.icon,
                                  label: m.shortLabel(isAr),
                                  active:
                                      isFeaturedActive && audio.trackMode == m,
                                  onTap: () {
                                    if (isFeaturedActive) {
                                      ref
                                          .read(audioDockControllerProvider
                                              .notifier)
                                          .switchTrackMode(m);
                                    } else {
                                      playTrackAt(0, mode: m);
                                    }
                                  },
                                ),
                              ),
                            if (featured.hasLyrics)
                              Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(end: 6),
                                child: _QuickActionChip(
                                  icon: Icons.lyrics_outlined,
                                  label: isAr ? 'الكلمات' : 'Lyrics',
                                  onTap: () => playTrackAt(
                                    0,
                                    openSheetTab: WorshipPlayerTab.lyrics,
                                  ),
                                ),
                              ),
                            if (featured.hasLyrics || featured.hasChords)
                              _QuickActionChip(
                                icon: Icons.piano_rounded,
                                label: isAr ? 'الكوردات' : 'Chords',
                                onTap: () => playTrackAt(
                                  0,
                                  openSheetTab: WorshipPlayerTab.chords,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // 4. Remaining Matched Songs List
            if (visibleList.length > 1) ...[
              const SizedBox(height: 8),
              for (var i = 1; i < visibleList.length; i++)
                Builder(
                  builder: (context) {
                    final track = visibleList[i];
                    final isActive =
                        !audio.isTts && audio.currentSong?.id == track.id;
                    final isTrackPlaying = isActive && audio.isPlaying;
                    final isLiked = libState.isLiked(track.id);
                    final plays = track.effectivePlayCount(liveStats);
                    final likes = track.effectiveLikeCount(liveStats);

                    return InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => playTrackAt(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 5,
                        ),
                        child: Row(
                          children: [
                            ElMediaImage(
                              imageUrl: track.rawCover,
                              width: 38,
                              height: 38,
                              borderRadius: BorderRadius.circular(9),
                              fallback: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.card,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  Icons.music_note_rounded,
                                  size: 18,
                                  color: colors.primaryCyan,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BidiText(
                                    track.displayTitle(isAr),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.8,
                                      fontWeight: FontWeight.w800,
                                      color: isActive
                                          ? colors.primaryCyan
                                          : colors.foreground,
                                    ),
                                  ),
                                  Text(
                                    [
                                      track.displayArtist(isAr),
                                      if (plays > 0) '▶ $plays',
                                      if (likes > 0) '♥ $likes',
                                    ].join(' • '),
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
                            if (isTrackPlaying)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 18,
                                  color: colors.primaryCyan,
                                ),
                              ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                isLiked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 17,
                                color: isLiked
                                    ? const Color(0xFFEC4899)
                                    : colors.mutedForeground,
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(worshipLibraryControllerProvider
                                        .notifier)
                                    .toggleLike(track);
                              },
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip:
                                  isAr ? 'إضافة لقائمة التشغيل' : 'Add to queue',
                              icon: Icon(
                                Icons.queue_music_rounded,
                                size: 17,
                                color: colors.mutedForeground,
                              ),
                              onPressed: () {
                                ref
                                    .read(audioDockControllerProvider.notifier)
                                    .addToQueue(track);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    duration: const Duration(seconds: 2),
                                    content: Text(
                                      isAr
                                          ? 'تمت الإضافة لقائمة التشغيل'
                                          : 'Added to queue',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
            if (parsedItems.length > 5)
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () =>
                      setState(() => _showAllTracks = !_showAllTracks),
                  icon: Icon(
                    _showAllTracks
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 17,
                  ),
                  label: Text(
                    _showAllTracks
                        ? (isAr ? 'عرض أقل' : 'Show less')
                        : (isAr
                            ? 'عرض كل الترانيم (${parsedItems.length})'
                            : 'Show all ${parsedItems.length} tracks'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    return Material(
      color: active
          ? colors.primaryCyan
          : colors.surfaceLow,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13.5,
                color: active ? colors.primaryForeground : colors.primaryCyan,
              ),
              const SizedBox(width: 4.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.2,
                  fontWeight: FontWeight.w800,
                  color: active ? colors.primaryForeground : colors.foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
