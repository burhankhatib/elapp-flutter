import 'dart:async';
import 'dart:convert';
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

/// The studio listening stem modes supported by EL App Worship tracks.
enum WorshipTrackMode {
  full,
  instrumental,
  vocals,
  mix;

  String label(bool isAr) => switch (this) {
        WorshipTrackMode.full => isAr ? 'ترنيمة كاملة' : 'Full Song',
        WorshipTrackMode.instrumental => isAr ? 'موسيقى فقط' : 'Instrumental',
        WorshipTrackMode.vocals => isAr ? 'صوت فقط' : 'Vocals',
        WorshipTrackMode.mix => isAr ? 'مكس' : 'Mix',
      };

  String shortLabel(bool isAr) => switch (this) {
        WorshipTrackMode.full => isAr ? 'كاملة' : 'Full',
        WorshipTrackMode.instrumental => isAr ? 'موسيقى' : 'Music',
        WorshipTrackMode.vocals => isAr ? 'صوت' : 'Vocals',
        WorshipTrackMode.mix => isAr ? 'مكس' : 'Mix',
      };

  IconData get icon => switch (this) {
        WorshipTrackMode.full => Icons.library_music_rounded,
        WorshipTrackMode.instrumental => Icons.piano_rounded,
        WorshipTrackMode.vocals => Icons.mic_rounded,
        WorshipTrackMode.mix => Icons.tune_rounded,
      };

  /// Safe analytics mode string accepted by backend `/api/music/analytics`.
  String get analyticsMode =>
      this == WorshipTrackMode.mix ? 'full' : name;

  static WorshipTrackMode fromName(String? raw) => switch (raw) {
        'instrumental' => WorshipTrackMode.instrumental,
        'vocals' => WorshipTrackMode.vocals,
        'mix' => WorshipTrackMode.mix,
        _ => WorshipTrackMode.full,
      };
}

/// Computes studio crossfader gains for a [balance] in `[0.0, 1.0]`:
/// - `0.0` = Instrumental only (100% music, 0% vocals)
/// - `0.5` = Full Mix (100% music, 100% vocals)
/// - `1.0` = Vocals only (0% music, 100% vocals)
({double instrumental, double vocals}) computeMixGains(double balance) {
  final b = balance.clamp(0.0, 1.0);
  if (b <= 0.5) {
    return (instrumental: 1.0, vocals: (b / 0.5).clamp(0.0, 1.0));
  }
  return (instrumental: ((1.0 - b) / 0.5).clamp(0.0, 1.0), vocals: 1.0);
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

  LoopMode get toJustAudioLoopMode => switch (this) {
        AudioRepeatMode.off => LoopMode.off,
        AudioRepeatMode.all => LoopMode.all,
        AudioRepeatMode.one => LoopMode.one,
      };

  static AudioRepeatMode fromName(String? raw) => switch (raw) {
        'all' => AudioRepeatMode.all,
        'one' => AudioRepeatMode.one,
        _ => AudioRepeatMode.off,
      };
}

/// Reactive overlay of live play, like, and playlist-save counts so UI counters update
/// instantaneously when a user plays, likes, or saves a track.
@immutable
class SongLiveStats {
  const SongLiveStats({
    required this.playCount,
    required this.likeCount,
    required this.saveCount,
  });

  final int playCount;
  final int likeCount;
  final int saveCount;

  int get popularityScore =>
      (likeCount * 10) + (saveCount * 8) + (playCount * 3);
}

class LiveSongStatsNotifier extends Notifier<Map<String, SongLiveStats>> {
  @override
  Map<String, SongLiveStats> build() => const {};

  void setServerStats(
    String songId, {
    int? playCount,
    int? likeCount,
    int? saveCount,
  }) {
    if (songId.isEmpty) return;
    final prev = state[songId];
    final next = SongLiveStats(
      playCount: math.max(0, playCount ?? prev?.playCount ?? 0),
      likeCount: math.max(0, likeCount ?? prev?.likeCount ?? 0),
      saveCount: math.max(0, saveCount ?? prev?.saveCount ?? 0),
    );
    state = {...state, songId: next};
  }

  void applyOptimisticDelta(
    WorshipSongItem song, {
    int playDelta = 0,
    int likeDelta = 0,
    int saveDelta = 0,
  }) {
    if (song.id.isEmpty) return;
    final prev = state[song.id];
    final basePlays = prev?.playCount ?? song.playCount;
    final baseLikes = prev?.likeCount ?? song.likeCount;
    final baseSaves = prev?.saveCount ?? song.saveCount;
    state = {
      ...state,
      song.id: SongLiveStats(
        playCount: math.max(0, basePlays + playDelta),
        likeCount: math.max(0, baseLikes + likeDelta),
        saveCount: math.max(0, baseSaves + saveDelta),
      ),
    };
  }
}

final liveSongStatsProvider =
    NotifierProvider<LiveSongStatsNotifier, Map<String, SongLiveStats>>(
  LiveSongStatsNotifier.new,
);

/// Typed representation of an EL App Worship Song including all 3 stem URLs,
/// bilingual metadata, lyrics, guitar/piano chords, genres, and popularity analytics.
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
    this.playCount = 0,
    this.likeCount = 0,
    this.saveCount = 0,
    this.totalListeningTime = 0,
    this.popularityScore = 0,
    this.genres = const [],
    this.isAutoplaySuggestion = false,
  });

  factory WorshipSongItem.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? fallbackAlbum,
    bool isAutoplaySuggestion = false,
  }) {
    String cleanStr(dynamic v) => v is String ? v.trim() : '';
    String? optStr(dynamic v) {
      final s = cleanStr(v);
      return s.isEmpty ? null : s;
    }

    int parseNonNegInt(dynamic v) {
      if (v is int) return v > 0 ? v : 0;
      if (v is double) return v > 0 ? v.round() : 0;
      if (v is String) {
        final parsed = int.tryParse(v);
        return parsed != null && parsed > 0 ? parsed : 0;
      }
      return 0;
    }

    int? parseDur(dynamic v) {
      final n = parseNonNegInt(v);
      return n > 0 ? n : null;
    }

    final rawGenres = json['genres'];
    final parsedGenres = rawGenres is List
        ? rawGenres
            .map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final plays = parseNonNegInt(json['play_count'] ?? json['playCount']);
    final likes = parseNonNegInt(json['like_count'] ?? json['likeCount']);
    final saves = parseNonNegInt(json['save_count'] ?? json['saveCount']);
    final listenSec = parseNonNegInt(
      json['total_listening_time'] ?? json['totalListeningTime'],
    );
    final rawPop = parseNonNegInt(
      json['popularity_score'] ?? json['popularityScore'],
    );
    final computedPop = rawPop > 0
        ? rawPop
        : (likes * 10) + (saves * 8) + (listenSec ~/ 60) + (plays * 3);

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
      durationSeconds: parseDur(json['duration'] ?? json['durationSeconds']),
      artistId:
          optStr(json['artist_id']) ?? optStr(fallbackAlbum?['artist_id']),
      artistName: optStr(json['artist_name']) ??
          optStr(json['artist']) ??
          optStr(fallbackAlbum?['artist_name']),
      artistNameAr: optStr(json['artist_name_ar']) ??
          optStr(json['artist_ar']) ??
          optStr(fallbackAlbum?['artist_name_ar']),
      albumId: optStr(json['album_id']) ?? optStr(fallbackAlbum?['id']),
      albumTitle:
          optStr(json['album_title']) ?? optStr(fallbackAlbum?['title']),
      albumTitleAr:
          optStr(json['album_title_ar']) ?? optStr(fallbackAlbum?['title_ar']),
      playCount: plays,
      likeCount: likes,
      saveCount: saves,
      totalListeningTime: listenSec,
      popularityScore: computedPop,
      genres: parsedGenres,
      isAutoplaySuggestion:
          isAutoplaySuggestion || json['is_autoplay'] == true,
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
  final int playCount;
  final int likeCount;
  final int saveCount;
  final int totalListeningTime;
  final int popularityScore;
  final List<String> genres;
  final bool isAutoplaySuggestion;

  int effectivePlayCount(Map<String, SongLiveStats> liveMap) =>
      math.max(playCount, liveMap[id]?.playCount ?? 0);

  int effectiveLikeCount(Map<String, SongLiveStats> liveMap) =>
      liveMap.containsKey(id) ? liveMap[id]!.likeCount : likeCount;

  int effectiveSaveCount(Map<String, SongLiveStats> liveMap) =>
      liveMap.containsKey(id) ? liveMap[id]!.saveCount : saveCount;

  int effectivePopularityScore(Map<String, SongLiveStats> liveMap) {
    final ov = liveMap[id];
    if (ov == null) return popularityScore;
    return math.max(popularityScore, ov.popularityScore);
  }

  String displayTitle(bool isAr) {
    if (isAr && titleAr != null && titleAr!.isNotEmpty) return titleAr!;
    return title.isNotEmpty ? title : (titleAr ?? 'Worship Track');
  }

  String displayArtist(bool isAr) {
    if (isAr && artistNameAr != null && artistNameAr!.isNotEmpty) {
      return artistNameAr!;
    }
    return artistName ??
        artistNameAr ??
        (isAr ? 'ترانيم ال أپ' : 'EL App Worship');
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
  bool get hasMix => hasVocals && hasInstrumental;

  bool hasMode(WorshipTrackMode mode) => switch (mode) {
        WorshipTrackMode.full => hasFull || hasVocals || hasInstrumental,
        WorshipTrackMode.instrumental => hasInstrumental,
        WorshipTrackMode.vocals => hasVocals,
        WorshipTrackMode.mix => hasMix,
      };

  List<WorshipTrackMode> get availableModes => [
        if (hasMode(WorshipTrackMode.full)) WorshipTrackMode.full,
        if (hasMode(WorshipTrackMode.instrumental))
          WorshipTrackMode.instrumental,
        if (hasMode(WorshipTrackMode.vocals)) WorshipTrackMode.vocals,
        if (hasMode(WorshipTrackMode.mix)) WorshipTrackMode.mix,
      ];

  String? resolvedUrlForMode(WorshipTrackMode mode) {
    final raw = switch (mode) {
      WorshipTrackMode.instrumental when hasInstrumental => instrumentalUrl,
      WorshipTrackMode.vocals when hasVocals => vocalsUrl,
      WorshipTrackMode.mix when hasMix => instrumentalUrl,
      _ => songUrl.isNotEmpty ? songUrl : (vocalsUrl ?? instrumentalUrl),
    };
    if (raw == null || raw.trim().isEmpty) return null;
    return AppConfig.resolveUrl(raw);
  }

  bool get hasLyrics =>
      (lyricsAr != null && lyricsAr!.trim().isNotEmpty) ||
      (lyrics != null && lyrics!.trim().isNotEmpty);

  String displayLyrics(bool isAr) {
    if (isAr) {
      if (lyricsAr != null && lyricsAr!.trim().isNotEmpty) {
        return lyricsAr!.trim();
      }
      if (lyrics != null && lyrics!.trim().isNotEmpty) return lyrics!.trim();
    } else {
      if (lyrics != null && lyrics!.trim().isNotEmpty) return lyrics!.trim();
      if (lyricsAr != null && lyricsAr!.trim().isNotEmpty) {
        return lyricsAr!.trim();
      }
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
        if (playCount > 0) 'play_count': playCount,
        if (likeCount > 0) 'like_count': likeCount,
        if (saveCount > 0) 'save_count': saveCount,
        if (totalListeningTime > 0) 'total_listening_time': totalListeningTime,
        if (popularityScore > 0) 'popularity_score': popularityScore,
        if (genres.isNotEmpty) 'genres': genres,
        if (isAutoplaySuggestion) 'is_autoplay': true,
      };

  WorshipSongItem copyWith({
    String? chords,
    int? playCount,
    int? likeCount,
    int? saveCount,
    bool? isAutoplaySuggestion,
  }) {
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
      playCount: playCount ?? this.playCount,
      likeCount: likeCount ?? this.likeCount,
      saveCount: saveCount ?? this.saveCount,
      totalListeningTime: totalListeningTime,
      popularityScore: popularityScore,
      genres: genres,
      isAutoplaySuggestion:
          isAutoplaySuggestion ?? this.isAutoplaySuggestion,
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
    this.mixBalance = 0.5,
    this.mixInstrumentalVolume = 1.0,
    this.mixVocalsVolume = 1.0,
    this.repeatMode = AudioRepeatMode.off,
    this.isShuffled = false,
    this.autoplayEnabled = true,
    this.isFetchingAutoplay = false,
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
  final double mixBalance;
  final double mixInstrumentalVolume;
  final double mixVocalsVolume;
  final AudioRepeatMode repeatMode;
  final bool isShuffled;
  final bool autoplayEnabled;
  final bool isFetchingAutoplay;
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
      (autoplayEnabled ||
          (queue.length > 1 &&
              (isShuffled ||
                  repeatMode != AudioRepeatMode.off ||
                  currentIndex < queue.length - 1)));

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
    double? mixBalance,
    double? mixInstrumentalVolume,
    double? mixVocalsVolume,
    AudioRepeatMode? repeatMode,
    bool? isShuffled,
    bool? autoplayEnabled,
    bool? isFetchingAutoplay,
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
      return ActiveAudioState(autoplayEnabled: this.autoplayEnabled);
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
      mixBalance: mixBalance ?? this.mixBalance,
      mixInstrumentalVolume:
          mixInstrumentalVolume ?? this.mixInstrumentalVolume,
      mixVocalsVolume: mixVocalsVolume ?? this.mixVocalsVolume,
      repeatMode: repeatMode ?? this.repeatMode,
      isShuffled: isShuffled ?? this.isShuffled,
      autoplayEnabled: autoplayEnabled ?? this.autoplayEnabled,
      isFetchingAutoplay: isFetchingAutoplay ?? this.isFetchingAutoplay,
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
/// - Native multi-track gapless lockscreen & background queue (`ElAudioHandler`)
/// - Spotify-style Autoplay Similar Songs (`∞ Autoplay`)
/// - Real-time Play & Listening Duration analytics (`POST /api/music/analytics`)
/// - Edge-TTS theological & scripture read-aloud
class AudioDockController extends Notifier<ActiveAudioState> {
  static const List<double> supportedSpeeds = [0.75, 1.0, 1.25, 1.5, 2.0];
  static const String _autoplayStorageKey = 'elapp_worship_autoplay_v1';
  static const String _savedQueueSessionKey =
      'elapp_saved_worship_queue_session_v1';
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

  // True when hydrated from disk on app startup before the user taps Play
  bool _needsNativeReloadOnPlay = false;

  // Autoplay Radio & Play Analytics tracking state
  bool _fetchingAutoplayGuard = false;
  String? _lastAutoplaySeedGuard;
  String _activeSource = 'explore';
  String? _analyticsTrackedSongId;
  bool _analyticsPlayReported = false;
  int _accumulatedListenMs = 0;
  Duration _lastObservedPos = Duration.zero;

  String get _platformTag {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isIOS) return 'ios';
      if (Platform.isAndroid) return 'android';
      if (Platform.isMacOS) return 'macos';
    } catch (_) {}
    return 'mobile';
  }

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
        _handler?.onNativeIndexChangedCallback = null;
        _handler?.onAutoAdvanceCallback = null;
      }
      _handler = null;
    });

    final prefs = ref.read(sharedPreferencesProvider);
    final savedAutoplay = prefs.getBool(_autoplayStorageKey) ?? true;
    final restored = _tryRestoreSavedSession(
      prefs.getString(_savedQueueSessionKey),
      autoplayEnabled: savedAutoplay,
    );
    if (restored != null) {
      _needsNativeReloadOnPlay = true;
      return restored;
    }

    return ActiveAudioState(autoplayEnabled: savedAutoplay);
  }

  ActiveAudioState? _tryRestoreSavedSession(
    String? raw, {
    required bool autoplayEnabled,
  }) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final rawQueue = decoded['queue'];
      if (rawQueue is! List || rawQueue.isEmpty) return null;
      final parsedQueue = rawQueue
          .whereType<Map>()
          .map((e) => WorshipSongItem.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.songUrl.isNotEmpty)
          .toList();
      if (parsedQueue.isEmpty) return null;
      final idx = ((decoded['currentIndex'] as num?)?.toInt() ?? 0)
          .clamp(0, parsedQueue.length - 1);
      final song = parsedQueue[idx];
      final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
      final mode = WorshipTrackMode.fromName(decoded['trackMode'] as String?);
      final rawMixBalance = (decoded['mixBalance'] as num?)?.toDouble() ?? 0.5;
      final mixBalance = rawMixBalance.clamp(0.0, 1.0);
      final mixGains = computeMixGains(mixBalance);
      final repeat = AudioRepeatMode.fromName(decoded['repeatMode'] as String?);
      final shuffled = decoded['isShuffled'] == true;
      final dur = song.durationSeconds != null
          ? Duration(seconds: song.durationSeconds!)
          : Duration.zero;
      return ActiveAudioState(
        title: song.displayTitle(isAr),
        subtitle: song.displayArtist(isAr),
        artworkUrl: song.resolvedCoverUrl,
        isPlaying: false,
        isLoading: false,
        isTts: false,
        currentSong: song,
        queue: parsedQueue,
        currentIndex: idx,
        trackMode: song.hasMode(mode) ? mode : WorshipTrackMode.full,
        mixBalance: mixBalance,
        mixInstrumentalVolume: mixGains.instrumental,
        mixVocalsVolume: mixGains.vocals,
        repeatMode: repeat,
        isShuffled: shuffled,
        autoplayEnabled: autoplayEnabled,
        duration: dur,
      );
    } catch (_) {
      return null;
    }
  }

  void _persistMusicSession() {
    if (state.isTts || state.currentSong == null || state.queue.isEmpty) return;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      // Keep persisted queue compact (window of up to 40 tracks around currentIndex)
      final start = math.max(0, state.currentIndex - 10);
      final end = math.min(state.queue.length, start + 40);
      final slice = state.queue.sublist(start, end);
      final relIdx = (state.currentIndex - start).clamp(0, slice.length - 1);
      final payload = jsonEncode({
        'currentIndex': relIdx,
        'trackMode': state.trackMode.name,
        'mixBalance': state.mixBalance,
        'repeatMode': state.repeatMode.name,
        'isShuffled': state.isShuffled,
        'queue': slice.map((s) => s.toJson()).toList(),
      });
      unawaited(prefs.setString(_savedQueueSessionKey, payload));
    } catch (_) {}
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
    handler.onTrackCompletedCallback = _handlePlaylistCompleted;
    handler.onNativeIndexChangedCallback = _handleNativeIndexChanged;
    handler.onAutoAdvanceCallback = _handleNativeAutoAdvance;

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
      _observeListeningProgress(pos);
      final now = DateTime.now();
      if (now.difference(_lastPositionEmit).inMilliseconds >= 180 ||
          pos == Duration.zero) {
        _lastPositionEmit = now;
        state = state.copyWith(position: pos);
      }
    });

    _durationSub = player.durationStream.listen((dur) {
      if (!state.hasTrack || dur == null || dur <= Duration.zero) return;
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

  // ---------------------------------------------------------------------------
  // Play & Listening Time Analytics Tracking (Works on Foreground & Lockscreen)
  // ---------------------------------------------------------------------------

  void _resetTrackAnalytics(WorshipSongItem? song) {
    _analyticsTrackedSongId = song?.id;
    _analyticsPlayReported = false;
    _accumulatedListenMs = 0;
    _lastObservedPos = Duration.zero;
  }

  void _flushPreviousTrackCompletionAnalytics() {
    final prevId = _analyticsTrackedSongId;
    if (prevId == null || prevId.isEmpty || state.isTts) return;
    if (!_analyticsPlayReported || _accumulatedListenMs < 16000) return;
    // Subtract the 8s already sent with the initial 'play' event
    final extraSec = ((_accumulatedListenMs - 8000) / 1000).round();
    if (extraSec <= 2) return;
    unawaited(
      ref
          .read(elAppApiClientProvider)
          .recordMusicAnalytics(
            songId: prevId,
            event: 'complete',
            listenSeconds: extraSec,
            trackMode: state.trackMode.analyticsMode,
            source: _activeSource,
            platform: _platformTag,
          )
          .catchError((_) => const <String, dynamic>{}),
    );
  }

  void _observeListeningProgress(Duration pos) {
    if (state.isTts) return;
    final song = state.currentSong;
    if (song == null || song.id.isEmpty) return;

    if (_analyticsTrackedSongId != song.id) {
      _resetTrackAnalytics(song);
    }

    final deltaMs = (pos - _lastObservedPos).inMilliseconds;
    _lastObservedPos = pos;
    if (deltaMs > 0 && deltaMs < 3500) {
      _accumulatedListenMs += deltaMs;
    }

    if (!_analyticsPlayReported && _accumulatedListenMs >= 8000) {
      _analyticsPlayReported = true;
      ref
          .read(liveSongStatsProvider.notifier)
          .applyOptimisticDelta(song, playDelta: 1);
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .recordMusicAnalytics(
              songId: song.id,
              event: 'play',
              listenSeconds: 8,
              trackMode: state.trackMode.analyticsMode,
              source: _activeSource,
              platform: _platformTag,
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
    }
  }

  // ---------------------------------------------------------------------------
  // Native Track Auto-Advance & Spotify-Style Autoplay Radio Replenishment
  // ---------------------------------------------------------------------------

  void _handleNativeAutoAdvance(int? previousIndex, int? currentIndex) {
    if (!ref.mounted || !state.hasTrack) return;
    if (state.sleepAtEndOfTrack) {
      final handler = _handler;
      unawaited(handler?.pause());
      state = state.copyWith(
        isPlaying: false,
        clearSleepTimer: true,
      );
    }
  }

  void _handleNativeIndexChanged(int newIndex) {
    if (!ref.mounted || state.isTts) return;
    if (newIndex < 0 || newIndex >= state.queue.length) return;
    if (newIndex == state.currentIndex &&
        state.currentSong?.id == state.queue[newIndex].id) {
      return;
    }

    _flushPreviousTrackCompletionAnalytics();

    final nextSong = state.queue[newIndex];
    _resetTrackAnalytics(nextSong);

    final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
    final cover = nextSong.resolvedCoverUrl;
    final fallbackDuration = nextSong.durationSeconds != null
        ? Duration(seconds: nextSong.durationSeconds!)
        : Duration.zero;

    state = state.copyWith(
      title: nextSong.displayTitle(isAr),
      subtitle: nextSong.displayArtist(isAr),
      artworkUrl: cover,
      clearArtwork: cover == null,
      currentSong: nextSong,
      currentIndex: newIndex,
      position: Duration.zero,
      duration: fallbackDuration,
      bufferedPosition: Duration.zero,
      clearError: true,
    );

    final handler = _handler;
    if (handler != null) {
      if (state.trackMode == WorshipTrackMode.mix && nextSong.hasMix) {
        final vocalsUrl = nextSong.resolvedUrlForMode(WorshipTrackMode.vocals);
        if (vocalsUrl != null && vocalsUrl.isNotEmpty) {
          unawaited(
            handler.configureMixVocals(
              vocalsUrl: vocalsUrl,
              instrumentalVolume: state.mixInstrumentalVolume,
              vocalsVolume: state.mixVocalsVolume,
              initialPosition: Duration.zero,
              autoPlay: handler.player.playing,
              speed: state.playbackSpeed,
            ),
          );
        } else {
          unawaited(handler.disableMix());
        }
      } else if (handler.isMixActive) {
        unawaited(handler.disableMix());
      }
    }

    _persistMusicSession();
    unawaited(
      ref
          .read(worshipLibraryControllerProvider.notifier)
          .recordRecentlyPlayed(nextSong),
    );

    // Proactively pre-buffer more Autoplay Radio songs when <= 2 tracks remain!
    unawaited(_maybeReplenishAutoplayQueue());
  }

  Future<void> _handlePlaylistCompleted() async {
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

    _flushPreviousTrackCompletionAnalytics();

    // Safety net: if Autoplay is enabled and the playlist reached completion before
    // background pre-fetch finished, fetch and resume seamlessly right now!
    if (state.autoplayEnabled && state.repeatMode == AudioRepeatMode.off) {
      final beforeLen = state.queue.length;
      await _maybeReplenishAutoplayQueue(force: true);
      if (ref.mounted && state.queue.length > beforeLen) {
        await playQueueAt(beforeLen);
        return;
      }
    }

    state = state.copyWith(isPlaying: false, position: Duration.zero);
  }

  /// Proactively fetches similar/popular worship tracks and appends them to BOTH
  /// Riverpod `state.queue` and the native `ExoPlayer` / `AVQueuePlayer` playlist
  /// before the active track finishes, guaranteeing zero-gap lockscreen continuity.
  Future<void> _maybeReplenishAutoplayQueue({bool force = false}) async {
    if (!ref.mounted || state.isTts) return;
    if (!state.autoplayEnabled && !force) return;
    if (state.repeatMode != AudioRepeatMode.off && !force) return;

    final seed = state.currentSong;
    if (seed == null || state.queue.isEmpty) return;

    final remaining = state.queue.length - 1 - math.max(0, state.currentIndex);
    if (!force && remaining > 2) return;

    final seedKey = '${seed.id}:${state.queue.length}';
    if (_fetchingAutoplayGuard) return;
    if (!force && _lastAutoplaySeedGuard == seedKey) return;

    _fetchingAutoplayGuard = true;
    _lastAutoplaySeedGuard = seedKey;
    state = state.copyWith(isFetchingAutoplay: true);

    try {
      final excludeIds = state.queue.map((s) => s.id).toList();
      final rawRecs = await ref
          .read(elAppApiClientProvider)
          .fetchAutoplayRecommendations(
            seedSongId: seed.id,
            artistId: seed.artistId,
            albumId: seed.albumId,
            genre: seed.genres.isNotEmpty ? seed.genres.first : null,
            trackMode: state.trackMode.analyticsMode,
            excludeIds: excludeIds,
            limit: 12,
          );
      if (!ref.mounted || state.isTts) return;

      final existingIds = state.queue.map((s) => s.id).toSet();
      final incoming = rawRecs
          .map((m) => WorshipSongItem.fromJson(m, isAutoplaySuggestion: true))
          .where((s) => s.songUrl.isNotEmpty && existingIds.add(s.id))
          .toList();

      if (incoming.isEmpty) {
        state = state.copyWith(isFetchingAutoplay: false);
        return;
      }

      final defaultArt = await _resolveDefaultArtUri();
      if (!ref.mounted || state.isTts) return;
      final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;

      final entries = <QueuedAudioEntry>[];
      final acceptedSongs = <WorshipSongItem>[];
      for (final s in incoming) {
        final entry = await _buildQueuedAudioEntry(
          song: s,
          preferredMode: state.trackMode,
          isAr: isAr,
          defaultArtUri: defaultArt,
        );
        if (entry != null) {
          entries.add(entry);
          acceptedSongs.add(s);
        }
      }

      if (entries.isNotEmpty && !_needsNativeReloadOnPlay && _handler != null) {
        await _handler!.appendPlaylistEntries(entries);
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        queue: [...state.queue, ...acceptedSongs],
        isFetchingAutoplay: false,
      );
      _persistMusicSession();
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(isFetchingAutoplay: false);
      }
    } finally {
      _fetchingAutoplayGuard = false;
    }
  }

  Future<Uri?> _resolveDefaultArtUri() async {
    if (_cachedDefaultArtUri != null) return _cachedDefaultArtUri;
    try {
      final data = await rootBundle.load('assets/icons/app-icon.png');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/elapp_default_media_art.png');
      if (!file.existsSync()) {
        await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _cachedDefaultArtUri = Uri.file(file.path);
      return _cachedDefaultArtUri;
    } catch (_) {
      return null;
    }
  }

  Future<Uri?> _resolveLockscreenArtUri(
    String? artworkUrl, {
    Uri? fallbackDefault,
  }) async {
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
    return fallbackDefault ?? await _resolveDefaultArtUri();
  }

  MediaItem _buildSongMediaItem({
    required WorshipSongItem song,
    required WorshipTrackMode mode,
    required bool isAr,
    required Uri? artUri,
    Duration? knownDuration,
  }) {
    final baseTitle = song.displayTitle(isAr);
    final modeSuffix =
        mode == WorshipTrackMode.full ? '' : ' • ${mode.shortLabel(isAr)}';
    return MediaItem(
      id: '${song.id}:${mode.name}',
      title: '$baseTitle$modeSuffix',
      artist: song.displayArtist(isAr),
      album:
          song.displayAlbum(isAr) ?? (isAr ? 'ال أپ • ترانيم' : 'EL App Worship'),
      duration: knownDuration ??
          (song.durationSeconds != null
              ? Duration(seconds: song.durationSeconds!)
              : null),
      artUri: artUri,
    );
  }

  Future<QueuedAudioEntry?> _buildQueuedAudioEntry({
    required WorshipSongItem song,
    required WorshipTrackMode preferredMode,
    required bool isAr,
    required Uri? defaultArtUri,
  }) async {
    final effectiveMode = song.hasMode(preferredMode)
        ? preferredMode
        : WorshipTrackMode.full;
    final resolvedUrl = song.resolvedUrlForMode(effectiveMode);
    if (resolvedUrl == null || resolvedUrl.isEmpty) return null;

    final cover = song.resolvedCoverUrl;
    Uri? artUri;
    if (cover != null &&
        (cover.startsWith('http://') || cover.startsWith('https://'))) {
      artUri = Uri.tryParse(cover) ?? defaultArtUri;
    } else {
      artUri = await _resolveLockscreenArtUri(
        cover,
        fallbackDefault: defaultArtUri,
      );
    }

    final mediaItem = _buildSongMediaItem(
      song: song,
      mode: effectiveMode,
      isAr: isAr,
      artUri: artUri,
    );
    return QueuedAudioEntry(
      mediaItem: mediaItem,
      urlOrFilePath: resolvedUrl,
    );
  }

  /// Plays a raw song map from the API, optionally loading [queueContext] as the Up Next queue.
  Future<void> playWorshipSong(
    Map<String, dynamic> song, {
    List<Map<String, dynamic>>? queueContext,
    Map<String, dynamic>? fallbackAlbum,
    WorshipTrackMode? initialMode,
    String source = 'explore',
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
      source: source,
    );
  }

  /// Plays an entire list of [WorshipSongItem] tracks starting at [startIndex].
  Future<void> playWorshipQueue(
    List<WorshipSongItem> songs, {
    int startIndex = 0,
    bool shuffle = false,
    WorshipTrackMode mode = WorshipTrackMode.full,
    String source = 'queue',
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
      source: source,
    );
  }

  /// Starts a Spotify-style Song Radio seeded from [seedSong].
  Future<void> startSongRadio(WorshipSongItem seedSong) async {
    if (!state.autoplayEnabled) {
      await setAutoplayEnabled(true);
    }
    _lastAutoplaySeedGuard = null;
    await playWorshipItem(
      seedSong,
      queue: [seedSong],
      index: 0,
      source: 'song_radio',
    );
  }

  /// Core multi-track playlist loader handling stem resolution, Riverpod state,
  /// native `ExoPlayer` / `AVQueuePlayer` queue, lockscreen [MediaItem], and Autoplay.
  Future<void> playWorshipItem(
    WorshipSongItem song, {
    List<WorshipSongItem>? queue,
    int? index,
    WorshipTrackMode? mode,
    Duration? initialPosition,
    bool autoPlay = true,
    String source = 'explore',
  }) async {
    _flushPreviousTrackCompletionAnalytics();

    final targetMode = (mode != null && song.hasMode(mode))
        ? mode
        : (song.hasMode(state.trackMode)
            ? state.trackMode
            : WorshipTrackMode.full);

    final resolvedUrl = song.resolvedUrlForMode(targetMode);
    if (resolvedUrl == null || resolvedUrl.isEmpty) return;

    final gen = ++_loadGeneration;
    _needsNativeReloadOnPlay = false;
    _activeSource = source;
    _resetTrackAnalytics(song);

    final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
    final rawQueue = queue ??
        (state.queue.isNotEmpty ? state.queue : <WorshipSongItem>[song]);

    // Filter to playable songs while keeping exact target index alignment
    final playableQueue = <WorshipSongItem>[];
    var targetIndex = 0;
    final requestedIdx = index ?? rawQueue.indexWhere((s) => s.id == song.id);
    for (var i = 0; i < rawQueue.length; i++) {
      final item = rawQueue[i];
      if (item.resolvedUrlForMode(WorshipTrackMode.full) == null) continue;
      if (i == requestedIdx || item.id == song.id) {
        targetIndex = playableQueue.length;
      }
      playableQueue.add(item);
    }
    if (playableQueue.isEmpty) {
      playableQueue.add(song);
      targetIndex = 0;
    }

    final activeSong = playableQueue[targetIndex];
    final cover = activeSong.resolvedCoverUrl;
    final fallbackDuration = activeSong.durationSeconds != null
        ? Duration(seconds: activeSong.durationSeconds!)
        : Duration.zero;

    state = state.copyWith(
      title: activeSong.displayTitle(isAr),
      subtitle: activeSong.displayArtist(isAr),
      artworkUrl: cover,
      clearArtwork: cover == null,
      isLoading: true,
      isPlaying: autoPlay,
      isTts: false,
      currentSong: activeSong,
      queue: playableQueue,
      currentIndex: targetIndex,
      trackMode: targetMode,
      position: initialPosition ?? Duration.zero,
      duration: initialPosition != null && state.duration > Duration.zero
          ? state.duration
          : fallbackDuration,
      bufferedPosition: Duration.zero,
      clearSavedSnapshot: true,
      clearError: true,
    );

    _persistMusicSession();
    unawaited(
      ref
          .read(worshipLibraryControllerProvider.notifier)
          .recordRecentlyPlayed(activeSong),
    );

    try {
      final handler = _ensureHandler();
      final defaultArt = await _resolveDefaultArtUri();
      if (gen != _loadGeneration) return;

      final entries = <QueuedAudioEntry>[];
      final verifiedSongs = <WorshipSongItem>[];
      var adjustedIndex = 0;

      for (var i = 0; i < playableQueue.length; i++) {
        final s = playableQueue[i];
        final entry = await _buildQueuedAudioEntry(
          song: s,
          preferredMode: targetMode,
          isAr: isAr,
          defaultArtUri: defaultArt,
        );
        if (entry != null) {
          if (i == targetIndex) {
            adjustedIndex = entries.length;
          }
          entries.add(entry);
          verifiedSongs.add(s);
        }
      }

      if (gen != _loadGeneration || entries.isEmpty) return;

      if (verifiedSongs.length != state.queue.length ||
          adjustedIndex != state.currentIndex) {
        state = state.copyWith(
          queue: verifiedSongs,
          currentIndex: adjustedIndex,
        );
      }

      await handler.loadPlaylistAndPlay(
        entries: entries,
        initialIndex: adjustedIndex,
        initialPosition: initialPosition,
        autoPlay: targetMode == WorshipTrackMode.mix ? false : autoPlay,
        loopMode: state.repeatMode.toJustAudioLoopMode,
        shuffleEnabled: state.isShuffled,
      );

      if (state.playbackSpeed != 1.0) {
        await handler.setSpeed(state.playbackSpeed);
      }

      if (gen != _loadGeneration) return;

      if (targetMode == WorshipTrackMode.mix && activeSong.hasMix) {
        final vocalsUrl = activeSong.resolvedUrlForMode(WorshipTrackMode.vocals);
        if (vocalsUrl != null && vocalsUrl.isNotEmpty) {
          await handler.configureMixVocals(
            vocalsUrl: vocalsUrl,
            instrumentalVolume: state.mixInstrumentalVolume,
            vocalsVolume: state.mixVocalsVolume,
            initialPosition: initialPosition ?? Duration.zero,
            autoPlay: autoPlay,
            speed: state.playbackSpeed,
          );
        } else {
          await handler.disableMix();
          if (autoPlay) unawaited(handler.play());
        }
      } else {
        await handler.disableMix();
      }

      // Immediately pre-populate Autoplay Radio tracks if queue has <= 2 upcoming tracks!
      unawaited(_maybeReplenishAutoplayQueue());
    } catch (err) {
      if (gen != _loadGeneration) return;
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: err.toString(),
      );
    }
  }

  /// Seamlessly switches between Full Song, Instrumental, Vocals, and Mix while preserving
  /// the exact current playback timestamp, full native queue, and play/pause state.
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
      source: _activeSource,
    );
  }

  /// Smoothly slides the master Mix crossfader between:
  /// - `0.0` = Instruments only (100% music, 0% vocals)
  /// - `0.5` = Full Mix (100% music, 100% vocals)
  /// - `1.0` = Vocals only (0% music, 100% vocals)
  Future<void> setMixBalance(double balance) async {
    final clamped = balance.clamp(0.0, 1.0);
    final gains = computeMixGains(clamped);
    state = state.copyWith(
      mixBalance: clamped,
      mixInstrumentalVolume: gains.instrumental,
      mixVocalsVolume: gains.vocals,
    );
    final handler = _handler;
    if (handler != null && state.trackMode == WorshipTrackMode.mix) {
      await handler.setMixVolumes(
        instrumentalVolume: gains.instrumental,
        vocalsVolume: gains.vocals,
      );
    }
    _persistMusicSession();
  }

  /// Independently adjusts the live volume of the Instrumental and/or Vocals stem
  /// in Mix mode (used by the Fine-Tune sliders).
  Future<void> setMixStemVolumes({
    double? instrumental,
    double? vocals,
  }) async {
    final nextInst = (instrumental ?? state.mixInstrumentalVolume).clamp(0.0, 1.0);
    final nextVoc = (vocals ?? state.mixVocalsVolume).clamp(0.0, 1.0);

    // Derive an approximate master crossfader position for visual consistency
    final total = nextInst + nextVoc;
    final derivedBalance = total <= 0.001
        ? 0.5
        : (nextVoc >= nextInst
            ? (1.0 - (nextInst / (nextVoc * 2))).clamp(0.5, 1.0)
            : (nextVoc / (nextInst * 2)).clamp(0.0, 0.5));

    state = state.copyWith(
      mixBalance: derivedBalance,
      mixInstrumentalVolume: nextInst,
      mixVocalsVolume: nextVoc,
    );
    final handler = _handler;
    if (handler != null && state.trackMode == WorshipTrackMode.mix) {
      await handler.setMixVolumes(
        instrumentalVolume: nextInst,
        vocalsVolume: nextVoc,
      );
    }
    _persistMusicSession();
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
    _needsNativeReloadOnPlay = false;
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
      autoplayEnabled: state.autoplayEnabled,
      playbackSpeed: state.playbackSpeed,
      savedMusicSnapshot: snapshot,
      lastSpokenText: clean,
    );

    try {
      final Uint8List mp3Bytes =
          await ref.read(elAppApiClientProvider).synthesizeSpeech(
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
      await handler.disableMix();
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

  /// Restores the worship hymn and full queue that was playing prior to TTS read-aloud.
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
      source: 'resume_after_tts',
    );
  }

  Future<void> togglePlayPause() async {
    if (_needsNativeReloadOnPlay && state.currentSong != null) {
      await playWorshipItem(
        state.currentSong!,
        queue: state.queue,
        index: state.currentIndex,
        mode: state.trackMode,
        initialPosition: state.position,
        autoPlay: true,
        source: 'restored_session',
      );
      return;
    }

    final handler = _ensureHandler();
    if (handler.player.playing) {
      await handler.pause();
    } else {
      if (handler.player.processingState == ProcessingState.completed) {
        await handler.seek(Duration.zero, index: 0);
      }
      await handler.play();
    }
  }

  Future<void> seek(Duration position) async {
    final handler = _handler;
    final clamped = position.isNegative ? Duration.zero : position;
    state = state.copyWith(position: clamped);
    _lastObservedPos = clamped;
    if (handler == null || _needsNativeReloadOnPlay) return;
    await handler.seek(clamped);
  }

  Future<void> skipSeconds(int deltaSeconds) async {
    final handler = _handler;
    final current = handler?.player.position ?? state.position;
    final maxDur = handler?.player.duration ?? state.duration;
    var target = current + Duration(seconds: deltaSeconds);
    if (target.isNegative) target = Duration.zero;
    if (maxDur > Duration.zero && target > maxDur) target = maxDur;
    await seek(target);
  }

  Future<void> playNext() async {
    if (state.isTts || state.queue.isEmpty) return;

    if (!_needsNativeReloadOnPlay &&
        _handler != null &&
        _handler!.player.hasNext) {
      await _handler!.player.seekToNext();
      if (!_handler!.player.playing) {
        unawaited(_handler!.play());
      }
      return;
    }

    if (state.currentIndex + 1 < state.queue.length) {
      await playQueueAt(state.currentIndex + 1);
      return;
    }

    if (state.repeatMode != AudioRepeatMode.off) {
      await playQueueAt(0);
      return;
    }

    // At end of queue with Autoplay ON -> fetch more radio songs and advance!
    if (state.autoplayEnabled) {
      final beforeLen = state.queue.length;
      await _maybeReplenishAutoplayQueue(force: true);
      if (ref.mounted && state.queue.length > beforeLen) {
        await playQueueAt(beforeLen);
        return;
      }
    }

    if (state.queue.length == 1) {
      await seek(Duration.zero);
      await _handler?.play();
    }
  }

  Future<void> playPrevious() async {
    if (state.isTts) {
      await seek(Duration.zero);
      return;
    }
    final pos = _handler?.player.position ?? state.position;
    if (pos.inSeconds >= 3) {
      await seek(Duration.zero);
      return;
    }

    if (!_needsNativeReloadOnPlay &&
        _handler != null &&
        _handler!.player.hasPrevious) {
      await _handler!.player.seekToPrevious();
      if (!_handler!.player.playing) {
        unawaited(_handler!.play());
      }
      return;
    }

    if (state.currentIndex > 0) {
      await playQueueAt(state.currentIndex - 1);
    } else if (state.repeatMode != AudioRepeatMode.off &&
        state.queue.length > 1) {
      await playQueueAt(state.queue.length - 1);
    } else {
      await seek(Duration.zero);
    }
  }

  Future<void> playQueueAt(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    if (!_needsNativeReloadOnPlay &&
        _handler != null &&
        index < _handler!.player.audioSources.length) {
      await _handler!.skipToQueueItem(index);
      _handleNativeIndexChanged(index);
      return;
    }
    await playWorshipItem(
      state.queue[index],
      queue: state.queue,
      index: index,
      mode: state.trackMode,
      source: _activeSource,
    );
  }

  Future<void> addToQueue(WorshipSongItem song) async {
    if (state.queue.isEmpty || state.currentSong == null || state.isTts) {
      await playWorshipItem(song, queue: [song], index: 0, source: 'queue');
      return;
    }
    if (state.queue.any((s) => s.id == song.id)) return;
    final cleanSong = song.copyWith(isAutoplaySuggestion: false);
    state = state.copyWith(queue: [...state.queue, cleanSong]);
    _persistMusicSession();

    if (!_needsNativeReloadOnPlay && _handler != null) {
      final defaultArt = await _resolveDefaultArtUri();
      final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
      final entry = await _buildQueuedAudioEntry(
        song: cleanSong,
        preferredMode: state.trackMode,
        isAr: isAr,
        defaultArtUri: defaultArt,
      );
      if (entry != null) {
        await _handler!.appendPlaylistEntries([entry]);
      }
    }
  }

  Future<void> playNextInQueue(WorshipSongItem song) async {
    if (state.queue.isEmpty || state.currentSong == null || state.isTts) {
      await playWorshipItem(song, queue: [song], index: 0, source: 'queue');
      return;
    }
    final cleanSong = song.copyWith(isAutoplaySuggestion: false);
    final existingIdx = state.queue.indexWhere((s) => s.id == cleanSong.id);
    if (existingIdx == state.currentIndex) return;

    if (existingIdx >= 0) {
      final targetIdx = existingIdx < state.currentIndex
          ? state.currentIndex
          : state.currentIndex + 1;
      await reorderQueue(existingIdx, targetIdx);
      return;
    }

    final insertIdx = (state.currentIndex + 1).clamp(0, state.queue.length);
    final updated = [...state.queue]..insert(insertIdx, cleanSong);
    state = state.copyWith(queue: updated);
    _persistMusicSession();

    if (!_needsNativeReloadOnPlay && _handler != null) {
      final defaultArt = await _resolveDefaultArtUri();
      final isAr = ref.read(appLanguageProvider) == AppLanguage.ar;
      final entry = await _buildQueuedAudioEntry(
        song: cleanSong,
        preferredMode: state.trackMode,
        isAr: isAr,
        defaultArtUri: defaultArt,
      );
      if (entry != null) {
        await _handler!.insertPlaylistEntry(insertIdx, entry);
      }
    }
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= state.queue.length ||
        newIndex < 0 ||
        newIndex >= state.queue.length ||
        oldIndex == newIndex) {
      return;
    }
    final activeId = state.currentSong?.id;
    final updated = [...state.queue];
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    final nextCurIdx = activeId != null
        ? updated.indexWhere((s) => s.id == activeId)
        : state.currentIndex;

    state = state.copyWith(
      queue: updated,
      currentIndex: nextCurIdx >= 0 ? nextCurIdx : 0,
    );
    _persistMusicSession();

    if (!_needsNativeReloadOnPlay && _handler != null) {
      await _handler!.movePlaylistEntry(oldIndex, newIndex);
    }
  }

  Future<void> clearUpcomingQueue() async {
    final cur = state.currentSong;
    if (cur == null) return;
    final curIdx = state.currentIndex;

    if (!_needsNativeReloadOnPlay && _handler != null) {
      if (curIdx + 1 < state.queue.length) {
        await _handler!.removePlaylistRange(curIdx + 1, state.queue.length);
      }
      if (curIdx > 0) {
        await _handler!.removePlaylistRange(0, curIdx);
      }
    }

    state = state.copyWith(queue: [cur], currentIndex: 0);
    _persistMusicSession();
  }

  void setSleepTimer(Duration? duration, {bool endOfTrack = false}) {
    _sleepTimer?.cancel();
    if (endOfTrack) {
      state = state.copyWith(clearSleepTimer: true);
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
        source: _activeSource,
      );
    } else {
      final adjustedIndex = index < state.currentIndex
          ? state.currentIndex - 1
          : state.currentIndex;
      state = state.copyWith(queue: updated, currentIndex: adjustedIndex);
      _persistMusicSession();
      if (!_needsNativeReloadOnPlay && _handler != null) {
        await _handler!.removePlaylistEntryAt(index);
      }
    }
  }

  Future<void> toggleShuffle() async {
    final next = !state.isShuffled;
    state = state.copyWith(isShuffled: next);
    _persistMusicSession();
    if (!_needsNativeReloadOnPlay && _handler != null) {
      await _handler!.setNativeShuffleEnabled(next);
    }
  }

  Future<void> cycleRepeatMode() async {
    final next = state.repeatMode.next;
    state = state.copyWith(repeatMode: next);
    _persistMusicSession();
    if (!_needsNativeReloadOnPlay && _handler != null) {
      await _handler!.setNativeLoopMode(next.toJustAudioLoopMode);
    }
    if (next == AudioRepeatMode.off && state.autoplayEnabled) {
      unawaited(_maybeReplenishAutoplayQueue());
    }
  }

  Future<void> toggleAutoplay() => setAutoplayEnabled(!state.autoplayEnabled);

  Future<void> setAutoplayEnabled(bool enabled) async {
    state = state.copyWith(autoplayEnabled: enabled);
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setBool(_autoplayStorageKey, enabled);
    } catch (_) {}

    if (enabled && !state.isTts) {
      _lastAutoplaySeedGuard = null;
      unawaited(_maybeReplenishAutoplayQueue());
    }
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
      final generated =
          await ref.read(elAppApiClientProvider).fetchOrGenerateSongChords(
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

  /// Triggered by the dedicated bottom-menu Music button:
  /// - If TTS is active with a saved worship session, resumes the saved worship queue.
  /// - If a worship song is already queued, resumes playback (or toggles pause when tapped while already on the Music tab).
  /// - Otherwise fetches the Most Popular worship songs and starts Continuous Autoplay immediately.
  Future<void> playOrToggleDedicatedMusic({
    bool toggleIfAlreadyPlaying = false,
  }) async {
    if (state.isTts && state.savedMusicSnapshot != null) {
      await resumeSavedWorshipMusic();
      return;
    }
    if (state.currentSong != null) {
      if (state.isPlaying) {
        if (toggleIfAlreadyPlaying) {
          await togglePlayPause();
        }
      } else {
        await togglePlayPause();
      }
      return;
    }

    try {
      final api = ref.read(elAppApiClientProvider);
      final catalog = await api.searchWorshipCatalog(
        type: 'songs',
        sort: 'most_popular',
        limit: 30,
      );
      var rawSongs = (catalog['songs'] is List)
          ? (catalog['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      if (rawSongs.isEmpty) {
        rawSongs = await api.fetchAutoplayRecommendations(limit: 20);
      }

      final items = rawSongs
          .map(WorshipSongItem.fromJson)
          .where((s) => s.songUrl.trim().isNotEmpty)
          .toList();
      if (items.isNotEmpty) {
        await playWorshipQueue(
          items,
          startIndex: 0,
          source: 'bottom_music_button',
        );
      }
    } catch (_) {}
  }

  /// Resolves and plays a shared worship track (`https://elapp.ai/chat?song=<id>`)
  /// received via a verified Android App Link or Universal Link.
  Future<void> playSongByIdFromDeepLink(String rawSongId) async {
    final targetId = rawSongId.trim();
    if (targetId.isEmpty) return;

    // If the requested song is already in the current queue, jump straight to it.
    final existingIdx = state.queue.indexWhere((s) => s.id == targetId);
    if (existingIdx >= 0) {
      await playQueueAt(existingIdx);
      return;
    }

    try {
      final api = ref.read(elAppApiClientProvider);
      final catalog = await api.searchWorshipCatalog(
        type: 'songs',
        sort: 'most_popular',
        limit: 100,
      );
      final rawSongs = (catalog['songs'] is List)
          ? (catalog['songs'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      final items = rawSongs
          .map(WorshipSongItem.fromJson)
          .where((s) => s.songUrl.trim().isNotEmpty)
          .toList();

      final matchIdx = items.indexWhere((s) => s.id == targetId);
      if (matchIdx >= 0) {
        await playWorshipQueue(
          items,
          startIndex: matchIdx,
          source: 'app_link_share',
        );
      } else if (items.isNotEmpty) {
        await playOrToggleDedicatedMusic();
      }
    } catch (_) {}
  }

  Future<void> stopAndDismiss() async {
    _flushPreviousTrackCompletionAnalytics();
    _loadGeneration++;
    _needsNativeReloadOnPlay = false;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      unawaited(prefs.remove(_savedQueueSessionKey));
    } catch (_) {}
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
