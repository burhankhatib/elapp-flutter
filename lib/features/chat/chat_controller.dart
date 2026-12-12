import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_language.dart';
import '../../core/storage/offline_cache_service.dart';
import '../auth/auth_controller.dart';
import 'chat_models.dart';

class ChatController extends Notifier<ChatWorkspaceState> {
  static const Uuid _uuid = Uuid();
  Timer? _flushTimer;

  @override
  ChatWorkspaceState build() {
    ref.onDispose(() {
      _flushTimer?.cancel();
    });
    Future.microtask(refreshHistory);
    final cached = ref
        .read(offlineCacheServiceProvider)
        .readCachedHistoryList()
        .map(ChatHistorySummary.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList();
    return ChatWorkspaceState(history: cached);
  }

  void setTradition(TheologicalTradition tradition) {
    state = state.copyWith(tradition: tradition);
    // Persist non-blocking if signed in
    final auth = ref.read(authControllerProvider);
    if (auth.isSignedIn) {
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .savePreferences({'theologicalTradition': tradition.apiValue})
            .catchError((_) {}),
      );
    }
  }

  void startNewChat() {
    if (state.isStreaming) return;
    state = state.copyWith(
      clearConversationId: true,
      messages: const [],
      clearError: true,
    );
  }

  Future<void> refreshHistory() async {
    state = state.copyWith(isLoadingHistory: true);
    try {
      final raw = await ref.read(elAppApiClientProvider).fetchHistory();
      final parsed = raw
          .map(ChatHistorySummary.fromJson)
          .where((item) => item.id.isNotEmpty)
          .toList();
      await ref
          .read(offlineCacheServiceProvider)
          .cacheHistoryList(parsed.map((e) => e.toJson()).toList());
      state = state.copyWith(history: parsed, isLoadingHistory: false);
    } catch (_) {
      state = state.copyWith(isLoadingHistory: false);
    }
  }

  Future<void> loadConversation(String id) async {
    if (state.isStreaming) return;
    state = state.copyWith(isLoadingHistory: true, clearError: true);
    try {
      final detail =
          await ref.read(elAppApiClientProvider).fetchConversation(id);
      final rawMsgs = detail['messages'];
      final loaded = <ChatMessage>[];
      if (rawMsgs is List) {
        for (final item in rawMsgs) {
          if (item is Map<String, dynamic>) {
            final content = (item['content'] as String?) ?? '';
            if (content.trim().isEmpty) continue;
            loaded.add(
              ChatMessage(
                id: (item['id'] as String?) ?? _uuid.v4(),
                role: (item['role'] as String?) ?? 'assistant',
                content: content,
                createdAt: DateTime.tryParse(
                      (item['created_at'] as String?) ?? '',
                    ) ??
                    DateTime.now(),
              ),
            );
          }
        }
      }
      final tradition =
          TheologicalTradition.fromApi(detail['tradition'] as String?);
      state = state.copyWith(
        conversationId: id,
        messages: loaded,
        tradition: tradition,
        isLoadingHistory: false,
      );
    } catch (err) {
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: err.toString(),
      );
    }
  }

  Future<void> deleteConversation(String id) async {
    try {
      await ref.read(elAppApiClientProvider).deleteConversation(id);
      final remaining = state.history.where((h) => h.id != id).toList();
      final clearActive = state.conversationId == id;
      state = state.copyWith(
        history: remaining,
        clearConversationId: clearActive,
        messages: clearActive ? const [] : state.messages,
      );
    } catch (err) {
      state = state.copyWith(errorMessage: err.toString());
    }
  }

  /// Sends a prompt and streams the AI theological response with 32ms frame throttling.
  Future<void> sendPrompt(String rawPrompt) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || state.isStreaming) return;

    final userMsg = ChatMessage(
      id: _uuid.v4(),
      role: 'user',
      content: prompt,
      createdAt: DateTime.now(),
    );
    final assistantId = _uuid.v4();
    final assistantPlaceholder = ChatMessage(
      id: assistantId,
      role: 'assistant',
      content: '',
      createdAt: DateTime.now(),
      isStreaming: true,
    );

    final outgoingMessages = [...state.messages, userMsg];
    state = state.copyWith(
      messages: [...outgoingMessages, assistantPlaceholder],
      isStreaming: true,
      clearError: true,
    );

    final accumulated = StringBuffer();
    var dirty = false;

    void flushToState({bool done = false}) {
      final updated = state.messages.map((m) {
        if (m.id == assistantId) {
          return m.copyWith(
            content: accumulated.toString(),
            isStreaming: !done,
          );
        }
        return m;
      }).toList();
      state = state.copyWith(
        messages: updated,
        isStreaming: !done,
      );
      dirty = false;
    }

    // 32ms (~30fps) throttle prevents layout jitter on mixed Arabic/Latin markdown
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(const Duration(milliseconds: 32), (_) {
      if (dirty) flushToState();
    });

    try {
      final lang = ref.read(appLanguageProvider);
      final resolvedId = await ref.read(elAppApiClientProvider).streamChat(
            uiMessages:
                outgoingMessages.map((m) => m.toVercelUiMessage()).toList(),
            language: lang,
            conversationId: state.conversationId,
            tradition: state.tradition.apiValue,
            onDelta: (delta) {
              accumulated.write(delta);
              dirty = true;
            },
          );

      _flushTimer?.cancel();
      flushToState(done: true);
      if (resolvedId != null && resolvedId.isNotEmpty) {
        state = state.copyWith(conversationId: resolvedId);
      }
      unawaited(refreshHistory());
    } catch (err) {
      _flushTimer?.cancel();
      final updated = state.messages
          .where((m) => !(m.id == assistantId && accumulated.isEmpty))
          .map((m) => m.id == assistantId ? m.copyWith(isStreaming: false) : m)
          .toList();
      state = state.copyWith(
        messages: updated,
        isStreaming: false,
        errorMessage: err.toString(),
      );
    }
  }
}

final chatControllerProvider =
    NotifierProvider<ChatController, ChatWorkspaceState>(ChatController.new);

/// Active bottom-navigation tab index (`0` = Chat, `1` = Bible, `2` = Study, `3` = Explore, `4` = Account).
class ActiveTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void selectTab(int index) {
    state = index.clamp(0, 4);
  }
}

final activeTabProvider =
    NotifierProvider<ActiveTabNotifier, int>(ActiveTabNotifier.new);
