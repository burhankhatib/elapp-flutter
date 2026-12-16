import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/update/app_update_controller.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../auth/sign_in_sheet.dart';
import '../bible/bible_books_data.dart';
import '../bible/bible_controller.dart';
import '../bible/bible_screen.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_models.dart';
import '../explore/audio_dock_controller.dart';
import '../explore/explore_screen.dart';
import '../study/study_screen.dart';

/// Hamburger Menu & Quick-Edit User Profile Hub (Tab 4 in [AppShell]).
///
/// Features:
/// 1. Top interactive User Profile Card with 1-tap quick controls (Photo upload,
///    Theme, Language, Tradition, Bible translation, Neural Voice & Text Size)
///    and a full Quick Profile Editor Sheet covering every field on `elapp.ai` (`/api/profile`).
/// 2. Complete directory of all EL App workspace sections and `elapp.ai` website pages.
class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key});

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends ConsumerState<MenuScreen> {
  Map<String, dynamic> _remoteProfile = const {};
  bool _loadingProfile = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadRemoteProfile);
  }

  Future<void> _loadRemoteProfile() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) {
      if (mounted) setState(() => _remoteProfile = const {});
      return;
    }
    setState(() => _loadingProfile = true);
    try {
      final profile = await ref.read(elAppApiClientProvider).fetchProfile();
      if (!mounted) return;
      setState(() {
        _remoteProfile = profile;
        _loadingProfile = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) {
      await showClerkSignInSheet(context);
      return;
    }

    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isEmpty) return;

    final picked = files.first;
    final Uint8List bytes = await picked.xFile.readAsBytes();
    if (bytes.isEmpty) return;

    setState(() => _uploadingAvatar = true);
    try {
      final imageUrl =
          await ref.read(elAppApiClientProvider).uploadProfileAvatar(
                fileName: picked.name,
                bytes: bytes,
              );
      if (imageUrl != null && imageUrl.isNotEmpty && mounted) {
        setState(() {
          _remoteProfile = {
            ..._remoteProfile,
            'avatarUrl': imageUrl,
          };
        });
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _openQuickProfileEditor() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) {
      await showClerkSignInSheet(context);
      return;
    }

    final updated = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _QuickProfileEditorSheet(
        initialProfile: _remoteProfile,
        fallbackName: auth.user?.displayName ?? '',
        onChangeAvatarTap: _pickAndUploadAvatar,
      ),
    );

    if (updated != null && mounted) {
      setState(() {
        _remoteProfile = {..._remoteProfile, ...updated};
      });
      await _loadRemoteProfile();
    }
  }

  void _openLanguageQuickPicker() {
    final strings = ref.read(appStringsProvider);
    final currentLang = ref.read(appLanguageProvider);
    final auth = ref.read(authControllerProvider);

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                strings.languageLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final lang in AppLanguage.values)
              ListTile(
                leading: Icon(
                  lang == currentLang
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: context.elColors.primaryCyan,
                ),
                title: Text('${lang.nativeName} (${lang.englishName})'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await ref
                      .read(appLanguageProvider.notifier)
                      .setLanguage(lang);
                  if (auth.isSignedIn) {
                    ref
                        .read(elAppApiClientProvider)
                        .savePreferences({
                          'interfaceLanguage': lang.code,
                          'rememberLanguage': true,
                        })
                        .catchError((_) {});
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openTraditionQuickPicker() {
    final strings = ref.read(appStringsProvider);
    final current = ref.read(chatControllerProvider).tradition;
    final auth = ref.read(authControllerProvider);

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                strings.traditionLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final t in TheologicalTradition.values)
              ListTile(
                leading: Icon(
                  t == current
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: context.elColors.primaryCyan,
                ),
                title: Text(t.label(strings.isAr)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  ref.read(chatControllerProvider.notifier).setTradition(t);
                  if (auth.isSignedIn) {
                    ref
                        .read(elAppApiClientProvider)
                        .saveProfile({
                          'theologicalTradition': t.apiValue,
                        })
                        .catchError((_) => const <String, dynamic>{});
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openBibleVersionQuickPicker() {
    final strings = ref.read(appStringsProvider);
    final currentLang = ref.read(appLanguageProvider);
    final current = ref.read(bibleControllerProvider).version;
    final versions = bibleVersionsForLanguage(
      currentLang,
      ensureIncludedCode: current,
    );

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                strings.preferredBibleLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final v in versions)
              ListTile(
                leading: Icon(
                  v.code == current
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: context.elColors.primaryCyan,
                ),
                title: Text(v.label),
                onTap: () {
                  Navigator.of(ctx).pop();
                  ref
                      .read(bibleControllerProvider.notifier)
                      .selectVersion(v.code);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openVoiceAndFontQuickSheet() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final colors = context.elColors;
          final strings = ref.watch(appStringsProvider);
          final ttsVoice = ref.watch(ttsVoiceProvider);
          final fontScale = ref.watch(readingFontScaleProvider);

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.isAr
                      ? 'الصوت وحجم خط القراءة'
                      : 'Neural Voice & Reading Font Size',
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<TtsVoiceProfile>(
                  key: ValueKey('voice_q_${ttsVoice.id}_${strings.isAr}'),
                  initialValue: ttsVoice,
                  decoration: InputDecoration(
                    labelText: strings.ttsVoiceLabel,
                    prefixIcon: const Icon(Icons.record_voice_over_outlined),
                  ),
                  items: [
                    for (final voice in TtsVoiceProfile.values)
                      DropdownMenuItem(
                        value: voice,
                        child: Text(voice.label(strings.isAr)),
                      ),
                  ],
                  onChanged: (voice) {
                    if (voice != null) {
                      ref.read(ttsVoiceProvider.notifier).setVoice(voice);
                    }
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.format_size_rounded, size: 19),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.textSizeLabel,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${(fontScale * 100).round()}%',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: colors.primaryCyan,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: fontScale,
                  min: 0.85,
                  max: 1.40,
                  divisions: 11,
                  onChanged: (v) =>
                      ref.read(readingFontScaleProvider.notifier).setScale(v),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openExploreModule(int initialSection) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExploreScreen(initialSection: initialSection),
      ),
    );
  }

  void _openHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _SavedHistorySheet(),
    );
  }

  void _openPersonalFilesSheet() {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) {
      showClerkSignInSheet(context);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _PersonalFilesSheet(),
    );
  }

  Future<void> _openWebPage(String path) async {
    final uri = Uri.parse(AppConfig.resolveUrl(path));
    final ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!ok) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmAndDeleteAccount() async {
    final strings = ref.read(appStringsProvider);
    final colors = context.elColors;
    final confirmCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.deleteAccount),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(strings.deleteAccountWarning),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'DELETE'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(strings.isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () =>
                Navigator.of(ctx).pop(confirmCtrl.text.trim() == 'DELETE'),
            child: Text(strings.deleteAccount),
          ),
        ],
      ),
    );
    confirmCtrl.dispose();

    if (confirmed == true) {
      try {
        await ref
            .read(authControllerProvider.notifier)
            .deleteAccountPermanently();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                strings.isAr
                    ? 'تم حذف الحساب والبيانات بنجاح.'
                    : 'Your account and personal data have been permanently deleted.',
              ),
            ),
          );
        }
      } catch (err) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err.toString())),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final currentLang = ref.watch(appLanguageProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final auth = ref.watch(authControllerProvider);
    final tradition = ref.watch(chatControllerProvider).tradition;
    final bibleVersion = ref.watch(bibleControllerProvider).version;
    final fontScale = ref.watch(readingFontScaleProvider);
    final updateState = ref.watch(appUpdateControllerProvider);

    ref.listen(authControllerProvider, (prev, next) {
      if ((prev?.isSignedIn ?? false) != next.isSignedIn) {
        _loadRemoteProfile();
      }
    });

    final rawRemoteName = (_remoteProfile['name'] as String?)?.trim() ?? '';
    final profileName = (rawRemoteName.isNotEmpty && rawRemoteName != 'Guest')
        ? rawRemoteName
        : (auth.user?.displayName ?? '');
    final profileEmail =
        ((_remoteProfile['email'] as String?)?.trim().isNotEmpty == true)
            ? (_remoteProfile['email'] as String).trim()
            : (auth.user?.email ?? '');
    final rawAvatar = (_remoteProfile['avatarUrl'] as String?)?.trim() ?? '';
    final resolvedAvatar = rawAvatar.isNotEmpty && rawAvatar != 'none'
        ? AppConfig.resolveUrl(rawAvatar)
        : (auth.user?.imageUrl ?? '');
    final country = (_remoteProfile['country'] as String?)?.trim() ?? '';
    final prefsMap = _remoteProfile['personalInstructionPrefs'];
    final advInstructions = prefsMap is Map
        ? ((prefsMap['advancedText'] as String?)?.trim() ?? '')
        : '';
    final hasCustomInstructions = advInstructions.isNotEmpty ||
        ((_remoteProfile['personalInstructions'] as String?)
                ?.trim()
                .isNotEmpty ??
            false);

    return Scaffold(
      appBar: AppBar(
        title: ElAppHeaderLockup(isArabic: strings.isAr, logoSize: 28),
        actions: [
          if (auth.isSignedIn)
            IconButton(
              tooltip: strings.isAr ? 'تعديل الملف الشخصي' : 'Edit Profile',
              icon: const Icon(Icons.edit_note_rounded),
              onPressed: _openQuickProfileEditor,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: [
          // ===================================================================
          // 1. TOP USER PROFILE CARD WITH QUICK-EDIT CONTROLS
          // ===================================================================
          GlassPanel(
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (auth.isSignedIn) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: _uploadingAvatar ? null : _pickAndUploadAvatar,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SizedBox(
                              width: 62,
                              height: 62,
                              child: _uploadingAvatar
                                  ? DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: colors.primaryCyan
                                            .withValues(alpha: 0.16),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Center(
                                        child: SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      ),
                                    )
                                  : ElMediaImage(
                                      imageUrl: resolvedAvatar.isNotEmpty
                                          ? resolvedAvatar
                                          : null,
                                      borderRadius: BorderRadius.circular(99),
                                      fallback: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: colors.primaryCyan
                                              .withValues(alpha: 0.16),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            auth.user!.initials,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 20,
                                              color: colors.primaryCyan,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                            Positioned(
                              bottom: -2,
                              right: -2,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: colors.primaryCyan,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.card,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 12,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _openQuickProfileEditor,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: BidiText(
                                      profileName.isNotEmpty
                                          ? profileName
                                          : 'Theologian',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 16,
                                    color: colors.primaryCyan,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                profileEmail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: colors.mutedForeground,
                                ),
                              ),
                              if (country.isNotEmpty ||
                                  hasCustomInstructions) ...[
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (country.isNotEmpty) country,
                                    if (hasCustomInstructions)
                                      (strings.isAr
                                          ? 'تعليمات ذكاء مخصصة نشطة'
                                          : 'Custom AI Instructions'),
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primaryCyan,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed:
                            _loadingProfile ? null : _openQuickProfileEditor,
                        icon: const Icon(Icons.tune_rounded, size: 16),
                        label: Text(
                          strings.isAr ? 'تعديل' : 'Edit',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      const ElAppAnimatedLogo(size: 46),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.guestModeTitle,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              strings.guestModeSubtitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.mutedForeground,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ElPrimaryButton(
                    label: strings.signIn,
                    icon: Icons.login_rounded,
                    useGradient: true,
                    onPressed: () => showClerkSignInSheet(context),
                  ),
                ],

                const SizedBox(height: 14),
                Divider(color: colors.border, height: 1),
                const SizedBox(height: 12),

                // 1-Tap Theme Mode Toggle right inside the top User Card
                SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: const Icon(Icons.brightness_auto_rounded, size: 16),
                      label: Text(strings.themeSystem),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode_outlined, size: 16),
                      label: Text(strings.themeLight),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode_outlined, size: 16),
                      label: Text(strings.themeDark),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (v) {
                    final next = v.first;
                    ref.read(appThemeModeProvider.notifier).setThemeMode(next);
                    if (auth.isSignedIn) {
                      final modeStr = switch (next) {
                        ThemeMode.light => 'light',
                        ThemeMode.dark => 'dark',
                        ThemeMode.system => 'system',
                      };
                      ref
                          .read(elAppApiClientProvider)
                          .saveProfile({'themeMode': modeStr})
                          .catchError((_) => const <String, dynamic>{});
                    }
                  },
                ),

                const SizedBox(height: 10),

                // 1-Tap Quick Profile Preference Pills
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _QuickPrefChip(
                      icon: Icons.language_rounded,
                      label: currentLang.nativeName,
                      onTap: _openLanguageQuickPicker,
                    ),
                    _QuickPrefChip(
                      icon: Icons.account_balance_outlined,
                      label: tradition.label(strings.isAr),
                      onTap: _openTraditionQuickPicker,
                    ),
                    _QuickPrefChip(
                      icon: Icons.menu_book_outlined,
                      label:
                          '${strings.isAr ? 'الترجمة' : 'Bible'}: $bibleVersion',
                      onTap: _openBibleVersionQuickPicker,
                    ),
                    _QuickPrefChip(
                      icon: Icons.record_voice_over_outlined,
                      label:
                          '${strings.isAr ? 'الخط والصوت' : 'Voice & Font'} (${(fontScale * 100).round()}%)',
                      onTap: _openVoiceAndFontQuickSheet,
                    ),
                    if (auth.isSignedIn)
                      _QuickPrefChip(
                        icon: Icons.auto_awesome_outlined,
                        label: strings.isAr
                            ? 'تعليماتي الشخصية للذكاء'
                            : 'AI Instructions & Details',
                        highlight: true,
                        onTap: _openQuickProfileEditor,
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ===================================================================
          // 2. ALL EL APP WORKSPACE SECTIONS & TOOLS
          // ===================================================================
          _SectionHeader(
            title: strings.isAr
                ? 'أقسام ومكتبات EL App'
                : 'EL App Sections & Study Tools',
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.local_library_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.isAr ? 'المكتبة اللاهوتية' : 'Book Library',
                  subtitle: strings.isAr
                      ? 'تصفح المراجع اللاهوتية وتحدث مع الكتب بالذكاء الاصطناعي'
                      : 'Read theological reference books & Chat with a Book',
                  badge: 'BOOKS',
                  onTap: () => _openExploreModule(0),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.article_rounded,
                  iconColor: colors.success,
                  title: strings.isAr
                      ? 'المقالات والدراسات'
                      : 'Theological Articles',
                  subtitle: strings.isAr
                      ? 'مقالات معمقة في اللاهوت، التاريخ، والدفاعيات'
                      : 'In-depth articles on scripture, history & theology',
                  onTap: () => _openExploreModule(1),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.manage_search_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.isAr
                      ? 'بحث النصوص الشامل'
                      : 'Universal Scripture Search',
                  subtitle: strings.isAr
                      ? 'بحث متزامن في الكتاب المقدس، القرآن، الحديث، والمكتبة'
                      : 'Search across Bible, Quran, Hadith & theological books',
                  onTap: () {
                    ref
                        .read(bibleSearchModeProvider.notifier)
                        .setSearchMode(true);
                    ref.read(activeTabProvider.notifier).selectTab(1);
                  },
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.balance_rounded,
                  iconColor: colors.warning,
                  title: strings.comparativeTheology,
                  subtitle: strings.isAr
                      ? 'دراسات مقارنة أكاديمية وموضوعية بين النصوص'
                      : 'Objective academic & textual comparative theology',
                  badge: 'NEW',
                  onTap: () {
                    ref
                        .read(studyComparativeModeProvider.notifier)
                        .setComparative(true);
                    ref.read(activeTabProvider.notifier).selectTab(2);
                  },
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.school_rounded,
                  iconColor: colors.success,
                  title: strings.personalBibleStudy,
                  subtitle: strings.isAr
                      ? 'دروس تفاعلية مخصصة، اختبارات فهم، وأمثلة عملية'
                      : 'Personalized AI lessons, comprehension quizzes & Q&A',
                  badge: 'AI',
                  onTap: () {
                    ref
                        .read(studyComparativeModeProvider.notifier)
                        .setComparative(false);
                    ref.read(activeTabProvider.notifier).selectTab(2);
                  },
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.music_note_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.isAr
                      ? 'استوديو الترانيم والموسيقى'
                      : 'Worship Music Studio',
                  subtitle: strings.isAr
                      ? 'تشغيل مستمر، ألبومات، كلمات، كوردات، وقوائم التشغيل'
                      : 'Continuous autoplay radio, albums, lyrics, chords & playlists',
                  onTap: () {
                    ref.read(activeTabProvider.notifier).selectTab(3);
                    ref
                        .read(audioDockControllerProvider.notifier)
                        .playOrToggleDedicatedMusic();
                  },
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.history_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.historyTitle,
                  subtitle: strings.isAr
                      ? 'استعرض أو استكمل محادثاتك السابقة'
                      : 'Browse, resume, or manage your saved conversations',
                  onTap: _openHistorySheet,
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.folder_special_rounded,
                  iconColor: colors.success,
                  title: strings.personalFilesTitle,
                  subtitle: strings.isAr
                      ? 'ارفع ملفات PDF و DOCX و TXT للبحث فيها داخل المحادثة'
                      : 'Upload PDF, DOCX & TXT notes for private AI RAG',
                  onTap: _openPersonalFilesSheet,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ===================================================================
          // 3. ALL ELAPP.AI WEBSITE PAGES & RESOURCES
          // ===================================================================
          _SectionHeader(
            title:
                strings.isAr ? 'صفحات موقع elapp.ai' : 'EL App Website Pages',
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.public_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.isAr
                      ? 'الصفحة الرئيسية للموقع'
                      : 'EL App Website Home',
                  subtitle: 'elapp.ai',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/'),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  iconColor: colors.primaryCyan,
                  title: strings.isAr ? 'عن تطبيق EL App' : 'About EL App',
                  subtitle: strings.isAr
                      ? 'الرؤية، المنهجية الأكاديمية، ومصادر البحث'
                      : 'Mission, theological methodology & research corpus',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/about'),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.integration_instructions_outlined,
                  iconColor: colors.success,
                  title: strings.isAr
                      ? 'واجهة المطورين وودجت المواقع (SDK)'
                      : 'Developer API & Widget SDK',
                  subtitle: strings.isAr
                      ? 'دليل تضمين EL App في موقعك أو تطبيقك'
                      : 'Embed EL App chat widget or integrate REST APIs',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/instructions'),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.insights_rounded,
                  iconColor: colors.warning,
                  title: strings.isAr
                      ? 'العرض والإحصائيات المباشرة'
                      : 'Live Platform Presentation',
                  subtitle: strings.isAr
                      ? 'نظرة تفاعلية على قدرات المنصة وإحصائياتها'
                      : 'Interactive platform showcase & live global stats',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/presentation'),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.privacy_tip_outlined,
                  iconColor: colors.mutedForeground,
                  title: strings.isAr ? 'سياسة الخصوصية' : 'Privacy Policy',
                  subtitle: 'elapp.ai/privacy',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/privacy'),
                ),
                Divider(height: 1, color: colors.border),
                _MenuTile(
                  icon: Icons.gavel_rounded,
                  iconColor: colors.mutedForeground,
                  title: strings.isAr ? 'شروط الاستخدام' : 'Terms of Use',
                  subtitle: 'elapp.ai/terms',
                  trailingIcon: Icons.open_in_new_rounded,
                  onTap: () => _openWebPage('/terms'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // ===================================================================
          // 4. IN-APP VERSION & UPDATES CARD
          // ===================================================================
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.system_update_rounded,
                        color: colors.primaryCyan,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          strings.isAr
                              ? 'إصدار التطبيق والتحديثات'
                              : 'App Version & Updates',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      StatusPill(
                        label: updateState.updateAvailable
                            ? (strings.isAr ? 'تحديث متاح' : 'Update Available')
                            : 'v${AppConfig.appVersion}+${AppConfig.appBuildNumber}',
                        color: updateState.updateAvailable
                            ? colors.warning
                            : colors.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (updateState.isFlexibleReadyToInstall ||
                      updateState.updateAvailable)
                    ElPrimaryButton(
                      useGradient: true,
                      isLoading: updateState.isDownloadingFlexible,
                      icon: Icons.download_rounded,
                      label: updateState.isFlexibleReadyToInstall
                          ? (strings.isAr
                              ? 'إعادة التشغيل لتثبيت التحديث'
                              : 'Restart to Finish Update')
                          : (strings.isAr
                              ? 'تحديث التطبيق الآن${updateState.latestVersion != null ? ' (v${updateState.latestVersion})' : ''}'
                              : 'Update Now${updateState.latestVersion != null ? ' (v${updateState.latestVersion})' : ''}'),
                      onPressed: () => ref
                          .read(appUpdateControllerProvider.notifier)
                          .triggerUpdate(),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: updateState.isManualChecking
                          ? null
                          : () async {
                              final found = await ref
                                  .read(appUpdateControllerProvider.notifier)
                                  .checkForUpdates(userInitiated: true);
                              if (!found && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      strings.isAr
                                          ? 'أنت تستخدم أحدث إصدار بالفعل (v${AppConfig.appVersion}).'
                                          : 'You are already on the latest version (v${AppConfig.appVersion}).',
                                    ),
                                  ),
                                );
                              }
                            },
                      icon: updateState.isManualChecking
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(
                        strings.isAr
                            ? 'التحقق من وجود تحديثات'
                            : 'Check for Updates',
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ===================================================================
          // 5. ACCOUNT SECURITY ACTIONS & VERSION BADGE
          // ===================================================================
          if (auth.isSignedIn) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: auth.isBusy
                  ? null
                  : () => ref.read(authControllerProvider.notifier).signOut(),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(strings.signOut),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: auth.isBusy ? null : _confirmAndDeleteAccount,
              icon: Icon(Icons.delete_forever_rounded, color: colors.danger),
              label: Text(
                strings.deleteAccount,
                style: TextStyle(
                  color: colors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],

          const SizedBox(height: 20),
          Text(
            '${AppConfig.appName} ${AppConfig.appVersionLabel} · ${AppConfig.bundleId}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: colors.mutedForeground.withValues(alpha: 0.75),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

class _QuickPrefChip extends StatelessWidget {
  const _QuickPrefChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          color: highlight
              ? colors.primaryCyan.withValues(alpha: 0.14)
              : colors.surfaceLow,
          border: Border.all(
            color: highlight
                ? colors.primaryCyan.withValues(alpha: 0.45)
                : colors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14.5,
              color: highlight ? colors.primaryCyan : colors.mutedForeground,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: highlight ? colors.primaryCyan : colors.foreground,
                ),
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: colors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.trailingIcon,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor, size: 21),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primaryCyan.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badge!,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: colors.primaryCyan,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: colors.mutedForeground,
        ),
      ),
      trailing: Icon(
        trailingIcon ?? Icons.chevron_right_rounded,
        size: 19,
        color: colors.mutedForeground,
      ),
      onTap: onTap,
    );
  }
}

/// Comprehensive Quick Profile Editor Sheet allowing 1-place editing of all
/// `elapp.ai` profile fields (`name`, `country`, `mobile`, `age`, `sex`,
/// `birthDate`, `theologicalTradition`, `activePersona`, `preferredBibleVersion`,
/// `interfaceLanguage`, `personalInstructions`, and profile photo).
class _QuickProfileEditorSheet extends ConsumerStatefulWidget {
  const _QuickProfileEditorSheet({
    required this.initialProfile,
    required this.fallbackName,
    required this.onChangeAvatarTap,
  });

  final Map<String, dynamic> initialProfile;
  final String fallbackName;
  final Future<void> Function() onChangeAvatarTap;

  @override
  ConsumerState<_QuickProfileEditorSheet> createState() =>
      _QuickProfileEditorSheetState();
}

class _QuickProfileEditorSheetState
    extends ConsumerState<_QuickProfileEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _ageCtrl;
  late final TextEditingController _birthDateCtrl;
  late final TextEditingController _instructionsCtrl;

  late String _sex;
  late String _persona;
  late TheologicalTradition _tradition;
  late String _bibleVersion;
  late AppLanguage _language;
  bool _saving = false;

  static const _personas = <({String id, String en, String ar})>[
    (id: 'theologian', en: 'Theologian', ar: 'لاهوتي أكاديمي'),
    (id: 'apologist', en: 'Apologist', ar: 'باحث دفاعيات'),
    (id: 'pastor', en: 'Pastoral Guide', ar: 'مرشد رعوي'),
    (id: 'historian', en: 'Church Historian', ar: 'مؤرخ كنسي'),
    (id: 'scholar', en: 'Biblical Languages Scholar', ar: 'باحث لغات كتابية'),
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.initialProfile;
    final rawName = (p['name'] as String?)?.trim() ?? '';
    final initName = (rawName.isNotEmpty && rawName != 'Guest')
        ? rawName
        : widget.fallbackName;
    _nameCtrl = TextEditingController(text: initName);
    _countryCtrl = TextEditingController(
      text: (p['country'] as String?)?.trim() ?? '',
    );
    _mobileCtrl = TextEditingController(
      text: (p['mobile'] as String?)?.trim() ?? '',
    );
    _ageCtrl = TextEditingController(
      text: p['age'] != null ? '${p['age']}' : '',
    );
    _birthDateCtrl = TextEditingController(
      text: (p['birthDate'] as String?)?.trim() ?? '',
    );
    final prefsMap = p['personalInstructionPrefs'];
    final advText = prefsMap is Map
        ? ((prefsMap['advancedText'] as String?) ?? '')
        : '';
    _instructionsCtrl = TextEditingController(
      text: advText.isNotEmpty
          ? advText
          : ((p['personalInstructions'] as String?) ?? ''),
    );

    final rawSex = (p['sex'] as String?)?.trim() ?? '';
    _sex = const ['', 'male', 'female'].contains(rawSex) ? rawSex : '';

    final rawPersona = (p['activePersona'] as String?)?.trim() ?? 'theologian';
    _persona = _personas.any((e) => e.id == rawPersona)
        ? rawPersona
        : 'theologian';

    _tradition = TheologicalTradition.fromApi(
      (p['theologicalTradition'] as String?) ??
          ref.read(chatControllerProvider).tradition.apiValue,
    );
    _language = ref.read(appLanguageProvider);
    _bibleVersion = (p['preferredBibleVersion'] as String?) ??
        ref.read(bibleControllerProvider).version;
    final validVersions = bibleVersionsForLanguage(
      _language,
      ensureIncludedCode: _bibleVersion,
    );
    if (!validVersions.any((v) => v.code == _bibleVersion)) {
      _bibleVersion = validVersions.first.code;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countryCtrl.dispose();
    _mobileCtrl.dispose();
    _ageCtrl.dispose();
    _birthDateCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final initial =
        DateTime.tryParse(_birthDateCtrl.text.trim()) ?? DateTime(1995, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      final iso =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() => _birthDateCtrl.text = iso);
    }
  }

  Future<void> _saveAll() async {
    setState(() => _saving = true);
    final api = ref.read(elAppApiClientProvider);
    final parsedAge = int.tryParse(_ageCtrl.text.trim());

    final profilePayload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'country': _countryCtrl.text.trim(),
      'mobile': _mobileCtrl.text.trim(),
      'age': parsedAge,
      'sex': _sex,
      'birthDate': _birthDateCtrl.text.trim().isEmpty
          ? null
          : _birthDateCtrl.text.trim(),
      'theologicalTradition': _tradition.apiValue,
      'activePersona': _persona,
      'personalInstructions': _instructionsCtrl.text.trim(),
    };

    try {
      await Future.wait([
        api.saveProfile(profilePayload),
        api.savePreferences({
          'theologicalTradition': _tradition.apiValue,
          'preferredBibleVersion': _bibleVersion,
          'interfaceLanguage': _language.code,
          'rememberLanguage': true,
          if (_countryCtrl.text.trim().isNotEmpty)
            'countryName': _countryCtrl.text.trim(),
        }),
      ]);

      await ref.read(chatControllerProvider.notifier).setTradition(_tradition);
      await ref.read(appLanguageProvider.notifier).setLanguage(_language);
      ref.read(bibleControllerProvider.notifier).selectVersion(_bibleVersion);

      if (mounted) {
        Navigator.of(context).pop({
          ...profilePayload,
          'preferredBibleVersion': _bibleVersion,
          'interfaceLanguage': _language.code,
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final availableVersions = bibleVersionsForLanguage(
      _language,
      ensureIncludedCode: _bibleVersion,
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.88,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isAr ? 'تعديل الملف الشخصي السريع' : 'Quick Edit Profile',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await widget.onChangeAvatarTap();
                    },
                    icon: const Icon(Icons.camera_alt_outlined, size: 17),
                    label: Text(isAr ? 'تغيير الصورة' : 'Change Photo'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.border),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: isAr ? 'الاسم الكامل / اللقب' : 'Display Name',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _countryCtrl,
                          decoration: InputDecoration(
                            labelText: isAr ? 'الدولة' : 'Country',
                            prefixIcon: const Icon(Icons.location_on_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: isAr ? 'رقم الجوال' : 'Mobile Phone',
                            prefixIcon: const Icon(Icons.phone_outlined),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ageCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: isAr ? 'العمر' : 'Age',
                            prefixIcon: const Icon(Icons.cake_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _sex,
                          decoration: InputDecoration(
                            labelText: isAr ? 'الجنس' : 'Gender',
                          ),
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(isAr ? 'غير محدد' : 'Unspecified'),
                            ),
                            DropdownMenuItem(
                              value: 'male',
                              child: Text(isAr ? 'ذكر' : 'Male'),
                            ),
                            DropdownMenuItem(
                              value: 'female',
                              child: Text(isAr ? 'أنثى' : 'Female'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _sex = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _birthDateCtrl,
                    readOnly: true,
                    onTap: _pickBirthDate,
                    decoration: InputDecoration(
                      labelText:
                          isAr ? 'تاريخ الميلاد (YYYY-MM-DD)' : 'Birth Date',
                      prefixIcon: const Icon(Icons.calendar_today_outlined),
                      suffixIcon: _birthDateCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () =>
                                  setState(() => _birthDateCtrl.clear()),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<TheologicalTradition>(
                    initialValue: _tradition,
                    decoration: InputDecoration(
                      labelText: strings.traditionLabel,
                      prefixIcon: const Icon(Icons.account_balance_outlined),
                    ),
                    items: [
                      for (final t in TheologicalTradition.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t.label(isAr)),
                        ),
                    ],
                    onChanged: (t) {
                      if (t != null) setState(() => _tradition = t);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _persona,
                    decoration: InputDecoration(
                      labelText: isAr ? 'شخصية المساعد الذكي' : 'AI Persona',
                      prefixIcon: const Icon(Icons.psychology_outlined),
                    ),
                    items: [
                      for (final p in _personas)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(isAr ? p.ar : p.en),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _persona = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('ed_bible_${_bibleVersion}_${_language.code}'),
                    initialValue: _bibleVersion,
                    decoration: InputDecoration(
                      labelText: strings.preferredBibleLabel,
                      prefixIcon: const Icon(Icons.menu_book_outlined),
                    ),
                    items: [
                      for (final v in availableVersions)
                        DropdownMenuItem(
                          value: v.code,
                          child: Text(v.label),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _bibleVersion = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<AppLanguage>(
                    initialValue: _language,
                    decoration: InputDecoration(
                      labelText: strings.languageLabel,
                      prefixIcon: const Icon(Icons.language_rounded),
                    ),
                    items: [
                      for (final lang in AppLanguage.values)
                        DropdownMenuItem(
                          value: lang,
                          child: Text(
                            '${lang.nativeName} (${lang.englishName})',
                          ),
                        ),
                    ],
                    onChanged: (l) {
                      if (l != null) {
                        setState(() {
                          _language = l;
                          final nextList = bibleVersionsForLanguage(
                            l,
                            ensureIncludedCode: _bibleVersion,
                          );
                          if (!nextList.any((v) => v.code == _bibleVersion)) {
                            _bibleVersion = nextList.first.code;
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _instructionsCtrl,
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      labelText: strings.personalAiInstructionsTitle,
                      hintText: strings.personalAiInstructionsHint,
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: ElPrimaryButton(
                label: strings.saveProfile,
                icon: Icons.check_circle_outline_rounded,
                isLoading: _saving,
                useGradient: true,
                onPressed: _saveAll,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedHistorySheet extends ConsumerWidget {
  const _SavedHistorySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final chatState = ref.watch(chatControllerProvider);
    final chatCtrl = ref.read(chatControllerProvider.notifier);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    strings.historyTitle,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: chatCtrl.refreshHistory,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: chatState.isLoadingHistory
                  ? const Center(child: CircularProgressIndicator())
                  : chatState.history.isEmpty
                      ? Center(
                          child: Text(
                            strings.noHistory,
                            style: TextStyle(color: colors.mutedForeground),
                          ),
                        )
                      : ListView.separated(
                          itemCount: chatState.history.length,
                          separatorBuilder: (_, __) =>
                              Divider(height: 1, color: colors.border),
                          itemBuilder: (context, index) {
                            final item = chatState.history[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: colors.primaryCyan,
                              ),
                              title: BidiText(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: colors.danger,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    chatCtrl.deleteConversation(item.id),
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                chatCtrl.loadConversation(item.id);
                                ref.read(activeTabProvider.notifier).selectTab(0);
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

class _PersonalFilesSheet extends ConsumerStatefulWidget {
  const _PersonalFilesSheet();

  @override
  ConsumerState<_PersonalFilesSheet> createState() =>
      _PersonalFilesSheetState();
}

class _PersonalFilesSheetState extends ConsumerState<_PersonalFilesSheet> {
  List<Map<String, dynamic>> _files = const [];
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final docs = await ref.read(elAppApiClientProvider).fetchPersonalFiles();
      if (mounted) {
        setState(() {
          _files = docs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx', 'txt', 'md'],
    );
    if (files.isEmpty) return;

    final picked = files.first;
    final Uint8List bytes = await picked.xFile.readAsBytes();
    if (bytes.isEmpty) return;

    setState(() => _uploading = true);
    try {
      await ref.read(elAppApiClientProvider).uploadPersonalFile(
            fileName: picked.name,
            bytes: bytes,
          );
      await _load();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    strings.personalFilesTitle,
                    style: const TextStyle(
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _uploading ? null : _upload,
                  icon: _uploading
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text(strings.uploadDocument),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _files.isEmpty
                      ? Center(
                          child: Text(
                            strings.isAr
                                ? 'ارفع ملفات PDF أو DOCX أو TXT لاستخدامها كمراجع خاصة في محادثاتك.'
                                : 'Upload PDF, DOCX, or TXT notes to query them inside AI Chat.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.mutedForeground),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _files.length,
                          itemBuilder: (context, index) {
                            final doc = _files[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.description_outlined,
                                color: colors.primaryCyan,
                              ),
                              title: Text(
                                (doc['title'] as String?) ??
                                    (doc['file_name'] as String?) ??
                                    'Document',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: colors.danger,
                                ),
                                onPressed: () async {
                                  final id = '${doc['id'] ?? ''}';
                                  if (id.isEmpty) return;
                                  await ref
                                      .read(elAppApiClientProvider)
                                      .deletePersonalFile(id);
                                  await _load();
                                },
                              ),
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
