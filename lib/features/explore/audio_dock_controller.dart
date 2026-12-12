import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../auth/auth_controller.dart';

@immutable
class ActiveAudioState {
  const ActiveAudioState({
    this.title,
    this.subtitle,
    this.artworkUrl,
    this.isPlaying = false,
    this.isLoading = false,
    this.isTts = false,
    this.errorMessage,
  });

  final String? title;
  final String? subtitle;
  final String? artworkUrl;
  final bool isPlaying;
  final bool isLoading;
  final bool isTts;
  final String? errorMessage;

  bool get hasTrack => title != null && title!.isNotEmpty;

  ActiveAudioState copyWith({
    String? title,
    String? subtitle,
    String? artworkUrl,
    bool? isPlaying,
    bool? isLoading,
    bool? isTts,
    String? errorMessage,
    bool clearTrack = false,
  }) {
    if (clearTrack) {
      return const ActiveAudioState();
    }
    return ActiveAudioState(
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      isTts: isTts ?? this.isTts,
      errorMessage: errorMessage,
    );
  }
}

/// Global audio controller powering both the persistent Worship Music mini-dock
/// and Edge-TTS theological/verse read-aloud across the app.
class AudioDockController extends Notifier<ActiveAudioState> {
  AudioPlayer? _player;

  @override
  ActiveAudioState build() {
    ref.onDispose(() {
      _player?.dispose();
      _player = null;
    });
    return const ActiveAudioState();
  }

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final player = AudioPlayer();
    player.playerStateStream.listen((playerState) {
      final playing = playerState.playing &&
          playerState.processingState != ProcessingState.completed;
      if (state.hasTrack) {
        state = state.copyWith(
          isPlaying: playing,
          isLoading: playerState.processingState == ProcessingState.loading ||
              playerState.processingState == ProcessingState.buffering,
        );
      }
    });
    _player = player;
    return player;
  }

  Future<void> playWorshipSong(Map<String, dynamic> song) async {
    final rawUrl = (song['song_url'] as String?) ??
        (song['vocals_url'] as String?) ??
        '';
    if (rawUrl.trim().isEmpty) return;

    final resolvedUrl = AppConfig.resolveUrl(rawUrl);
    final lang = ref.read(appLanguageProvider);
    final title = (lang == AppLanguage.ar &&
            (song['title_ar'] as String?)?.isNotEmpty == true)
        ? song['title_ar'] as String
        : (song['title'] as String? ?? 'Worship Track');
    final artist = (lang == AppLanguage.ar &&
            (song['artist_name_ar'] as String?)?.isNotEmpty == true)
        ? song['artist_name_ar'] as String
        : (song['artist_name'] as String? ?? 'EL App Worship');
    final cover = (song['cover_image'] as String?) ??
        (song['album_cover'] as String?);

    state = ActiveAudioState(
      title: title,
      subtitle: artist,
      artworkUrl: cover != null && cover.isNotEmpty
          ? AppConfig.resolveUrl(cover)
          : null,
      isLoading: true,
      isPlaying: false,
      isTts: false,
    );

    try {
      final player = _ensurePlayer();
      await player.setUrl(resolvedUrl);
      await player.play();
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> speakText({
    required String text,
    required String label,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    final lang = ref.read(appLanguageProvider);
    state = ActiveAudioState(
      title: label,
      subtitle: lang == AppLanguage.ar ? 'قراءة صوتية' : 'EL App Voice Synthesis',
      isLoading: true,
      isPlaying: false,
      isTts: true,
    );

    try {
      final Uint8List mp3Bytes = await ref
          .read(elAppApiClientProvider)
          .synthesizeSpeech(text: clean, language: lang);
      final tempDir = await getTemporaryDirectory();
      final tempFile = File(
        '${tempDir.path}/elapp_tts_${DateTime.now().millisecondsSinceEpoch}.mp3',
      );
      await tempFile.writeAsBytes(mp3Bytes, flush: true);

      final player = _ensurePlayer();
      await player.setFilePath(tempFile.path);
      await player.play();
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> togglePlayPause() async {
    final player = _player;
    if (player == null) return;
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  Future<void> stopAndDismiss() async {
    try {
      await _player?.stop();
    } catch (_) {}
    state = state.copyWith(clearTrack: true);
  }
}

final audioDockControllerProvider =
    NotifierProvider<AudioDockController, ActiveAudioState>(
  AudioDockController.new,
);
