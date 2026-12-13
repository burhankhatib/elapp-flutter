import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/l10n/html_content_normalizer.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../auth/sign_in_sheet.dart';
import '../explore/audio_dock_controller.dart';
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

  void _showTraditionPicker() {
    final isAr = ref.read(appStringsProvider).isAr;
    final current = ref.read(chatControllerProvider).tradition;
    final colors = context.elColors;

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
              const SizedBox(height: 12),
              for (final t in TheologicalTradition.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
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
                      fontWeight:
                          t == current ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    ref.read(chatControllerProvider.notifier).setTradition(t);
                    Navigator.of(ctx).pop();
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
    final chatState = ref.watch(chatControllerProvider);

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
                ? _HeroEmptyState(onSelectPrompt: _send)
                : ListView.separated(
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
                        previousUserQuestion: prevQuestion,
                        fallbackRtl: strings.language.isRtl,
                        onTapCitation: _showCitationLookupSheet,
                        onTapFollowUp: chatState.isStreaming ? null : _send,
                      );
                    },
                  ),
          ),
          _ComposerBar(
            controller: _inputController,
            hintText: strings.askPlaceholder,
            isStreaming: chatState.isStreaming,
            onSend: () => _send(),
          ),
        ],
      ),
    );
  }
}

class _HeroEmptyState extends ConsumerWidget {
  const _HeroEmptyState({required this.onSelectPrompt});

  final void Function(String prompt) onSelectPrompt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final auth = ref.watch(authControllerProvider);

    return Container(
      decoration: BoxDecoration(gradient: colors.subtleHeroGlow),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
        children: [
          const Center(
            child: ElAppAnimatedLogo(size: 84),
          ),
          const SizedBox(height: 14),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'EL ',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: colors.foreground,
                  ),
                ),
                const BrandGradientText(
                  'App',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.heroSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              color: colors.mutedForeground,
              height: 1.45,
            ),
          ),
          if (auth.isGuest) ...[
            const SizedBox(height: 18),
            GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => showClerkSignInSheet(context),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_sync_outlined,
                    color: colors.primaryCyan,
                    size: 21,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      strings.signInForHistory,
                      style: TextStyle(
                        fontSize: 13,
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
          const SizedBox(height: 24),
          for (final prompt in strings.promptSuggestions) ...[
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
                          fontSize: 14,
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
    this.previousUserQuestion,
    this.onTapFollowUp,
  });

  final ChatMessage message;
  final String? previousUserQuestion;
  final bool fallbackRtl;
  final void Function(String citation) onTapCitation;
  final void Function(String question)? onTapFollowUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);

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
          Row(
            children: [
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
          if (parsedRich.isEmpty && message.isStreaming)
            Text(
              strings.isAr ? 'يبحث في المصادر...' : 'Researching sources...',
              style: TextStyle(
                fontSize: 13.5,
                fontStyle: FontStyle.italic,
                color: colors.mutedForeground,
              ),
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
                          label: strings.isAr
                              ? 'إجابة ال أپ'
                              : 'EL App Response',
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

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.hintText,
    required this.isStreaming,
    required this.onSend,
  });

  final TextEditingController controller;
  final String hintText;
  final bool isStreaming;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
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
                  horizontal: 16,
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
                        return ListTile(
                          selected: selected,
                          selectedTileColor:
                              colors.primaryCyan.withValues(alpha: 0.10),
                          leading: Icon(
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
