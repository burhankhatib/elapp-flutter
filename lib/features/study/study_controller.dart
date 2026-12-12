import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../auth/auth_controller.dart';

@immutable
class StudyHubState {
  const StudyHubState({
    this.lessons = const [],
    this.studyProfile,
    this.comparativeTopics = const [],
    this.isLoadingBibleStudy = false,
    this.isGeneratingLesson = false,
    this.isLoadingComparative = false,
    this.errorMessage,
  });

  final List<Map<String, dynamic>> lessons;
  final Map<String, dynamic>? studyProfile;
  final List<Map<String, dynamic>> comparativeTopics;
  final bool isLoadingBibleStudy;
  final bool isGeneratingLesson;
  final bool isLoadingComparative;
  final String? errorMessage;

  StudyHubState copyWith({
    List<Map<String, dynamic>>? lessons,
    Map<String, dynamic>? studyProfile,
    List<Map<String, dynamic>>? comparativeTopics,
    bool? isLoadingBibleStudy,
    bool? isGeneratingLesson,
    bool? isLoadingComparative,
    String? errorMessage,
    bool clearError = false,
  }) {
    return StudyHubState(
      lessons: lessons ?? this.lessons,
      studyProfile: studyProfile ?? this.studyProfile,
      comparativeTopics: comparativeTopics ?? this.comparativeTopics,
      isLoadingBibleStudy: isLoadingBibleStudy ?? this.isLoadingBibleStudy,
      isGeneratingLesson: isGeneratingLesson ?? this.isGeneratingLesson,
      isLoadingComparative: isLoadingComparative ?? this.isLoadingComparative,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class StudyController extends Notifier<StudyHubState> {
  @override
  StudyHubState build() {
    Future.microtask(refreshAll);
    return const StudyHubState();
  }

  Future<void> refreshAll() async {
    await Future.wait([
      loadBibleStudy(),
      loadComparativeTopics(),
    ]);
  }

  Future<void> loadBibleStudy() async {
    state = state.copyWith(isLoadingBibleStudy: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      final data =
          await ref.read(elAppApiClientProvider).fetchBibleStudy(language: lang);
      final rawLessons = data['lessons'];
      final lessons = rawLessons is List
          ? rawLessons
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const <Map<String, dynamic>>[];

      state = state.copyWith(
        lessons: lessons,
        studyProfile: data['profile'] is Map<String, dynamic>
            ? data['profile'] as Map<String, dynamic>
            : null,
        isLoadingBibleStudy: false,
      );
    } catch (err) {
      state = state.copyWith(
        isLoadingBibleStudy: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> generateNewLesson({String customTopic = ''}) async {
    state = state.copyWith(isGeneratingLesson: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      await ref.read(elAppApiClientProvider).generateBibleStudyLesson(
            language: lang,
            customTopic: customTopic,
          );
      await loadBibleStudy();
      state = state.copyWith(isGeneratingLesson: false);
    } catch (err) {
      state = state.copyWith(
        isGeneratingLesson: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> markLessonCompleted(String lessonId, {int? quizScore}) async {
    try {
      final lang = ref.read(appLanguageProvider);
      await ref.read(elAppApiClientProvider).updateBibleStudyProgress(
        payload: {
          'action': 'complete_lesson',
          'lessonId': lessonId,
          'lang': lang.code,
          if (quizScore != null) 'quizScore': quizScore,
        },
      );
      await loadBibleStudy();
    } catch (_) {}
  }

  Future<void> loadComparativeTopics() async {
    state = state.copyWith(isLoadingComparative: true);
    try {
      final lang = ref.read(appLanguageProvider);
      final topics = await ref
          .read(elAppApiClientProvider)
          .fetchComparativeTopics(language: lang);
      state = state.copyWith(
        comparativeTopics: topics,
        isLoadingComparative: false,
      );
    } catch (err) {
      state = state.copyWith(
        isLoadingComparative: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> markComparativeRead(String topicId) async {
    try {
      await ref.read(elAppApiClientProvider).markComparativeTopicRead(topicId);
    } catch (_) {}
  }
}

final studyControllerProvider =
    NotifierProvider<StudyController, StudyHubState>(StudyController.new);
