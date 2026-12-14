import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/l10n/html_content_normalizer.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/el_media_image.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../auth/sign_in_sheet.dart';
import '../explore/audio_dock_controller.dart';
import 'biblical_characters_data.dart';
import 'chat_controller.dart';
import 'chat_models.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send([String? preset]) {
    final text = preset ?? _inputController.text;
    if (text.trim().isEmpty) return;
    if (preset == null) _inputController.clear();
    FocusScope.of(context).unfocus();
    ref.read(chatControllerProvider.notifier).sendPrompt(text);
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _showCitationLookupSheet(String citation) async {
    final lang = ref.read(appLanguageProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _CitationLookupSheet(
        citation: citation,
        language: lang,
      ),
    );
  }

  void _showCharacterPicker() {
    final currentIds = ref.read(chatControllerProvider).selectedCharacterIds;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BiblicalCharacterPickerSheet(
        initialSelectedIds: currentIds,
        onApply: (ids) {
          ref.read(chatControllerProvider.notifier).setCharacters(ids);
        },
      ),
    );
  }

  void _showRelatedVideosSheet({
    required ChatMessage message,
    String? userQuestion,
  }) {
    final plainAnswer = HtmlContentNormalizer.toPlainText(message.content);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RelatedVideosSheet(
        question: userQuestion ?? '',
        answerPlain: plainAnswer,
        messageId: message.id,
      ),
    );
  }

  void _showTraditionPicker() {
    final isAr = ref.read(appStringsProvider).isAr;
    final current = ref.read(chatControllerProvider).tradition;
    final colors = context.elColors;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ref.read(appStringsProvider).traditionLabel,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in TheologicalTradition.values)
                        ListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          leading: Icon(
                            t == current
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: t == current
                                ? colors.primaryCyan
                                : colors.mutedForeground,
                          ),
                          title: Text(
                            t.label(isAr),
                            style: TextStyle(
                              fontWeight: t == current
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          onTap: () {
                            ref
                                .read(chatControllerProvider.notifier)
                                .setTradition(t);
                            Navigator.of(ctx).pop();
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _resolveComposerHint(ChatWorkspaceState chatState, AppStrings strings) {
    final lang = strings.language;
    if (chatState.isBookMode) {
      final bookTitle = chatState.activeBook!.localizedTitle(lang);
      return strings.isAr
          ? 'اسأل في كتاب "$bookTitle"...'
          : 'Ask about "$bookTitle"...';
    }
    if (chatState.hasActiveCharacters) {
      if (chatState.isMultiCharacter && chatState.focusedCharacterId != null) {
        final focused = findBiblicalCharacter(chatState.focusedCharacterId);
        if (focused != null) {
          final name = focused.displayName(lang);
          return strings.isAr ? 'وجّه سؤالك إلى $name...' : 'Ask $name...';
        }
      }
      final names = chatState.selectedCharacterIds
          .map(findBiblicalCharacter)
          .whereType<BiblicalCharacterMeta>()
          .map((c) => c.displayName(lang))
          .toList();
      if (names.isNotEmpty) {
        final joined = names.join(strings.isAr ? '، ' : ', ');
        return strings.isAr ? 'حاور $joined...' : 'Message $joined...';
      }
    }
    return strings.askPlaceholder;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final chatState = ref.watch(chatControllerProvider);
    final fontScale = ref.watch(readingFontScaleProvider);

    return Scaffold(
      key: _scaffoldKey,
      drawer: _HistoryDrawer(onSelectConversation: (id) {
        Navigator.of(context).pop();
        ref.read(chatControllerProvider.notifier).loadConversation(id);
      }),
      appBar: AppBar(
        leading: IconButton(
          tooltip: strings.historyTitle,
          icon: const Icon(Icons.menu_rounded),
          onPressed: () {
            ref.read(chatControllerProvider.notifier).refreshHistory();
            _scaffoldKey.currentState?.openDrawer();
          },
        ),
        title: ElAppHeaderLockup(isArabic: strings.isAr, logoSize: 32),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: StatusPill(
              label: chatState.tradition.label(strings.isAr),
              icon: Icons.tune_rounded,
              onTap: _showTraditionPicker,
            ),
          ),
          IconButton(
            tooltip: strings.newChat,
            icon: const Icon(Icons.edit_square, size: 20),
            onPressed: chatState.isStreaming
                ? null
                : () => ref.read(chatControllerProvider.notifier).startNewChat(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (chatState.isBookMode)
            _ActiveBookModeBanner(
              book: chatState.activeBook!,
              language: strings.language,
              onChangeBook: () {
                ref.read(activeTabProvider.notifier).selectTab(3);
              },
              onExit: chatState.isStreaming
                  ? null
                  : () =>
                      ref.read(chatControllerProvider.notifier).exitBookMode(),
            )
          else if (chatState.hasActiveCharacters)
            _ActiveCharacterModeBanner(
              characterIds: chatState.selectedCharacterIds,
              focusedCharacterId: chatState.focusedCharacterId,
              language: strings.language,
              onOpenPicker: _showCharacterPicker,
              onToggleFocus: (id) => ref
                  .read(chatControllerProvider.notifier)
                  .toggleFocusedCharacter(id),
              onExit: chatState.isStreaming
                  ? null
                  : () => ref
                      .read(chatControllerProvider.notifier)
                      .clearCharacters(),
            ),
          if (chatState.errorMessage != null)
            Container(
              width: double.infinity,
              color: colors.danger.withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Text(
                chatState.errorMessage!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: chatState.messages.isEmpty
                ? _HeroEmptyState(
                    onSelectPrompt: _send,
                    onOpenCharacters: _showCharacterPicker,
                  )
                : MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(fontScale),
                    ),
                    child: ListView.separated(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      itemCount: chatState.messages.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final msg = chatState.messages[index];
                        String? prevQuestion;
                        if (!msg.isUser && index > 0) {
                          for (var i = index - 1; i >= 0; i--) {
                            if (chatState.messages[i].isUser) {
                              prevQuestion = chatState.messages[i].content;
                              break;
                            }
                          }
                        }
                        return _ChatMessageTile(
                          message: msg,
                          activePersonaFallback: chatState.personaApiValue,
                          previousUserQuestion: prevQuestion,
                          fallbackRtl: strings.language.isRtl,
                          onTapCitation: _showCitationLookupSheet,
                          onTapFollowUp: chatState.isStreaming ? null : _send,
                          onTapRelatedVideos: () => _showRelatedVideosSheet(
                            message: msg,
                            userQuestion: prevQuestion,
                          ),
                        );
                      },
                    ),
                  ),
          ),
          _ComposerBar(
            controller: _inputController,
            hintText: _resolveComposerHint(chatState, strings),
            isStreaming: chatState.isStreaming,
            selectedCharacterIds: chatState.selectedCharacterIds,
            isBookMode: chatState.isBookMode,
            onOpenCharacters: _showCharacterPicker,
            onSend: () => _send(),
          ),
        ],
      ),
    );
  }
}

class _ActiveCharacterModeBanner extends StatelessWidget {
  const _ActiveCharacterModeBanner({
    required this.characterIds,
    required this.focusedCharacterId,
    required this.language,
    required this.onOpenPicker,
    required this.onToggleFocus,
    required this.onExit,
  });

  final List<String> characterIds;
  final String? focusedCharacterId;
  final AppLanguage language;
  final VoidCallback onOpenPicker;
  final void Function(String id) onToggleFocus;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final isAr = language == AppLanguage.ar;
    final chars = characterIds
        .map(findBiblicalCharacter)
        .whereType<BiblicalCharacterMeta>()
        .toList();
    if (chars.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.primaryCyan.withValues(alpha: colors.isDark ? 0.10 : 0.07),
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          if (chars.length == 1) ...[
            BiblicalCharacterAvatar(
              character: chars.first,
              size: 28,
              highlightBorder: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: onOpenPicker,
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chars.first.displayName(language),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: colors.foreground,
                      ),
                    ),
                    Text(
                      chars.first.displayDescription(language),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in chars)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => onToggleFocus(c.id),
                          child: Container(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              4,
                              3,
                              9,
                              3,
                            ),
                            decoration: BoxDecoration(
                              color: focusedCharacterId == c.id
                                  ? colors.primaryCyan.withValues(alpha: 0.22)
                                  : colors.card,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: focusedCharacterId == c.id
                                    ? colors.primaryCyan
                                    : colors.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                BiblicalCharacterAvatar(
                                  character: c,
                                  size: 22,
                                  highlightBorder: focusedCharacterId == c.id,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  c.displayName(language),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: focusedCharacterId == c.id
                                        ? colors.primaryCyan
                                        : colors.foreground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onOpenPicker,
            child: Text(
              isAr ? 'تغيير' : 'Change',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.primaryCyan,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: isAr ? 'إنهاء وضع الشخصية' : 'Exit character mode',
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.mutedForeground,
            ),
            onPressed: onExit,
          ),
        ],
      ),
    );
  }
}

class _ActiveBookModeBanner extends StatelessWidget {
  const _ActiveBookModeBanner({
    required this.book,
    required this.language,
    required this.onChangeBook,
    required this.onExit,
  });

  final ActiveBookContext book;
  final AppLanguage language;
  final VoidCallback onChangeBook;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final isAr = language == AppLanguage.ar;
    final title = book.localizedTitle(language);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.primaryCyan.withValues(alpha: colors.isDark ? 0.11 : 0.08),
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            height: 36,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: ElBookCoverArtwork(
                title: title,
                author: book.author,
                coverUrl: book.coverUrl,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.menu_book_rounded,
                      size: 12,
                      color: colors.primaryCyan,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isAr ? 'محادثة مع كتاب' : 'Book Chat Mode',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: colors.primaryCyan,
                      ),
                    ),
                  ],
                ),
                BidiText(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onChangeBook,
            child: Text(
              isAr ? 'تغيير الكتاب' : 'Change',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.primaryCyan,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: isAr ? 'إنهاء محادثة الكتاب' : 'Exit Book Mode',
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.mutedForeground,
            ),
            onPressed: onExit,
          ),
        ],
      ),
    );
  }
}

class _HeroEmptyState extends ConsumerWidget {
  const _HeroEmptyState({
    required this.onSelectPrompt,
    required this.onOpenCharacters,
  });

  final void Function(String prompt) onSelectPrompt;
  final VoidCallback onOpenCharacters;

  List<String> _contextualPrompts(
    ChatWorkspaceState chatState,
    AppStrings strings,
  ) {
    final isAr = strings.isAr;
    final lang = strings.language;
    if (chatState.isBookMode) {
      final bookTitle = chatState.activeBook!.localizedTitle(lang);
      return isAr
          ? [
              'لخّص الأطروحة الرئيسية والأفكار المحورية في كتاب "$bookTitle"',
              'ما أهم الحجج والشواهد الكتابية التي يطرحها المؤلف؟',
              'اشرح أبرز المفاهيم اللاهوتية الواردة في فصول هذا الكتاب',
              'ما الدروس والتطبيقات العملية التي يمكن استخلاصها من الكتاب؟',
            ]
          : [
              'Summarize the central thesis and core chapters of "$bookTitle"',
              'What are the strongest arguments and scripture references in this book?',
              'Explain the key theological concepts discussed by the author',
              'What practical takeaways does this book offer for readers today?',
            ];
    }

    if (chatState.hasActiveCharacters) {
      final first = findBiblicalCharacter(chatState.selectedCharacterIds.first);
      if (first != null) {
        final name = first.displayName(lang);
        if (chatState.isMultiCharacter) {
          return isAr
              ? [
                  'كيف ينظر كل منكم إلى مفهوم الإيمان والعهد من واقع تجربته؟',
                  'ما الرسالة الجوهرية التي تودون نقلها للقارئ المعاصر؟',
                  'اشرحوا كيف تتكامل شهادتكم التاريخية والكتابية معاً',
                ]
              : [
                  'How does each of you understand covenant and faithfulness from your perspective?',
                  'What core message would each of you emphasize to a seeker today?',
                  'How do your historical testimonies complement one another?',
                ];
        }
        return isAr
            ? [
                'عرّفني بنفسك وبأهم المحطات في رسالتك يا $name',
                'ما الفكرة اللاهوتية المحورية في النصوص المرتبطة بك؟',
                'ما النصيحة التي تقدمها لمن يمر بتجربة شك أو ضيق؟',
              ]
            : [
                'Introduce your life, calling, and historical context, $name',
                'What is the central theological theme in the writings linked to you?',
                'What wisdom would you share with someone facing trials or questions?',
              ];
      }
    }

    return strings.promptSuggestions;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final auth = ref.watch(authControllerProvider);
    final chatState = ref.watch(chatControllerProvider);
    final prompts = _contextualPrompts(chatState, strings);

    final showcaseChars = kShowcaseCharacterIds
        .map(findBiblicalCharacter)
        .whereType<BiblicalCharacterMeta>()
        .toList();

    return Container(
      decoration: BoxDecoration(gradient: colors.subtleHeroGlow),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          if (chatState.isBookMode) ...[
            Center(
              child: SizedBox(
                width: 96,
                height: 136,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ElBookCoverArtwork(
                    title: chatState.activeBook!.localizedTitle(strings.language),
                    author: chatState.activeBook!.author,
                    category: chatState.activeBook!.category,
                    coverUrl: chatState.activeBook!.coverUrl,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            BidiText(
              chatState.activeBook!.localizedTitle(strings.language),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.isAr
                  ? 'إجابات موثقة مباشرة من فصول ومقاطع هذا الكتاب'
                  : 'Answers grounded directly in passages from this book',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: colors.mutedForeground,
              ),
            ),
          ] else if (chatState.hasActiveCharacters) ...[
            Center(
              child: Wrap(
                spacing: -8,
                alignment: WrapAlignment.center,
                children: [
                  for (final id in chatState.selectedCharacterIds)
                    if (findBiblicalCharacter(id) case final char?)
                      BiblicalCharacterAvatar(
                        character: char,
                        size: 64,
                        highlightBorder: true,
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              chatState.selectedCharacterIds
                  .map(findBiblicalCharacter)
                  .whereType<BiblicalCharacterMeta>()
                  .map((c) => c.displayName(strings.language))
                  .join(strings.isAr ? ' • ' : ' • '),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 6),
            if (chatState.selectedCharacterIds.length == 1)
              Text(
                findBiblicalCharacter(chatState.selectedCharacterIds.first)
                        ?.displayDescription(strings.language) ??
                    '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: colors.mutedForeground,
                  height: 1.4,
                ),
              )
            else
              Text(
                strings.isAr
                    ? 'حوار جماعي متعدد الشخصيات — اضغط على اسم أي شخصية بالأعلى لتوجيه السؤال إليها'
                    : 'Multi-character dialogue — tap any character above to address them directly',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: colors.mutedForeground,
                  height: 1.4,
                ),
              ),
          ] else ...[
            const Center(
              child: ElAppAnimatedLogo(size: 80),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'EL ',
                    style: TextStyle(
                      fontSize: 33,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                      color: colors.foreground,
                    ),
                  ),
                  const BrandGradientText(
                    'App',
                    style: TextStyle(
                      fontSize: 33,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.heroSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: colors.mutedForeground,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            // Clean single-line Biblical Character Selector Showcase Card (matches web UX without clutter)
            GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              borderRadius: 16,
              blurSigma: 0,
              backgroundColor: colors.card,
              borderColor: colors.primaryCyan.withValues(alpha: 0.28),
              onTap: onOpenCharacters,
              child: Row(
                children: [
                  SizedBox(
                    width: 86,
                    height: 30,
                    child: Stack(
                      children: [
                        for (var i = 0; i < showcaseChars.length; i++)
                          PositionedDirectional(
                            start: i * 18.0,
                            child: BiblicalCharacterAvatar(
                              character: showcaseChars[i],
                              size: 30,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.biblicalCharacters,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: colors.foreground,
                          ),
                        ),
                        Text(
                          strings.isAr
                              ? 'حاور ${kBiblicalCharacters.length} شخصية فردياً أو جماعياً'
                              : 'Dialogue with ${kBiblicalCharacters.length} figures 1-on-1 or in groups',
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
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colors.primaryCyan,
                  ),
                ],
              ),
            ),
            if (auth.isGuest) ...[
              const SizedBox(height: 10),
              GlassPanel(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                borderRadius: 16,
                onTap: () => showClerkSignInSheet(context),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_sync_outlined,
                      color: colors.primaryCyan,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        strings.signInForHistory,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: colors.mutedForeground,
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 20),
          for (final prompt in prompts) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassPanel(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                borderRadius: 16,
                blurSigma: 0,
                backgroundColor: colors.card,
                borderColor: colors.border,
                onTap: () => onSelectPrompt(prompt),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 17,
                      color: colors.primaryCyan,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BidiText(
                        prompt,
                        fallbackRtl: strings.language.isRtl,
                        style: TextStyle(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w600,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChatMessageTile extends ConsumerWidget {
  const _ChatMessageTile({
    required this.message,
    required this.fallbackRtl,
    required this.onTapCitation,
    this.activePersonaFallback = 'theologian',
    this.previousUserQuestion,
    this.onTapFollowUp,
    this.onTapRelatedVideos,
  });

  final ChatMessage message;
  final String activePersonaFallback;
  final String? previousUserQuestion;
  final bool fallbackRtl;
  final void Function(String citation) onTapCitation;
  final void Function(String question)? onTapFollowUp;
  final VoidCallback? onTapRelatedVideos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final lang = strings.language;

    if (message.isUser) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.82,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.userBubble,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(5),
              ),
            ),
            child: BidiText(
              message.content,
              fallbackRtl: fallbackRtl,
              style: TextStyle(
                color: colors.userBubbleForeground,
                fontSize: 15,
                height: 1.48,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    final parsedRich = HtmlContentNormalizer.parseRichContent(message.content);
    final citations = message.isStreaming
        ? const <String>[]
        : BidiUtils.extractCitations(message.content);
    final suggestedQuestions = message.isStreaming
        ? const <String>[]
        : parsedRich.suggestedQuestions;

    final effectivePersona = message.persona ?? activePersonaFallback;
    final personaIds = parsePersonaIds(effectivePersona);
    final singleCharacter =
        personaIds.length == 1 ? findBiblicalCharacter(personaIds.first) : null;
    final dialogueBlocks = parseCharacterDialogueBlocks(message.content);
    final hasExplicitSpeakerTurns =
        dialogueBlocks.any((b) => b.character != null);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.aiBubble,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!hasExplicitSpeakerTurns) ...[
            Row(
              children: [
                if (singleCharacter != null) ...[
                  BiblicalCharacterAvatar(
                    character: singleCharacter,
                    size: 26,
                    highlightBorder: true,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    singleCharacter.displayName(lang),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: colors.foreground,
                    ),
                  ),
                ] else ...[
                  const ElAppAnimatedLogo(
                    size: 22,
                    animate: false,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'EL App',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
                if (message.isStreaming) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: colors.primaryCyan,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (parsedRich.isEmpty && message.isStreaming)
            Text(
              strings.isAr ? 'يبحث في المصادر...' : 'Researching sources...',
              style: TextStyle(
                fontSize: 13.5,
                fontStyle: FontStyle.italic,
                color: colors.mutedForeground,
              ),
            )
          else if (hasExplicitSpeakerTurns)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < dialogueBlocks.length; i++) ...[
                  if (i > 0) ...[
                    const SizedBox(height: 12),
                    Divider(color: colors.border, height: 1),
                    const SizedBox(height: 12),
                  ],
                  if (dialogueBlocks[i].character != null) ...[
                    Row(
                      children: [
                        BiblicalCharacterAvatar(
                          character: dialogueBlocks[i].character!,
                          size: 26,
                          highlightBorder: true,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          dialogueBlocks[i].character!.displayName(lang),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: colors.primaryCyan,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  BidiMarkdown(
                    data: dialogueBlocks[i].content,
                    fallbackRtl: fallbackRtl,
                    onTapLink: (url) {
                      final uri = Uri.tryParse(url);
                      if (uri != null) launchUrl(uri);
                    },
                  ),
                ],
              ],
            )
          else
            BidiMarkdown(
              data: message.content,
              fallbackRtl: fallbackRtl,
              onTapLink: (url) {
                final uri = Uri.tryParse(url);
                if (uri != null) launchUrl(uri);
              },
            ),
          if (citations.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cite in citations)
                  StatusPill(
                    label: cite,
                    icon: Icons.menu_book_rounded,
                    onTap: () => onTapCitation(cite),
                  ),
              ],
            ),
          ],
          if (suggestedQuestions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 12),
            BidiText(
              parsedRich.suggestedHeader ??
                  (strings.isAr ? 'متابعة البحث:' : 'Continue exploring:'),
              fallbackRtl: fallbackRtl,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.mutedForeground,
              ),
            ),
            const SizedBox(height: 8),
            for (final q in suggestedQuestions)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Material(
                  color: colors.surfaceLow,
                  borderRadius: BorderRadius.circular(13),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: onTapFollowUp != null ? () => onTapFollowUp!(q) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: colors.primaryCyan.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.subdirectory_arrow_left_rounded,
                            size: 15,
                            color: colors.primaryCyan,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: BidiText(
                              q,
                              fallbackRtl: fallbackRtl,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: colors.foreground,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
          if (!message.isStreaming && message.content.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onTapRelatedVideos != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: strings.relatedVideos,
                    icon: Icon(
                      Icons.smart_display_outlined,
                      size: 18,
                      color: colors.mutedForeground,
                    ),
                    onPressed: onTapRelatedVideos,
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.listenTts,
                  icon: Icon(
                    Icons.volume_up_outlined,
                    size: 18,
                    color: colors.mutedForeground,
                  ),
                  onPressed: () {
                    final plain =
                        HtmlContentNormalizer.toPlainText(message.content);
                    if (plain.isEmpty) return;
                    ref
                        .read(audioDockControllerProvider.notifier)
                        .speakText(
                          text: plain,
                          label: singleCharacter != null
                              ? singleCharacter.displayName(lang)
                              : (strings.isAr
                                  ? 'إجابة ال أپ'
                                  : 'EL App Response'),
                        );
                  },
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.copyText,
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 17,
                    color: colors.mutedForeground,
                  ),
                  onPressed: () {
                    final plain =
                        HtmlContentNormalizer.toPlainText(message.content);
                    Clipboard.setData(ClipboardData(text: plain));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(strings.copied)),
                    );
                  },
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.isAr ? 'مشاركة الإجابة' : 'Share answer',
                  icon: Icon(
                    Icons.ios_share_rounded,
                    size: 17,
                    color: colors.mutedForeground,
                  ),
                  onPressed: () {
                    final isContentAr = BidiUtils.isParagraphRtl(
                      message.content,
                      fallbackRtl: strings.isAr,
                    );
                    final shareText = HtmlContentNormalizer.buildAiShareText(
                      rawAnswer: message.content,
                      userQuestion: previousUserQuestion,
                      isArabic: isContentAr,
                    );
                    if (shareText.isEmpty) return;
                    SharePlus.instance.share(
                      ShareParams(text: shareText),
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ComposerBar extends ConsumerWidget {
  const _ComposerBar({
    required this.controller,
    required this.hintText,
    required this.isStreaming,
    required this.selectedCharacterIds,
    required this.isBookMode,
    required this.onOpenCharacters,
    required this.onSend,
  });

  final TextEditingController controller;
  final String hintText;
  final bool isStreaming;
  final List<String> selectedCharacterIds;
  final bool isBookMode;
  final VoidCallback onOpenCharacters;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final activeChar = selectedCharacterIds.isNotEmpty
        ? findBiblicalCharacter(selectedCharacterIds.first)
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Tooltip(
            message: strings.biblicalCharacters,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: isStreaming ? null : onOpenCharacters,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: activeChar != null
                      ? colors.primaryCyan.withValues(alpha: 0.14)
                      : colors.surfaceLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: activeChar != null
                        ? colors.primaryCyan
                        : colors.border,
                  ),
                ),
                child: activeChar != null
                    ? Stack(
                        clipBehavior: Clip.none,
                        children: [
                          BiblicalCharacterAvatar(
                            character: activeChar,
                            size: 30,
                            showBorder: false,
                          ),
                          if (selectedCharacterIds.length > 1)
                            PositionedDirectional(
                              end: -4,
                              bottom: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryCyan,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '+${selectedCharacterIds.length - 1}',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: colors.primaryForeground,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      )
                    : Icon(
                        Icons.diversity_3_rounded,
                        size: 20,
                        color: isBookMode
                            ? colors.mutedForeground.withValues(alpha: 0.6)
                            : colors.primaryCyan,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: hintText,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: colors.brandGradient,
              borderRadius: BorderRadius.circular(15),
            ),
            child: IconButton(
              onPressed: isStreaming ? null : onSend,
              icon: isStreaming
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _BiblicalCharacterPickerSheet extends ConsumerStatefulWidget {
  const _BiblicalCharacterPickerSheet({
    required this.initialSelectedIds,
    required this.onApply,
  });

  final List<String> initialSelectedIds;
  final void Function(List<String> selectedIds) onApply;

  @override
  ConsumerState<_BiblicalCharacterPickerSheet> createState() =>
      _BiblicalCharacterPickerSheetState();
}

class _BiblicalCharacterPickerSheetState
    extends ConsumerState<_BiblicalCharacterPickerSheet> {
  late final List<String> _selected = [...widget.initialSelectedIds];
  CharacterCategory? _categoryFilter;
  String _search = '';

  void _toggleCharacter(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        if (_selected.length >= 4) {
          _selected.removeAt(0);
        }
        _selected.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final lang = strings.language;
    final isAr = strings.isAr;

    final query = _search.trim().toLowerCase();
    final filtered = kBiblicalCharacters.where((c) {
      if (_categoryFilter != null && c.category != _categoryFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return c.nameEn.toLowerCase().contains(query) ||
          c.nameAr.contains(query) ||
          c.descEn.toLowerCase().contains(query) ||
          c.descAr.contains(query);
    }).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 14,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.biblicalCharacters,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: colors.foreground,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strings.multiCharacterHint,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_selected.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      widget.onApply(const []);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      isAr ? 'الوضع الافتراضي' : 'Reset Default',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: isAr
                    ? 'ابحث عن شخصية كتابية أو تاريخية...'
                    : 'Search biblical or historical characters...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(isAr ? 'الكل' : 'All'),
                      selected: _categoryFilter == null,
                      onSelected: (_) => setState(() => _categoryFilter = null),
                    ),
                  ),
                  for (final cat in CharacterCategory.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(cat.label(isAr)),
                        selected: _categoryFilter == cat,
                        onSelected: (_) =>
                            setState(() => _categoryFilter = cat),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final char = filtered[index];
                  final isSelected = _selected.contains(char.id);
                  return Material(
                    color: isSelected
                        ? colors.primaryCyan
                            .withValues(alpha: colors.isDark ? 0.14 : 0.09)
                        : colors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                      side: BorderSide(
                        color: isSelected ? colors.primaryCyan : colors.border,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () => _toggleCharacter(char.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            BiblicalCharacterAvatar(
                              character: char,
                              size: 44,
                              highlightBorder: isSelected,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          char.displayName(lang),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: colors.foreground,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '· ${char.category.label(isAr)}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colors.primaryCyan,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    char.displayDescription(lang),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.2,
                                      color: colors.mutedForeground,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.add_circle_outline_rounded,
                              color: isSelected
                                  ? colors.primaryCyan
                                  : colors.mutedForeground,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            ElPrimaryButton(
              useGradient: true,
              icon: Icons.forum_outlined,
              label: _selected.isEmpty
                  ? strings.defaultTheologian
                  : (isAr
                      ? 'بدء الحوار (${_selected.length})'
                      : 'Start Dialogue (${_selected.length})'),
              onPressed: () {
                widget.onApply(_selected);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RelatedVideosSheet extends ConsumerStatefulWidget {
  const _RelatedVideosSheet({
    required this.question,
    required this.answerPlain,
    required this.messageId,
  });

  final String question;
  final String answerPlain;
  final String messageId;

  @override
  ConsumerState<_RelatedVideosSheet> createState() =>
      _RelatedVideosSheetState();
}

class _RelatedVideosSheetState extends ConsumerState<_RelatedVideosSheet> {
  List<Map<String, dynamic>> _videos = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final lang = ref.read(appLanguageProvider);
      final convId = ref.read(chatControllerProvider).conversationId;
      final results =
          await ref.read(elAppApiClientProvider).searchRelatedVideos(
                question: widget.question,
                answerQuery: widget.answerPlain,
                language: lang,
                conversationId: convId,
                messageId: widget.messageId,
              );
      if (mounted) {
        setState(() {
          _videos = results;
          _loading = false;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = err.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.76,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.smart_display_rounded,
                  color: colors.primaryCyan,
                ),
                const SizedBox(width: 10),
                Text(
                  strings.relatedVideos,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: colors.foreground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.danger),
                          ),
                        )
                      : _videos.isEmpty
                          ? Center(
                              child: Text(
                                isAr
                                    ? 'لم يتم العثور على مقاطع فيديو مطابقة تماماً لهذا السؤال.'
                                    : 'No closely matching video segments found for this topic.',
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(color: colors.mutedForeground),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _videos.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final v = _videos[index];
                                final videoId =
                                    (v['videoId'] as String?) ?? '';
                                final title =
                                    (v['episodeTitle'] as String?) ?? 'Episode';
                                final showName =
                                    (v['showName'] as String?) ?? '';
                                final timestamp =
                                    (v['timestampLabel'] as String?) ?? '';
                                final url = (v['youtubeUrl'] as String?) ?? '';
                                final excerpt =
                                    (v['excerpt'] as String?) ?? '';
                                final thumb = videoId.isNotEmpty
                                    ? 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg'
                                    : '';

                                return Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      final uri = Uri.tryParse(url);
                                      if (uri != null) {
                                        launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          SizedBox(
                                            width: 112,
                                            height: 70,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                ElMediaImage(
                                                  imageUrl: thumb,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                if (timestamp.isNotEmpty)
                                                  PositionedDirectional(
                                                    bottom: 5,
                                                    end: 5,
                                                    child: Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.black
                                                            .withValues(
                                                                alpha: 0.78),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                      ),
                                                      child: Text(
                                                        timestamp,
                                                        style: const TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (showName.isNotEmpty)
                                                  Text(
                                                    showName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: colors.primaryCyan,
                                                    ),
                                                  ),
                                                BidiText(
                                                  title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                if (excerpt.isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  BidiText(
                                                    excerpt,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color: colors
                                                          .mutedForeground,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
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

class _HistoryDrawer extends ConsumerWidget {
  const _HistoryDrawer({required this.onSelectConversation});

  final void Function(String id) onSelectConversation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final chatState = ref.watch(chatControllerProvider);
    final auth = ref.watch(authControllerProvider);

    return Drawer(
      backgroundColor: colors.card,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
              child: Row(
                children: [
                  ElAppHeaderLockup(isArabic: strings.isAr, logoSize: 28),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add_comment_outlined, size: 20),
                    onPressed: () {
                      Navigator.of(context).pop();
                      ref.read(chatControllerProvider.notifier).startNewChat();
                    },
                  ),
                ],
              ),
            ),
            Divider(color: colors.border, height: 1),
            if (auth.isGuest)
              Padding(
                padding: const EdgeInsets.all(14),
                child: ElPrimaryButton(
                  label: strings.signIn,
                  icon: Icons.login_rounded,
                  useGradient: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    showClerkSignInSheet(context);
                  },
                ),
              ),
            Expanded(
              child: chatState.history.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          strings.noHistory,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.mutedForeground),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: chatState.history.length,
                      itemBuilder: (context, index) {
                        final item = chatState.history[index];
                        final selected = item.id == chatState.conversationId;
                        final itemChars = parsePersonaIds(item.persona);
                        final leadChar = itemChars.isNotEmpty
                            ? findBiblicalCharacter(itemChars.first)
                            : null;

                        return ListTile(
                          selected: selected,
                          selectedTileColor:
                              colors.primaryCyan.withValues(alpha: 0.10),
                          leading: leadChar != null
                              ? BiblicalCharacterAvatar(
                                  character: leadChar,
                                  size: 26,
                                  highlightBorder: selected,
                                )
                              : Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 18,
                                  color: selected
                                      ? colors.primaryCyan
                                      : colors.mutedForeground,
                                ),
                          title: BidiText(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.mutedForeground,
                            ),
                            onPressed: () => ref
                                .read(chatControllerProvider.notifier)
                                .deleteConversation(item.id),
                          ),
                          onTap: () => onSelectConversation(item.id),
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

class _CitationLookupSheet extends ConsumerStatefulWidget {
  const _CitationLookupSheet({
    required this.citation,
    required this.language,
  });

  final String citation;
  final AppLanguage language;

  @override
  ConsumerState<_CitationLookupSheet> createState() =>
      _CitationLookupSheetState();
}

class _CitationLookupSheetState extends ConsumerState<_CitationLookupSheet> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ref.read(elAppApiClientProvider).lookupCitation(
            citation: widget.citation,
            language: widget.language,
          );
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = err.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final title = (_data?['title'] as String?) ?? widget.citation;
    final subtitle = (_data?['subtitle'] as String?) ?? '';
    final primaryText = (_data?['textPrimary'] as String?) ??
        (_data?['text'] as String?) ??
        '';
    final secondaryText = (_data?['textSecondary'] as String?) ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: colors.foreground,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 13, color: colors.primaryCyan),
            ),
          ],
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Text(_error!, style: TextStyle(color: colors.danger))
          else ...[
            BidiText(
              primaryText.isNotEmpty
                  ? primaryText
                  : 'Reference: ${widget.citation}',
              style: TextStyle(
                fontSize: 16,
                height: 1.65,
                color: colors.foreground,
              ),
            ),
            if (secondaryText.isNotEmpty) ...[
              const SizedBox(height: 12),
              Divider(color: colors.border),
              const SizedBox(height: 8),
              BidiText(
                secondaryText,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
