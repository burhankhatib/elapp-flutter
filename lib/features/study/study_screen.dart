import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/l10n/html_content_normalizer.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/glass_widgets.dart';
import '../auth/auth_controller.dart';
import '../chat/chat_controller.dart';
import 'study_controller.dart';

class StudyComparativeModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setComparative(bool enabled) => state = enabled;
}

final studyComparativeModeProvider =
    NotifierProvider<StudyComparativeModeNotifier, bool>(
  StudyComparativeModeNotifier.new,
);

class StudyScreen extends ConsumerStatefulWidget {
  const StudyScreen({super.key});

  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends ConsumerState<StudyScreen> {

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

  Future<void> _generatePersonalComparative() async {
    final strings = ref.read(appStringsProvider);
    final convId = ref.read(chatControllerProvider).conversationId;
    final ok = await ref
        .read(studyControllerProvider.notifier)
        .generatePersonalComparativeTopic(conversationId: convId);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.isAr
                ? 'تم توليد دراسة لاهوتية مقارنة جديدة بناءً على أسئلتك.'
                : 'Generated a new personalized comparative theology study.',
          ),
        ),
      );
    } else {
      final err = ref.read(studyControllerProvider).errorMessage;
      if (err != null && err.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
      }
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
    final showComparative = ref.watch(studyComparativeModeProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: ElTopSegmentedBar<bool>(
          selected: showComparative,
          onChanged: (v) => ref
              .read(studyComparativeModeProvider.notifier)
              .setComparative(v),
          items: [
            ElSegmentItem<bool>(
              value: false,
              icon: Icons.school_outlined,
              label: strings.isAr ? 'دراسة الكتاب' : 'Bible Study',
            ),
            ElSegmentItem<bool>(
              value: true,
              icon: Icons.balance_rounded,
              label: strings.comparativeTheology,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                ref.read(studyControllerProvider.notifier).refreshAll(),
          ),
        ],
      ),
      floatingActionButton: !showComparative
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
          : FloatingActionButton.extended(
              onPressed: studyState.isGeneratingComparative
                  ? null
                  : _generatePersonalComparative,
              backgroundColor: colors.primaryCyan,
              foregroundColor: colors.primaryForeground,
              icon: studyState.isGeneratingComparative
                  ? SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primaryForeground,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(strings.generateComparativeStudy),
            ),
      body: showComparative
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

    final profile = state.studyProfile;
    final totalXp = (profile?['total_xp'] as num?)?.toInt() ?? 0;
    final streak = (profile?['current_streak'] as num?)?.toInt() ?? 0;
    final completedCount = (profile?['lessons_completed'] as num?)?.toInt() ?? 0;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: state.lessons.length + (profile != null ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, rawIndex) {
        if (profile != null && rawIndex == 0) {
          return GlassPanel(
            blurSigma: 0,
            backgroundColor: colors.card,
            borderColor: colors.primaryCyan.withValues(alpha: 0.28),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StudyStatItem(
                  icon: Icons.bolt_rounded,
                  value: '$totalXp XP',
                  label: strings.isAr ? 'النقاط' : 'Experience',
                  colors: colors,
                ),
                _StudyStatItem(
                  icon: Icons.local_fire_department_rounded,
                  value: '$streak',
                  label: strings.isAr ? 'أيام متتالية' : 'Day Streak',
                  colors: colors,
                ),
                _StudyStatItem(
                  icon: Icons.task_alt_rounded,
                  value: '$completedCount',
                  label: strings.isAr ? 'دروس مكتملة' : 'Completed',
                  colors: colors,
                ),
              ],
            ),
          );
        }

        final index = profile != null ? rawIndex - 1 : rawIndex;
        final lesson = state.lessons[index];
        final title = (lesson['title'] as String?) ?? 'Lesson ${index + 1}';
        final scriptureRef = (lesson['core_scripture_ref'] as String?) ??
            (lesson['scripture_reference'] as String?) ??
            '';
        final subtitle = (lesson['concise_summary'] as String?) ??
            (lesson['subtitle'] as String?) ??
            scriptureRef;
        final courseTitle = (lesson['course_title'] as String?) ?? '';
        final status = (lesson['userStatus'] as String?) ?? 'unlocked';
        final isCompleted = status == 'completed';
        final quizCompleted = lesson['quizCompleted'] == true;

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
                      color: isCompleted ? colors.success : colors.primaryCyan,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (courseTitle.isNotEmpty || scriptureRef.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              [
                                if (courseTitle.isNotEmpty) courseTitle,
                                if (scriptureRef.isNotEmpty) scriptureRef,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: colors.primaryCyan,
                              ),
                            ),
                          ),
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
                        if (quizCompleted) ...[
                          const SizedBox(height: 5),
                          Text(
                            strings.isAr
                                ? '✓ تم اجتياز الاختبار (${lesson['quizScore'] ?? 0}/${lesson['quizTotal'] ?? 3})'
                                : '✓ Quiz completed (${lesson['quizScore'] ?? 0}/${lesson['quizTotal'] ?? 3})',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.success,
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: state.comparativeTopics.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final topic = state.comparativeTopics[index];
        final title = (topic['title'] as String?) ??
            (topic['concept'] as String?) ??
            'Topic';
        final category = (topic['category'] as String?) ?? '';
        final rawSummary = (topic['concept'] as String?) ??
            (topic['summary'] as String?) ??
            (topic['christian_text'] as String?) ??
            (topic['christian_view'] as String?) ??
            '';
        final summary = HtmlContentNormalizer.toPlainText(rawSummary);
        final isRead = topic['isRead'] == true;
        final isGenerated = topic['is_generated'] == true;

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
                      if (category.isNotEmpty) StatusPill(label: category),
                      if (isGenerated) ...[
                        const SizedBox(width: 6),
                        StatusPill(
                          label: strings.isAr ? 'مخصّص لك' : 'Personalized',
                          icon: Icons.auto_awesome_rounded,
                        ),
                      ],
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
                  if (summary.isNotEmpty && summary != title) ...[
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

class _StudyStatItem extends StatelessWidget {
  const _StudyStatItem({
    required this.icon,
    required this.value,
    required this.label,
    required this.colors,
  });

  final IconData icon;
  final String value;
  final String label;
  final ElAppColors colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: colors.primaryCyan),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: colors.foreground,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: colors.mutedForeground,
          ),
        ),
      ],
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
  bool _showQuiz = false;
  final Map<int, int> _selectedAnswers = {};
  bool _quizSubmitted = false;

  final _questionController = TextEditingController();
  String? _topicAnswer;
  bool _asking = false;

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _quizQuestions {
    final raw = widget.lesson['quick_test'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  String _formatPracticalExamples(dynamic rawExamples) {
    if (rawExamples is String) return rawExamples;
    if (rawExamples is List) {
      final buf = StringBuffer();
      for (final item in rawExamples) {
        if (item is Map) {
          final title = (item['title'] as String?) ?? '';
          final context = (item['context'] as String?) ?? '';
          final story = (item['story'] as String?) ?? '';
          final takeaway = (item['takeaway'] as String?) ?? '';
          if (title.isNotEmpty) {
            buf.writeln(
              '### $title${context.isNotEmpty ? ' ($context)' : ''}\n',
            );
          }
          if (story.isNotEmpty) buf.writeln('$story\n');
          if (takeaway.isNotEmpty) buf.writeln('> **$takeaway**\n');
        }
      }
      return buf.toString().trim();
    }
    return '';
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

  int _computeQuizScore(List<Map<String, dynamic>> questions) {
    var score = 0;
    for (var i = 0; i < questions.length; i++) {
      final correctIdx = (questions[i]['correctIndex'] as num?)?.toInt() ?? 0;
      if (_selectedAnswers[i] == correctIdx) {
        score += 1;
      }
    }
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final isAr = strings.isAr;
    final lesson = widget.lesson;
    final lessonId = (lesson['id'] as String?) ?? '';

    final title = (lesson['title'] as String?) ?? 'Bible Study Lesson';
    final scriptureRef = (lesson['core_scripture_ref'] as String?) ??
        (lesson['scripture_reference'] as String?) ??
        '';
    final scriptureText = (lesson['core_scripture_text'] as String?) ??
        (lesson['scripture_text'] as String?) ??
        '';

    final deepDive = (lesson['deep_dive_html'] as String?) ??
        (lesson['explanation'] as String?) ??
        (lesson['content'] as String?) ??
        (lesson['concise_summary'] as String?) ??
        (lesson['summary'] as String?) ??
        '';
    final keyPoints = lesson['key_points'] is List
        ? (lesson['key_points'] as List).whereType<String>().toList()
        : const <String>[];
    final culturalBridge = (lesson['cultural_bridge_note'] as String?) ?? '';
    final simplified = (lesson['simplified_answer'] as String?) ??
        (lesson['simplified_explanation'] as String?) ??
        '';
    final examples = _formatPracticalExamples(
      lesson['practical_examples'] ?? lesson['application'],
    );
    final quizQuestions = _quizQuestions;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.90,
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
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (simplified.isNotEmpty)
                  FilterChip(
                    label: Text(strings.simplifyLesson),
                    selected: _showSimplified,
                    onSelected: (v) {
                      setState(() => _showSimplified = v);
                      if (v && lessonId.isNotEmpty) {
                        ref
                            .read(studyControllerProvider.notifier)
                            .recordLessonEvent(lessonId, eventType: 'simplify');
                      }
                    },
                  ),
                if (examples.isNotEmpty)
                  FilterChip(
                    label: Text(strings.practicalExamples),
                    selected: _showExamples,
                    onSelected: (v) {
                      setState(() => _showExamples = v);
                      if (v && lessonId.isNotEmpty) {
                        ref
                            .read(studyControllerProvider.notifier)
                            .recordLessonEvent(lessonId, eventType: 'examples');
                      }
                    },
                  ),
                if (quizQuestions.isNotEmpty)
                  FilterChip(
                    avatar: const Icon(Icons.quiz_outlined, size: 16),
                    label: Text(strings.takeQuiz),
                    selected: _showQuiz,
                    onSelected: (v) => setState(() => _showQuiz = v),
                  ),
              ],
            ),
            if (keyPoints.isNotEmpty && !_showSimplified) ...[
              const SizedBox(height: 14),
              GlassPanel(
                blurSigma: 0,
                backgroundColor: colors.surfaceLow,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final pt in keyPoints)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '• ',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: colors.primaryCyan,
                              ),
                            ),
                            Expanded(
                              child: BidiText(
                                pt,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            BidiMarkdown(
              data: _showSimplified && simplified.isNotEmpty
                  ? simplified
                  : deepDive,
              fallbackRtl: strings.language.isRtl,
            ),
            if (culturalBridge.isNotEmpty && !_showSimplified) ...[
              const SizedBox(height: 14),
              GlassPanel(
                blurSigma: 0,
                backgroundColor:
                    colors.primaryCyan.withValues(alpha: colors.isDark ? 0.09 : 0.06),
                borderColor: colors.primaryCyan.withValues(alpha: 0.25),
                child: BidiMarkdown(
                  data: culturalBridge,
                  fallbackRtl: strings.language.isRtl,
                ),
              ),
            ],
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
            if (_showQuiz && quizQuestions.isNotEmpty) ...[
              const SizedBox(height: 18),
              Divider(color: colors.border),
              const SizedBox(height: 12),
              Text(
                strings.takeQuiz,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(height: 12),
              for (var qIdx = 0; qIdx < quizQuestions.length; qIdx++) ...[
                _buildQuizQuestionCard(
                  qIdx: qIdx,
                  questionMap: quizQuestions[qIdx],
                  colors: colors,
                  isAr: isAr,
                ),
                const SizedBox(height: 12),
              ],
              if (!_quizSubmitted)
                ElPrimaryButton(
                  useGradient: true,
                  icon: Icons.fact_check_outlined,
                  label: isAr
                      ? 'تحقق من الإجابات وإتمام الدرس'
                      : 'Check Answers & Complete Lesson',
                  onPressed: _selectedAnswers.length < quizQuestions.length
                      ? null
                      : () {
                          final score = _computeQuizScore(quizQuestions);
                          setState(() => _quizSubmitted = true);
                          if (lessonId.isNotEmpty) {
                            ref
                                .read(studyControllerProvider.notifier)
                                .markLessonCompleted(
                                  lessonId,
                                  quizScore: score,
                                  quizTotal: quizQuestions.length,
                                );
                          }
                        },
                )
              else
                GlassPanel(
                  blurSigma: 0,
                  backgroundColor: colors.success.withValues(alpha: 0.12),
                  borderColor: colors.success.withValues(alpha: 0.35),
                  child: Text(
                    isAr
                        ? 'نتيجتك: ${_computeQuizScore(quizQuestions)} من ${quizQuestions.length} — تم تسجيل تقدمك ونقاط الخبرة!'
                        : 'Score: ${_computeQuizScore(quizQuestions)} / ${quizQuestions.length} — XP & lesson completion saved!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: colors.success,
                    ),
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
                hintText: isAr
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
            if (!_showQuiz)
              ElPrimaryButton(
                label: quizQuestions.isNotEmpty
                    ? strings.takeQuiz
                    : (isAr ? 'إتمام الدرس' : 'Mark Lesson Completed'),
                icon: quizQuestions.isNotEmpty
                    ? Icons.quiz_outlined
                    : Icons.check_circle_outline_rounded,
                useGradient: true,
                onPressed: () {
                  if (quizQuestions.isNotEmpty) {
                    setState(() => _showQuiz = true);
                    return;
                  }
                  if (lessonId.isNotEmpty) {
                    ref
                        .read(studyControllerProvider.notifier)
                        .markLessonCompleted(lessonId);
                  }
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuizQuestionCard({
    required int qIdx,
    required Map<String, dynamic> questionMap,
    required ElAppColors colors,
    required bool isAr,
  }) {
    final questionText = (questionMap['question'] as String?) ?? '';
    final options = questionMap['options'] is List
        ? (questionMap['options'] as List).map((e) => '$e').toList()
        : const <String>[];
    final correctIndex = (questionMap['correctIndex'] as num?)?.toInt() ?? 0;
    final explanation = (questionMap['explanation'] as String?) ?? '';
    final picked = _selectedAnswers[qIdx];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BidiText(
            '${qIdx + 1}. $questionText',
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          for (var optIdx = 0; optIdx < options.length; optIdx++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _quizSubmitted
                    ? null
                    : () => setState(() => _selectedAnswers[qIdx] = optIdx),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _quizSubmitted
                        ? (optIdx == correctIndex
                            ? colors.success.withValues(alpha: 0.14)
                            : (picked == optIdx
                                ? colors.danger.withValues(alpha: 0.12)
                                : colors.surfaceLow))
                        : (picked == optIdx
                            ? colors.primaryCyan.withValues(alpha: 0.15)
                            : colors.surfaceLow),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _quizSubmitted
                          ? (optIdx == correctIndex
                              ? colors.success
                              : (picked == optIdx
                                  ? colors.danger
                                  : colors.border))
                          : (picked == optIdx
                              ? colors.primaryCyan
                              : colors.border),
                    ),
                  ),
                  child: BidiText(
                    options[optIdx],
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          if (_quizSubmitted && explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            BidiText(
              explanation,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.mutedForeground,
                height: 1.45,
              ),
            ),
          ],
        ],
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
    final isAr = strings.isAr;

    final title = (topic['title'] as String?) ??
        (topic['concept'] as String?) ??
        'Comparative Study';
    final concept = (topic['concept'] as String?) ?? '';

    final christianHeading = (topic['christian_heading'] as String?) ??
        (isAr ? 'المنظور الكتابي المسيحي' : 'Biblical / Christian Perspective');
    final christianView = (topic['christian_text'] as String?) ??
        (topic['christian_view'] as String?) ??
        (topic['biblical_perspective'] as String?) ??
        '';
    final christianQuote = (topic['christian_quote'] as String?) ?? '';
    final christianRef = (topic['christian_ref'] as String?) ?? '';
    final christianPillars = topic['christian_pillars'] is List
        ? (topic['christian_pillars'] as List).map((e) => '$e').toList()
        : const <String>[];

    final islamicHeading = (topic['islam_heading'] as String?) ??
        (isAr
            ? 'المنظور في التراث الإسلامي'
            : 'Perspective in Islamic Tradition');
    final islamicView = (topic['islam_text'] as String?) ??
        (topic['islamic_view'] as String?) ??
        (topic['quranic_perspective'] as String?) ??
        '';
    final islamicQuote = (topic['islam_quote'] as String?) ?? '';
    final islamicRef = (topic['islam_ref'] as String?) ?? '';
    final islamicPillars = topic['islam_pillars'] is List
        ? (topic['islam_pillars'] as List).map((e) => '$e').toList()
        : const <String>[];

    final analysis = (topic['comparative_analysis'] as String?) ??
        (topic['content'] as String?) ??
        (topic['summary'] as String?) ??
        '';

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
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
            if (concept.isNotEmpty && concept != title) ...[
              const SizedBox(height: 6),
              BidiText(
                concept,
                style: TextStyle(
                  fontSize: 14,
                  color: colors.mutedForeground,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (christianView.isNotEmpty) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(label: christianHeading),
              ),
              const SizedBox(height: 10),
              BidiMarkdown(
                data: christianView,
                fallbackRtl: strings.language.isRtl,
              ),
              if (christianQuote.isNotEmpty) ...[
                const SizedBox(height: 10),
                GlassPanel(
                  blurSigma: 0,
                  backgroundColor: colors.surfaceLow,
                  child: BidiText(
                    christianRef.isNotEmpty
                        ? '“$christianQuote” — $christianRef'
                        : '“$christianQuote”',
                    style: const TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
              if (christianPillars.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in christianPillars) StatusPill(label: p),
                  ],
                ),
              ],
              const SizedBox(height: 18),
            ],
            if (islamicView.isNotEmpty) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(label: islamicHeading),
              ),
              const SizedBox(height: 10),
              BidiMarkdown(
                data: islamicView,
                fallbackRtl: strings.language.isRtl,
              ),
              if (islamicQuote.isNotEmpty) ...[
                const SizedBox(height: 10),
                GlassPanel(
                  blurSigma: 0,
                  backgroundColor: colors.surfaceLow,
                  child: BidiText(
                    islamicRef.isNotEmpty
                        ? '“$islamicQuote” — $islamicRef'
                        : '“$islamicQuote”',
                    style: const TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
              if (islamicPillars.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in islamicPillars) StatusPill(label: p),
                  ],
                ),
              ],
              const SizedBox(height: 18),
            ],
            if (analysis.isNotEmpty) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(
                  label: isAr
                      ? 'التحليل الأكاديمي المقارن'
                      : 'Comparative Academic Analysis',
                ),
              ),
              const SizedBox(height: 8),
              BidiMarkdown(
                data: analysis,
                fallbackRtl: strings.language.isRtl,
              ),
              const SizedBox(height: 20),
            ],
            ElPrimaryButton(
              label: isAr
                  ? 'ناقش هذا الموضوع بعمق في المحادثة'
                  : 'Explore Deeper in Theological Chat',
              icon: Icons.chat_outlined,
              useGradient: true,
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(activeTabProvider.notifier).selectTab(0);
                ref.read(chatControllerProvider.notifier).sendPrompt(
                      isAr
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
