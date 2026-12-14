import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../chat/biblical_characters_data.dart';
import '../chat/chat_controller.dart';
import '../explore/audio_dock_controller.dart';
import 'bible_books_data.dart';
import 'bible_controller.dart';

/// Opens the rich Scripture & Comparative Context Explorer bottom sheet
/// mirroring the Right Context Explorer on `elapp.ai` (`GET /api/lookup`).
Future<void> showScriptureContextExplorerSheet(
  BuildContext context, {
  required String citation,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ScriptureContextExplorerSheet(initialCitation: citation),
  );
}

enum _ExplorerTab { commentary, lexicon }

class ScriptureContextExplorerSheet extends ConsumerStatefulWidget {
  const ScriptureContextExplorerSheet({
    super.key,
    required this.initialCitation,
  });

  final String initialCitation;

  @override
  ConsumerState<ScriptureContextExplorerSheet> createState() =>
      _ScriptureContextExplorerSheetState();
}

class _ScriptureContextExplorerSheetState
    extends ConsumerState<ScriptureContextExplorerSheet> {
  late String _activeCitation = widget.initialCitation;
  final List<String> _historyStack = [];
  final TextEditingController _questionCtrl = TextEditingController();

  _ExplorerTab _activeTab = _ExplorerTab.commentary;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  static final RegExp _hebrewScriptRe = RegExp(r'[\u0590-\u05FF]');
  static final RegExp _greekScriptRe = RegExp(r'[\u0370-\u03FF\u1F00-\u1FFF]');

  @override
  void initState() {
    super.initState();
    _loadCitation(_activeCitation);
  }

  @override
  void dispose() {
    _questionCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCitation(String citation) async {
    setState(() {
      _activeCitation = citation;
      _loading = true;
      _error = null;
      _activeTab = _ExplorerTab.commentary;
    });

    try {
      final lang = ref.read(appLanguageProvider);
      final bibleVersion = ref.read(bibleControllerProvider).version;
      final res = await ref.read(elAppApiClientProvider).lookupCitation(
            citation: citation,
            language: lang,
            bibleVersion: bibleVersion,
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

  void _navigateToCrossReference(String nextCitation) {
    if (nextCitation.trim().isEmpty || nextCitation == _activeCitation) return;
    _historyStack.add(_activeCitation);
    _loadCitation(nextCitation.trim());
  }

  void _navigateBackInStack() {
    if (_historyStack.isEmpty) return;
    final previous = _historyStack.removeLast();
    _loadCitation(previous);
  }

  ({BibleBookMeta book, int chapter})? _tryParseBibleBookAndChapter(
    String rawCitation,
  ) {
    final cleaned =
        rawCitation.replaceAll('[', '').replaceAll(']', '').trim();
    final match = RegExp(r'^(.+?)\s+(\d+)(?::\d+(?:-\d+)?)?$').firstMatch(
      cleaned,
    );
    if (match == null) return null;
    final rawBook = match.group(1)?.trim() ?? '';
    final chapter = int.tryParse(match.group(2) ?? '') ?? 1;
    final bookMeta = findBibleBookByKey(rawBook);
    if (bookMeta == null) return null;
    return (
      book: bookMeta,
      chapter: chapter.clamp(1, bookMeta.chapters),
    );
  }

  BiblicalCharacterMeta? _matchMentionedCharacter(String rawName) {
    final direct = findBiblicalCharacter(rawName);
    if (direct != null) return direct;

    final lower = rawName.trim().toLowerCase();
    const aliases = <String, String>{
      'jesus christ': 'jesus',
      'paul the apostle': 'paul',
      'peter the apostle': 'peter',
      'simon peter': 'peter',
      'سمعان بطرس': 'peter',
      'virgin mary': 'mary',
      'mary the virgin': 'mary',
      'مريم العذراء': 'mary',
      'john the apostle': 'john_apostle',
      'john the beloved': 'john_apostle',
      'يوحنا الرسول': 'john_apostle',
      'john the baptist': 'john_baptist',
      'يوحنا المعمدان': 'john_baptist',
      'mary magdalene': 'mary_magdalene',
      'مريم المجدلية': 'mary_magdalene',
      'james the just': 'james_just',
      'يعقوب البار': 'james_just',
      'prophet muhammad': 'muhammad',
      'عمر بن الخطاب': 'umar',
      'عثمان بن عفان': 'uthman',
      'علي بن أبي طالب': 'ali',
      'أبو بكر الصديق': 'abu_bakr',
    };
    final mappedId = aliases[lower] ?? aliases[rawName.trim()];
    if (mappedId != null) {
      return findBiblicalCharacter(mappedId);
    }
    return null;
  }

  void _askQuestionAboutPassage([String? customPrompt]) {
    final strings = ref.read(appStringsProvider);
    final rawQ = (customPrompt ?? _questionCtrl.text).trim();
    final title = (_data?['title'] as String?) ?? _activeCitation;
    final primaryText = (_data?['textPrimary'] as String?) ?? '';

    final prompt = rawQ.isNotEmpty
        ? (strings.isAr
            ? 'حول النص ($title): $rawQ'
            : 'Regarding $title: $rawQ')
        : (strings.isAr
            ? 'اشرح السياق التاريخي واللاهوتي واللغوي لهذا النص: $title${primaryText.isNotEmpty ? ' — "$primaryText"' : ''}'
            : 'Explain the historical, linguistic, and theological context of $title${primaryText.isNotEmpty ? ' — "$primaryText"' : ''}');

    Navigator.of(context).pop();
    ref.read(activeTabProvider.notifier).selectTab(0);
    ref.read(chatControllerProvider.notifier).sendPrompt(prompt);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;

    final title = (_data?['title'] as String?) ?? _activeCitation;
    final subtitle = (_data?['subtitle'] as String?) ?? '';
    final type = (_data?['type'] as String?) ?? 'bible';
    final versionOrCollection = (_data?['versionOrCollection'] as String?) ??
        (type == 'quran'
            ? (isAr ? 'القرآن' : 'Quran')
            : type == 'hadith'
                ? (isAr ? 'الحديث' : 'Hadith')
                : '');
    final primaryText = (_data?['textPrimary'] as String?) ??
        (_data?['text'] as String?) ??
        '';
    final secondaryText = (_data?['textSecondary'] as String?) ?? '';
    final commentary = (_data?['commentary'] as String?)?.trim() ?? '';

    final rawLexicon = _data?['lexicon'];
    final lexiconList = rawLexicon is List
        ? rawLexicon.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];

    final rawCrossRefs = _data?['crossReferences'];
    final crossRefs = rawCrossRefs is List
        ? rawCrossRefs.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];

    final rawCharacters = _data?['characters'];
    final mentionedCharacters = rawCharacters is List
        ? rawCharacters.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];

    final parsedBibleTarget = type == 'bible'
        ? (_tryParseBibleBookAndChapter(_activeCitation) ??
            _tryParseBibleBookAndChapter(title))
        : null;

    final showLexiconTab = type == 'bible' || lexiconList.isNotEmpty;
    final spokenVerseText =
        (isAr && secondaryText.isNotEmpty) ? secondaryText : primaryText;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: [
                  if (_historyStack.isNotEmpty)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: isAr ? 'رجوع' : 'Back',
                      onPressed: _navigateBackInStack,
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    )
                  else
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.primaryCyan.withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        Icons.explore_outlined,
                        size: 18,
                        color: colors.primaryCyan,
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.contextExplorerTitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: colors.primaryCyan,
                          ),
                        ),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: colors.foreground,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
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
                  if (versionOrCollection.isNotEmpty)
                    StatusPill(label: versionOrCollection.toUpperCase()),
                ],
              ),
            ),

            if (showLexiconTab && !_loading && _error == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: ElTopSegmentedBar<_ExplorerTab>(
                  selected: _activeTab,
                  onChanged: (t) => setState(() => _activeTab = t),
                  items: [
                    ElSegmentItem(
                      value: _ExplorerTab.commentary,
                      icon: Icons.menu_book_rounded,
                      label: strings.commentaryTab,
                    ),
                    ElSegmentItem(
                      value: _ExplorerTab.lexicon,
                      icon: Icons.translate_rounded,
                      label: lexiconList.isNotEmpty
                          ? '${strings.lexiconTab} (${lexiconList.length})'
                          : strings.lexiconTab,
                    ),
                  ],
                ),
              ),

            Divider(color: colors.border, height: 1),

            // Body
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.danger),
                            ),
                          ),
                        )
                      : _activeTab == _ExplorerTab.lexicon
                          ? _buildLexiconTab(
                              context,
                              lexiconList: lexiconList,
                              isAr: isAr,
                            )
                          : ListView(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 18),
                              children: [
                                // 1. Primary Passage Card
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: colors.card,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              title,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: colors.primaryCyan,
                                              ),
                                            ),
                                          ),
                                          if (spokenVerseText.isNotEmpty)
                                            StatusPill(
                                              label: strings.listenTts,
                                              icon: Icons.volume_up_rounded,
                                              onTap: () {
                                                ref
                                                    .read(
                                                      audioDockControllerProvider
                                                          .notifier,
                                                    )
                                                    .speakText(
                                                      text: spokenVerseText,
                                                      label: title,
                                                    );
                                              },
                                            ),
                                          const SizedBox(width: 6),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: strings.copyText,
                                            icon: const Icon(
                                              Icons.copy_rounded,
                                              size: 16,
                                            ),
                                            onPressed: () {
                                              final body = [
                                                title,
                                                if (primaryText.isNotEmpty)
                                                  primaryText,
                                                if (secondaryText.isNotEmpty)
                                                  secondaryText,
                                              ].join('\n');
                                              Clipboard.setData(
                                                ClipboardData(text: body),
                                              );
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(strings.copied),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      BidiText(
                                        primaryText.isNotEmpty
                                            ? primaryText
                                            : _activeCitation,
                                        style: TextStyle(
                                          fontSize: 16,
                                          height: 1.65,
                                          fontWeight: FontWeight.w600,
                                          color: colors.foreground,
                                        ),
                                      ),
                                      if (secondaryText.isNotEmpty &&
                                          secondaryText != primaryText) ...[
                                        const SizedBox(height: 10),
                                        Divider(color: colors.border),
                                        const SizedBox(height: 8),
                                        BidiText(
                                          secondaryText,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            height: 1.58,
                                            color: colors.mutedForeground,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                if (parsedBibleTarget != null) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      ref
                                          .read(activeTabProvider.notifier)
                                          .selectTab(1);
                                      ref
                                          .read(
                                            bibleControllerProvider.notifier,
                                          )
                                          .selectBookAndChapter(
                                            parsedBibleTarget.book,
                                            parsedBibleTarget.chapter,
                                          );
                                    },
                                    icon: const Icon(
                                      Icons.auto_stories_outlined,
                                      size: 17,
                                    ),
                                    label: Text(
                                      isAr
                                          ? 'فتح الفصل الكامل في الكتاب المقدس'
                                          : 'Open Full Chapter in Bible Reader',
                                    ),
                                  ),
                                ],

                                // 2. Commentary & Exposition
                                if (commentary.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          type == 'hadith'
                                              ? (isAr
                                                  ? 'الدرجة والسياق'
                                                  : 'Grade & Analysis')
                                              : (isAr
                                                  ? 'التفسير والشرح اللاهوتي'
                                                  : 'Commentary & Exposition'),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: colors.mutedForeground,
                                          ),
                                        ),
                                      ),
                                      StatusPill(
                                        label: isAr
                                            ? 'استمع للتفسير'
                                            : 'Listen Commentary',
                                        icon: Icons.headphones_rounded,
                                        onTap: () {
                                          ref
                                              .read(
                                                audioDockControllerProvider
                                                    .notifier,
                                              )
                                              .speakText(
                                                text: commentary,
                                                label: isAr
                                                    ? '$title — التفسير'
                                                    : '$title — Commentary',
                                              );
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(15),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceLow,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: colors.border),
                                    ),
                                    child: BidiText(
                                      commentary,
                                      style: TextStyle(
                                        fontSize: 14.2,
                                        height: 1.62,
                                        color: colors.foreground,
                                      ),
                                    ),
                                  ),
                                ],

                                // 3. Characters Mentioned (Direct 1-on-1 Dialogue Launch)
                                if (mentionedCharacters.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    isAr
                                        ? 'الشخصيات المرتبطة بالنص'
                                        : 'Characters Mentioned',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final rawChar in mentionedCharacters)
                                        _buildCharacterChip(
                                          context,
                                          rawName: rawChar,
                                          citationTitle: title,
                                          isAr: isAr,
                                        ),
                                    ],
                                  ),
                                ],

                                // 4. Cross References
                                if (crossRefs.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    isAr
                                        ? 'شواهد ونصوص مرتبطة'
                                        : 'Cross References',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final refCite in crossRefs)
                                        ActionChip(
                                          avatar: Icon(
                                            Icons.link_rounded,
                                            size: 15,
                                            color: colors.primaryCyan,
                                          ),
                                          label: Text(refCite),
                                          onPressed: () =>
                                              _navigateToCrossReference(
                                            refCite,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
            ),

            // Sticky Ask AI about Verse Footer
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              decoration: BoxDecoration(
                color: colors.card,
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _questionCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _askQuestionAboutPassage(),
                      decoration: InputDecoration(
                        hintText: isAr
                            ? 'اسأل الذكاء الاصطناعي عن هذا النص...'
                            : 'Ask AI about this passage...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: colors.brandGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: IconButton(
                      tooltip: strings.askAiAboutVerse,
                      onPressed: _askQuestionAboutPassage,
                      icon: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCharacterChip(
    BuildContext context, {
    required String rawName,
    required String citationTitle,
    required bool isAr,
  }) {
    final colors = context.elColors;
    final lang = ref.read(appLanguageProvider);
    final matched = _matchMentionedCharacter(rawName);
    if (matched == null) {
      return StatusPill(label: rawName, icon: Icons.person_outline_rounded);
    }

    return ActionChip(
      avatar: BiblicalCharacterAvatar(
        character: matched,
        size: 22,
        showBorder: false,
      ),
      label: Text(
        isAr
            ? 'حاور ${matched.displayName(lang)}'
            : 'Ask ${matched.displayName(lang)}',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: colors.foreground,
        ),
      ),
      side: BorderSide(color: colors.primaryCyan.withValues(alpha: 0.45)),
      backgroundColor: colors.primaryCyan.withValues(alpha: 0.08),
      onPressed: () {
        Navigator.of(context).pop();
        ref.read(activeTabProvider.notifier).selectTab(0);
        ref
            .read(chatControllerProvider.notifier)
            .setCharacters([matched.id], startFreshThread: true);
        ref.read(chatControllerProvider.notifier).sendPrompt(
              isAr
                  ? 'حدثني من منظورك عن هذا النص وسياقه: $citationTitle'
                  : 'Share your perspective and context on $citationTitle.',
            );
      },
    );
  }

  Widget _buildLexiconTab(
    BuildContext context, {
    required List<Map<String, dynamic>> lexiconList,
    required bool isAr,
  }) {
    final colors = context.elColors;

    if (lexiconList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.translate_rounded,
                size: 36,
                color: colors.mutedForeground,
              ),
              const SizedBox(height: 10),
              Text(
                isAr
                    ? 'لم يتم العثور على مفردات معجمية مفصلة لهذه الآية بعد — يمكنك سؤال المساعد الذكي في الأسفل لتحليل الكلمات اليونانية أو العبرية.'
                    : 'No Strong’s lexicon breakdown is cached for this verse yet — ask AI below for a full Greek/Hebrew word study.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      itemCount: lexiconList.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final lex = lexiconList[index];
        final word = (lex['word'] as String?) ?? '';
        final translit = (lex['translit'] as String?) ?? '';
        final strongs = (lex['strongs'] as String?) ?? '';
        final original = (lex['original'] as String?) ?? '';
        final definition = (lex['definition'] as String?) ?? '';
        final hebrew = (lex['hebrew'] as String?) ?? '';
        final hebrewTranslit = (lex['hebrewTranslit'] as String?) ?? '';
        final hebrewStrongs = (lex['hebrewStrongs'] as String?) ?? '';

        final isHeb = _hebrewScriptRe.hasMatch(original);
        final isGrk = _greekScriptRe.hasMatch(original);
        final scriptBadge = isHeb
            ? (isAr ? 'عبري' : 'HEB')
            : isGrk
                ? (isAr ? 'يوناني' : 'GRK')
                : '';

        return Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (strongs.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryCyan.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        strongs,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: colors.primaryCyan,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        if (word.isNotEmpty)
                          Text(
                            word,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: colors.foreground,
                            ),
                          ),
                        if (translit.isNotEmpty)
                          Text(
                            '($translit)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontStyle: FontStyle.italic,
                              color: colors.mutedForeground,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (original.isNotEmpty) ...[
                    if (scriptBadge.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          scriptBadge,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: colors.warning,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      original,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: colors.warning,
                      ),
                    ),
                  ],
                ],
              ),
              if (hebrew.isNotEmpty && hebrew != original) ...[
                const SizedBox(height: 8),
                Divider(color: colors.border, height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (hebrewStrongs.isNotEmpty) ...[
                      Text(
                        hebrewStrongs,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: colors.success,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        [
                          isAr ? 'المقابل العبري' : 'Hebrew Root',
                          if (hebrewTranslit.isNotEmpty) '($hebrewTranslit)',
                        ].join(' '),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ),
                    Text(
                      hebrew,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: colors.success,
                      ),
                    ),
                  ],
                ),
              ],
              if (definition.isNotEmpty) ...[
                const SizedBox(height: 10),
                BidiText(
                  definition,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
