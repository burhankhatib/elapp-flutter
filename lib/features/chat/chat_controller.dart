import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_language.dart';
import '../../core/storage/offline_cache_service.dart';
import '../auth/auth_controller.dart';
import 'biblical_characters_data.dart';
import 'chat_models.dart';

class ChatController extends Notifier<ChatWorkspaceState> {
  static const Uuid _uuid = Uuid();
  static const String _traditionStorageKey = 'elapp_theological_tradition';
  static const String _traditionPendingSyncKey =
      'elapp_theological_tradition_pending_sync';
  Timer? _flushTimer;

  @override
  ChatWorkspaceState build() {
    ref.onDispose(() {
      _flushTimer?.cancel();
    });

    final prefs = ref.read(sharedPreferencesProvider);
    final savedTraditionCode = prefs.getString(_traditionStorageKey);
    final initialTradition = TheologicalTradition.fromApi(savedTraditionCode);

    // Sync conversation history whenever authentication user changes.
    ref.listen(authControllerProvider, (prev, next) {
      if (!next.isInitialized) return;
      if (prev?.isInitialized != true || prev?.user?.id != next.user?.id) {
        unawaited(refreshHistory());
      }
    });

    // Synchronize theological tradition with `/api/preferences` without losing local choices.
    ref.listen<Map<String, dynamic>?>(syncedPreferencesProvider, (prev, remote) {
      if (remote == null || remote.isEmpty) return;
      _applySyncedTradition(remote);
    });

    final syncedNow = ref.read(syncedPreferencesProvider);
    if (syncedNow != null && syncedNow.isNotEmpty) {
      Future.microtask(() => _applySyncedTradition(syncedNow));
    }

    Future.microtask(refreshHistory);
    final cached = ref
        .read(offlineCacheServiceProvider)
        .readCachedHistoryList()
        .map(ChatHistorySummary.fromJson)
        .where((item) => item.id.isNotEmpty)
        .toList();
    return ChatWorkspaceState(
      history: cached,
      tradition: initialTradition,
    );
  }

  void _applySyncedTradition(Map<String, dynamic> remote) {
    final prefs = ref.read(sharedPreferencesProvider);
    final hasPendingLocalChoice =
        prefs.getBool(_traditionPendingSyncKey) ?? false;

    if (hasPendingLocalChoice) {
      // User explicitly chose a doctrine locally (e.g. before sign-in or while offline);
      // push their choice up to `/api/preferences` instead of reverting to DB default.
      final localChoice = state.tradition;
      if (ref.read(authControllerProvider).isSignedIn) {
        unawaited(
          ref
              .read(elAppApiClientProvider)
              .savePreferences({'theologicalTradition': localChoice.apiValue})
              .then((_) async {
                await prefs.setBool(_traditionPendingSyncKey, false);
              })
              .catchError((_) {}),
        );
      }
      return;
    }

    final remoteTradition = remote['theological_tradition'] as String?;
    if (remoteTradition != null && remoteTradition.isNotEmpty) {
      final resolved = TheologicalTradition.fromApi(remoteTradition);
      state = state.copyWith(tradition: resolved);
      unawaited(prefs.setString(_traditionStorageKey, resolved.apiValue));
    }
  }

  Future<void> setTradition(TheologicalTradition tradition) async {
    state = state.copyWith(tradition: tradition);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_traditionStorageKey, tradition.apiValue);
    await prefs.setBool(_traditionPendingSyncKey, true);

    final auth = ref.read(authControllerProvider);
    if (auth.isSignedIn) {
      try {
        await ref
            .read(elAppApiClientProvider)
            .savePreferences({'theologicalTradition': tradition.apiValue});
        await prefs.setBool(_traditionPendingSyncKey, false);
      } catch (_) {
        // Keep `_traditionPendingSyncKey = true` so next sync retries automatically.
      }
    }
  }

  /// Activates one or more Biblical/Historical characters (or clears back to `'theologian'`).
  void setCharacters(List<String> characterIds, {bool startFreshThread = true}) {
    if (state.isStreaming) return;
    final cleanIds = <String>[];
    for (final raw in characterIds) {
      final found = findBiblicalCharacter(raw);
      if (found != null && !cleanIds.contains(found.id)) {
        cleanIds.add(found.id);
      }
    }

    final keepFocus = state.focusedCharacterId != null &&
            cleanIds.contains(state.focusedCharacterId)
        ? state.focusedCharacterId
        : null;

    state = state.copyWith(
      selectedCharacterIds: List<String>.unmodifiable(cleanIds),
      focusedCharacterId: keepFocus,
      clearFocusedCharacter: keepFocus == null,
      clearActiveBook: cleanIds.isNotEmpty ? true : false,
      clearConversationId: startFreshThread,
      messages: startFreshThread ? const [] : state.messages,
      clearError: true,
    );

    if (ref.read(authControllerProvider).isSignedIn) {
      final personaVal = cleanIds.isEmpty ? 'theologian' : cleanIds.join(',');
      unawaited(
        ref
            .read(elAppApiClientProvider)
            .savePreferences({'activePersona': personaVal})
            .catchError((_) {}),
      );
    }
  }

  void clearCharacters({bool startFreshThread = true}) {
    setCharacters(const [], startFreshThread: startFreshThread);
  }

  void toggleFocusedCharacter(String characterId) {
    if (!state.selectedCharacterIds.contains(characterId)) return;
    if (state.focusedCharacterId == characterId) {
      state = state.copyWith(clearFocusedCharacter: true);
    } else {
      state = state.copyWith(focusedCharacterId: characterId);
    }
  }

  /// Activates RAG-grounded "Chat with a Book" mode (`mode: 'book'`, `bookTitle`, `bookId`).
  void startBookChat(ActiveBookContext book) {
    if (state.isStreaming) return;
    state = state.copyWith(
      activeBook: book,
      selectedCharacterIds: const [],
      clearFocusedCharacter: true,
      clearConversationId: true,
      messages: const [],
      clearError: true,
    );
  }

  void exitBookMode({bool startFreshThread = true}) {
    if (state.isStreaming) return;
    state = state.copyWith(
      clearActiveBook: true,
      clearConversationId: startFreshThread,
      messages: startFreshThread ? const [] : state.messages,
      clearError: true,
    );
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
    if (!ref.mounted) return;
    state = state.copyWith(isLoadingHistory: true);
    try {
      final raw = await ref.read(elAppApiClientProvider).fetchHistory();
      if (!ref.mounted) return;
      final parsed = raw
          .map(ChatHistorySummary.fromJson)
          .where((item) => item.id.isNotEmpty)
          .toList();
      await ref
          .read(offlineCacheServiceProvider)
          .cacheHistoryList(parsed.map((e) => e.toJson()).toList());
      if (!ref.mounted) return;
      state = state.copyWith(history: parsed, isLoadingHistory: false);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoadingHistory: false);
    }
  }

  Future<void> loadConversation(String id) async {
    if (state.isStreaming) return;
    state = state.copyWith(isLoadingHistory: true, clearError: true);
    try {
      final detail =
          await ref.read(elAppApiClientProvider).fetchConversation(id);
      final rawPersona = detail['persona'] as String?;
      final restoredChars = parsePersonaIds(rawPersona);
      final rawMsgs = detail['messages'];
      final loaded = <ChatMessage>[];
      if (rawMsgs is List) {
        for (final item in rawMsgs) {
          if (item is Map<String, dynamic>) {
            final content = (item['content'] as String?) ?? '';
            if (content.trim().isEmpty) continue;
            final role = (item['role'] as String?) ?? 'assistant';
            loaded.add(
              ChatMessage(
                id: (item['id'] as String?) ?? _uuid.v4(),
                role: role,
                content: content,
                persona: role == 'assistant' ? rawPersona : null,
                createdAt: DateTime.tryParse(
                      (item['created_at'] as String?) ?? '',
                    ) ??
                    DateTime.now(),
              ),
            );
          }
        }
      }
      state = state.copyWith(
        conversationId: id,
        messages: loaded,
        selectedCharacterIds: restoredChars,
        clearFocusedCharacter: true,
        clearActiveBook: true,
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

  /// Sends a prompt and streams the AI theological, character, or book-grounded response.
  Future<void> sendPrompt(String rawPrompt) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || state.isStreaming) return;

    final activePersona = state.personaApiValue;
    final activeBook = state.activeBook;
    final focusedPersona =
        state.isMultiCharacter ? state.focusedCharacterId : null;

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
      persona: activePersona,
    );

    final outgoingMessages = [...state.messages, userMsg];
    state = state.copyWith(
      messages: [...outgoingMessages, assistantPlaceholder],
      isStreaming: true,
      clearError: true,
    );

    final accumulated = StringBuffer();
    ChatWorshipPayload? accumulatedWorship;
    var dirty = false;

    void flushToState({bool done = false}) {
      final updated = state.messages.map((m) {
        if (m.id == assistantId) {
          return m.copyWith(
            content: accumulated.toString(),
            isStreaming: !done,
            worshipPayload: accumulatedWorship,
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
            persona: activePersona,
            focusedPersona: focusedPersona,
            mode: activeBook != null ? 'book' : 'general',
            bookTitle: activeBook?.canonicalTitle,
            bookId: activeBook?.id,
            onDelta: (delta) {
              accumulated.write(delta);
              dirty = true;
            },
            onWorshipToolOutput: (toolJson) {
              final incoming = ChatWorshipPayload.fromToolJson(toolJson);
              if (incoming.hasContent) {
                accumulatedWorship = accumulatedWorship == null
                    ? incoming
                    : accumulatedWorship!.merge(incoming);
                dirty = true;
              }
            },
          );

      _flushTimer?.cancel();
      if (!ref.mounted) return;
      flushToState(done: true);
      if (resolvedId != null && resolvedId.isNotEmpty) {
        state = state.copyWith(conversationId: resolvedId);
      }
      unawaited(refreshHistory());
    } catch (err) {
      _flushTimer?.cancel();
      if (!ref.mounted) return;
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
