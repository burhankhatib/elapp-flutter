import 'dart:async';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/update/app_update_controller.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../bible/bible_screen.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_screen.dart';
import '../explore/audio_dock_controller.dart';
import '../explore/explore_screen.dart';
import '../explore/worship_player_sheet.dart';
import '../menu/menu_screen.dart';
import '../study/study_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    this.enableDeepLinkListener = true,
  });

  final bool enableDeepLinkListener;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  StreamSubscription<Uri>? _linkSub;
  DateTime _lastUpdateCheck = DateTime.fromMillisecondsSinceEpoch(0);

  static const _tabs = <Widget>[
    ChatScreen(),
    BibleScreen(),
    StudyScreen(),
    ExploreScreen(initialSection: 2, worshipOnlyMode: true),
    MenuScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enableDeepLinkListener) {
      _initDeepLinks();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _lastUpdateCheck = DateTime.now();
          unawaited(
            ref.read(appUpdateControllerProvider.notifier).checkForUpdates(),
          );
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.enableDeepLinkListener) {
      final now = DateTime.now();
      if (now.difference(_lastUpdateCheck).inMinutes >= 30) {
        _lastUpdateCheck = now;
        unawaited(
          ref.read(appUpdateControllerProvider.notifier).checkForUpdates(),
        );
      }
    }
  }

  Future<void> _initDeepLinks() async {
    try {
      final appLinks = AppLinks();
      final initial = await appLinks.getInitialLink();
      if (initial != null) {
        _handleIncomingUri(initial);
      }
      _linkSub = appLinks.uriLinkStream.listen(_handleIncomingUri);
    } catch (_) {
      // Safe no-op in headless widget tests or unsupported desktop runners
    }
  }

  String? _lastConsumedTicket;

  void _handleIncomingUri(Uri uri) {
    if (AppConfig.isOAuthCallbackUri(uri)) {
      final ticket = uri.queryParameters['ticket']?.trim();
      if (ticket != null && ticket.isNotEmpty) {
        if (_lastConsumedTicket == ticket) return;
        _lastConsumedTicket = ticket;
      }
      ref.read(authControllerProvider.notifier).handleOAuthDeepLink(uri);
      return;
    }

    if (AppConfig.isChatDeepLinkUri(uri)) {
      final songId = uri.queryParameters['song']?.trim() ?? '';
      if (songId.isNotEmpty) {
        ref.read(activeTabProvider.notifier).selectTab(3);
        unawaited(
          ref
              .read(audioDockControllerProvider.notifier)
              .playSongByIdFromDeepLink(songId),
        );
        return;
      }

      final tab = uri.queryParameters['tab']?.trim().toLowerCase() ?? '';
      final tabIndex = switch (tab) {
        'bible' => 1,
        'study' => 2,
        'music' || 'worship' => 3,
        'menu' || 'profile' => 4,
        _ => 0,
      };
      ref.read(activeTabProvider.notifier).selectTab(tabIndex);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final currentIndex = ref.watch(activeTabProvider);
    final audioState = ref.watch(audioDockControllerProvider);
    final updateState = ref.watch(appUpdateControllerProvider);

    if (updateState.forceUpdate) {
      return _ForceUpdateScreen(updateState: updateState, isAr: strings.isAr);
    }

    return Scaffold(
      body: Column(
        children: [
          if (updateState.shouldShowBanner)
            SafeArea(
              bottom: false,
              child: _InAppUpdateBanner(
                updateState: updateState,
                isAr: strings.isAr,
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: currentIndex,
              children: _tabs,
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (audioState.hasTrack) const _MiniAudioDock(),
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.glassBackground,
                  border: Border(top: BorderSide(color: colors.glassBorder)),
                ),
                child: NavigationBar(
                  selectedIndex: currentIndex,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  indicatorColor: colors.primaryCyan.withValues(alpha: 0.16),
                  onDestinationSelected: (idx) {
                    HapticFeedback.selectionClick();
                    if (idx == 3) {
                      final wasOnMusic = currentIndex == 3;
                      ref.read(activeTabProvider.notifier).selectTab(3);
                      unawaited(
                        ref
                            .read(audioDockControllerProvider.notifier)
                            .playOrToggleDedicatedMusic(
                              toggleIfAlreadyPlaying: wasOnMusic,
                            ),
                      );
                      return;
                    }
                    ref.read(activeTabProvider.notifier).selectTab(idx);
                  },
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      selectedIcon: Icon(
                        Icons.chat_bubble_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navChat,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.auto_stories_outlined),
                      selectedIcon: Icon(
                        Icons.auto_stories_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navBible,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.school_outlined),
                      selectedIcon: Icon(
                        Icons.school_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navStudy,
                    ),
                    NavigationDestination(
                      icon: Icon(
                        (!audioState.isTts && audioState.isPlaying)
                            ? Icons.graphic_eq_rounded
                            : Icons.play_circle_outline_rounded,
                        color: (!audioState.isTts && audioState.isPlaying)
                            ? colors.primaryCyan
                            : null,
                      ),
                      selectedIcon: Icon(
                        (!audioState.isTts && audioState.isPlaying)
                            ? Icons.graphic_eq_rounded
                            : Icons.play_circle_fill_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navMusic,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.menu_rounded),
                      selectedIcon: Icon(
                        Icons.menu_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navMenu,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAudioDock extends ConsumerWidget {
  const _MiniAudioDock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final audio = ref.watch(audioDockControllerProvider);
    final song = audio.currentSong;

    final displayTitle =
        song != null ? song.displayTitle(isAr) : (audio.title ?? '');
    final displaySubtitle =
        song != null ? song.displayArtist(isAr) : (audio.subtitle ?? '');
    final modeBadge = (!audio.isTts && audio.trackMode != WorshipTrackMode.full)
        ? audio.trackMode.shortLabel(isAr)
        : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primaryCyan.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: colors.primaryCyan.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => showWorshipPlayerSheet(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 8, 6, 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 42,
                      height: 42,
                      child: ElMediaImage(
                        imageUrl: song?.rawCover ?? audio.artworkUrl,
                        borderRadius: BorderRadius.circular(11),
                        fallback: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: colors.brandGradient,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            audio.isTts
                                ? Icons.record_voice_over_rounded
                                : Icons.music_note_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: BidiText(
                                  displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (modeBadge != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryCyan
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    modeBadge,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: colors.primaryCyan,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (displaySubtitle.isNotEmpty)
                            BidiText(
                              displaySubtitle,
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
                    if (song != null && song.hasLyrics)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: isAr ? 'الكلمات' : 'Lyrics',
                        icon: Icon(
                          Icons.lyrics_outlined,
                          size: 19,
                          color: colors.primaryCyan,
                        ),
                        onPressed: () => showWorshipPlayerSheet(
                          context,
                          initialTab: WorshipPlayerTab.lyrics,
                        ),
                      ),
                    if (audio.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          audio.isPlaying
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_fill_rounded,
                          color: colors.primaryCyan,
                          size: 31,
                        ),
                        onPressed: () => ref
                            .read(audioDockControllerProvider.notifier)
                            .togglePlayPause(),
                      ),
                    if (!audio.isTts && audio.canSkipNext)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: isAr ? 'التالي' : 'Next',
                        icon: Icon(
                          Icons.skip_next_rounded,
                          size: 22,
                          color: colors.foreground,
                        ),
                        onPressed: () => ref
                            .read(audioDockControllerProvider.notifier)
                            .playNext(),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.mutedForeground,
                      ),
                      onPressed: () => ref
                          .read(audioDockControllerProvider.notifier)
                          .stopAndDismiss(),
                    ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                minHeight: 2.5,
                value: audio.progressFraction,
                backgroundColor: colors.surfaceHigh,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primaryCyan),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InAppUpdateBanner extends ConsumerWidget {
  const _InAppUpdateBanner({
    required this.updateState,
    required this.isAr,
  });

  final AppUpdateState updateState;
  final bool isAr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final isReady = updateState.isFlexibleReadyToInstall;
    final isDownloading = updateState.isDownloadingFlexible;
    final ver = updateState.latestVersion;

    final String titleText;
    if (isReady) {
      titleText = isAr
          ? 'اكتمل تنزيل التحديث — أعد التشغيل للتثبيت'
          : 'Update downloaded — Restart to apply';
    } else if (isDownloading) {
      titleText = isAr
          ? 'جاري تنزيل التحديث داخل التطبيق...'
          : 'Downloading update in background...';
    } else {
      titleText = isAr
          ? 'يتوفر إصدار جديد ${ver != null ? '(v$ver)' : ''}'
          : 'New update available ${ver != null ? '(v$ver)' : ''}';
    }

    final notes = updateState.releaseNotes(isAr);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.fromLTRB(13, 9, 8, 9),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.primaryCyan.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            isReady
                ? Icons.install_mobile_rounded
                : Icons.system_update_rounded,
            color: colors.primaryCyan,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                  ),
                ),
                if (!isDownloading && notes != null && notes.isNotEmpty)
                  Text(
                    notes,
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
          const SizedBox(width: 6),
          if (isDownloading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.primaryCyan,
                foregroundColor: colors.primaryForeground,
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => ref
                  .read(appUpdateControllerProvider.notifier)
                  .triggerUpdate(),
              child: Text(
                isReady
                    ? (isAr ? 'تثبيت' : 'Restart')
                    : (isAr ? 'تحديث' : 'Update'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (!isReady && !isDownloading)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.close_rounded,
                size: 17,
                color: colors.mutedForeground,
              ),
              onPressed: () => ref
                  .read(appUpdateControllerProvider.notifier)
                  .dismissBanner(),
            ),
        ],
      ),
    );
  }
}

class _ForceUpdateScreen extends ConsumerWidget {
  const _ForceUpdateScreen({
    required this.updateState,
    required this.isAr,
  });

  final AppUpdateState updateState;
  final bool isAr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final notes = updateState.releaseNotes(isAr);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ElAppAnimatedLogo(size: 76),
                const SizedBox(height: 18),
                Text(
                  isAr ? 'تحديث مطلوب للمتابعة' : 'Required Update Available',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: colors.foreground,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  notes ??
                      (isAr
                          ? 'يرجى تحديث تطبيق ال أپ إلى أحدث إصدار للحصول على آخر التحسينات والميزات.'
                          : 'Please update EL App to the latest version to continue.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.55,
                    color: colors.mutedForeground,
                  ),
                ),
                const SizedBox(height: 24),
                ElPrimaryButton(
                  useGradient: true,
                  icon: Icons.system_update_rounded,
                  label: isAr ? 'تحديث التطبيق الآن' : 'Update App Now',
                  onPressed: () => ref
                      .read(appUpdateControllerProvider.notifier)
                      .triggerUpdate(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
