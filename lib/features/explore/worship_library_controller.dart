import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import 'audio_dock_controller.dart';
import 'worship_player_sheet.dart';

/// Reserved playlist ID used to persist and cloud-sync Liked Songs across mobile & web (`elapp.ai`).
const String kLikedSongsPlaylistId = 'pl_liked_songs';

@immutable
class WorshipPlaylist {
  const WorshipPlaylist({
    required this.id,
    required this.name,
    this.description,
    this.coverImage,
    this.songs = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String? coverImage;
  final List<WorshipSongItem> songs;
  final String createdAt;
  final String updatedAt;

  bool get isLikedSongsCollection =>
      id == kLikedSongsPlaylistId ||
      name.trim().toLowerCase() == 'liked songs' ||
      name.trim() == 'الترانيم المفضلة';

  String? get effectiveCover =>
      coverImage ??
      songs
          .map((s) => s.rawCover)
          .firstWhere((c) => c != null && c.isNotEmpty, orElse: () => null);

  factory WorshipPlaylist.fromJson(Map<String, dynamic> json) {
    final rawSongs = json['songs'];
    final parsedSongs = rawSongs is List
        ? rawSongs
            .whereType<Map>()
            .map((e) => WorshipSongItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <WorshipSongItem>[];
    final now = DateTime.now().toUtc().toIso8601String();
    return WorshipPlaylist(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? (json['name'] as String).trim()
          : 'Worship Playlist',
      description: json['description'] as String?,
      coverImage: json['cover_image'] as String?,
      songs: parsedSongs,
      createdAt: (json['createdAt'] as String?) ?? now,
      updatedAt: (json['updatedAt'] as String?) ?? now,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (description != null) 'description': description,
        'cover_image': effectiveCover,
        'songs': songs.map((s) => s.toJson()).toList(),
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  WorshipPlaylist copyWith({
    String? name,
    String? description,
    String? coverImage,
    List<WorshipSongItem>? songs,
    String? updatedAt,
  }) {
    return WorshipPlaylist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      coverImage: coverImage ?? this.coverImage,
      songs: songs ?? this.songs,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now().toUtc().toIso8601String(),
    );
  }
}

@immutable
class WorshipLibraryState {
  const WorshipLibraryState({
    this.playlists = const [],
    this.recentlyPlayed = const [],
    this.isSyncing = false,
  });

  final List<WorshipPlaylist> playlists;
  final List<WorshipSongItem> recentlyPlayed;
  final bool isSyncing;

  WorshipPlaylist? get _likedPlaylist {
    for (final p in playlists) {
      if (p.isLikedSongsCollection) return p;
    }
    return null;
  }

  List<WorshipSongItem> get likedSongs => _likedPlaylist?.songs ?? const [];

  List<WorshipPlaylist> get customPlaylists =>
      playlists.where((p) => !p.isLikedSongsCollection).toList();

  bool isLiked(String songId) =>
      likedSongs.any((s) => s.id == songId);

  WorshipLibraryState copyWith({
    List<WorshipPlaylist>? playlists,
    List<WorshipSongItem>? recentlyPlayed,
    bool? isSyncing,
  }) {
    return WorshipLibraryState(
      playlists: playlists ?? this.playlists,
      recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }
}

class WorshipLibraryController extends Notifier<WorshipLibraryState> {
  static const String _playlistsStorageKey = 'elapp_worship_playlists_v1';
  static const String _recentStorageKey = 'elapp_worship_recent_v1';
  static const int _maxRecent = 30;

  @override
  WorshipLibraryState build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final localPlaylists = _readLocalPlaylists(prefs.getString(_playlistsStorageKey));
    final localRecent = _readLocalSongs(prefs.getString(_recentStorageKey));

    ref.listen(authControllerProvider, (prev, next) {
      if (!next.isInitialized) return;
      if ((prev?.isSignedIn ?? false) == false && next.isSignedIn) {
        unawaited(syncFromCloud());
      }
    });

    if (ref.read(authControllerProvider).isSignedIn) {
      Future.microtask(syncFromCloud);
    }

    return WorshipLibraryState(
      playlists: localPlaylists,
      recentlyPlayed: localRecent,
    );
  }

  static List<WorshipPlaylist> _readLocalPlaylists(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => WorshipPlaylist.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static List<WorshipSongItem> _readLocalSongs(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => WorshipSongItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _persistLocalPlaylists(List<WorshipPlaylist> next) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _playlistsStorageKey,
      jsonEncode(next.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> _persistPlaylistsAndCloud(List<WorshipPlaylist> next) async {
    state = state.copyWith(playlists: List<WorshipPlaylist>.unmodifiable(next));
    await _persistLocalPlaylists(next);
    if (ref.read(authControllerProvider).isSignedIn) {
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .saveWorshipPlaylists(
              playlists: next.map((p) => p.toJson()).toList(),
            )
            .catchError((_) {}),
      );
    }
  }

  /// Fetches `/api/music/playlists` and merges cloud playlists + Liked Songs with any local items.
  Future<void> syncFromCloud() async {
    if (!ref.read(authControllerProvider).isSignedIn) return;
    if (!ref.mounted) return;
    state = state.copyWith(isSyncing: true);
    try {
      final data =
          await ref.read(elAppApiClientProvider).fetchWorshipPlaylists();
      if (!ref.mounted) return;
      final rawList = data['playlists'];
      final remoteList = rawList is List
          ? rawList
              .whereType<Map>()
              .map((e) => WorshipPlaylist.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <WorshipPlaylist>[];

      if (remoteList.isEmpty && state.playlists.isNotEmpty) {
        // Push existing local playlists/likes up to cloud on first sign-in
        await ref.read(elAppApiClientProvider).saveWorshipPlaylists(
              playlists: state.playlists.map((p) => p.toJson()).toList(),
            );
        if (!ref.mounted) return;
        state = state.copyWith(isSyncing: false);
        return;
      }

      // Merge Liked Songs across local + remote so no liked track is ever lost
      final mergedMap = <String, WorshipPlaylist>{};
      final mergedLikes = <WorshipSongItem>[];
      final seenLikeIds = <String>{};

      for (final p in [...remoteList, ...state.playlists]) {
        if (p.isLikedSongsCollection) {
          for (final s in p.songs) {
            if (seenLikeIds.add(s.id)) mergedLikes.add(s);
          }
        } else if (!mergedMap.containsKey(p.id)) {
          mergedMap[p.id] = p;
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      final combined = <WorshipPlaylist>[
        if (mergedLikes.isNotEmpty)
          WorshipPlaylist(
            id: kLikedSongsPlaylistId,
            name: 'Liked Songs',
            songs: mergedLikes,
            createdAt: now,
            updatedAt: now,
          ),
        ...mergedMap.values,
      ];

      state = state.copyWith(
        playlists: List<WorshipPlaylist>.unmodifiable(combined),
        isSyncing: false,
      );
      await _persistLocalPlaylists(combined);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(isSyncing: false);
    }
  }

  Future<bool> toggleLike(WorshipSongItem song) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final existingLiked = state._likedPlaylist;
    final currentSongs = existingLiked != null
        ? [...existingLiked.songs]
        : <WorshipSongItem>[];

    final idx = currentSongs.indexWhere((s) => s.id == song.id);
    final bool nowLiked;
    if (idx >= 0) {
      currentSongs.removeAt(idx);
      nowLiked = false;
    } else {
      currentSongs.insert(0, song);
      nowLiked = true;
    }

    final others =
        state.playlists.where((p) => !p.isLikedSongsCollection).toList();
    final updated = <WorshipPlaylist>[
      if (currentSongs.isNotEmpty)
        (existingLiked != null
            ? existingLiked.copyWith(songs: currentSongs, updatedAt: now)
            : WorshipPlaylist(
                id: kLikedSongsPlaylistId,
                name: 'Liked Songs',
                songs: currentSongs,
                createdAt: now,
                updatedAt: now,
              )),
      ...others,
    ];
    await _persistPlaylistsAndCloud(updated);

    ref.read(liveSongStatsProvider.notifier).applyOptimisticDelta(
          song,
          likeDelta: nowLiked ? 1 : -1,
        );
    unawaited(
      ref
          .read(elAppApiClientProvider)
          .recordMusicAnalytics(
            songId: song.id,
            event: nowLiked ? 'like' : 'unlike',
          )
          .then((res) {
            if (!ref.mounted) return;
            final stats = res['stats'];
            if (stats is Map) {
              ref.read(liveSongStatsProvider.notifier).setServerStats(
                    song.id,
                    playCount: (stats['play_count'] as num?)?.toInt(),
                    likeCount: (stats['like_count'] as num?)?.toInt(),
                    saveCount: (stats['save_count'] as num?)?.toInt(),
                  );
            }
          })
          .catchError((_) {}),
    );

    return nowLiked;
  }

  Future<WorshipPlaylist> createPlaylist({
    required String name,
    String? description,
    List<WorshipSongItem> initialSongs = const [],
  }) async {
    final cleanName = name.trim().isEmpty ? 'Worship Playlist' : name.trim();
    final now = DateTime.now().toUtc().toIso8601String();
    final created = WorshipPlaylist(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      description:
          description?.trim().isNotEmpty == true ? description!.trim() : null,
      songs: initialSongs,
      createdAt: now,
      updatedAt: now,
    );

    final liked = state._likedPlaylist;
    final customs = state.customPlaylists;
    final next = <WorshipPlaylist>[
      if (liked != null) liked,
      created,
      ...customs,
    ];
    await _persistPlaylistsAndCloud(next);
    for (final s in initialSongs.take(15)) {
      ref
          .read(liveSongStatsProvider.notifier)
          .applyOptimisticDelta(s, saveDelta: 1);
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .recordMusicAnalytics(songId: s.id, event: 'save')
            .catchError((_) => const <String, dynamic>{}),
      );
    }
    return created;
  }

  Future<void> renamePlaylist(
    String playlistId, {
    required String name,
    String? description,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final next = state.playlists.map((p) {
      if (p.id == playlistId) {
        return p.copyWith(name: clean, description: description);
      }
      return p;
    }).toList();
    await _persistPlaylistsAndCloud(next);
  }

  Future<void> deletePlaylist(String playlistId) async {
    if (playlistId == kLikedSongsPlaylistId) return;
    final next = state.playlists.where((p) => p.id != playlistId).toList();
    await _persistPlaylistsAndCloud(next);
  }

  Future<bool> addSongsToPlaylist(
    String playlistId,
    List<WorshipSongItem> songsToAdd,
  ) async {
    var addedAny = false;
    final newlySaved = <WorshipSongItem>[];
    final next = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      final existingIds = p.songs.map((s) => s.id).toSet();
      final incoming =
          songsToAdd.where((s) => existingIds.add(s.id)).toList();
      if (incoming.isEmpty) return p;
      addedAny = true;
      newlySaved.addAll(incoming);
      return p.copyWith(songs: [...p.songs, ...incoming]);
    }).toList();

    if (addedAny) {
      await _persistPlaylistsAndCloud(next);
      for (final s in newlySaved.take(15)) {
        ref
            .read(liveSongStatsProvider.notifier)
            .applyOptimisticDelta(s, saveDelta: 1);
        unawaited(
          ref
              .read(elAppApiClientProvider)
              .recordMusicAnalytics(songId: s.id, event: 'save')
              .catchError((_) => const <String, dynamic>{}),
        );
      }
    }
    return addedAny;
  }

  Future<void> removeSongFromPlaylist(String playlistId, String songId) async {
    WorshipSongItem? removedItem;
    final next = state.playlists.map((p) {
      if (p.id != playlistId) return p;
      for (final s in p.songs) {
        if (s.id == songId) removedItem = s;
      }
      return p.copyWith(
        songs: p.songs.where((s) => s.id != songId).toList(),
      );
    }).toList();
    await _persistPlaylistsAndCloud(next);
    if (removedItem != null) {
      ref
          .read(liveSongStatsProvider.notifier)
          .applyOptimisticDelta(removedItem!, saveDelta: -1);
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .recordMusicAnalytics(songId: songId, event: 'unsave')
            .catchError((_) => const <String, dynamic>{}),
      );
    }
  }

  Future<void> recordRecentlyPlayed(WorshipSongItem song) async {
    final updated = <WorshipSongItem>[
      song,
      ...state.recentlyPlayed.where((s) => s.id != song.id),
    ];
    if (updated.length > _maxRecent) {
      updated.removeRange(_maxRecent, updated.length);
    }
    state = state.copyWith(
      recentlyPlayed: List<WorshipSongItem>.unmodifiable(updated),
    );
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _recentStorageKey,
      jsonEncode(updated.map((s) => s.toJson()).toList()),
    );
  }
}

final worshipLibraryControllerProvider =
    NotifierProvider<WorshipLibraryController, WorshipLibraryState>(
  WorshipLibraryController.new,
);

/// Opens a clean modal dialog to create a new worship playlist (optionally seeded with [initialSongs]).
Future<WorshipPlaylist?> showCreateWorshipPlaylistDialog(
  BuildContext context,
  WidgetRef ref, {
  List<WorshipSongItem> initialSongs = const [],
  String? suggestedName,
}) async {
  final isAr = ref.read(appStringsProvider).isAr;
  final nameCtrl = TextEditingController(text: suggestedName ?? '');
  final descCtrl = TextEditingController();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(isAr ? 'إنشاء قائمة تشغيل جديدة' : 'New Worship Playlist'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: isAr ? 'اسم القائمة' : 'Playlist name',
              hintText: isAr
                  ? 'مثلاً: ترانيم الصباح والتأمل'
                  : 'e.g. Morning Prayer & Reflection',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: descCtrl,
            decoration: InputDecoration(
              labelText:
                  isAr ? 'وصف اختياري' : 'Optional description',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(isAr ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(isAr ? 'إنشاء' : 'Create'),
        ),
      ],
    ),
  );

  final name = nameCtrl.text.trim();
  final desc = descCtrl.text.trim();
  nameCtrl.dispose();
  descCtrl.dispose();

  if (confirmed != true) return null;
  return ref.read(worshipLibraryControllerProvider.notifier).createPlaylist(
        name: name.isEmpty
            ? (isAr ? 'قائمة ترانيمي' : 'My Worship Playlist')
            : name,
        description: desc,
        initialSongs: initialSongs,
      );
}

/// Opens a clean bottom sheet to add [songs] (single track or album) to any playlist or create a new one.
Future<void> showAddToWorshipPlaylistSheet(
  BuildContext context, {
  required List<WorshipSongItem> songs,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AddToPlaylistSheet(songs: songs),
  );
}

class _AddToPlaylistSheet extends ConsumerWidget {
  const _AddToPlaylistSheet({required this.songs});

  final List<WorshipSongItem> songs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final libState = ref.watch(worshipLibraryControllerProvider);
    final playlists = libState.customPlaylists;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.playlist_add_rounded, color: colors.primaryCyan),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.addToPlaylist,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: colors.foreground,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final created = await showCreateWorshipPlaylistDialog(
                        context,
                        ref,
                        initialSongs: songs,
                      );
                      if (created != null && context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isAr
                                  ? 'تم إنشاء "${created.name}" وإضافة الترنيمة.'
                                  : 'Created "${created.name}" and added track.',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(strings.newPlaylist),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (songs.length == 1)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  title: Text(
                    strings.likedSongsTitle,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  trailing: Icon(
                    libState.isLiked(songs.first.id)
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    color: libState.isLiked(songs.first.id)
                        ? colors.primaryCyan
                        : colors.mutedForeground,
                  ),
                  onTap: () async {
                    final nowLiked = await ref
                        .read(worshipLibraryControllerProvider.notifier)
                        .toggleLike(songs.first);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            nowLiked
                                ? (isAr
                                    ? 'تمت الإضافة إلى الترانيم المفضلة.'
                                    : 'Added to Liked Songs.')
                                : (isAr
                                    ? 'تمت الإزالة من الترانيم المفضلة.'
                                    : 'Removed from Liked Songs.'),
                          ),
                        ),
                      );
                    }
                  },
                ),
              if (playlists.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: ElPrimaryButton(
                    useGradient: true,
                    icon: Icons.add_rounded,
                    label: strings.newPlaylist,
                    onPressed: () async {
                      final created = await showCreateWorshipPlaylistDialog(
                        context,
                        ref,
                        initialSongs: songs,
                      );
                      if (created != null && context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final pl = playlists[index];
                      final alreadyContainsAll = songs.every(
                        (s) => pl.songs.any((x) => x.id == s.id),
                      );
                      return ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: SizedBox(
                          width: 44,
                          height: 44,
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
                        trailing: Icon(
                          alreadyContainsAll
                              ? Icons.check_circle_rounded
                              : Icons.add_circle_outline_rounded,
                          color: alreadyContainsAll
                              ? colors.success
                              : colors.primaryCyan,
                        ),
                        onTap: () async {
                          await ref
                              .read(worshipLibraryControllerProvider.notifier)
                              .addSongsToPlaylist(pl.id, songs);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isAr
                                      ? 'تمت الإضافة إلى "${pl.name}".'
                                      : 'Added to "${pl.name}".',
                                ),
                              ),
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
      ),
    );
  }
}

/// Opens a sheet inspecting and playing a saved [WorshipPlaylist] (or Liked Songs).
Future<void> showWorshipPlaylistDetailSheet(
  BuildContext context, {
  required String playlistId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PlaylistDetailSheet(playlistId: playlistId),
  );
}

class _PlaylistDetailSheet extends ConsumerWidget {
  const _PlaylistDetailSheet({required this.playlistId});

  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final libState = ref.watch(worshipLibraryControllerProvider);
    final audio = ref.watch(audioDockControllerProvider);

    final isLikedView = playlistId == kLikedSongsPlaylistId;
    WorshipPlaylist? playlist;
    if (!isLikedView) {
      for (final p in libState.customPlaylists) {
        if (p.id == playlistId) {
          playlist = p;
          break;
        }
      }
      if (playlist == null) {
        return const SizedBox.shrink();
      }
    }

    final songs = isLikedView ? libState.likedSongs : playlist!.songs;
    final displayTitle =
        isLikedView ? strings.likedSongsTitle : playlist!.name;

    void playAll({bool shuffle = false}) {
      if (songs.isEmpty) return;
      ref.read(audioDockControllerProvider.notifier).playWorshipQueue(
            songs,
            shuffle: shuffle,
          );
      Navigator.of(context).pop();
      showWorshipPlayerSheet(context);
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.84,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (isLikedView)
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  )
                else
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: ElMediaImage(
                      imageUrl: playlist!.effectiveCover,
                      borderRadius: BorderRadius.circular(16),
                      fallback: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceLow,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.queue_music_rounded,
                          size: 30,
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
                        displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: colors.foreground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAr
                            ? '${songs.length} ترنيمة'
                            : '${songs.length} tracks',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isLikedView)
                  IconButton(
                    tooltip: isAr ? 'حذف القائمة' : 'Delete playlist',
                    icon: Icon(Icons.delete_outline_rounded, color: colors.danger),
                    onPressed: () async {
                      await ref
                          .read(worshipLibraryControllerProvider.notifier)
                          .deletePlaylist(playlistId);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
            if (songs.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElPrimaryButton(
                      useGradient: true,
                      icon: Icons.play_arrow_rounded,
                      label: isAr ? 'تشغيل الكل' : 'Play All',
                      onPressed: () => playAll(shuffle: false),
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
                      onPressed: () => playAll(shuffle: true),
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: Text(isAr ? 'عشوائي' : 'Shuffle'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: songs.isEmpty
                  ? Center(
                      child: Text(
                        isLikedView
                            ? (isAr
                                ? 'لم تضف ترانيم للمفضلة بعد. اضغط على أيقونة القلب بجانب أي ترنيمة لحفظها.'
                                : 'No liked songs yet. Tap the heart icon on any hymn to save it here.')
                            : (isAr
                                ? 'هذه القائمة فارغة حالياً.'
                                : 'This playlist is empty.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.mutedForeground),
                      ),
                    )
                  : ListView.separated(
                      itemCount: songs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final item = songs[index];
                        final active =
                            audio.currentSong?.id == item.id && !audio.isTts;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          selected: active,
                          selectedTileColor:
                              colors.primaryCyan.withValues(alpha: 0.12),
                          leading: ElMediaImage(
                            imageUrl: item.rawCover,
                            width: 46,
                            height: 46,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          title: BidiText(
                            item.displayTitle(isAr),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: BidiText(
                            item.displayArtist(isAr),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.remove_circle_outline_rounded,
                              size: 19,
                              color: colors.mutedForeground,
                            ),
                            onPressed: () {
                              if (isLikedView) {
                                ref
                                    .read(
                                        worshipLibraryControllerProvider
                                            .notifier)
                                    .toggleLike(item);
                              } else {
                                ref
                                    .read(
                                        worshipLibraryControllerProvider
                                            .notifier)
                                    .removeSongFromPlaylist(
                                        playlistId, item.id);
                              }
                            },
                          ),
                          onTap: () {
                            ref
                                .read(audioDockControllerProvider.notifier)
                                .playWorshipQueue(songs, startIndex: index);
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
