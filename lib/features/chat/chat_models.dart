import 'package:flutter/foundation.dart';

import '../../core/l10n/app_language.dart';

enum TheologicalTradition {
  genericProtestant('generic_protestant', 'Protestant', 'بروتستانتي عام'),
  reformed('reformed', 'Reformed', 'مُصلَح'),
  coptic('coptic', 'Coptic Orthodox', 'قبطي أرثوذكسي'),
  orthodox('orthodox', 'Eastern Orthodox', 'أرثوذكسي شرقي'),
  catholic('catholic', 'Catholic', 'كاثوليكي'),
  maronite('maronite', 'Maronite', 'ماروني'),
  anglican('anglican', 'Anglican', 'أنجليكاني'),
  pentecostal('pentecostal', 'Pentecostal', 'خمسيني'),
  mbb('mbb', 'Contextual (MBB)', 'خلفيات الشرق الأوسط');

  const TheologicalTradition(this.apiValue, this.labelEn, this.labelAr);

  final String apiValue;
  final String labelEn;
  final String labelAr;

  String label(bool isAr) => isAr ? labelAr : labelEn;

  static TheologicalTradition fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return TheologicalTradition.genericProtestant;
    }
    final clean = raw.trim().toLowerCase();
    for (final t in TheologicalTradition.values) {
      if (t.apiValue == clean) return t;
    }
    return TheologicalTradition.genericProtestant;
  }
}

/// Active RAG book context for "Chat with a Book" (`mode: 'book'` on `/api/chat`).
@immutable
class ActiveBookContext {
  const ActiveBookContext({
    required this.id,
    required this.canonicalTitle,
    this.author = '',
    this.category = '',
    this.coverUrl = '',
    this.translations = const {},
  });

  final String id;
  final String canonicalTitle;
  final String author;
  final String category;
  final String coverUrl;
  final Map<String, dynamic> translations;

  factory ActiveBookContext.fromBookMap(Map<String, dynamic> book) {
    final rawTrans = book['translations'];
    return ActiveBookContext(
      id: '${book['id'] ?? ''}',
      canonicalTitle: (book['title'] as String?) ?? 'Book',
      author: (book['author'] as String?) ?? '',
      category: (book['category'] as String?) ?? '',
      coverUrl: (book['cover_url'] as String?) ??
          (book['cover_image'] as String?) ??
          (book['coverUrl'] as String?) ??
          '',
      translations: rawTrans is Map
          ? Map<String, dynamic>.from(rawTrans)
          : const <String, dynamic>{},
    );
  }

  String localizedTitle(AppLanguage lang) {
    final entry = translations[lang.code];
    if (entry is Map) {
      final loc = (entry['title'] as String?)?.trim() ?? '';
      if (loc.isNotEmpty && loc != 'N/A') return loc;
    }
    return canonicalTitle;
  }
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.isStreaming = false,
    this.persona,
  });

  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final bool isStreaming;
  final String? persona;

  bool get isUser => role == 'user';

  ChatMessage copyWith({
    String? content,
    bool? isStreaming,
    String? persona,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      persona: persona ?? this.persona,
    );
  }

  Map<String, dynamic> toVercelUiMessage() => {
        'id': id,
        'role': role,
        'parts': [
          {'type': 'text', 'text': content},
        ],
      };
}

@immutable
class ChatHistorySummary {
  const ChatHistorySummary({
    required this.id,
    required this.title,
    required this.createdAt,
    this.persona,
  });

  final String id;
  final String title;
  final String createdAt;
  final String? persona;

  factory ChatHistorySummary.fromJson(Map<String, dynamic> json) {
    return ChatHistorySummary(
      id: (json['id'] as String?) ?? '',
      title: (json['query'] as String?) ??
          (json['title'] as String?) ??
          'Conversation',
      createdAt: (json['created_at'] as String?) ?? '',
      persona: json['persona'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'query': title,
        'created_at': createdAt,
        'type': 'chat',
        if (persona != null) 'persona': persona,
      };
}

@immutable
class ChatWorkspaceState {
  const ChatWorkspaceState({
    this.conversationId,
    this.messages = const [],
    this.history = const [],
    this.tradition = TheologicalTradition.genericProtestant,
    this.selectedCharacterIds = const [],
    this.focusedCharacterId,
    this.activeBook,
    this.isStreaming = false,
    this.isLoadingHistory = false,
    this.errorMessage,
  });

  final String? conversationId;
  final List<ChatMessage> messages;
  final List<ChatHistorySummary> history;
  final TheologicalTradition tradition;
  final List<String> selectedCharacterIds;
  final String? focusedCharacterId;
  final ActiveBookContext? activeBook;
  final bool isStreaming;
  final bool isLoadingHistory;
  final String? errorMessage;

  bool get hasActiveCharacters => selectedCharacterIds.isNotEmpty;
  bool get isMultiCharacter => selectedCharacterIds.length > 1;
  bool get isBookMode => activeBook != null;

  String get personaApiValue => selectedCharacterIds.isEmpty
      ? 'theologian'
      : selectedCharacterIds.join(',');

  ChatWorkspaceState copyWith({
    String? conversationId,
    bool clearConversationId = false,
    List<ChatMessage>? messages,
    List<ChatHistorySummary>? history,
    TheologicalTradition? tradition,
    List<String>? selectedCharacterIds,
    String? focusedCharacterId,
    bool clearFocusedCharacter = false,
    ActiveBookContext? activeBook,
    bool clearActiveBook = false,
    bool? isStreaming,
    bool? isLoadingHistory,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChatWorkspaceState(
      conversationId: clearConversationId
          ? null
          : (conversationId ?? this.conversationId),
      messages: messages ?? this.messages,
      history: history ?? this.history,
      tradition: tradition ?? this.tradition,
      selectedCharacterIds: selectedCharacterIds ?? this.selectedCharacterIds,
      focusedCharacterId: clearFocusedCharacter
          ? null
          : (focusedCharacterId ?? this.focusedCharacterId),
      activeBook: clearActiveBook ? null : (activeBook ?? this.activeBook),
      isStreaming: isStreaming ?? this.isStreaming,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
