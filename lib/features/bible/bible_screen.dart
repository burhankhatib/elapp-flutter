import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/glass_widgets.dart';
import '../chat/chat_controller.dart';
import '../explore/audio_dock_controller.dart';
import 'bible_books_data.dart';
import 'bible_controller.dart';
import 'scripture_context_explorer_sheet.dart';

class BibleSearchModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setSearchMode(bool enabled) => state = enabled;
}

final bibleSearchModeProvider =
    NotifierProvider<BibleSearchModeNotifier, bool>(
  BibleSearchModeNotifier.new,
);

class BibleScreen extends ConsumerStatefulWidget {
  const BibleScreen({super.key});

  @override
  ConsumerState<BibleScreen> createState() => _BibleScreenState();
}

class _BibleScreenState extends ConsumerState<BibleScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openBookPicker() {
    final isAr = ref.read(appStringsProvider).isAr;
    final state = ref.read(bibleControllerProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BookAndChapterPickerSheet(
        initialBook: state.selectedBook,
        initialChapter: state.selectedChapter,
        isArabic: isAr,
        onSelected: (book, chapter) {
          ref
              .read(bibleControllerProvider.notifier)
              .selectBookAndChapter(book, chapter);
        },
      ),
    );
  }

  void _openBookmarksSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _SavedBookmarksSheet(),
    );
  }

  void _openVerseActions(BibleVerseItem verse) {
    final state = ref.read(bibleControllerProvider);
    final strings = ref.read(appStringsProvider);
    final bookTitle = state.selectedBook.displayName(strings.isAr);
    final reference = '$bookTitle ${state.selectedChapter}:${verse.verse}';
    final canonicalRef =
        '${state.selectedBook.nameEn} ${state.selectedChapter}:${verse.verse}';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _VerseActionSheet(
        verse: verse,
        displayReference: reference,
        canonicalReference: canonicalRef,
        version: state.version,
        verseText: verse.text,
      ),
    );
  }

  void _listenFullChapter() {
    final state = ref.read(bibleControllerProvider);
    if (state.verses.isEmpty) return;
    final strings = ref.read(appStringsProvider);
    final bookTitle = state.selectedBook.displayName(strings.isAr);
    final chapterTitle = '$bookTitle ${state.selectedChapter} (${state.version})';
    final combinedText = state.verses.map((v) => v.text.trim()).join(' ');
    if (combinedText.isEmpty) return;
    ref.read(audioDockControllerProvider.notifier).speakText(
          text: combinedText,
          label: chapterTitle,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final bibleState = ref.watch(bibleControllerProvider);
    final showSearchMode = ref.watch(bibleSearchModeProvider);
    final fontScale = ref.watch(readingFontScaleProvider);
    final versionItems = bibleVersionsForLanguage(
      strings.language,
      ensureIncludedCode: bibleState.version,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: ElTopSegmentedBar<bool>(
          selected: showSearchMode,
          onChanged: (s) => ref
              .read(bibleSearchModeProvider.notifier)
              .setSearchMode(s),
          items: [
            ElSegmentItem<bool>(
              value: false,
              icon: Icons.auto_stories_outlined,
              label: strings.bibleReaderTab,
            ),
            ElSegmentItem<bool>(
              value: true,
              icon: Icons.manage_search_rounded,
              label: strings.scriptureSearchTab,
            ),
          ],
        ),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: strings.bookmarksTitle,
            icon: Icon(
              bibleState.bookmarks.isNotEmpty
                  ? Icons.bookmarks_rounded
                  : Icons.bookmarks_outlined,
              size: 20,
              color: bibleState.bookmarks.isNotEmpty
                  ? colors.primaryCyan
                  : colors.mutedForeground,
            ),
            onPressed: _openBookmarksSheet,
          ),
          PopupMenuButton<String>(
            tooltip: strings.preferredBibleLabel,
            initialValue: bibleState.version,
            onSelected: (v) =>
                ref.read(bibleControllerProvider.notifier).selectVersion(v),
            itemBuilder: (_) => [
              for (final v in versionItems)
                PopupMenuItem<String>(
                  value: v.code,
                  child: Text(v.label),
                ),
            ],
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12, start: 4),
              child: StatusPill(
                label: bibleState.version,
                icon: Icons.translate_rounded,
              ),
            ),
          ),
        ],
      ),
      body: showSearchMode
          ? _ScriptureSearchView(controller: _searchController)
          : Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: colors.card,
                    border: Border(bottom: BorderSide(color: colors.border)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: bibleState.selectedChapter > 1
                            ? () => ref
                                .read(bibleControllerProvider.notifier)
                                .previousChapter()
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _openBookPicker,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    '${bibleState.selectedBook.displayName(strings.isAr)} ${bibleState.selectedChapter}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: colors.foreground,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: colors.primaryCyan,
                                ),
                                if (bibleState.loadedFromOfflineCache) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.offline_pin_outlined,
                                    size: 16,
                                    color: colors.success,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: strings.listenChapter,
                        onPressed: bibleState.verses.isEmpty ||
                                bibleState.isLoadingChapter
                            ? null
                            : _listenFullChapter,
                        icon: Icon(
                          Icons.headphones_rounded,
                          size: 20,
                          color: colors.primaryCyan,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: bibleState.selectedChapter <
                                bibleState.selectedBook.chapters
                            ? () => ref
                                .read(bibleControllerProvider.notifier)
                                .nextChapter()
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: bibleState.isLoadingChapter
                      ? const Center(child: CircularProgressIndicator())
                      : bibleState.verses.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  bibleState.errorMessage ??
                                      (strings.isAr
                                          ? 'تعذر تحميل الفصل.'
                                          : 'Could not load chapter.'),
                                  textAlign: TextAlign.center,
                                  style:
                                      TextStyle(color: colors.mutedForeground),
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(18, 16, 18, 28),
                              itemCount: bibleState.verses.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = bibleState.verses[index];
                                final isVerseRtl =
                                    isRtlBibleVersion(bibleState.version) ||
                                        BidiUtils.isParagraphRtl(item.text);
                                final isBookmarked =
                                    bibleState.isBookmarked(item.verse);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _openVerseActions(item),
                                  child: Container(
                                    decoration: isBookmarked
                                        ? BoxDecoration(
                                            color: colors.primaryCyan
                                                .withValues(alpha: 0.08),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          )
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    child: Directionality(
                                      textDirection: isVerseRtl
                                          ? TextDirection.rtl
                                          : TextDirection.ltr,
                                      child: RichText(
                                        text: TextSpan(
                                          children: [
                                            TextSpan(
                                              text: isBookmarked
                                                  ? '★ ${item.verse}  '
                                                  : '${item.verse}  ',
                                              style: TextStyle(
                                                fontSize: 12.5 * fontScale,
                                                fontWeight: FontWeight.w800,
                                                color: colors.primaryCyan,
                                              ),
                                            ),
                                            TextSpan(
                                              text: item.text,
                                              style: TextStyle(
                                                fontSize:
                                                    (isVerseRtl ? 18 : 16) *
                                                        fontScale,
                                                height: isVerseRtl ? 1.82 : 1.62,
                                                color: colors.foreground,
                                              ),
                                            ),
                                          ],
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

class _ScriptureSearchView extends ConsumerWidget {
  const _ScriptureSearchView({required this.controller});

  final TextEditingController controller;

  static const _scopes = [
    ('all', 'All', 'الكل'),
    ('bible', 'Bible', 'الكتاب المقدس'),
    ('quran', 'Quran', 'القرآن'),
    ('hadith', 'Hadith', 'الحديث'),
    ('library', 'Books', 'المكتبة'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final state = ref.watch(bibleControllerProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (q) =>
                ref.read(bibleControllerProvider.notifier).runSearch(q),
            decoration: InputDecoration(
              hintText: strings.searchScriptureHint,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: () => ref
                    .read(bibleControllerProvider.notifier)
                    .runSearch(controller.text),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              for (final scope in _scopes)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(strings.isAr ? scope.$3 : scope.$2),
                    selected: state.searchScope == scope.$1,
                    onSelected: (_) => ref
                        .read(bibleControllerProvider.notifier)
                        .runSearch(controller.text, scope: scope.$1),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: state.isSearching
              ? const Center(child: CircularProgressIndicator())
              : state.searchResults.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          state.searchQuery.isEmpty
                              ? strings.searchScriptureHint
                              : (strings.isAr
                                  ? 'لم يتم العثور على نتائج مطابقة.'
                                  : 'No matching passages found.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.mutedForeground),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      itemCount: state.searchResults.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = state.searchResults[index];
                        final citation = (item['citation'] as String?) ??
                            (item['title'] as String?) ??
                            'Source';
                        final badge =
                            (item['versionOrCollection'] as String?) ??
                                (item['type'] as String?) ??
                                '';
                        final textPrimary = (item['textPrimary'] as String?) ??
                            (item['text'] as String?) ??
                            '';
                        final textSecondary =
                            (item['textSecondary'] as String?) ?? '';

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        citation,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: colors.foreground,
                                        ),
                                      ),
                                    ),
                                    if (badge.isNotEmpty)
                                      StatusPill(label: badge.toUpperCase()),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                BidiText(
                                  textPrimary,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    height: 1.62,
                                    color: colors.foreground,
                                  ),
                                ),
                                if (textSecondary.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  BidiText(
                                    textSecondary,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.5,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton.icon(
                                      icon: const Icon(
                                        Icons.explore_outlined,
                                        size: 16,
                                      ),
                                      label: Text(strings.contextExplorerTitle),
                                      onPressed: () =>
                                          showScriptureContextExplorerSheet(
                                        context,
                                        citation: citation,
                                      ),
                                    ),
                                    TextButton.icon(
                                      icon: const Icon(
                                        Icons.auto_awesome_outlined,
                                        size: 16,
                                      ),
                                      label: Text(strings.askAiAboutVerse),
                                      onPressed: () {
                                        ref
                                            .read(activeTabProvider.notifier)
                                            .selectTab(0);
                                        ref
                                            .read(
                                              chatControllerProvider.notifier,
                                            )
                                            .sendPrompt(
                                              strings.isAr
                                                  ? 'اشرح هذا النص وسياقه التاريخي واللغوي: $citation — "$textPrimary"'
                                                  : 'Explain this passage in its linguistic and historical context: $citation — "$textPrimary"',
                                            );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _BookAndChapterPickerSheet extends StatefulWidget {
  const _BookAndChapterPickerSheet({
    required this.initialBook,
    required this.initialChapter,
    required this.isArabic,
    required this.onSelected,
  });

  final BibleBookMeta initialBook;
  final int initialChapter;
  final bool isArabic;
  final void Function(BibleBookMeta book, int chapter) onSelected;

  @override
  State<_BookAndChapterPickerSheet> createState() =>
      _BookAndChapterPickerSheetState();
}

class _BookAndChapterPickerSheetState
    extends State<_BookAndChapterPickerSheet> {
  late BibleBookMeta _book = widget.initialBook;
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final filtered = kBibleBooks.where((b) {
      if (_filter.trim().isEmpty) return true;
      final q = _filter.trim().toLowerCase();
      return b.nameEn.toLowerCase().contains(q) || b.nameAr.contains(q);
    }).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              onChanged: (v) => setState(() => _filter = v),
              decoration: InputDecoration(
                hintText:
                    widget.isArabic ? 'ابحث عن سفر...' : 'Filter books...',
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) {
                        final b = filtered[idx];
                        final selected = b.key == _book.key;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          selectedTileColor:
                              colors.primaryCyan.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          title: Text(
                            b.displayName(widget.isArabic),
                            style: TextStyle(
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                            ),
                          ),
                          onTap: () => setState(() => _book = b),
                        );
                      },
                    ),
                  ),
                  VerticalDivider(color: colors.border, width: 16),
                  Expanded(
                    flex: 2,
                    child: GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                      ),
                      itemCount: _book.chapters,
                      itemBuilder: (context, idx) {
                        final ch = idx + 1;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            widget.onSelected(_book, ch);
                            Navigator.of(context).pop();
                          },
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.border),
                            ),
                            child: Center(
                              child: Text(
                                '$ch',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedBookmarksSheet extends ConsumerWidget {
  const _SavedBookmarksSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final bookmarks = ref.watch(bibleControllerProvider).bookmarks;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              strings.bookmarksTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: bookmarks.isEmpty
                  ? Center(
                      child: Text(
                        strings.isAr
                            ? 'اضغط على أي آية أثناء القراءة لحفظها في علاماتك المرجعية.'
                            : 'Tap any verse while reading to save it to your bookmarks.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.mutedForeground),
                      ),
                    )
                  : ListView.separated(
                      itemCount: bookmarks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final bm = bookmarks[index];
                        final bookMeta = findBibleBookByKey(bm.bookKey);
                        final displayBook =
                            bookMeta?.displayName(strings.isAr) ?? bm.bookKey;
                        return Card(
                          child: ListTile(
                            title: Text(
                              '$displayBook ${bm.chapter}:${bm.verse} (${bm.version})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: BidiText(
                              bm.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              if (bookMeta != null) {
                                ref
                                    .read(bibleControllerProvider.notifier)
                                    .selectBookAndChapter(bookMeta, bm.chapter);
                              }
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

class _VerseActionSheet extends ConsumerStatefulWidget {
  const _VerseActionSheet({
    required this.verse,
    required this.displayReference,
    required this.canonicalReference,
    required this.version,
    required this.verseText,
  });

  final BibleVerseItem verse;
  final String displayReference;
  final String canonicalReference;
  final String version;
  final String verseText;

  @override
  ConsumerState<_VerseActionSheet> createState() => _VerseActionSheetState();
}

class _VerseActionSheetState extends ConsumerState<_VerseActionSheet> {
  final _repaintKey = GlobalKey();
  bool _sharingImage = false;

  Future<void> _shareAsImageCard() async {
    setState(() => _sharingImage = true);
    try {
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/elapp_verse_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '${widget.displayReference} (${widget.version}) — EL App',
        ),
      );
    } finally {
      if (mounted) setState(() => _sharingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stylized shareable verse card preview
          RepaintBoundary(
            key: _repaintKey,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF09090B),
                    const Color(0xFF131926),
                    colors.brandGradientVia.withValues(alpha: 0.45),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const ElAppAnimatedLogo(
                        size: 24,
                        color: Colors.white,
                        animate: false,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'EL APP',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        widget.version,
                        style: const TextStyle(
                          color: Color(0xFF22D3EE),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  BidiText(
                    '“${widget.verseText}”',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      height: 1.65,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    widget.displayReference,
                    style: const TextStyle(
                      color: Color(0xFF22D3EE),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElPrimaryButton(
            label: strings.askAiAboutVerse,
            icon: Icons.auto_awesome_rounded,
            useGradient: true,
            onPressed: () {
              Navigator.of(context).pop();
              ref.read(activeTabProvider.notifier).selectTab(0);
              ref.read(chatControllerProvider.notifier).sendPrompt(
                    strings.isAr
                        ? 'اشرح ${widget.displayReference} ("${widget.verseText}") في سياقه الكتابي واللغوي.'
                        : 'Explain ${widget.canonicalReference} ("${widget.verseText}") in its biblical and linguistic context.',
                  );
            },
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              final refToOpen = widget.canonicalReference;
              Navigator.of(context).pop();
              showScriptureContextExplorerSheet(
                context,
                citation: refToOpen,
              );
            },
            icon: Icon(
              Icons.explore_outlined,
              size: 18,
              color: colors.primaryCyan,
            ),
            label: Text(
              strings.isAr
                  ? 'التفسير والأصل اليوناني والعبري'
                  : 'Commentary & Greek/Hebrew Lexicon',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    ref.read(audioDockControllerProvider.notifier).speakText(
                          text: widget.verseText,
                          label: widget.displayReference,
                        );
                  },
                  icon: const Icon(Icons.volume_up_outlined, size: 18),
                  label: Text(strings.listenTts),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sharingImage ? null : _shareAsImageCard,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: Text(strings.shareVerse),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () {
                  ref
                      .read(bibleControllerProvider.notifier)
                      .toggleBookmark(widget.verse);
                },
                icon: Icon(
                  ref
                          .watch(bibleControllerProvider)
                          .isBookmarked(widget.verse.verse)
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 17,
                  color: colors.primaryCyan,
                ),
                label: Text(
                  ref
                          .watch(bibleControllerProvider)
                          .isBookmarked(widget.verse.verse)
                      ? (strings.isAr ? 'محفوظة' : 'Bookmarked')
                      : (strings.isAr ? 'حفظ الآية' : 'Bookmark'),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(
                      text:
                          '${widget.displayReference} (${widget.version}): ${widget.verseText}',
                    ),
                  );
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(strings.copied)),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(strings.copyText),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
