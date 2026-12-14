import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/update/app_update_controller.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../auth/sign_in_sheet.dart';
import '../bible/bible_books_data.dart';
import '../bible/bible_controller.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_models.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  List<Map<String, dynamic>> _personalFiles = const [];
  bool _loadingFiles = false;
  bool _uploadingFile = false;

  final _displayNameCtrl = TextEditingController();
  final _personalInstructionsCtrl = TextEditingController();
  bool _loadingProfile = false;
  bool _savingProfile = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadSignedInData);
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _personalInstructionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSignedInData() async {
    await Future.wait([
      _loadPersonalFilesIfSignedIn(),
      _loadProfileIfSignedIn(),
    ]);
  }

  Future<void> _loadProfileIfSignedIn() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) return;
    setState(() => _loadingProfile = true);
    try {
      final profile = await ref.read(elAppApiClientProvider).fetchProfile();
      if (mounted) {
        final name = (profile['name'] as String?) ?? '';
        final prefsMap = profile['personalInstructionPrefs'];
        final advText = prefsMap is Map
            ? ((prefsMap['advancedText'] as String?) ?? '')
            : '';
        final instructions = advText.isNotEmpty
            ? advText
            : ((profile['personalInstructions'] as String?) ?? '');
        _displayNameCtrl.text = name == 'Guest' ? '' : name;
        _personalInstructionsCtrl.text = instructions;
        setState(() => _loadingProfile = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _saveProfileAndMemory() async {
    if (_savingProfile) return;
    final strings = ref.read(appStringsProvider);
    setState(() => _savingProfile = true);
    try {
      await ref.read(elAppApiClientProvider).saveProfile({
        'name': _displayNameCtrl.text.trim(),
        'personalInstructions': _personalInstructionsCtrl.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.isAr
                  ? 'تم حفظ تفضيلاتك الشخصية بنجاح.'
                  : 'Personal AI preferences saved.',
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
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _loadPersonalFilesIfSignedIn() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) return;
    setState(() => _loadingFiles = true);
    try {
      final docs = await ref.read(elAppApiClientProvider).fetchPersonalFiles();
      if (mounted) {
        setState(() {
          _personalFiles = docs;
          _loadingFiles = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingFiles = false);
    }
  }

  Future<void> _uploadPersonalDocument() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx', 'txt', 'md'],
    );
    if (files.isEmpty) return;

    final picked = files.first;
    final Uint8List bytes = await picked.xFile.readAsBytes();
    if (bytes.isEmpty) return;

    setState(() => _uploadingFile = true);
    try {
      await ref.read(elAppApiClientProvider).uploadPersonalFile(
            fileName: picked.name,
            bytes: bytes,
          );
      await _loadPersonalFilesIfSignedIn();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingFile = false);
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
        await ref.read(authControllerProvider.notifier).deleteAccountPermanently();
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
    final ttsVoice = ref.watch(ttsVoiceProvider);
    final fontScale = ref.watch(readingFontScaleProvider);
    final updateState = ref.watch(appUpdateControllerProvider);
    final availableBibleVersions = bibleVersionsForLanguage(
      currentLang,
      ensureIncludedCode: bibleVersion,
    );

    ref.listen(authControllerProvider, (prev, next) {
      if ((prev?.isSignedIn ?? false) == false && next.isSignedIn) {
        _loadSignedInData();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: ElAppHeaderLockup(isArabic: strings.isAr, logoSize: 30),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          // 1. Clerk Identity / Guest Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: auth.isSignedIn
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor:
                                  colors.primaryCyan.withValues(alpha: 0.16),
                              child: Text(
                                auth.user!.initials,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: colors.primaryCyan,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    auth.user!.displayName,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    auth.user!.email,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: 'Clerk',
                              icon: Icons.verified_rounded,
                              color: colors.success,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: auth.isBusy
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .signOut(),
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: Text(strings.signOut),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                                  const SizedBox(height: 4),
                                  Text(
                                    strings.guestModeSubtitle,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.mutedForeground,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ElPrimaryButton(
                          label: strings.signIn,
                          icon: Icons.login_rounded,
                          useGradient: true,
                          onPressed: () => showClerkSignInSheet(context),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 16),

          // 2. Appearance & Language
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    strings.appearanceTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_rounded, size: 17),
                        label: Text(strings.themeSystem),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined, size: 17),
                        label: Text(strings.themeLight),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined, size: 17),
                        label: Text(strings.themeDark),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (v) => ref
                        .read(appThemeModeProvider.notifier)
                        .setThemeMode(v.first),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<AppLanguage>(
                    key: ValueKey('lang_${currentLang.code}'),
                    initialValue: currentLang,
                    decoration: InputDecoration(
                      labelText: strings.languageLabel,
                      prefixIcon: const Icon(Icons.language_rounded),
                    ),
                    items: [
                      for (final lang in AppLanguage.values)
                        DropdownMenuItem(
                          value: lang,
                          child: Text('${lang.nativeName} (${lang.englishName})'),
                        ),
                    ],
                    onChanged: (lang) async {
                      if (lang == null) return;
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
                  const SizedBox(height: 14),
                  DropdownButtonFormField<TheologicalTradition>(
                    key: ValueKey('trad_${tradition.apiValue}_${strings.isAr}'),
                    initialValue: tradition,
                    decoration: InputDecoration(
                      labelText: strings.traditionLabel,
                      prefixIcon: const Icon(Icons.account_balance_outlined),
                    ),
                    items: [
                      for (final t in TheologicalTradition.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t.label(strings.isAr)),
                        ),
                    ],
                    onChanged: (t) {
                      if (t != null) {
                        ref.read(chatControllerProvider.notifier).setTradition(t);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey('bible_${bibleVersion}_${currentLang.code}'),
                    initialValue: bibleVersion,
                    decoration: InputDecoration(
                      labelText: strings.preferredBibleLabel,
                      prefixIcon: const Icon(Icons.menu_book_outlined),
                    ),
                    items: [
                      for (final v in availableBibleVersions)
                        DropdownMenuItem(
                          value: v.code,
                          child: Text(v.label),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(bibleControllerProvider.notifier).selectVersion(v);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<TtsVoiceProfile>(
                    key: ValueKey('voice_${ttsVoice.id}_${strings.isAr}'),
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
            ),
          ),

          // 3. App Version & In-App Update Card
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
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
                            fontSize: 16,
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
                  const SizedBox(height: 8),
                  Text(
                    strings.isAr
                        ? 'الإصدار المثبّت حالياً: v${AppConfig.appVersion} (بناء ${AppConfig.appBuildNumber})'
                        : 'Installed version: v${AppConfig.appVersion} (Build ${AppConfig.appBuildNumber})',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.mutedForeground,
                    ),
                  ),
                  if (updateState.updateAvailable &&
                      updateState.releaseNotes(strings.isAr) != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      updateState.releaseNotes(strings.isAr)!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: colors.foreground,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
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

          // 4. Personal AI Instructions & Profile Memory + Personal Files RAG
          if (auth.isSignedIn) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.psychology_outlined,
                          color: colors.primaryCyan,
                          size: 21,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            strings.personalAiInstructionsTitle,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_loadingProfile)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      TextField(
                        controller: _displayNameCtrl,
                        decoration: InputDecoration(
                          labelText:
                              strings.isAr ? 'الاسم المعروض' : 'Display Name',
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _personalInstructionsCtrl,
                        minLines: 3,
                        maxLines: 5,
                        decoration: InputDecoration(
                          alignLabelWithHint: true,
                          hintText: strings.personalAiInstructionsHint,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElPrimaryButton(
                        useGradient: true,
                        isLoading: _savingProfile,
                        icon: Icons.save_outlined,
                        label: strings.saveProfile,
                        onPressed: _saveProfileAndMemory,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.personalFilesTitle,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed:
                              _uploadingFile ? null : _uploadPersonalDocument,
                          icon: _uploadingFile
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.upload_file_rounded, size: 18),
                          label: Text(strings.uploadDocument),
                        ),
                      ],
                    ),
                    if (_loadingFiles)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_personalFiles.isEmpty)
                      Text(
                        strings.isAr
                            ? 'ارفع ملفات PDF أو DOCX أو TXT لاستخدامها كمراجع خاصة في محادثاتك.'
                            : 'Upload PDF, DOCX, or TXT notes to query them inside AI Chat.',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.mutedForeground,
                        ),
                      )
                    else
                      for (final doc in _personalFiles)
                        ListTile(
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
                              await _loadPersonalFilesIfSignedIn();
                            },
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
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
          const SizedBox(height: 22),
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
