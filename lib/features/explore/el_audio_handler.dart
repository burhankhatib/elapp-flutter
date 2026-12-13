import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

/// Native background & lockscreen media session handler bridging `just_audio`
/// with Android `MediaSession` / foreground MediaStyle notification and iOS
/// `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` (Spotify / Anghami UX).
class ElAudioHandler extends BaseAudioHandler with SeekHandler {
  ElAudioHandler({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    _bindPlayerStreams();
  }

  final AudioPlayer _player;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<double>? _speedSub;

  /// Optional external queue callbacks registered by [AudioDockController]
  /// so hardware/lockscreen Next & Previous buttons advance the app's queue.
  Future<void> Function()? onSkipToNextCallback;
  Future<void> Function()? onSkipToPreviousCallback;
  Future<void> Function()? onTrackCompletedCallback;

  AudioPlayer get player => _player;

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
      if (duration == null) return;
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
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  /// Sets the active lockscreen/notification metadata and loads [urlOrFilePath].
  Future<void> loadAndPlayMedia({
    required MediaItem item,
    required String urlOrFilePath,
    bool isLocalFile = false,
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    await ensureAudioSession();
    mediaItem.add(item);

    final Duration? resolvedDuration;
    if (isLocalFile) {
      resolvedDuration = await _player.setFilePath(
        urlOrFilePath,
        initialPosition: initialPosition,
      );
    } else {
      resolvedDuration = await _player.setUrl(
        urlOrFilePath,
        initialPosition: initialPosition,
      );
    }

    if (resolvedDuration != null) {
      mediaItem.add(item.copyWith(duration: resolvedDuration));
    }

    if (autoPlay) {
      unawaited(_player.play());
    } else {
      _broadcastPlaybackState();
    }
  }

  /// Updates the displayed lockscreen [MediaItem] (for example when language or stem label changes).
  void updateNowPlayingItem(MediaItem item) {
    final dur = _player.duration ?? item.duration;
    mediaItem.add(dur != null ? item.copyWith(duration: dur) : item);
  }

  @override
  Future<void> play() async {
    await ensureAudioSession();
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> fastForward() async {
    final dur = _player.duration;
    final target = _player.position + const Duration(seconds: 10);
    if (dur != null && target > dur) {
      await _player.seek(dur);
    } else {
      await _player.seek(target);
    }
  }

  @override
  Future<void> rewind() async {
    final target = _player.position - const Duration(seconds: 10);
    await _player.seek(target.isNegative ? Duration.zero : target);
  }

  @override
  Future<void> skipToNext() async {
    final cb = onSkipToNextCallback;
    if (cb != null) {
      await cb();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    final cb = onSkipToPreviousCallback;
    if (cb != null) {
      await cb();
    } else {
      await _player.seek(Duration.zero);
    }
  }

  @override
  Future<void> stop() async {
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
    await _eventSub?.cancel();
    await _stateSub?.cancel();
    await _durationSub?.cancel();
    await _speedSub?.cancel();
    await _player.dispose();
  }
}
