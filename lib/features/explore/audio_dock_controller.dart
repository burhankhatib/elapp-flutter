import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/widgets/el_media_image.dart';
import '../auth/auth_controller.dart';
import 'el_audio_handler.dart';
import 'worship_library_controller.dart';

/// The 3 studio listening stem modes supported by EL App Worship tracks.
enum WorshipTrackMode {
  full,
  instrumental,
  vocals;

  String label(bool isAr) => switch (this) {
        WorshipTrackMode.full => isAr ? 'ترنيمة كاملة' : 'Full Song',
        WorshipTrackMode.instrumental => isAr ? 'موسيقى فقط' : 'Instrumental',
        WorshipTrackMode.vocals => isAr ? 'صوت فقط' : 'Vocals',
      };

  String shortLabel(bool isAr) => switch (this) {
        WorshipTrackMode.full => isAr ? 'كاملة' : 'Full',
        WorshipTrackMode.instrumental => isAr ? 'موسيقى' : 'Music',
        WorshipTrackMode.vocals => isAr ? 'صوت' : 'Vocals',
      };

  IconData get icon => switch (this) {
        WorshipTrackMode.full => Icons.library_music_rounded,
        WorshipTrackMode.instrumental => Icons.piano_rounded,
        WorshipTrackMode.vocals => Icons.mic_rounded,
      };
}

enum AudioRepeatMode {
  off,
  all,
  one;

  AudioRepeatMode get next => switch (this) {
        AudioRepeatMode.off => AudioRepeatMode.all,
        AudioRepeatMode.all => AudioRepeatMode.one,
        AudioRepeatMode.one => AudioRepeatMode.off,
      };

  IconData get icon => switch (this) {
        AudioRepeatMode.one => Icons.repeat_one_rounded,
        _ => Icons.repeat_rounded,
      };
}

/// Typed representation of an EL App Worship Song including all 3 stem URLs,
/// bilingual metadata, lyrics, and guitar/piano chords.
@immutable
class WorshipSongItem {
  const WorshipSongItem({
    required this.id,
    required this.title,
    this.titleAr,
    this.coverImage,
    this.albumCover,
    required this.songUrl,
    this.vocalsUrl,
    this.instrumentalUrl,
    this.lyrics,
    this.lyricsAr,
    this.chords,
    this.durationSeconds,
    this.artistId,
    this.artistName,
    this.artistNameAr,
    this.albumId,
    this.albumTitle,
    this.albumTitleAr,
  });

  factory WorshipSongItem.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? fallbackAlbum,
  }) {
    String cleanStr(dynamic v) => v is String ? v.trim() : '';
    String? optStr(dynamic v) {
      final s = cleanStr(v);
      return s.isEmpty ? null : s;
    }

    int? parseDur(dynamic v) {
      if (v is int) return v > 0 ? v : null;
      if (v is double) return v > 0 ? v.round() : null;
      if (v is String) {
        final parsed = double.tryParse(v);
        return parsed != null && parsed > 0 ? parsed.round() : null;
      }
      return null;
    }

    return WorshipSongItem(
      id: cleanStr(json['id']).isNotEmpty
          ? cleanStr(json['id'])
          : '${json['title'] ?? DateTime.now().millisecondsSinceEpoch}',
      title: cleanStr(json['title']).isNotEmpty
          ? cleanStr(json['title'])
          : (optStr(json['title_ar']) ?? 'Worship Track'),
      titleAr: optStr(json['title_ar']),
      coverImage:
          optStr(json['cover_image']) ?? optStr(fallbackAlbum?['cover_image']),
      albumCover:
          optStr(json['album_cover']) ?? optStr(fallbackAlbum?['cover_image']),
      songUrl: cleanStr(json['song_url']),
      vocalsUrl: optStr(json['vocals_url']),
      instrumentalUrl: optStr(json['instrumental_url']),
      lyrics: optStr(json['lyrics']),
      lyricsAr: optStr(json['lyrics_ar']),
      chords: optStr(json['chords']),
      durationSeconds: parseDur(json['duration']),
      artistId:
          optStr(json['artist_id']) ?? optStr(fallbackAlbum?['artist_id']),
      artistName:
          optStr(json['artist_name']) ?? optStr(fallbackAlbum?['artist_name']),
      artistNameAr: optStr(json['artist_name_ar']) ??
          optStr(fallbackAlbum?['artist_name_ar']),
      albumId: optStr(json['album_id']) ?? optStr(fallbackAlbum?['id']),
      albumTitle:
          optStr(json['album_title']) ?? optStr(fallbackAlbum?['title']),
      albumTitleAr:
          optStr(json['album_title_ar']) ?? optStr(fallbackAlbum?['title_ar']),
    );
  }

  final String id;
  final String title;
  final String? titleAr;
  final String? coverImage;
  final String? albumCover;
  final String songUrl;
  final String? vocalsUrl;
  final String? instrumentalUrl;
  final String? lyrics;
  final String? lyricsAr;
  final String? chords;
  final int? durationSeconds;
  final String? artistId;
  final String? artistName;
  final String? artistNameAr;
  final String? albumId;
  final String? albumTitle;
  final String? albumTitleAr;

  String displayTitle(bool isAr) {
    if (isAr && titleAr != null && titleAr!.isNotEmpty) return titleAr!;
    return title.isNotEmpty ? title : (titleAr ?? 'Worship Track');
  }

  String displayArtist(bool isAr) {
    if (isAr && artistNameAr != null && artistNameAr!.isNotEmpty) {
      return artistNameAr!;
    }
    return artistName ?? artistNameAr ?? (isAr ? 'ترانيم ال أپ' : 'EL App Worship');
  }

  String? displayAlbum(bool isAr) {
    if (isAr && albumTitleAr != null && albumTitleAr!.isNotEmpty) {
      return albumTitleAr;
    }
    return albumTitle ?? albumTitleAr;
  }

  String? get rawCover => coverImage ?? albumCover;

  String? get resolvedCoverUrl {
    final raw = rawCover;
    if (raw == null || raw.isEmpty) return null;
    return AppConfig.resolveUrl(raw);
  }

  bool get hasVocals => vocalsUrl != null && vocalsUrl!.isNotEmpty;
  bool get hasInstrumental =>
      instrumentalUrl != null && instrumentalUrl!.isNotEmpty;
  bool get hasFull => songUrl.isNotEmpty;

  bool hasMode(WorshipTrackMode mode) => switch (mode) {
        WorshipTrackMode.full =>
          hasFull || hasVocals || hasInstrumental,
        WorshipTrackMode.instrumental => hasInstrumental,
        WorshipTrackMode.vocals => hasVocals,
      };

  List<WorshipTrackMode> get availableModes => [
        if (hasMode(WorshipTrackMode.full)) WorshipTrackMode.full,
        if (hasMode(WorshipTrackMode.instrumental))
          WorshipTrackMode.instrumental,
        if (hasMode(WorshipTrackMode.vocals)) WorshipTrackMode.vocals,
      ];

  String? resolvedUrlForMode(WorshipTrackMode mode) {
    final raw = switch (mode) {
      WorshipTrackMode.instrumental when hasInstrumental => instrumentalUrl,
      WorshipTrackMode.vocals when hasVocals => vocalsUrl,
      _ => songUrl.isNotEmpty
          ? songUrl
          : (vocalsUrl ?? instrumentalUrl),
    };
    if (raw == null || raw.trim().isEmpty) return null;
    return AppConfig.resolveUrl(raw);
  }

  bool get hasLyrics =>
      (lyricsAr != null && lyricsAr!.trim().isNotEmpty) ||
      (lyrics != null && lyrics!.trim().isNotEmpty);

  String displayLyrics(bool isAr) {
    if (isAr) {
      if (lyricsAr != null && lyricsAr!.trim().isNotEmpty) return lyricsAr!.trim();
      if (lyrics != null && lyrics!.trim().isNotEmpty) return lyrics!.trim();
    } else {
      if (lyrics != null && lyrics!.trim().isNotEmpty) return lyrics!.trim();
      if (lyricsAr != null && lyricsAr!.trim().isNotEmpty) return lyricsAr!.trim();
    }
    return '';
  }

  bool get hasChords => chords != null && chords!.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (titleAr != null) 'title_ar': titleAr,
        if (coverImage != null) 'cover_image': coverImage,
        if (albumCover != null) 'album_cover': albumCover,
        'song_url': songUrl,
        if (vocalsUrl != null) 'vocals_url': vocalsUrl,
        if (instrumentalUrl != null) 'instrumental_url': instrumentalUrl,
        if (lyrics != null) 'lyrics': lyrics,
        if (lyricsAr != null) 'lyrics_ar': lyricsAr,
        if (chords != null) 'chords': chords,
        if (durationSeconds != null) 'duration': durationSeconds,
        if (artistId != null) 'artist_id': artistId,
        if (artistName != null) 'artist_name': artistName,
        if (artistNameAr != null) 'artist_name_ar': artistNameAr,
        if (albumId != null) 'album_id': albumId,
        if (albumTitle != null) 'album_title': albumTitle,
        if (albumTitleAr != null) 'album_title_ar': albumTitleAr,
      };

  WorshipSongItem copyWith({String? chords}) {
    return WorshipSongItem(
      id: id,
      title: title,
      titleAr: titleAr,
      coverImage: coverImage,
      albumCover: albumCover,
      songUrl: songUrl,
      vocalsUrl: vocalsUrl,
      instrumentalUrl: instrumentalUrl,
      lyrics: lyrics,
      lyricsAr: lyricsAr,
      chords: chords ?? this.chords,
      durationSeconds: durationSeconds,
      artistId: artistId,
      artistName: artistName,
      artistNameAr: artistNameAr,
      albumId: albumId,
      albumTitle: albumTitle,
      albumTitleAr: albumTitleAr,
    );
  }
}

@immutable
class SavedWorshipMusicSnapshot {
  const SavedWorshipMusicSnapshot({
    required this.song,
    required this.queue,
    required this.currentIndex,
    required this.trackMode,
    required this.position,
    required this.wasPlaying,
  });

  final WorshipSongItem song;
  final List<WorshipSongItem> queue;
  final int currentIndex;
  final WorshipTrackMode trackMode;
  final Duration position;
  final bool wasPlaying;
}

@immutable
class ActiveAudioState {
  const ActiveAudioState({
    this.title,
    this.subtitle,
    this.artworkUrl,
    this.isPlaying = false,
    this.isLoading = false,
    this.isTts = false,
    this.currentSong,
    this.queue = const [],
    this.currentIndex = -1,
    this.trackMode = WorshipTrackMode.full,
    this.repeatMode = AudioRepeatMode.off,
    this.isShuffled = false,
    this.playbackSpeed = 1.0,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.isGeneratingChords = false,
    this.savedMusicSnapshot,
    this.sleepTimerEndTime,
    this.sleepAtEndOfTrack = false,
    this.lastSpokenText,
    this.errorMessage,
  });

  final String? title;
  final String? subtitle;
  final String? artworkUrl;
  final bool isPlaying;
  final bool isLoading;
  final bool isTts;

  final WorshipSongItem? currentSong;
  final List<WorshipSongItem> queue;
  final int currentIndex;
  final WorshipTrackMode trackMode;
  final AudioRepeatMode repeatMode;
  final bool isShuffled;
  final double playbackSpeed;
  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final bool isGeneratingChords;
  final SavedWorshipMusicSnapshot? savedMusicSnapshot;
  final DateTime? sleepTimerEndTime;
  final bool sleepAtEndOfTrack;
  final String? lastSpokenText;
  final String? errorMessage;

  bool get hasSleepTimer => sleepAtEndOfTrack || sleepTimerEndTime != null;

  bool get hasTrack => title != null && title!.isNotEmpty;

  double get progressFraction {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  bool get canSkipNext =>
      !isTts &&
      queue.length > 1 &&
      (isShuffled ||
          repeatMode != AudioRepeatMode.off ||
          currentIndex < queue.length - 1);

  bool get canSkipPrevious =>
      !isTts &&
      (position.inSeconds >= 3 ||
          (queue.length > 1 &&
              (isShuffled ||
                  repeatMode != AudioRepeatMode.off ||
                  currentIndex > 0)));

  ActiveAudioState copyWith({
    String? title,
    String? subtitle,
    String? artworkUrl,
    bool clearArtwork = false,
    bool? isPlaying,
    bool? isLoading,
    bool? isTts,
    WorshipSongItem? currentSong,
    bool clearCurrentSong = false,
    List<WorshipSongItem>? queue,
    int? currentIndex,
    WorshipTrackMode? trackMode,
    AudioRepeatMode? repeatMode,
    bool? isShuffled,
    double? playbackSpeed,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    bool? isGeneratingChords,
    SavedWorshipMusicSnapshot? savedMusicSnapshot,
    bool clearSavedSnapshot = false,
    DateTime? sleepTimerEndTime,
    bool clearSleepTimer = false,
    bool? sleepAtEndOfTrack,
    String? lastSpokenText,
    String? errorMessage,
    bool clearError = false,
    bool clearTrack = false,
  }) {
    if (clearTrack) {
      return const ActiveAudioState();
    }
    return ActiveAudioState(
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      artworkUrl: clearArtwork ? null : (artworkUrl ?? this.artworkUrl),
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      isTts: isTts ?? this.isTts,
      currentSong:
          clearCurrentSong ? null : (currentSong ?? this.currentSong),
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      trackMode: trackMode ?? this.trackMode,
      repeatMode: repeatMode ?? this.repeatMode,
      isShuffled: isShuffled ?? this.isShuffled,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      isGeneratingChords: isGeneratingChords ?? this.isGeneratingChords,
      savedMusicSnapshot: clearSavedSnapshot
          ? null
          : (savedMusicSnapshot ?? this.savedMusicSnapshot),
      sleepTimerEndTime: clearSleepTimer
          ? null
          : (sleepTimerEndTime ?? this.sleepTimerEndTime),
      sleepAtEndOfTrack: clearSleepTimer
          ? false
          : (sleepAtEndOfTrack ?? this.sleepAtEndOfTrack),
      lastSpokenText: lastSpokenText ?? this.lastSpokenText,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Overridden at app startup in `main.dart` with the initialized [AudioService] handler.
final elAudioHandlerProvider = Provider<ElAudioHandler?>((ref) => null);

/// Global audio controller powering:
/// - Worship Music Studio (Full Song / Instrumental / Vocals stems, Lyrics, Chords, Queue)
/// - Lockscreen & Notification media session controls (`audio_service`)
/// - Edge-TTS theological & scripture read-aloud
class AudioDockController extends Notifier<ActiveAudioState> {
  static const List<double> supportedSpeeds = [0.75, 1.0, 1.25, 1.5, 2.0];
  static final math.Random _random = math.Random();

  ElAudioHandler? _handler;
  bool _ownsLocalHandler = false;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<Duration>? _bufferedSub;
  Timer? _sleepTimer;
  DateTime _lastPositionEmit = DateTime.fromMillisecondsSinceEpoch(0);
  Uri? _cachedDefaultArtUri;
  int _loadGeneration = 0;

  @override
  ActiveAudioState build() {
    ref.onDispose(() {
      _sleepTimer?.cancel();
      _playerStateSub?.cancel();
      _positionSub?.cancel();
      _durationSub?.cancel();
      _bufferedSub?.cancel();
      if (_ownsLocalHandler) {
        _handler?.disposeHandler();
      } else {
        _handler?.onSkipToNextCallback = null;
        _handler?.onSkipToPreviousCallback = null;
        _handler?.onTrackCompletedCallback = null;
      }
      _handler = null;
    });
    return const ActiveAudioState();
  }

  ElAudioHandler _ensureHandler() {
    if (_handler != null) return _handler!;
    final injected = ref.read(elAudioHandlerProvider);
    if (injected != null) {
      _handler = injected;
      _ownsLocalHandler = false;
    } else {
      _handler = ElAudioHandler();
      _ownsLocalHandler = true;
    }

    final handler = _handler!;
    handler.onSkipToNextCallback = playNext;
    handler.onSkipToPreviousCallback = playPrevious;
    handler.onTrackCompletedCallback = _handleTrackCompleted;

    final player = handler.player;

    _playerStateSub = player.playerStateStream.listen((playerState) {
      if (!state.hasTrack) return;
      final playing = playerState.playing &&
          playerState.processingState != ProcessingState.completed;
      final loading =
          playerState.processingState == ProcessingState.loading ||
              playerState.processingState == ProcessingState.buffering;
      if (state.isPlaying != playing || state.isLoading != loading) {
        state = state.copyWith(isPlaying: playing, isLoading: loading);
      }
    });

    _positionSub = player.positionStream.listen((pos) {
      if (!state.hasTrack) return;
      final now = DateTime.now();
      if (now.difference(_lastPositionEmit).inMilliseconds >= 180 ||
          pos == Duration.zero) {
        _lastPositionEmit = now;
        state = state.copyWith(position: pos);
      }
    });

    _durationSub = player.durationStream.listen((dur) {
      if (!state.hasTrack || dur == null) return;
      if (state.duration != dur) {
        state = state.copyWith(duration: dur);
      }
    });

    _bufferedSub = player.bufferedPositionStream.listen((buf) {
      if (!state.hasTrack) return;
      if ((buf - state.bufferedPosition).inMilliseconds.abs() >= 450) {
        state = state.copyWith(bufferedPosition: buf);
      }
    });

    return handler;
  }

  Future<void> _handleTrackCompleted() async {
    if (!state.hasTrack) return;

    if (state.sleepAtEndOfTrack) {
      final handler = _handler;
      await handler?.pause();
      await handler?.seek(Duration.zero);
      state = state.copyWith(
        isPlaying: false,
        position: Duration.zero,
        clearSleepTimer: true,
      );
      return;
    }

    if (state.isTts) {
      final handler = _handler;
      await handler?.player.pause();
      await handler?.player.seek(Duration.zero);
      state = state.copyWith(isPlaying: false, position: Duration.zero);
      return;
    }

    if (state.repeatMode == AudioRepeatMode.one) {
      final handler = _handler;
      if (handler != null) {
        await handler.seek(Duration.zero);
        await handler.play();
      }
      return;
    }

    if (state.queue.length > 1) {
      if (state.isShuffled) {
        await playNext();
        return;
      }
      if (state.currentIndex + 1 < state.queue.length) {
        await playQueueAt(state.currentIndex + 1);
        return;
      }
      if (state.repeatMode == AudioRepeatMode.all) {
        await playQueueAt(0);
        return;
      }
    } else if (state.repeatMode == AudioRepeatMode.all &&
        state.currentSong != null) {
      final handler = _handler;
      if (handler != null) {
        await handler.seek(Duration.zero);
        await handler.play();
      }
      return;
    }

    state = state.copyWith(isPlaying: false, position: Duration.zero);
  }

  Future<Uri?> _resolveLockscreenArtUri(String? artworkUrl) async {
    if (artworkUrl != null && artworkUrl.isNotEmpty) {
      if (artworkUrl.startsWith('http://') ||
          artworkUrl.startsWith('https://')) {
        return Uri.tryParse(artworkUrl);
      }
      if (artworkUrl.startsWith('data:image/')) {
        final bytes = ElMediaImage.decodeDataUri(artworkUrl);
        if (bytes != null) {
          try {
            final dir = await getTemporaryDirectory();
            final file = File(
              '${dir.path}/elapp_art_${artworkUrl.hashCode.abs()}.png',
            );
            if (!file.existsSync()) {
              await file.writeAsBytes(bytes, flush: true);
            }
            return Uri.file(file.path);
          } catch (_) {}
        }
      }
    }

    if (_cachedDefaultArtUri != null) return _cachedDefaultArtUri;
    try {
      final data = await rootBundle.load('assets/icons/app-icon.png');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/elapp_default_media_art.png');
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      _cachedDefaultArtUri = Uri.file(file.path);
      return _cachedDefaultArtUri;
    } catch (_) {
      return null;
    }
  }

  MediaItem _buildSongMediaItem({
    required WorshipSongItem song,
    required WorshipTrackMode mode,
    required bool isAr,
    required Uri? artUri,
    Duration? knownDuration,
  }) {
    final baseTitle = song.displayTitle(isAr);
    final modeSuffix = mode == WorshipTrackMode.full
        ? ''
        : ' • ${mode.shortLabel(isAr)}';
    return MediaItem(
      id: '${song.id}:${mode.name}',
      title: '$baseTitle$modeSuffix',
      artist: song.displayArtist(isAr),
      album: song.displayAlbum(isAr) ?? (isAr ? 'ال أپ • ترانيم' : 'EL App Worship'),
      duration: knownDuration ??
          (song.durationSeconds != null
              ? Duration(seconds: song.durationSeconds!)
              : null),
      artUri: artUri,
    );
  }

  /// Plays a raw song map from the API, optionally loading [queueContext] as the Up Next queue.
  Future<void> playWorshipSong(
    Map<String, dynamic> song, {
    List<Map<String, dynamic>>? queueContext,
    Map<String, dynamic>? fallbackAlbum,
    WorshipTrackMode? initialMode,
  }) async {
    final parsedTarget =
        WorshipSongItem.fromJson(song, fallbackAlbum: fallbackAlbum);
    final parsedQueue = queueContext != null && queueContext.isNotEmpty
        ? queueContext
            .map((s) => WorshipSongItem.fromJson(s, fallbackAlbum: fallbackAlbum))
            .toList()
        : <WorshipSongItem>[parsedTarget];

    var startIndex =
        parsedQueue.indexWhere((item) => item.id == parsedTarget.id);
    if (startIndex < 0) {
      parsedQueue.insert(0, parsedTarget);
      startIndex = 0;
    }

    await playWorshipItem(
      parsedQueue[startIndex],
      queue: parsedQueue,
      index: startIndex,
      mode: initialMode,
    );
  }

  /// Plays an entire list of [WorshipSongItem] tracks starting at [startIndex].
  Future<void> playWorshipQueue(
    List<WorshipSongItem> songs, {
    int startIndex = 0,
    bool shuffle = false,
    WorshipTrackMode mode = WorshipTrackMode.full,
  }) async {
    if (songs.isEmpty) return;
    final clampedIndex = shuffle
        ? _random.nextInt(songs.length)
        : startIndex.clamp(0, songs.length - 1);
    state = state.copyWith(isShuffled: shuffle);
    await playWorshipItem(
      songs[clampedIndex],
      queue: songs,
      index: clampedIndex,
      mode: mode,
    );
  }

  /// Core track loader handling stem resolution, Riverpod state, and lockscreen [MediaItem].
  Future<void> playWorshipItem(
    WorshipSongItem song, {
    List<WorshipSongItem>? queue,
    int? index,
    WorshipTrackMode? mode,
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    final targetMode =
        (mode != null && song.hasMode(mode))
            ? mode
            : (song.hasMode(state.trackMode)
                ? state.trackMode
                : WorshipTrackMode.full);

    final resolvedUrl = song.resolvedUrlForMode(targetMode);
    if (resolvedUrl == null || resolvedUrl.isEmpty) return;

    final gen = ++_loadGeneration;
    final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
    final effectiveQueue = queue ??
        (state.queue.isNotEmpty ? state.queue : <WorshipSongItem>[song]);
    final effectiveIndex =
        index ?? effectiveQueue.indexWhere((s) => s.id == song.id);
    final cover = song.resolvedCoverUrl;
    final fallbackDuration = song.durationSeconds != null
        ? Duration(seconds: song.durationSeconds!)
        : Duration.zero;

    state = state.copyWith(
      title: song.displayTitle(isAr),
      subtitle: song.displayArtist(isAr),
      artworkUrl: cover,
      clearArtwork: cover == null,
      isLoading: true,
      isPlaying: autoPlay,
      isTts: false,
      currentSong: song,
      queue: effectiveQueue,
      currentIndex: effectiveIndex >= 0 ? effectiveIndex : 0,
      trackMode: targetMode,
      position: initialPosition ?? Duration.zero,
      duration: initialPosition != null && state.duration > Duration.zero
          ? state.duration
          : fallbackDuration,
      bufferedPosition: Duration.zero,
      clearSavedSnapshot: true,
      clearError: true,
    );

    unawaited(
      ref
          .read(worshipLibraryControllerProvider.notifier)
          .recordRecentlyPlayed(song),
    );

    try {
      final handler = _ensureHandler();
      final artUri = await _resolveLockscreenArtUri(cover);
      if (gen != _loadGeneration) return;

      final mediaItem = _buildSongMediaItem(
        song: song,
        mode: targetMode,
        isAr: isAr,
        artUri: artUri,
        knownDuration:
            fallbackDuration > Duration.zero ? fallbackDuration : null,
      );

      await handler.loadAndPlayMedia(
        item: mediaItem,
        urlOrFilePath: resolvedUrl,
        isLocalFile: false,
        initialPosition: initialPosition,
        autoPlay: autoPlay,
      );

      if (state.playbackSpeed != 1.0) {
        await handler.setSpeed(state.playbackSpeed);
      }
    } catch (err) {
      if (gen != _loadGeneration) return;
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: err.toString(),
      );
    }
  }

  /// Seamlessly switches between Full Song, Instrumental, and Vocals while preserving
  /// the exact current playback timestamp and play/pause state.
  Future<void> switchTrackMode(WorshipTrackMode mode) async {
    final song = state.currentSong;
    if (song == null || state.isTts) return;
    if (mode == state.trackMode || !song.hasMode(mode)) return;

    final handler = _ensureHandler();
    final savedPos = handler.player.position;
    final shouldPlay = state.isPlaying || handler.player.playing;

    await playWorshipItem(
      song,
      queue: state.queue,
      index: state.currentIndex,
      mode: mode,
      initialPosition: savedPos,
      autoPlay: shouldPlay,
    );
  }

  Future<void> speakText({
    required String text,
    required String label,
    TtsVoiceProfile? voiceOverride,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    if (voiceOverride != null) {
      await ref.read(ttsVoiceProvider.notifier).setVoice(voiceOverride);
      if (!ref.mounted) return;
    }
    final TtsVoiceProfile activeVoice =
        voiceOverride ?? ref.read(ttsVoiceProvider);

    // Save active worship song snapshot so the user can resume worship music afterwards
    SavedWorshipMusicSnapshot? snapshot = state.savedMusicSnapshot;
    if (!state.isTts && state.currentSong != null) {
      snapshot = SavedWorshipMusicSnapshot(
        song: state.currentSong!,
        queue: state.queue,
        currentIndex: state.currentIndex,
        trackMode: state.trackMode,
        position: _handler?.player.position ?? state.position,
        wasPlaying: state.isPlaying,
      );
    }

    final gen = ++_loadGeneration;
    final lang = ref.read(appLanguageProvider);
    final isAr = lang == AppLanguage.ar;
    final subtitle =
        '${activeVoice.label(isAr)} • ${isAr ? 'ال أپ' : 'EL App'}';

    state = ActiveAudioState(
      title: label,
      subtitle: subtitle,
      isLoading: true,
      isPlaying: false,
      isTts: true,
      playbackSpeed: state.playbackSpeed,
      savedMusicSnapshot: snapshot,
      lastSpokenText: clean,
    );

    try {
      final Uint8List mp3Bytes = await ref
          .read(elAppApiClientProvider)
          .synthesizeSpeech(
            text: clean,
            language: lang,
            voice: activeVoice.id,
          );
      if (!ref.mounted || gen != _loadGeneration) return;

      final tempDir = await getTemporaryDirectory();
      final tempFile = File(
        '${tempDir.path}/elapp_tts_${DateTime.now().millisecondsSinceEpoch}.mp3',
      );
      await tempFile.writeAsBytes(mp3Bytes, flush: true);

      final handler = _ensureHandler();
      final artUri = await _resolveLockscreenArtUri(null);
      if (gen != _loadGeneration) return;

      await handler.loadAndPlayMedia(
        item: MediaItem(
          id: 'tts_${tempFile.path.hashCode}',
          title: label,
          artist: subtitle,
          album: 'EL App',
          artUri: artUri,
        ),
        urlOrFilePath: tempFile.path,
        isLocalFile: true,
        autoPlay: true,
      );
      if (state.playbackSpeed != 1.0) {
        await handler.setSpeed(state.playbackSpeed);
      }
    } catch (err) {
      if (gen != _loadGeneration) return;
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: err.toString(),
      );
    }
  }

  /// Restores the worship hymn that was playing prior to TTS read-aloud.
  Future<void> resumeSavedWorshipMusic() async {
    final snap = state.savedMusicSnapshot;
    if (snap == null) return;
    await playWorshipItem(
      snap.song,
      queue: snap.queue,
      index: snap.currentIndex,
      mode: snap.trackMode,
      initialPosition: snap.position,
      autoPlay: true,
    );
  }

  Future<void> togglePlayPause() async {
    final handler = _handler;
    if (handler == null) return;
    if (handler.player.playing) {
      await handler.pause();
    } else {
      if (handler.player.processingState == ProcessingState.completed) {
        await handler.seek(Duration.zero);
      }
      await handler.play();
    }
  }

  Future<void> seek(Duration position) async {
    final handler = _handler;
    if (handler == null) return;
    final clamped = position.isNegative ? Duration.zero : position;
    state = state.copyWith(position: clamped);
    await handler.seek(clamped);
  }

  Future<void> skipSeconds(int deltaSeconds) async {
    final handler = _handler;
    if (handler == null) return;
    final current = handler.player.position;
    final maxDur = handler.player.duration ?? state.duration;
    var target = current + Duration(seconds: deltaSeconds);
    if (target.isNegative) target = Duration.zero;
    if (maxDur > Duration.zero && target > maxDur) target = maxDur;
    await seek(target);
  }

  Future<void> playNext() async {
    if (state.isTts || state.queue.isEmpty) return;
    if (state.queue.length == 1) {
      await seek(Duration.zero);
      await _handler?.play();
      return;
    }

    int nextIdx;
    if (state.isShuffled) {
      final candidates = List<int>.generate(state.queue.length, (i) => i)
        ..remove(state.currentIndex);
      nextIdx = candidates[_random.nextInt(candidates.length)];
    } else if (state.currentIndex + 1 < state.queue.length) {
      nextIdx = state.currentIndex + 1;
    } else if (state.repeatMode != AudioRepeatMode.off) {
      nextIdx = 0;
    } else {
      return;
    }

    await playQueueAt(nextIdx);
  }

  Future<void> playPrevious() async {
    if (state.isTts) {
      await seek(Duration.zero);
      return;
    }
    final pos = _handler?.player.position ?? state.position;
    if (pos.inSeconds >= 3 || state.queue.length <= 1) {
      await seek(Duration.zero);
      return;
    }

    int prevIdx;
    if (state.isShuffled) {
      final candidates = List<int>.generate(state.queue.length, (i) => i)
        ..remove(state.currentIndex);
      prevIdx = candidates[_random.nextInt(candidates.length)];
    } else if (state.currentIndex > 0) {
      prevIdx = state.currentIndex - 1;
    } else if (state.repeatMode != AudioRepeatMode.off) {
      prevIdx = state.queue.length - 1;
    } else {
      await seek(Duration.zero);
      return;
    }

    await playQueueAt(prevIdx);
  }

  Future<void> playQueueAt(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    await playWorshipItem(
      state.queue[index],
      queue: state.queue,
      index: index,
      mode: state.trackMode,
    );
  }

  void addToQueue(WorshipSongItem song) {
    if (state.queue.any((s) => s.id == song.id)) return;
    state = state.copyWith(queue: [...state.queue, song]);
  }

  void playNextInQueue(WorshipSongItem song) {
    if (state.queue.isEmpty || state.currentSong == null) {
      unawaited(playWorshipItem(song, queue: [song], index: 0));
      return;
    }
    final filtered = state.queue.where((s) => s.id != song.id).toList();
    final curIdx = filtered.indexWhere((s) => s.id == state.currentSong!.id);
    final insertIdx = curIdx >= 0 ? curIdx + 1 : filtered.length;
    filtered.insert(insertIdx, song);
    state = state.copyWith(
      queue: filtered,
      currentIndex: curIdx >= 0 ? curIdx : state.currentIndex,
    );
  }

  void clearUpcomingQueue() {
    final cur = state.currentSong;
    if (cur == null) return;
    state = state.copyWith(queue: [cur], currentIndex: 0);
  }

  void setSleepTimer(Duration? duration, {bool endOfTrack = false}) {
    _sleepTimer?.cancel();
    if (endOfTrack) {
      state = state.copyWith(
        clearSleepTimer: true,
      );
      state = state.copyWith(sleepAtEndOfTrack: true);
      return;
    }
    if (duration == null) {
      state = state.copyWith(clearSleepTimer: true);
      return;
    }
    final endTime = DateTime.now().add(duration);
    state = state.copyWith(
      sleepTimerEndTime: endTime,
      sleepAtEndOfTrack: false,
    );
    _sleepTimer = Timer(duration, () async {
      if (!ref.mounted) return;
      await _handler?.pause();
      if (!ref.mounted) return;
      state = state.copyWith(isPlaying: false, clearSleepTimer: true);
    });
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final updated = [...state.queue]..removeAt(index);
    if (updated.isEmpty) {
      await stopAndDismiss();
      return;
    }
    if (index == state.currentIndex) {
      final nextIdx = index.clamp(0, updated.length - 1);
      await playWorshipItem(
        updated[nextIdx],
        queue: updated,
        index: nextIdx,
      );
    } else {
      final adjustedIndex =
          index < state.currentIndex ? state.currentIndex - 1 : state.currentIndex;
      state = state.copyWith(queue: updated, currentIndex: adjustedIndex);
    }
  }

  void toggleShuffle() {
    state = state.copyWith(isShuffled: !state.isShuffled);
  }

  void cycleRepeatMode() {
    state = state.copyWith(repeatMode: state.repeatMode.next);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.25);
    state = state.copyWith(playbackSpeed: clamped);
    await _handler?.setSpeed(clamped);
  }

  Future<void> cyclePlaybackSpeed() async {
    final idx = supportedSpeeds.indexOf(state.playbackSpeed);
    final next = supportedSpeeds[(idx + 1) % supportedSpeeds.length];
    await setPlaybackSpeed(next);
  }

  /// Fetches or AI-generates guitar/piano chords for the active song and caches them.
  Future<void> loadOrGenerateChords() async {
    final song = state.currentSong;
    if (song == null || song.hasChords || state.isGeneratingChords) return;

    state = state.copyWith(isGeneratingChords: true, clearError: true);
    try {
      final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
      final generated = await ref
          .read(elAppApiClientProvider)
          .fetchOrGenerateSongChords(
            songId: song.id,
            title: song.displayTitle(isAr),
            artist: song.displayArtist(isAr),
            lyrics: song.displayLyrics(isAr),
          );
      if (generated.trim().isNotEmpty && state.currentSong?.id == song.id) {
        final updatedSong = song.copyWith(chords: generated.trim());
        final updatedQueue = state.queue
            .map((s) => s.id == song.id ? updatedSong : s)
            .toList();
        state = state.copyWith(
          currentSong: updatedSong,
          queue: updatedQueue,
          isGeneratingChords: false,
        );
      } else {
        state = state.copyWith(isGeneratingChords: false);
      }
    } catch (err) {
      state = state.copyWith(
        isGeneratingChords: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> stopAndDismiss() async {
    _loadGeneration++;
    try {
      await _handler?.stop();
    } catch (_) {}
    state = state.copyWith(clearTrack: true);
  }
}

final audioDockControllerProvider =
    NotifierProvider<AudioDockController, ActiveAudioState>(
  AudioDockController.new,
);
