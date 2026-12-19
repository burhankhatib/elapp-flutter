import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

/// Represents a single audio track prepared for native multi-track gapless playback
/// inside Android `ExoPlayer` and iOS `AVQueuePlayer`.
class QueuedAudioEntry {
  const QueuedAudioEntry({
    required this.mediaItem,
    required this.urlOrFilePath,
    this.isLocalFile = false,
  });

  final MediaItem mediaItem;
  final String urlOrFilePath;
  final bool isLocalFile;

  AudioSource toAudioSource() {
    if (isLocalFile) {
      return AudioSource.file(urlOrFilePath, tag: mediaItem);
    }
    return AudioSource.uri(Uri.parse(urlOrFilePath), tag: mediaItem);
  }
}

/// Native background & lockscreen media session handler bridging `just_audio`
/// multi-track playlists with Android `MediaSession` / foreground MediaStyle
/// notification and iOS `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`.
///
/// Loading the full queue into `AudioPlayer.setAudioSources(...)` ensures that
/// track-to-track transitions happen natively inside `ExoPlayer` (Android) and
/// `AVQueuePlayer` (iOS) with zero gap and zero dependency on waking the Dart
/// UI isolate when the phone is locked or another app is in the foreground.
class ElAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  ElAudioHandler({AudioPlayer? player, AudioPlayer? vocalsMixPlayer})
      : _player = player ??
            AudioPlayer(
              useProxyForRequestHeaders: false,
              useLazyPreparation: true,
              maxSkipsOnError: 3,
            ),
        _vocalsMixPlayer = vocalsMixPlayer ??
            AudioPlayer(
              useProxyForRequestHeaders: false,
              useLazyPreparation: true,
            ) {
    _bindPlayerStreams();
  }

  final AudioPlayer _player;
  final AudioPlayer _vocalsMixPlayer;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<double>? _speedSub;
  StreamSubscription<SequenceState>? _sequenceSub;
  StreamSubscription<PositionDiscontinuity>? _discontinuitySub;
  Timer? _mixDriftTimer;

  bool _isMixActive = false;
  String? _loadedMixVocalsUrl;
  int? _lastReportedIndex;
  bool _suppressIndexCallbacks = false;

  /// External callbacks registered by [AudioDockController] so Riverpod UI state,
  /// analytics, sleep timer, and Spotify-style Autoplay stay synchronized with
  /// native background transitions.
  Future<void> Function()? onSkipToNextCallback;
  Future<void> Function()? onSkipToPreviousCallback;
  Future<void> Function()? onTrackCompletedCallback;
  void Function(int newIndex)? onNativeIndexChangedCallback;
  void Function(int? previousIndex, int? currentIndex)? onAutoAdvanceCallback;

  AudioPlayer get player => _player;
  AudioPlayer get vocalsMixPlayer => _vocalsMixPlayer;
  bool get isMixActive => _isMixActive;

  bool _sessionConfigured = false;

  Future<void> ensureAudioSession() async {
    if (_sessionConfigured) return;
    _sessionConfigured = true;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {
      // Safe no-op in headless widget tests
    }
  }

  void _bindPlayerStreams() {
    _eventSub = _player.playbackEventStream.listen(
      (_) => _broadcastPlaybackState(),
      onError: (_) => _broadcastPlaybackState(),
    );

    _sequenceSub = _player.sequenceStateStream.listen((seqState) {
      final currentSource = seqState.currentSource;
      final tag = currentSource?.tag;
      if (tag is MediaItem) {
        final currentMedia = mediaItem.valueOrNull;
        if (currentMedia?.id != tag.id ||
            currentMedia?.title != tag.title ||
            currentMedia?.artUri != tag.artUri) {
          final dur = _player.duration;
          mediaItem.add(
            dur != null && dur > Duration.zero
                ? tag.copyWith(duration: dur)
                : tag,
          );
        }
      }

      final idx = seqState.currentIndex;
      if (!_suppressIndexCallbacks &&
          idx != null &&
          idx != _lastReportedIndex) {
        _lastReportedIndex = idx;
        onNativeIndexChangedCallback?.call(idx);
      }
    });

    _discontinuitySub =
        _player.positionDiscontinuityStream.listen((discontinuity) {
      if (discontinuity.reason == PositionDiscontinuityReason.autoAdvance) {
        onAutoAdvanceCallback?.call(
          discontinuity.previousEvent.currentIndex,
          discontinuity.event.currentIndex,
        );
      }
    });

    _stateSub = _player.playerStateStream.listen((playerState) {
      _broadcastPlaybackState();
      if (playerState.processingState == ProcessingState.completed) {
        final cb = onTrackCompletedCallback;
        if (cb != null) {
          unawaited(cb());
        }
      }
    });

    _durationSub = _player.durationStream.listen((duration) {
      if (duration == null || duration <= Duration.zero) return;
      final current = mediaItem.valueOrNull;
      if (current != null && current.duration != duration) {
        mediaItem.add(current.copyWith(duration: duration));
      }
      _broadcastPlaybackState();
    });

    _speedSub = _player.speedStream.listen((_) => _broadcastPlaybackState());
  }

  void _broadcastPlaybackState() {
    final playing = _player.playing &&
        _player.processingState != ProcessingState.completed;

    final processingState = switch (_player.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };

    final repeatMode = switch (_player.loopMode) {
      LoopMode.off => AudioServiceRepeatMode.none,
      LoopMode.one => AudioServiceRepeatMode.one,
      LoopMode.all => AudioServiceRepeatMode.all,
    };

    final shuffleMode = _player.shuffleModeEnabled
        ? AudioServiceShuffleMode.all
        : AudioServiceShuffleMode.none;

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.skipToQueueItem,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.setRepeatMode,
          MediaAction.setShuffleMode,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _player.currentIndex,
        repeatMode: repeatMode,
        shuffleMode: shuffleMode,
      ),
    );
  }

  /// Loads a multi-track native playlist into `ExoPlayer` / `AVQueuePlayer` so
  /// songs advance gaplessly in the background and on the lockscreen.
  Future<void> loadPlaylistAndPlay({
    required List<QueuedAudioEntry> entries,
    int initialIndex = 0,
    Duration? initialPosition,
    bool autoPlay = true,
    LoopMode loopMode = LoopMode.off,
    bool shuffleEnabled = false,
  }) async {
    if (entries.isEmpty) return;
    await ensureAudioSession();

    final clampedIndex = initialIndex.clamp(0, entries.length - 1);
    final items = entries.map((e) => e.mediaItem).toList();
    final activeItem = items[clampedIndex];

    _suppressIndexCallbacks = true;
    _lastReportedIndex = clampedIndex;
    queue.add(items);
    mediaItem.add(activeItem);

    try {
      await _player.setLoopMode(loopMode);
      await _player.setShuffleModeEnabled(shuffleEnabled);

      final sources = entries.map((e) => e.toAudioSource()).toList();
      final resolvedDuration = await _player.setAudioSources(
        sources,
        initialIndex: clampedIndex,
        initialPosition: initialPosition,
        preload: true,
      );

      if (shuffleEnabled && entries.length > 1) {
        await _player.shuffle();
      }

      if (resolvedDuration != null && resolvedDuration > Duration.zero) {
        mediaItem.add(activeItem.copyWith(duration: resolvedDuration));
      }
    } finally {
      _suppressIndexCallbacks = false;
    }

    if (autoPlay) {
      unawaited(_player.play());
    } else {
      _broadcastPlaybackState();
    }
  }

  /// Convenience single-item loader (used for synthesized TTS read-aloud files).
  Future<void> loadAndPlayMedia({
    required MediaItem item,
    required String urlOrFilePath,
    bool isLocalFile = false,
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    await loadPlaylistAndPlay(
      entries: [
        QueuedAudioEntry(
          mediaItem: item,
          urlOrFilePath: urlOrFilePath,
          isLocalFile: isLocalFile,
        ),
      ],
      initialIndex: 0,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
      loopMode: LoopMode.off,
      shuffleEnabled: false,
    );
  }

  /// Appends new tracks (e.g., user "Add to Queue" or Spotify-style Autoplay Radio)
  /// directly to the live native `ExoPlayer` / `AVQueuePlayer` playlist with zero interruption.
  Future<void> appendPlaylistEntries(List<QueuedAudioEntry> newEntries) async {
    if (newEntries.isEmpty) return;
    final updatedQueue = [...queue.value, ...newEntries.map((e) => e.mediaItem)];
    queue.add(updatedQueue);
    await _player.addAudioSources(
      newEntries.map((e) => e.toAudioSource()).toList(),
    );
  }

  /// Inserts a track at [index] (e.g., "Play Next") in the live native playlist.
  Future<void> insertPlaylistEntry(int index, QueuedAudioEntry entry) async {
    final currentQueue = [...queue.value];
    final clamped = index.clamp(0, currentQueue.length);
    currentQueue.insert(clamped, entry.mediaItem);
    queue.add(currentQueue);
    await _player.insertAudioSource(clamped, entry.toAudioSource());
    _lastReportedIndex = _player.currentIndex;
  }

  /// Removes a track at [index] from the live native playlist.
  Future<void> removePlaylistEntryAt(int index) async {
    final currentQueue = [...queue.value];
    if (index < 0 || index >= currentQueue.length) return;
    currentQueue.removeAt(index);
    queue.add(currentQueue);
    if (index < _player.audioSources.length) {
      await _player.removeAudioSourceAt(index);
    }
    _lastReportedIndex = _player.currentIndex;
  }

  /// Removes a range `[start, end)` of tracks from the live native playlist.
  Future<void> removePlaylistRange(int start, int end) async {
    final currentQueue = [...queue.value];
    if (start < 0 || end > currentQueue.length || start >= end) return;
    currentQueue.removeRange(start, end);
    queue.add(currentQueue);
    if (end <= _player.audioSources.length) {
      await _player.removeAudioSourceRange(start, end);
    }
    _lastReportedIndex = _player.currentIndex;
  }

  /// Moves a track from [fromIndex] to [toIndex] inside the live native playlist.
  Future<void> movePlaylistEntry(int fromIndex, int toIndex) async {
    final currentQueue = [...queue.value];
    if (fromIndex < 0 ||
        fromIndex >= currentQueue.length ||
        toIndex < 0 ||
        toIndex >= currentQueue.length ||
        fromIndex == toIndex) {
      return;
    }
    final moved = currentQueue.removeAt(fromIndex);
    currentQueue.insert(toIndex, moved);
    queue.add(currentQueue);
    if (fromIndex < _player.audioSources.length &&
        toIndex < _player.audioSources.length) {
      await _player.moveAudioSource(fromIndex, toIndex);
    }
    _lastReportedIndex = _player.currentIndex;
  }

  Future<void> setNativeLoopMode(LoopMode mode) async {
    await _player.setLoopMode(mode);
    _broadcastPlaybackState();
  }

  Future<void> setNativeShuffleEnabled(bool enabled) async {
    await _player.setShuffleModeEnabled(enabled);
    if (enabled && _player.audioSources.length > 1) {
      await _player.shuffle();
    }
    _broadcastPlaybackState();
  }

  /// Updates the displayed lockscreen [MediaItem] (for example when language or stem label changes).
  void updateNowPlayingItem(MediaItem item) {
    final dur = _player.duration ?? item.duration;
    mediaItem.add(dur != null ? item.copyWith(duration: dur) : item);
  }

  /// Configures and starts the companion vocals stem synchronized with the
  /// primary instrumental player for real-time Mix mode playback.
  Future<void> configureMixVocals({
    required String vocalsUrl,
    required double instrumentalVolume,
    required double vocalsVolume,
    Duration? initialPosition,
    bool autoPlay = true,
    double speed = 1.0,
  }) async {
    await ensureAudioSession();
    _isMixActive = true;
    await _player.setVolume(instrumentalVolume.clamp(0.0, 1.0));
    await _vocalsMixPlayer.setVolume(vocalsVolume.clamp(0.0, 1.0));

    final needsLoad = _loadedMixVocalsUrl != vocalsUrl;
    if (needsLoad) {
      _loadedMixVocalsUrl = vocalsUrl;
      await _vocalsMixPlayer.setLoopMode(_player.loopMode);
      await _vocalsMixPlayer.setAudioSource(
        AudioSource.uri(Uri.parse(vocalsUrl)),
        initialPosition: initialPosition ?? _player.position,
        preload: true,
      );
    } else if (initialPosition != null) {
      await _vocalsMixPlayer.seek(initialPosition);
    }

    if ((speed - 1.0).abs() > 0.001) {
      await _vocalsMixPlayer.setSpeed(speed);
    } else {
      await _vocalsMixPlayer.setSpeed(1.0);
    }

    if (autoPlay) {
      final targetPos = initialPosition ?? _player.position;
      await Future.wait([
        _player.seek(targetPos),
        _vocalsMixPlayer.seek(targetPos),
      ]);
      if (!_player.playing) {
        unawaited(_player.play());
      }
      unawaited(_vocalsMixPlayer.play());
      _startMixDriftCorrection();
    } else {
      await _vocalsMixPlayer.pause();
      _stopMixDriftCorrection();
    }
  }

  /// Updates the live stereo mix gains for instrumental and vocals stems without
  /// interrupting playback.
  Future<void> setMixVolumes({
    required double instrumentalVolume,
    required double vocalsVolume,
  }) async {
    await _player.setVolume(instrumentalVolume.clamp(0.0, 1.0));
    if (_isMixActive) {
      await _vocalsMixPlayer.setVolume(vocalsVolume.clamp(0.0, 1.0));
    }
  }

  /// Disables dual-stem Mix mode, stops the companion vocals player, and
  /// restores full volume on the primary player.
  Future<void> disableMix() async {
    _stopMixDriftCorrection();
    _isMixActive = false;
    _loadedMixVocalsUrl = null;
    try {
      await _vocalsMixPlayer.stop();
    } catch (_) {}
    await _player.setVolume(1.0);
  }

  void _startMixDriftCorrection() {
    _mixDriftTimer?.cancel();
    _mixDriftTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_isMixActive || !_player.playing) return;
      final primaryPos = _player.position;
      final vocalsPos = _vocalsMixPlayer.position;
      final driftMs = (vocalsPos - primaryPos).inMilliseconds.abs();
      if (driftMs > 180) {
        unawaited(_vocalsMixPlayer.seek(primaryPos));
      }
    });
  }

  void _stopMixDriftCorrection() {
    _mixDriftTimer?.cancel();
    _mixDriftTimer = null;
  }

  @override
  Future<void> play() async {
    await ensureAudioSession();
    if (_isMixActive) {
      final pos = _player.position;
      unawaited(_vocalsMixPlayer.seek(pos));
      await Future.wait([
        _player.play(),
        _vocalsMixPlayer.play(),
      ]);
      _startMixDriftCorrection();
      return;
    }
    await _player.play();
  }

  @override
  Future<void> pause() async {
    _stopMixDriftCorrection();
    if (_isMixActive) {
      await Future.wait([
        _player.pause(),
        _vocalsMixPlayer.pause(),
      ]);
      return;
    }
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position, {int? index}) async {
    if (_isMixActive && index == null) {
      await Future.wait([
        _player.seek(position),
        _vocalsMixPlayer.seek(position),
      ]);
      return;
    }
    await _player.seek(position, index: index);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_isMixActive) {
      await Future.wait([
        _player.setSpeed(speed),
        _vocalsMixPlayer.setSpeed(speed),
      ]);
      return;
    }
    await _player.setSpeed(speed);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final loop = switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all || AudioServiceRepeatMode.group => LoopMode.all,
      AudioServiceRepeatMode.none => LoopMode.off,
    };
    await setNativeLoopMode(loop);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    await setNativeShuffleEnabled(enabled);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _player.audioSources.length) return;
    await _player.seek(Duration.zero, index: index);
    if (!_player.playing) {
      unawaited(_player.play());
    }
  }

  @override
  Future<void> fastForward() async {
    final dur = _player.duration;
    final target = _player.position + const Duration(seconds: 10);
    if (dur != null && target > dur) {
      await seek(dur);
    } else {
      await seek(target);
    }
  }

  @override
  Future<void> rewind() async {
    final target = _player.position - const Duration(seconds: 10);
    await seek(target.isNegative ? Duration.zero : target);
  }

  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) {
      await _player.seekToNext();
      if (!_player.playing) {
        unawaited(_player.play());
      }
      return;
    }
    final cb = onSkipToNextCallback;
    if (cb != null) {
      await cb();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.position.inSeconds >= 3) {
      await seek(Duration.zero);
      return;
    }
    if (_player.hasPrevious) {
      await _player.seekToPrevious();
      if (!_player.playing) {
        unawaited(_player.play());
      }
      return;
    }
    final cb = onSkipToPreviousCallback;
    if (cb != null) {
      await cb();
    } else {
      await seek(Duration.zero);
    }
  }

  @override
  Future<void> stop() async {
    _stopMixDriftCorrection();
    _isMixActive = false;
    _loadedMixVocalsUrl = null;
    try {
      await _vocalsMixPlayer.stop();
    } catch (_) {}
    await _player.setVolume(1.0);
    await _player.stop();
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    await super.stop();
  }

  Future<void> disposeHandler() async {
    _stopMixDriftCorrection();
    await _eventSub?.cancel();
    await _sequenceSub?.cancel();
    await _discontinuitySub?.cancel();
    await _stateSub?.cancel();
    await _durationSub?.cancel();
    await _speedSub?.cancel();
    await _vocalsMixPlayer.dispose();
    await _player.dispose();
  }
}
