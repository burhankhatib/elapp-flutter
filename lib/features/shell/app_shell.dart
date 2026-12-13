import 'dart:async';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/theme/app_tokens.dart';
import '../account/account_screen.dart';
import '../auth/auth_controller.dart';
import '../bible/bible_screen.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_screen.dart';
import '../explore/audio_dock_controller.dart';
import '../explore/explore_screen.dart';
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

class _AppShellState extends ConsumerState<AppShell> {
  StreamSubscription<Uri>? _linkSub;

  static const _tabs = <Widget>[
    ChatScreen(),
    BibleScreen(),
    StudyScreen(),
    ExploreScreen(),
    AccountScreen(),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.enableDeepLinkListener) {
      _initDeepLinks();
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
    final isOAuthCallback = (uri.scheme == AppConfig.deepLinkScheme &&
            uri.host == AppConfig.oauthCallbackHost) ||
        uri.path.contains('oauth-callback');

    if (isOAuthCallback) {
      final ticket = uri.queryParameters['ticket']?.trim();
      if (ticket != null && ticket.isNotEmpty) {
        if (_lastConsumedTicket == ticket) return;
        _lastConsumedTicket = ticket;
      }
      ref.read(authControllerProvider.notifier).handleOAuthDeepLink(uri);
    }
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final currentIndex = ref.watch(activeTabProvider);
    final audioState = ref.watch(audioDockControllerProvider);

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: _tabs,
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
                      icon: const Icon(Icons.explore_outlined),
                      selectedIcon: Icon(
                        Icons.explore_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navExplore,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.person_outline_rounded),
                      selectedIcon: Icon(
                        Icons.person_rounded,
                        color: colors.primaryCyan,
                      ),
                      label: strings.navAccount,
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
    final audio = ref.watch(audioDockControllerProvider);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primaryCyan.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: colors.primaryCyan.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            audio.isTts ? Icons.record_voice_over_rounded : Icons.music_note_rounded,
            color: colors.primaryCyan,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  audio.title ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (audio.subtitle != null && audio.subtitle!.isNotEmpty)
                  Text(
                    audio.subtitle!,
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
          if (audio.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 18,
                height: 18,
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
                size: 28,
              ),
              onPressed: () => ref
                  .read(audioDockControllerProvider.notifier)
                  .togglePlayPause(),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.mutedForeground,
            ),
            onPressed: () =>
                ref.read(audioDockControllerProvider.notifier).stopAndDismiss(),
          ),
        ],
      ),
    );
  }
}
