import 'package:flutter/foundation.dart';

enum TheologicalTradition {
  genericProtestant('generic_protestant', 'Protestant', 'بروتستانتي عام'),
  reformed('reformed', 'Reformed', 'مُصلَح'),
  catholic('catholic', 'Catholic', 'كاثوليكي'),
  orthodox('orthodox', 'Orthodox', 'أرثوذكسي'),
  mbb('mbb', 'Contextual (MBB)', 'خلفيات الشرق الأوسط');

  const TheologicalTradition(this.apiValue, this.labelEn, this.labelAr);

  final String apiValue;
  final String labelEn;
  final String labelAr;

  String label(bool isAr) => isAr ? labelAr : labelEn;

  static TheologicalTradition fromApi(String? raw) {
    for (final t in TheologicalTradition.values) {
      if (t.apiValue == raw) return t;
    }
    return TheologicalTradition.genericProtestant;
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
  });

  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final bool isStreaming;

  bool get isUser => role == 'user';

  ChatMessage copyWith({
    String? content,
    bool? isStreaming,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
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
    this.isStreaming = false,
    this.isLoadingHistory = false,
    this.errorMessage,
  });

  final String? conversationId;
  final List<ChatMessage> messages;
  final List<ChatHistorySummary> history;
  final TheologicalTradition tradition;
  final bool isStreaming;
  final bool isLoadingHistory;
  final String? errorMessage;

  ChatWorkspaceState copyWith({
    String? conversationId,
    bool clearConversationId = false,
    List<ChatMessage>? messages,
    List<ChatHistorySummary>? history,
    TheologicalTradition? tradition,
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
      isStreaming: isStreaming ?? this.isStreaming,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
