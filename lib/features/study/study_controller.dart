import 'dart:async';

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
    this.isGeneratingComparative = false,
    this.loadedLanguageCode = '',
    this.errorMessage,
  });

  final List<Map<String, dynamic>> lessons;
  final Map<String, dynamic>? studyProfile;
  final List<Map<String, dynamic>> comparativeTopics;
  final bool isLoadingBibleStudy;
  final bool isGeneratingLesson;
  final bool isLoadingComparative;
  final bool isGeneratingComparative;
  final String loadedLanguageCode;
  final String? errorMessage;

  StudyHubState copyWith({
    List<Map<String, dynamic>>? lessons,
    Map<String, dynamic>? studyProfile,
    List<Map<String, dynamic>>? comparativeTopics,
    bool? isLoadingBibleStudy,
    bool? isGeneratingLesson,
    bool? isLoadingComparative,
    bool? isGeneratingComparative,
    String? loadedLanguageCode,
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
      isGeneratingComparative:
          isGeneratingComparative ?? this.isGeneratingComparative,
      loadedLanguageCode: loadedLanguageCode ?? this.loadedLanguageCode,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class StudyController extends Notifier<StudyHubState> {
  int _bibleStudyEpoch = 0;
  int _comparativeEpoch = 0;

  @override
  StudyHubState build() {
    // Re-fetch Bible Study & Comparative Theology immediately whenever user language changes!
    ref.listen<AppLanguage>(appLanguageProvider, (prev, next) {
      if (prev != next) {
        // Clear stale-language cards immediately while loading the new language
        state = state.copyWith(
          lessons: const [],
          comparativeTopics: const [],
          clearError: true,
        );
        unawaited(refreshAll());
      }
    });

    // Re-fetch when authentication identity changes (guest -> signed-in user or sign-out).
    ref.listen(authControllerProvider, (prev, next) {
      if (!next.isInitialized) return;
      final prevUserId = prev?.user?.id;
      final nextUserId = next.user?.id;
      if (prev?.isInitialized != true || prevUserId != nextUserId) {
        unawaited(refreshAll());
      }
    });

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
    final epoch = ++_bibleStudyEpoch;
    final lang = ref.read(appLanguageProvider);
    state = state.copyWith(isLoadingBibleStudy: true, clearError: true);
    try {
      final data =
          await ref.read(elAppApiClientProvider).fetchBibleStudy(language: lang);
      if (!ref.mounted || epoch != _bibleStudyEpoch) return;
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
        loadedLanguageCode: lang.code,
        isLoadingBibleStudy: false,
      );
    } catch (err) {
      if (!ref.mounted || epoch != _bibleStudyEpoch) return;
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

  Future<void> recordLessonEvent(
    String lessonId, {
    required String eventType,
    int? quizScore,
    int? quizTotal,
  }) async {
    try {
      final lang = ref.read(appLanguageProvider);
      await ref.read(elAppApiClientProvider).updateBibleStudyProgress(
        payload: {
          'action': 'record_progress',
          'eventType': eventType,
          'lessonId': lessonId,
          'lang': lang.code,
          if (quizScore != null) 'quizScore': quizScore,
          if (quizTotal != null) 'quizTotal': quizTotal,
        },
      );
      await loadBibleStudy();
    } catch (_) {}
  }

  Future<void> markLessonCompleted(
    String lessonId, {
    int? quizScore,
    int? quizTotal,
  }) async {
    await recordLessonEvent(
      lessonId,
      eventType: quizScore != null ? 'submit_quiz' : 'complete_lesson',
      quizScore: quizScore,
      quizTotal: quizTotal,
    );
  }

  Future<void> loadComparativeTopics() async {
    final epoch = ++_comparativeEpoch;
    final lang = ref.read(appLanguageProvider);
    state = state.copyWith(isLoadingComparative: true);
    try {
      final topics = await ref
          .read(elAppApiClientProvider)
          .fetchComparativeTopics(language: lang);
      if (!ref.mounted || epoch != _comparativeEpoch) return;
      state = state.copyWith(
        comparativeTopics: topics,
        loadedLanguageCode: lang.code,
        isLoadingComparative: false,
      );
    } catch (err) {
      if (!ref.mounted || epoch != _comparativeEpoch) return;
      state = state.copyWith(
        isLoadingComparative: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<bool> generatePersonalComparativeTopic({String? conversationId}) async {
    if (state.isGeneratingComparative) return false;
    state = state.copyWith(isGeneratingComparative: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      await ref.read(elAppApiClientProvider).generatePersonalComparativeStudy(
            language: lang,
            conversationId: conversationId,
          );
      await loadComparativeTopics();
      state = state.copyWith(isGeneratingComparative: false);
      return true;
    } catch (err) {
      state = state.copyWith(
        isGeneratingComparative: false,
        errorMessage: err.toString(),
      );
      return false;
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
