import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import 'audio_dock_controller.dart';
import 'worship_library_controller.dart';

enum WorshipPlayerTab { player, lyrics, chords }

Future<void> showWorshipPlayerSheet(
  BuildContext context, {
  WorshipPlayerTab initialTab = WorshipPlayerTab.player,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => WorshipPlayerSheet(initialTab: initialTab),
  );
}

class WorshipPlayerSheet extends ConsumerStatefulWidget {
  const WorshipPlayerSheet({
    super.key,
    this.initialTab = WorshipPlayerTab.player,
  });

  final WorshipPlayerTab initialTab;

  @override
  ConsumerState<WorshipPlayerSheet> createState() => _WorshipPlayerSheetState();
}

class _WorshipPlayerSheetState extends ConsumerState<WorshipPlayerSheet> {
  late WorshipPlayerTab _tab = widget.initialTab;
  double? _dragSeekFraction;
  double _lyricsFontSize = 18.5;
  int _transposeSemitones = 0;

  static const List<String> _chromaticScale = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  static const Map<String, String> _flatMap = {
    'Db': 'C#',
    'Eb': 'D#',
    'Gb': 'F#',
    'Ab': 'G#',
    'Bb': 'A#',
  };

  static String _transposeChords(String raw, int semitones) {
    if (semitones == 0) return raw;
    return raw.replaceAllMapped(RegExp(r'\[([A-G][b#]?[^\]]*)\]'), (outer) {
      final inner = outer.group(1) ?? '';
      final shifted = inner.replaceAllMapped(RegExp(r'([A-G][b#]?)'), (m) {
        final note = m.group(1) ?? '';
        final norm = _flatMap[note] ?? note;
        final idx = _chromaticScale.indexOf(norm);
        if (idx < 0) return note;
        return _chromaticScale[(idx + semitones + 120) % 12];
      });
      return '[$shifted]';
    });
  }

  static String _formatTime(Duration d) {
    final totalSec = d.inSeconds;
    if (totalSec <= 0) return '0:00';
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs < 10 ? '0' : ''}$secs';
  }

  void _shareCurrentTrack(ActiveAudioState audio, AppStrings strings) {
    final isAr = strings.isAr;
    final song = audio.currentSong;
    if (song == null) {
      final title = audio.title ?? 'EL App';
      SharePlus.instance.share(
        ShareParams(text: '$title\nhttps://elapp.ai'),
      );
      return;
    }

    final title = song.displayTitle(isAr);
    final artist = song.displayArtist(isAr);
    final lyrics = song.displayLyrics(isAr);
    final buf = StringBuffer()
      ..writeln('$title — $artist');
    if (_tab == WorshipPlayerTab.lyrics && lyrics.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(lyrics);
    } else if (lyrics.isNotEmpty) {
      final excerpt =
          lyrics.length > 260 ? '${lyrics.substring(0, 260).trim()}…' : lyrics;
      buf
        ..writeln()
        ..writeln(excerpt);
    }
    buf
      ..writeln()
      ..write(
        isAr
            ? '— ال أپ • EL App\nhttps://elapp.ai/chat?song=${Uri.encodeComponent(song.id)}'
            : '— EL App\nhttps://elapp.ai/chat?song=${Uri.encodeComponent(song.id)}',
      );
    unawaited(
      ref
          .read(elAppApiClientProvider)
          .recordMusicAnalytics(songId: song.id, event: 'share')
          .catchError((_) => const <String, dynamic>{}),
    );
    SharePlus.instance.share(ShareParams(text: buf.toString()));
  }

  void _openQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _UpNextQueueSheet(),
    );
  }

  void _openSleepTimerSheet(bool isAr) {
    final colors = context.elColors;
    final options = <(String, Duration?, bool)>[
      (isAr ? 'إيقاف المؤقّت' : 'Off', null, false),
      (isAr ? '15 دقيقة' : '15 minutes', const Duration(minutes: 15), false),
      (isAr ? '30 دقيقة' : '30 minutes', const Duration(minutes: 30), false),
      (isAr ? '45 دقيقة' : '45 minutes', const Duration(minutes: 45), false),
      (isAr ? '60 دقيقة' : '60 minutes', const Duration(minutes: 60), false),
      (
        isAr ? 'عند انتهاء الترنيمة الحالية' : 'End of current track',
        null,
        true,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAr ? 'مؤقّت النوم' : 'Sleep Timer',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(height: 8),
              for (final opt in options)
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.bedtime_outlined,
                    color: colors.primaryCyan,
                  ),
                  title: Text(
                    opt.$1,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    ref
                        .read(audioDockControllerProvider.notifier)
                        .setSleepTimer(opt.$2, endOfTrack: opt.$3);
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openVoicePickerSheet(ActiveAudioState audio, bool isAr) {
    final colors = context.elColors;
    final currentVoice = ref.read(ttsVoiceProvider);

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAr ? 'اختر صوت القراءة' : 'Choose Reading Voice',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(height: 8),
              for (final v in TtsVoiceProfile.values)
                ListTile(
                  dense: true,
                  leading: Icon(
                    v == currentVoice
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: v == currentVoice
                        ? colors.primaryCyan
                        : colors.mutedForeground,
                  ),
                  title: Text(
                    v.label(isAr),
                    style: TextStyle(
                      fontWeight: v == currentVoice
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    final text = audio.lastSpokenText;
                    if (text != null && text.isNotEmpty) {
                      ref.read(audioDockControllerProvider.notifier).speakText(
                            text: text,
                            label: audio.title ?? 'EL App',
                            voiceOverride: v,
                          );
                    } else {
                      ref.read(ttsVoiceProvider.notifier).setVoice(v);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final audio = ref.watch(audioDockControllerProvider);
    final isAr = strings.isAr;

    if (!audio.hasTrack) {
      return const SizedBox.shrink();
    }

    final song = audio.currentSong;
    final isTts = audio.isTts || song == null;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.92,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4.5,
            decoration: BoxDecoration(
              color: colors.mutedForeground.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: isAr ? 'تصغير المشغل' : 'Minimize player',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: isTts
                      ? Center(
                          child: StatusPill(
                            label: isAr ? 'القراءة الصوتية' : 'Voice Synthesis',
                            icon: Icons.record_voice_over_rounded,
                          ),
                        )
                      : ElTopSegmentedBar<WorshipPlayerTab>(
                          height: 38,
                          compact: true,
                          selected: _tab,
                          onChanged: (next) => setState(() => _tab = next),
                          items: [
                            ElSegmentItem(
                              value: WorshipPlayerTab.player,
                              icon: Icons.play_circle_outline_rounded,
                              label: isAr ? 'المشغّل' : 'Player',
                            ),
                            ElSegmentItem(
                              value: WorshipPlayerTab.lyrics,
                              icon: Icons.lyrics_outlined,
                              label: isAr ? 'الكلمات' : 'Lyrics',
                            ),
                            ElSegmentItem(
                              value: WorshipPlayerTab.chords,
                              icon: Icons.music_note_outlined,
                              label: isAr ? 'الكوردات' : 'Chords',
                            ),
                          ],
                        ),
                ),
                if (!isTts)
                  IconButton(
                    tooltip: isAr ? 'قائمة التشغيل' : 'Up Next Queue',
                    onPressed: _openQueueSheet,
                    icon: Badge(
                      isLabelVisible: audio.queue.length > 1,
                      label: Text('${audio.queue.length}'),
                      child: const Icon(Icons.queue_music_rounded, size: 22),
                    ),
                  ),
                IconButton(
                  tooltip: isAr ? 'مشاركة' : 'Share',
                  icon: const Icon(Icons.ios_share_rounded, size: 20),
                  onPressed: () => _shareCurrentTrack(audio, strings),
                ),
              ],
            ),
          ),
          if (audio.errorMessage != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                audio.errorMessage!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: colors.danger),
              ),
            ),
          Expanded(
            child: isTts
                ? _buildPlayerBody(context, audio, null, colors, isAr)
                : switch (_tab) {
                    WorshipPlayerTab.player =>
                      _buildPlayerBody(context, audio, song, colors, isAr),
                    WorshipPlayerTab.lyrics =>
                      _buildLyricsBody(context, audio, song, colors, isAr),
                    WorshipPlayerTab.chords =>
                      _buildChordsBody(context, audio, song, colors, isAr),
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBody(
    BuildContext context,
    ActiveAudioState audio,
    WorshipSongItem? song,
    ElAppColors colors,
    bool isAr,
  ) {
    final title =
        song != null ? song.displayTitle(isAr) : (audio.title ?? 'EL App');
    final artist =
        song != null ? song.displayArtist(isAr) : (audio.subtitle ?? '');
    final album = song?.displayAlbum(isAr);

    final totalMs = audio.duration.inMilliseconds;
    final sliderFraction = _dragSeekFraction ?? audio.progressFraction;
    final displayedPos = _dragSeekFraction != null && totalMs > 0
        ? Duration(milliseconds: (_dragSeekFraction! * totalMs).round())
        : audio.position;

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
      children: [
        // Cover Art
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280, maxHeight: 280),
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primaryCyan.withValues(
                        alpha: colors.isDark ? 0.20 : 0.14,
                      ),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: ElMediaImage(
                    imageUrl: song?.rawCover ?? audio.artworkUrl,
                    fit: BoxFit.cover,
                    fallback: DecoratedBox(
                      decoration: BoxDecoration(gradient: colors.brandGradient),
                      child: Center(
                        child: Icon(
                          audio.isTts
                              ? Icons.record_voice_over_rounded
                              : Icons.album_rounded,
                          size: 84,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),

        // Track Title, Artist, Like & Playlist Quick Actions
        Row(
          children: [
            if (song != null)
              IconButton(
                tooltip: isAr ? 'إضافة إلى قائمة تشغيل' : 'Add to playlist',
                icon: Icon(
                  Icons.playlist_add_rounded,
                  color: colors.mutedForeground,
                ),
                onPressed: () =>
                    showAddToWorshipPlaylistSheet(context, songs: [song]),
              )
            else
              const SizedBox(width: 40),
            Expanded(
              child: BidiText(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: colors.foreground,
                  height: 1.25,
                ),
              ),
            ),
            if (song != null)
              Consumer(
                builder: (context, ref, _) {
                  final liked = ref
                      .watch(worshipLibraryControllerProvider)
                      .isLiked(song.id);
                  return IconButton(
                    tooltip: isAr ? 'المفضلة' : 'Like song',
                    icon: Icon(
                      liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: liked
                          ? const Color(0xFFEC4899)
                          : colors.mutedForeground,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      ref
                          .read(worshipLibraryControllerProvider.notifier)
                          .toggleLike(song);
                    },
                  );
                },
              )
            else
              const SizedBox(width: 40),
          ],
        ),
        if (artist.isNotEmpty) ...[
          const SizedBox(height: 5),
          BidiText(
            album != null && album.isNotEmpty && album != title
                ? '$artist • $album'
                : artist,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.primaryCyan,
            ),
          ),
        ],
        if (song != null)
          Consumer(
            builder: (context, ref, _) {
              final liveStats = ref.watch(liveSongStatsProvider);
              final plays = song.effectivePlayCount(liveStats);
              final likes = song.effectiveLikeCount(liveStats);
              final saves = song.effectiveSaveCount(liveStats);
              if (plays <= 0 && likes <= 0 && saves <= 0) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  children: [
                    if (plays > 0)
                      Text(
                        isAr ? '▶ $plays استماع' : '▶ $plays plays',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.mutedForeground,
                        ),
                      ),
                    if (likes > 0)
                      Text(
                        isAr ? '♥ $likes إعجاب' : '♥ $likes likes',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEC4899),
                        ),
                      ),
                    if (saves > 0)
                      Text(
                        isAr ? '★ $saves حفظ' : '★ $saves saves',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.primaryCyan,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),

        // 4 Studio Listening Modes (Full Song + Instrumental + Vocals + Mix)
        if (song != null) ...[
          const SizedBox(height: 18),
          _ListeningModeBar(
            song: song,
            activeMode: audio.trackMode,
            isAr: isAr,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: audio.trackMode == WorshipTrackMode.mix && song.hasMix
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _StudioMixPanel(
                      audio: audio,
                      isAr: isAr,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],

        const SizedBox(height: 18),

        // Scrubber / Seek Bar
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
            activeTrackColor: colors.primaryCyan,
            inactiveTrackColor: colors.surfaceHigh,
            thumbColor: colors.primaryCyan,
          ),
          child: Slider(
            value: sliderFraction.clamp(0.0, 1.0),
            onChanged: totalMs > 0
                ? (v) => setState(() => _dragSeekFraction = v)
                : null,
            onChangeEnd: totalMs > 0
                ? (v) {
                    final target =
                        Duration(milliseconds: (v * totalMs).round());
                    setState(() => _dragSeekFraction = null);
                    ref.read(audioDockControllerProvider.notifier).seek(target);
                  }
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatTime(displayedPos),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.mutedForeground,
                ),
              ),
              Text(
                _formatTime(audio.duration),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Main Transport Controls
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (song != null)
                IconButton(
                  tooltip: isAr ? 'تشغيل عشوائي' : 'Shuffle',
                  onPressed: () => ref
                      .read(audioDockControllerProvider.notifier)
                      .toggleShuffle(),
                  icon: Icon(
                    Icons.shuffle_rounded,
                    size: 22,
                    color: audio.isShuffled
                        ? colors.primaryCyan
                        : colors.mutedForeground,
                  ),
                ),
              if (song != null)
                IconButton(
                  tooltip: isAr ? 'السابق' : 'Previous',
                  onPressed: audio.canSkipPrevious
                      ? () => ref
                          .read(audioDockControllerProvider.notifier)
                          .playPrevious()
                      : null,
                  icon: const Icon(Icons.skip_previous_rounded, size: 31),
                ),
              IconButton(
                tooltip: '-10s',
                onPressed: () => ref
                    .read(audioDockControllerProvider.notifier)
                    .skipSeconds(-10),
                icon: Icon(
                  Icons.replay_10_rounded,
                  size: 26,
                  color: colors.foreground,
                ),
              ),
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .togglePlayPause();
                },
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: colors.brandGradient,
                    boxShadow: [
                      BoxShadow(
                        color: colors.primaryCyan.withValues(alpha: 0.34),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Center(
                    child: audio.isLoading
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            audio.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 38,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '+10s',
                onPressed: () => ref
                    .read(audioDockControllerProvider.notifier)
                    .skipSeconds(10),
                icon: Icon(
                  Icons.forward_10_rounded,
                  size: 26,
                  color: colors.foreground,
                ),
              ),
              if (song != null)
                IconButton(
                  tooltip: isAr ? 'التالي' : 'Next',
                  onPressed: audio.canSkipNext
                      ? () => ref
                          .read(audioDockControllerProvider.notifier)
                          .playNext()
                      : null,
                  icon: const Icon(Icons.skip_next_rounded, size: 31),
                ),
              if (song != null)
                IconButton(
                  tooltip: isAr ? 'تكرار' : 'Repeat',
                  onPressed: () => ref
                      .read(audioDockControllerProvider.notifier)
                      .cycleRepeatMode(),
                  icon: Icon(
                    audio.repeatMode.icon,
                    size: 22,
                    color: audio.repeatMode != AudioRepeatMode.off
                        ? colors.primaryCyan
                        : colors.mutedForeground,
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // Quick Friendly Action Chips Row
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            if (song != null)
              StatusPill(
                label: isAr ? 'كلمات الترنيمة' : 'View Lyrics',
                icon: Icons.lyrics_outlined,
                color: song.hasLyrics
                    ? colors.primaryCyan
                    : colors.mutedForeground,
                onTap: () => setState(() => _tab = WorshipPlayerTab.lyrics),
              ),
            StatusPill(
              label: '${audio.playbackSpeed}x',
              icon: Icons.speed_rounded,
              onTap: () => ref
                  .read(audioDockControllerProvider.notifier)
                  .cyclePlaybackSpeed(),
            ),
            if (audio.isTts)
              StatusPill(
                label: ref.watch(ttsVoiceProvider).label(isAr),
                icon: Icons.record_voice_over_rounded,
                color: colors.primaryCyan,
                onTap: () => _openVoicePickerSheet(audio, isAr),
              ),
            StatusPill(
              label: audio.sleepAtEndOfTrack
                  ? (isAr ? 'نوم: نهاية الترنيمة' : 'Sleep: End of track')
                  : audio.sleepTimerEndTime != null
                      ? (isAr
                          ? 'نوم: ${audio.sleepTimerEndTime!.difference(DateTime.now()).inMinutes + 1} د'
                          : 'Sleep: ${audio.sleepTimerEndTime!.difference(DateTime.now()).inMinutes + 1}m')
                      : (isAr ? 'مؤقّت النوم' : 'Sleep Timer'),
              icon: Icons.bedtime_outlined,
              color: audio.hasSleepTimer
                  ? colors.primaryCyan
                  : colors.mutedForeground,
              onTap: () => _openSleepTimerSheet(isAr),
            ),
            if (song != null)
              StatusPill(
                label: isAr
                    ? (audio.autoplayEnabled
                        ? 'تشغيل تلقائي ∞'
                        : 'تشغيل تلقائي متوقف')
                    : (audio.autoplayEnabled ? 'Autoplay ∞' : 'Autoplay Off'),
                icon: Icons.all_inclusive_rounded,
                color: audio.autoplayEnabled
                    ? colors.primaryCyan
                    : colors.mutedForeground,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .toggleAutoplay();
                },
              ),
            if (song != null)
              StatusPill(
                label: isAr ? 'راديو الترنيمة' : 'Song Radio',
                icon: Icons.podcasts_rounded,
                onTap: () {
                  HapticFeedback.lightImpact();
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .startSongRadio(song);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      duration: const Duration(seconds: 2),
                      content: Text(
                        isAr
                            ? 'تم تشغيل راديو ترانيم مشابهة بدون توقف.'
                            : 'Started continuous Song Radio mix.',
                      ),
                    ),
                  );
                },
              ),
            if (song != null)
              StatusPill(
                label: isAr
                    ? 'القائمة (${audio.currentIndex + 1}/${audio.queue.length})'
                    : 'Queue (${audio.currentIndex + 1}/${audio.queue.length})',
                icon: Icons.queue_music_rounded,
                onTap: _openQueueSheet,
              ),
            if (audio.isTts && audio.savedMusicSnapshot != null)
              StatusPill(
                label: isAr ? 'استئناف الترنيمة' : 'Resume Worship Song',
                icon: Icons.music_note_rounded,
                onTap: () => ref
                    .read(audioDockControllerProvider.notifier)
                    .resumeSavedWorshipMusic(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildLyricsBody(
    BuildContext context,
    ActiveAudioState audio,
    WorshipSongItem song,
    ElAppColors colors,
    bool isAr,
  ) {
    final lyrics = song.displayLyrics(isAr);

    return Column(
      children: [
        _CompactStudioHeader(
          audio: audio,
          song: song,
          isAr: isAr,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
          child: Row(
            children: [
              Text(
                isAr ? 'كلمات الترنيمة' : 'Hymn Lyrics',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.foreground,
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: isAr ? 'تصغير الخط' : 'Smaller font',
                onPressed: _lyricsFontSize > 14
                    ? () => setState(() => _lyricsFontSize -= 1.5)
                    : null,
                icon: const Icon(Icons.text_decrease_rounded, size: 18),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: isAr ? 'تكبير الخط' : 'Larger font',
                onPressed: _lyricsFontSize < 26
                    ? () => setState(() => _lyricsFontSize += 1.5)
                    : null,
                icon: const Icon(Icons.text_increase_rounded, size: 18),
              ),
              if (lyrics.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isAr ? 'نسخ الكلمات' : 'Copy lyrics',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: lyrics));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAr ? 'تم نسخ كلمات الترنيمة' : 'Lyrics copied',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                ),
            ],
          ),
        ),
        Expanded(
          child: lyrics.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      isAr
                          ? 'لا تتوفر كلمات مكتوبة لهذه الترنيمة حالياً.'
                          : 'No written lyrics are available for this track yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.mutedForeground),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: colors.border),
                    ),
                    child: BidiText(
                      lyrics,
                      textAlign: TextAlign.center,
                      fallbackRtl: isAr,
                      style: TextStyle(
                        fontSize: _lyricsFontSize,
                        height: 1.92,
                        fontWeight: FontWeight.w600,
                        color: colors.foreground,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildChordsBody(
    BuildContext context,
    ActiveAudioState audio,
    WorshipSongItem song,
    ElAppColors colors,
    bool isAr,
  ) {
    final rawChords = song.chords ?? '';
    final transposed = rawChords.isNotEmpty
        ? _transposeChords(rawChords, _transposeSemitones)
        : '';

    return Column(
      children: [
        _CompactStudioHeader(
          audio: audio,
          song: song,
          isAr: isAr,
        ),
        if (transposed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: Row(
              children: [
                Text(
                  isAr ? 'تغيير الطبقة:' : 'Transpose:',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.mutedForeground,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _transposeSemitones -= 1),
                  icon: const Icon(Icons.remove_rounded, size: 17),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _transposeSemitones = 0),
                    child: Text(
                      _transposeSemitones > 0
                          ? '+$_transposeSemitones'
                          : '$_transposeSemitones',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _transposeSemitones == 0
                            ? colors.foreground
                            : colors.primaryCyan,
                      ),
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _transposeSemitones += 1),
                  icon: const Icon(Icons.add_rounded, size: 17),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: isAr ? 'نسخ الكوردات' : 'Copy chords',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: transposed));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAr ? 'تم نسخ الكوردات' : 'Chords copied',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                ),
              ],
            ),
          ),
        Expanded(
          child: transposed.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.piano_rounded,
                          size: 46,
                          color: colors.primaryCyan,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          song.hasLyrics
                              ? (isAr
                                  ? 'يمكنك توليد كوردات الجيتار والبيانو لهذه الترنيمة تلقائياً.'
                                  : 'Generate guitar & piano chords for this hymn.')
                              : (isAr
                                  ? 'لا تتوفر كلمات أو كوردات لهذه الترنيمة حالياً.'
                                  : 'No lyrics or chords available for this track.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.mutedForeground),
                        ),
                        if (song.hasLyrics) ...[
                          const SizedBox(height: 16),
                          ElPrimaryButton(
                            fullWidth: false,
                            useGradient: true,
                            isLoading: audio.isGeneratingChords,
                            icon: Icons.auto_awesome_rounded,
                            label:
                                isAr ? 'توليد الكوردات' : 'Generate Chords',
                            onPressed: () => ref
                                .read(audioDockControllerProvider.notifier)
                                .loadOrGenerateChords(),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: colors.border),
                    ),
                    child: _FormattedChordSheet(
                      chordsText: transposed,
                      fallbackRtl: isAr,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Prominent 4-option studio switcher for Full Song, Instrumental, Vocals, and Mix.
class _ListeningModeBar extends ConsumerWidget {
  const _ListeningModeBar({
    required this.song,
    required this.activeMode,
    required this.isAr,
    this.compact = false,
  });

  final WorshipSongItem song;
  final WorshipTrackMode activeMode;
  final bool isAr;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceLow,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          for (final mode in WorshipTrackMode.values)
            Expanded(
              child: Builder(
                builder: (context) {
                  final available = song.hasMode(mode);
                  final selected = activeMode == mode;

                  return AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: available ? 1.0 : 0.42,
                    child: Material(
                      color: selected
                          ? colors.primaryCyan
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () {
                          if (!available) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                duration: const Duration(seconds: 2),
                                content: Text(
                                  mode == WorshipTrackMode.mix
                                      ? (isAr
                                          ? 'وضع المكس يتطلب توفر مساري الصوت والموسيقى معاً.'
                                          : 'Mix mode requires both Vocals and Instrumental stems.')
                                      : (isAr
                                          ? 'نسخة "${mode.label(true)}" غير متوفرة لهذه الترنيمة.'
                                          : '${mode.label(false)} stem is not available for this track.'),
                                ),
                              ),
                            );
                            return;
                          }
                          HapticFeedback.selectionClick();
                          ref
                              .read(audioDockControllerProvider.notifier)
                              .switchTrackMode(mode);
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: compact ? 7 : 9,
                            horizontal: 4,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  mode.icon,
                                  size: compact ? 14 : 15.5,
                                  color: selected
                                      ? colors.primaryForeground
                                      : colors.foreground,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  mode.shortLabel(isAr),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: compact ? 11.5 : 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: selected
                                        ? colors.primaryForeground
                                        : colors.foreground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Interactive Studio Stem Mixer allowing users to smoothly crossfade between
/// Instruments (`0.0`), Full Mix (`0.5`), and Vocals (`1.0`), pick quick presets,
/// or expand Fine-Tune for independent Vocals & Instruments volume faders.
class _StudioMixPanel extends ConsumerStatefulWidget {
  const _StudioMixPanel({
    required this.audio,
    required this.isAr,
    this.compact = false,
  });

  final ActiveAudioState audio;
  final bool isAr;
  final bool compact;

  @override
  ConsumerState<_StudioMixPanel> createState() => _StudioMixPanelState();
}

class _StudioMixPanelState extends ConsumerState<_StudioMixPanel> {
  bool _showFineTune = false;
  double? _lastSnapPoint;

  String _balanceCaption(double balance, bool isAr) {
    if (balance <= 0.08) return isAr ? 'موسيقى فقط' : 'Instruments';
    if (balance >= 0.92) return isAr ? 'صوت فقط' : 'Vocals';
    if ((balance - 0.5).abs() <= 0.06) return isAr ? 'مكس كامل' : 'Full Mix';
    if (balance < 0.5) return isAr ? 'تدريب (موسيقى أعلى)' : 'Practice Mix';
    return isAr ? 'إبراز الصوت' : 'Vocal Boost';
  }

  double _applySoftDetent(double raw) {
    if ((raw - 0.5).abs() <= 0.03) return 0.5;
    if (raw <= 0.02) return 0.0;
    if (raw >= 0.98) return 1.0;
    return raw;
  }

  void _maybeHapticSnap(double value) {
    final double? snap = (value == 0.0 || value == 0.5 || value == 1.0)
        ? value
        : null;
    if (snap != null && snap != _lastSnapPoint) {
      HapticFeedback.selectionClick();
    }
    _lastSnapPoint = snap;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final audio = widget.audio;
    final isAr = widget.isAr;
    final instPct = (audio.mixInstrumentalVolume * 100).round();
    final vocPct = (audio.mixVocalsVolume * 100).round();
    final balance = audio.mixBalance.clamp(0.0, 1.0);

    final presets = <(String, double)>[
      (isAr ? 'موسيقى' : 'Music', 0.0),
      (isAr ? 'صوت 50%' : '50% Vocals', 0.25),
      (isAr ? 'كاملة' : 'Full Mix', 0.5),
      (isAr ? 'موسيقى 50%' : '50% Music', 0.75),
      (isAr ? 'صوت' : 'Vocals', 1.0),
    ];

    return Container(
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 10 : 14,
        widget.compact ? 8 : 12,
        widget.compact ? 10 : 14,
        widget.compact ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceLow,
        borderRadius: BorderRadius.circular(widget.compact ? 14 : 18),
        border: Border.all(
          color: colors.primaryCyan.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.graphic_eq_rounded,
                size: widget.compact ? 15 : 17,
                color: colors.primaryCyan,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _balanceCaption(balance, isAr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.compact ? 12 : 13,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                  ),
                ),
              ),
              if (!widget.compact)
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _showFineTune = !_showFineTune);
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _showFineTune
                          ? colors.primaryCyan.withValues(alpha: 0.16)
                          : colors.surfaceHigh.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _showFineTune
                            ? colors.primaryCyan.withValues(alpha: 0.5)
                            : colors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 13,
                          color: _showFineTune
                              ? colors.primaryCyan
                              : colors.mutedForeground,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isAr ? 'ضبط دقيق' : 'Fine-tune',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _showFineTune
                                ? colors.primaryCyan
                                : colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: widget.compact ? 4 : 8),

          // Master Crossfader (always LTR: Instruments ◀── Full ──▶ Vocals)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Center detent tick mark for Full Mix (0.5)
                IgnorePointer(
                  child: Container(
                    width: 2.5,
                    height: 16,
                    decoration: BoxDecoration(
                      color: colors.primaryCyan.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: widget.compact ? 4 : 5.5,
                    activeTrackColor: colors.primaryCyan,
                    inactiveTrackColor:
                        colors.primaryCyan.withValues(alpha: 0.28),
                    thumbColor: colors.primaryCyan,
                    overlayColor: colors.primaryCyan.withValues(alpha: 0.16),
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: widget.compact ? 7 : 9,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 16,
                    ),
                  ),
                  child: Slider(
                    value: balance,
                    onChanged: (raw) {
                      final snapped = _applySoftDetent(raw);
                      _maybeHapticSnap(snapped);
                      ref
                          .read(audioDockControllerProvider.notifier)
                          .setMixBalance(snapped);
                    },
                  ),
                ),
              ],
            ),
          ),

          // Stem level readout row (always LTR to match slider ends)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.piano_rounded,
                        size: 13,
                        color: instPct > 0
                            ? colors.primaryCyan
                            : colors.mutedForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isAr ? 'موسيقى $instPct%' : 'Music $instPct%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: instPct > 0
                              ? colors.foreground
                              : colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(audioDockControllerProvider.notifier)
                          .setMixBalance(0.5);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: Text(
                        isAr ? 'كاملة' : 'Full',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: (balance - 0.5).abs() <= 0.04
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: (balance - 0.5).abs() <= 0.04
                              ? colors.primaryCyan
                              : colors.mutedForeground,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isAr ? 'صوت $vocPct%' : 'Vocals $vocPct%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: vocPct > 0
                              ? colors.foreground
                              : colors.mutedForeground,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.mic_rounded,
                        size: 13,
                        color: vocPct > 0
                            ? colors.primaryCyan
                            : colors.mutedForeground,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (!widget.compact) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < presets.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Builder(
                      builder: (context) {
                        final preset = presets[i];
                        final active = (balance - preset.$2).abs() <= 0.04;
                        return InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(audioDockControllerProvider.notifier)
                                .setMixBalance(preset.$2);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? colors.primaryCyan
                                  : colors.card,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: active
                                    ? colors.primaryCyan
                                    : colors.border,
                              ),
                            ),
                            child: Text(
                              preset.$1,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: active
                                    ? colors.primaryForeground
                                    : colors.foreground,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _showFineTune
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        children: [
                          Divider(
                            height: 1,
                            color: colors.border.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 10),
                          _StemVolumeRow(
                            icon: Icons.piano_rounded,
                            label: isAr ? 'الموسيقى' : 'Instruments',
                            value: audio.mixInstrumentalVolume,
                            onChanged: (v) => ref
                                .read(audioDockControllerProvider.notifier)
                                .setMixStemVolumes(instrumental: v),
                          ),
                          const SizedBox(height: 4),
                          _StemVolumeRow(
                            icon: Icons.mic_rounded,
                            label: isAr ? 'الصوت' : 'Vocals',
                            value: audio.mixVocalsVolume,
                            onChanged: (v) => ref
                                .read(audioDockControllerProvider.notifier)
                                .setMixStemVolumes(vocals: v),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

class _StemVolumeRow extends StatelessWidget {
  const _StemVolumeRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final pct = (value * 100).round();
    final muted = value <= 0.001;

    return Row(
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          icon: Icon(
            muted ? Icons.volume_off_rounded : icon,
            size: 18,
            color: muted ? colors.mutedForeground : colors.primaryCyan,
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            onChanged(muted ? 1.0 : 0.0);
          },
        ),
        SizedBox(
          width: 78,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: muted ? colors.mutedForeground : colors.foreground,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.5,
              activeTrackColor: colors.primaryCyan,
              inactiveTrackColor: colors.surfaceHigh,
              thumbColor: colors.primaryCyan,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Slider(
              value: value.clamp(0.0, 1.0),
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            '$pct%',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: muted ? colors.mutedForeground : colors.foreground,
            ),
          ),
        ),
      ],
    );
  }
}

/// Sticky mini control header displayed at the top of Lyrics & Chords tabs so users
/// can switch between Full / Instrumental / Vocals / Mix and pause/play without leaving the lyrics!
class _CompactStudioHeader extends ConsumerWidget {
  const _CompactStudioHeader({
    required this.audio,
    required this.song,
    required this.isAr,
  });

  final ActiveAudioState audio;
  final WorshipSongItem song;
  final bool isAr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ElMediaImage(
                imageUrl: song.rawCover,
                width: 40,
                height: 40,
                borderRadius: BorderRadius.circular(10),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BidiText(
                      song.displayTitle(isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    BidiText(
                      song.displayArtist(isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => ref
                    .read(audioDockControllerProvider.notifier)
                    .togglePlayPause(),
                icon: audio.isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        audio.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_fill_rounded,
                        color: colors.primaryCyan,
                        size: 32,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _ListeningModeBar(
            song: song,
            activeMode: audio.trackMode,
            isAr: isAr,
            compact: true,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: audio.trackMode == WorshipTrackMode.mix && song.hasMix
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _StudioMixPanel(
                      audio: audio,
                      isAr: isAr,
                      compact: true,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 3,
              value: audio.progressFraction,
              backgroundColor: colors.surfaceHigh,
              valueColor: AlwaysStoppedAnimation<Color>(colors.primaryCyan),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormattedChordSheet extends StatelessWidget {
  const _FormattedChordSheet({
    required this.chordsText,
    required this.fallbackRtl,
  });

  final String chordsText;
  final bool fallbackRtl;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final lines = chordsText.split('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines)
          if (line.trim().isEmpty)
            const SizedBox(height: 12)
          else if (line.trim().toLowerCase().startsWith('key:') ||
              line.trim().startsWith('المقام:'))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(
                  label: line.trim(),
                  icon: Icons.music_note_rounded,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildChordLine(line, colors),
            ),
      ],
    );
  }

  Widget _buildChordLine(String line, ElAppColors colors) {
    final isRtl = BidiUtils.isParagraphRtl(line, fallbackRtl: fallbackRtl);
    final regex = RegExp(r'\[([A-G][b#]?[^\]]*)\]');
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in regex.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: line.substring(cursor, match.start),
            style: TextStyle(
              fontSize: 16,
              height: 1.75,
              color: colors.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      final chord = match.group(1) ?? '';
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: colors.primaryCyan.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: colors.primaryCyan.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              chord,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colors.primaryCyan,
              ),
            ),
          ),
        ),
      );
      cursor = match.end;
    }

    if (cursor < line.length) {
      spans.add(
        TextSpan(
          text: line.substring(cursor),
          style: TextStyle(
            fontSize: 16,
            height: 1.75,
            color: colors.foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Text.rich(TextSpan(children: spans)),
    );
  }
}

class _UpNextQueueSheet extends ConsumerWidget {
  const _UpNextQueueSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final isAr = ref.watch(appStringsProvider).isAr;
    final audio = ref.watch(audioDockControllerProvider);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.76,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.queue_music_rounded, color: colors.primaryCyan),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isAr
                        ? 'قائمة التشغيل (${audio.queue.length})'
                        : 'Up Next Queue (${audio.queue.length})',
                    style: TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      color: colors.foreground,
                    ),
                  ),
                ),
                if (audio.queue.length > 1)
                  TextButton(
                    onPressed: () => ref
                        .read(audioDockControllerProvider.notifier)
                        .clearUpcomingQueue(),
                    child: Text(isAr ? 'مسح التالي' : 'Clear Next'),
                  ),
                if (audio.queue.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      final created = await showCreateWorshipPlaylistDialog(
                        context,
                        ref,
                        initialSongs: audio.queue,
                      );
                      if (created != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isAr
                                  ? 'تم حفظ القائمة باسم "${created.name}".'
                                  : 'Saved queue as "${created.name}".',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(
                      Icons.playlist_add_check_rounded,
                      size: 18,
                    ),
                    label: Text(isAr ? 'حفظ' : 'Save'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Spotify-style Autoplay Similar Content Switch Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.all_inclusive_rounded,
                    size: 20,
                    color: audio.autoplayEnabled
                        ? colors.primaryCyan
                        : colors.mutedForeground,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAr
                              ? 'التشغيل التلقائي المتواصل (Autoplay)'
                              : 'Continuous Autoplay',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: colors.foreground,
                          ),
                        ),
                        Text(
                          isAr
                              ? 'متابعة تشغيل ترانيم مشابهة تلقائياً حتى على شاشة القفل'
                              : 'Keep playing similar worship tracks even on the lock screen',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (audio.isFetchingAutoplay)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  Switch.adaptive(
                    value: audio.autoplayEnabled,
                    activeThumbColor: colors.primaryCyan,
                    onChanged: (val) => ref
                        .read(audioDockControllerProvider.notifier)
                        .setAutoplayEnabled(val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: audio.queue.length,
                onReorderItem: (oldIndex, newIndex) {
                  ref
                      .read(audioDockControllerProvider.notifier)
                      .reorderQueue(oldIndex, newIndex);
                },
                itemBuilder: (context, index) {
                  final item = audio.queue[index];
                  final active = index == audio.currentIndex;
                  return ListTile(
                    key: ValueKey('q_${item.id}_$index'),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    selected: active,
                    selectedTileColor:
                        colors.primaryCyan.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              size: 19,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        ElMediaImage(
                          imageUrl: item.rawCover,
                          width: 42,
                          height: 42,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ],
                    ),
                    title: BidiText(
                      item.displayTitle(isAr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    subtitle: Row(
                      children: [
                        Flexible(
                          child: BidiText(
                            item.displayArtist(isAr),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        if (item.isAutoplaySuggestion) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  colors.primaryCyan.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isAr ? 'تلقائي ∞' : 'Radio ∞',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: colors.primaryCyan,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (active)
                          Icon(
                            Icons.graphic_eq_rounded,
                            color: colors.primaryCyan,
                            size: 20,
                          ),
                        if (audio.queue.length > 1)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colors.mutedForeground,
                            ),
                            onPressed: () => ref
                                .read(audioDockControllerProvider.notifier)
                                .removeFromQueue(index),
                          ),
                      ],
                    ),
                    onTap: () {
                      ref
                          .read(audioDockControllerProvider.notifier)
                          .playQueueAt(index);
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
