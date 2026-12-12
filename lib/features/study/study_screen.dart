import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../chat/chat_controller.dart';
import 'study_controller.dart';

class StudyScreen extends ConsumerStatefulWidget {
  const StudyScreen({super.key});

  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends ConsumerState<StudyScreen> {
  bool _showComparative = false;

  Future<void> _promptGenerateLesson() async {
    final strings = ref.read(appStringsProvider);
    final topicController = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.generateNextLesson),
        content: TextField(
          controller: topicController,
          decoration: InputDecoration(
            hintText: strings.isAr
                ? 'موضوع اختياري (مثلاً: الملكوت، الإيمان...)'
                : 'Optional custom topic (e.g. Covenant, Grace...)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(strings.isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(topicController.text),
            child: Text(strings.generateNextLesson),
          ),
        ],
      ),
    );
    topicController.dispose();

    if (submitted != null) {
      await ref
          .read(studyControllerProvider.notifier)
          .generateNewLesson(customTopic: submitted);
    }
  }

  void _openLessonDetail(Map<String, dynamic> lesson) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BibleStudyLessonReaderSheet(lesson: lesson),
    );
  }

  void _openComparativeDetail(Map<String, dynamic> topic) {
    final id = topic['id'] as String?;
    if (id != null && id.isNotEmpty) {
      ref.read(studyControllerProvider.notifier).markComparativeRead(id);
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ComparativeTopicSheet(topic: topic),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final studyState = ref.watch(studyControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment<bool>(
              value: false,
              icon: const Icon(Icons.school_outlined, size: 17),
              label: Text(strings.isAr ? 'دراسة الكتاب' : 'Bible Study'),
            ),
            ButtonSegment<bool>(
              value: true,
              icon: const Icon(Icons.balance_rounded, size: 17),
              label: Text(strings.comparativeTheology),
            ),
          ],
          selected: {_showComparative},
          onSelectionChanged: (v) => setState(() => _showComparative = v.first),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                ref.read(studyControllerProvider.notifier).refreshAll(),
          ),
        ],
      ),
      floatingActionButton: !_showComparative
          ? FloatingActionButton.extended(
              onPressed: studyState.isGeneratingLesson
                  ? null
                  : _promptGenerateLesson,
              backgroundColor: colors.primaryCyan,
              foregroundColor: colors.primaryForeground,
              icon: studyState.isGeneratingLesson
                  ? SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primaryForeground,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(strings.generateNextLesson),
            )
          : null,
      body: _showComparative
          ? _buildComparativeList(studyState, strings, colors)
          : _buildBibleStudyList(studyState, strings, colors),
    );
  }

  Widget _buildBibleStudyList(
    StudyHubState state,
    AppStrings strings,
    ElAppColors colors,
  ) {
    if (state.isLoadingBibleStudy && state.lessons.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.lessons.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            state.errorMessage ??
                (strings.isAr
                    ? 'اضغط "توليد درس جديد" لبدء رحلتك الدراسية.'
                    : 'Tap "Generate New Lesson" to begin your personal Bible study.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.mutedForeground),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: state.lessons.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final lesson = state.lessons[index];
        final title = (lesson['title'] as String?) ?? 'Lesson ${index + 1}';
        final subtitle = (lesson['subtitle'] as String?) ??
            (lesson['scripture_reference'] as String?) ??
            '';
        final status = (lesson['userStatus'] as String?) ?? 'unlocked';
        final isCompleted = status == 'completed';

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openLessonDetail(lesson),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? colors.success.withValues(alpha: 0.14)
                          : colors.primaryCyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.menu_book_rounded,
                      color:
                          isCompleted ? colors.success : colors.primaryCyan,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BidiText(
                          title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: colors.foreground,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          BidiText(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildComparativeList(
    StudyHubState state,
    AppStrings strings,
    ElAppColors colors,
  ) {
    if (state.isLoadingComparative && state.comparativeTopics.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.comparativeTopics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            strings.isAr
                ? 'لا توجد مواضيع مقارنة متاحة حالياً.'
                : 'No comparative theology topics loaded yet.',
            style: TextStyle(color: colors.mutedForeground),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: state.comparativeTopics.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final topic = state.comparativeTopics[index];
        final title = (topic['title'] as String?) ??
            (topic['concept'] as String?) ??
            'Topic';
        final category = (topic['category'] as String?) ?? '';
        final summary = (topic['summary'] as String?) ??
            (topic['christian_view'] as String?) ??
            '';
        final isRead = topic['isRead'] == true;

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openComparativeDetail(topic),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (category.isNotEmpty)
                        StatusPill(label: category),
                      const Spacer(),
                      if (isRead)
                        Icon(
                          Icons.done_all_rounded,
                          size: 17,
                          color: colors.success,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  BidiText(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.foreground,
                    ),
                  ),
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    BidiText(
                      summary,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BibleStudyLessonReaderSheet extends ConsumerStatefulWidget {
  const _BibleStudyLessonReaderSheet({required this.lesson});

  final Map<String, dynamic> lesson;

  @override
  ConsumerState<_BibleStudyLessonReaderSheet> createState() =>
      _BibleStudyLessonReaderSheetState();
}

class _BibleStudyLessonReaderSheetState
    extends ConsumerState<_BibleStudyLessonReaderSheet> {
  bool _showSimplified = false;
  bool _showExamples = false;
  final _questionController = TextEditingController();
  String? _topicAnswer;
  bool _asking = false;

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _askLessonQuestion() async {
    final q = _questionController.text.trim();
    if (q.isEmpty || _asking) return;
    setState(() => _asking = true);
    try {
      final lang = ref.read(appLanguageProvider);
      final answer =
          await ref.read(elAppApiClientProvider).askBibleStudyTopicQuestion(
                language: lang,
                lessonId: (widget.lesson['id'] as String?) ?? '',
                topicTitle: (widget.lesson['title'] as String?) ?? 'Lesson',
                question: q,
              );
      if (mounted) {
        setState(() {
          _topicAnswer = answer;
          _asking = false;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _topicAnswer = err.toString();
          _asking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final lesson = widget.lesson;

    final title = (lesson['title'] as String?) ?? 'Bible Study Lesson';
    final scriptureRef = (lesson['scripture_reference'] as String?) ?? '';
    final scriptureText = (lesson['scripture_text'] as String?) ?? '';
    final mainContent = (lesson['explanation'] as String?) ??
        (lesson['content'] as String?) ??
        (lesson['summary'] as String?) ??
        '';
    final simplified = (lesson['simplified_explanation'] as String?) ?? '';
    final examples = (lesson['practical_examples'] as String?) ??
        (lesson['application'] as String?) ??
        '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: ListView(
          children: [
            BidiText(
              title,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            if (scriptureRef.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(
                  label: scriptureRef,
                  icon: Icons.menu_book_rounded,
                ),
              ),
            ],
            if (scriptureText.isNotEmpty) ...[
              const SizedBox(height: 14),
              GlassPanel(
                blurSigma: 0,
                backgroundColor: colors.surfaceLow,
                child: BidiText(
                  scriptureText,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontStyle: FontStyle.italic,
                    height: 1.65,
                    color: colors.foreground,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                if (simplified.isNotEmpty)
                  FilterChip(
                    label: Text(strings.simplifyLesson),
                    selected: _showSimplified,
                    onSelected: (v) => setState(() => _showSimplified = v),
                  ),
                if (examples.isNotEmpty)
                  FilterChip(
                    label: Text(strings.practicalExamples),
                    selected: _showExamples,
                    onSelected: (v) => setState(() => _showExamples = v),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            BidiMarkdown(
              data: _showSimplified && simplified.isNotEmpty
                  ? simplified
                  : mainContent,
              fallbackRtl: strings.language.isRtl,
            ),
            if (_showExamples && examples.isNotEmpty) ...[
              const SizedBox(height: 14),
              GlassPanel(
                blurSigma: 0,
                backgroundColor: colors.surfaceLow,
                child: BidiMarkdown(
                  data: examples,
                  fallbackRtl: strings.language.isRtl,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Divider(color: colors.border),
            const SizedBox(height: 12),
            TextField(
              controller: _questionController,
              onSubmitted: (_) => _askLessonQuestion(),
              decoration: InputDecoration(
                hintText: strings.isAr
                    ? 'اسأل سؤالاً حول هذا الدرس...'
                    : 'Ask a question about this lesson...',
                suffixIcon: IconButton(
                  onPressed: _asking ? null : _askLessonQuestion,
                  icon: _asking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ),
            ),
            if (_topicAnswer != null && _topicAnswer!.isNotEmpty) ...[
              const SizedBox(height: 12),
              GlassPanel(
                blurSigma: 0,
                backgroundColor: colors.surfaceLow,
                child: BidiMarkdown(
                  data: _topicAnswer!,
                  fallbackRtl: strings.language.isRtl,
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElPrimaryButton(
              label: strings.isAr ? 'إتمام الدرس' : 'Mark Lesson Completed',
              icon: Icons.check_circle_outline_rounded,
              useGradient: true,
              onPressed: () {
                final id = (lesson['id'] as String?) ?? '';
                if (id.isNotEmpty) {
                  ref
                      .read(studyControllerProvider.notifier)
                      .markLessonCompleted(id);
                }
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ComparativeTopicSheet extends ConsumerWidget {
  const _ComparativeTopicSheet({required this.topic});

  final Map<String, dynamic> topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);

    final title = (topic['title'] as String?) ??
        (topic['concept'] as String?) ??
        'Comparative Study';
    final christianView = (topic['christian_view'] as String?) ??
        (topic['biblical_perspective'] as String?) ??
        '';
    final islamicView = (topic['islamic_view'] as String?) ??
        (topic['quranic_perspective'] as String?) ??
        '';
    final analysis = (topic['comparative_analysis'] as String?) ??
        (topic['content'] as String?) ??
        (topic['summary'] as String?) ??
        '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ListView(
          children: [
            BidiText(
              title,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 16),
            if (christianView.isNotEmpty) ...[
              StatusPill(
                label: strings.isAr
                    ? 'المنظور الكتابي المسيحي'
                    : 'Biblical / Christian Perspective',
              ),
              const SizedBox(height: 8),
              BidiMarkdown(
                data: christianView,
                fallbackRtl: strings.language.isRtl,
              ),
              const SizedBox(height: 16),
            ],
            if (islamicView.isNotEmpty) ...[
              StatusPill(
                label: strings.isAr
                    ? 'المنظور في التراث الإسلامي'
                    : 'Perspective in Islamic Tradition',
              ),
              const SizedBox(height: 8),
              BidiMarkdown(
                data: islamicView,
                fallbackRtl: strings.language.isRtl,
              ),
              const SizedBox(height: 16),
            ],
            if (analysis.isNotEmpty) ...[
              StatusPill(
                label: strings.isAr
                    ? 'التحليل الأكاديمي المقارن'
                    : 'Comparative Academic Analysis',
              ),
              const SizedBox(height: 8),
              BidiMarkdown(
                data: analysis,
                fallbackRtl: strings.language.isRtl,
              ),
              const SizedBox(height: 20),
            ],
            ElPrimaryButton(
              label: strings.isAr
                  ? 'ناقش هذا الموضوع بعمق في المحادثة'
                  : 'Explore Deeper in Theological Chat',
              icon: Icons.chat_outlined,
              useGradient: true,
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(activeTabProvider.notifier).selectTab(0);
                ref.read(chatControllerProvider.notifier).sendPrompt(
                      strings.isAr
                          ? 'قدّم تحليلاً أكاديمياً مقارناً ومحايداً لموضوع: $title'
                          : 'Provide an objective, academic comparative theological analysis of: $title',
                    );
              },
            ),
          ],
        ),
      ),
    );
  }
}
