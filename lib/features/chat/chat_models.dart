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

/// Structured payload emitted by `searchWorshipMusic` tool calls in `/api/chat`,
/// enabling native playable Worship Music cards directly inside AI chat bubbles.
@immutable
class ChatWorshipPayload {
  const ChatWorshipPayload({
    this.songs = const [],
    this.albums = const [],
    this.artists = const [],
    this.requestType = 'song',
    this.viewPreference = 'player',
    this.trackPreference = 'full',
    this.query = '',
  });

  factory ChatWorshipPayload.fromToolJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> parseMapList(dynamic v) {
      if (v is! List) return const [];
      return v
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    final parsedArtists = parseMapList(json['artists']);
    final singleArtist = json['artist'] is Map
        ? <Map<String, dynamic>>[Map<String, dynamic>.from(json['artist'] as Map)]
        : const <Map<String, dynamic>>[];

    return ChatWorshipPayload(
      songs: parseMapList(json['songs']),
      albums: parseMapList(json['albums']),
      artists: parsedArtists.isNotEmpty ? parsedArtists : singleArtist,
      requestType: (json['requestType'] as String?) ?? 'song',
      viewPreference: (json['viewPreference'] as String?) ?? 'player',
      trackPreference: (json['trackPreference'] as String?) ?? 'full',
      query: (json['query'] as String?) ?? '',
    );
  }

  final List<Map<String, dynamic>> songs;
  final List<Map<String, dynamic>> albums;
  final List<Map<String, dynamic>> artists;
  final String requestType;
  final String viewPreference;
  final String trackPreference;
  final String query;

  bool get hasContent => songs.isNotEmpty || albums.isNotEmpty;

  /// Merges multiple `searchWorshipMusic` tool calls within one assistant turn without duplicates.
  ChatWorshipPayload merge(ChatWorshipPayload next) {
    final seenSongs = <String>{};
    final mergedSongs = <Map<String, dynamic>>[];
    for (final s in [...songs, ...next.songs]) {
      final id = '${s['id'] ?? ''}'.trim();
      if (id.isNotEmpty && seenSongs.add(id)) mergedSongs.add(s);
    }

    final seenAlbums = <String>{};
    final mergedAlbums = <Map<String, dynamic>>[];
    for (final a in [...albums, ...next.albums]) {
      final id = '${a['id'] ?? ''}'.trim();
      if (id.isNotEmpty && seenAlbums.add(id)) mergedAlbums.add(a);
    }

    final seenArtists = <String>{};
    final mergedArtists = <Map<String, dynamic>>[];
    for (final ar in [...artists, ...next.artists]) {
      final id = '${ar['id'] ?? ''}'.trim();
      if (id.isNotEmpty && seenArtists.add(id)) mergedArtists.add(ar);
    }

    return ChatWorshipPayload(
      songs: mergedSongs,
      albums: mergedAlbums,
      artists: mergedArtists,
      requestType: next.requestType.isNotEmpty ? next.requestType : requestType,
      viewPreference:
          next.viewPreference.isNotEmpty ? next.viewPreference : viewPreference,
      trackPreference: next.trackPreference.isNotEmpty
          ? next.trackPreference
          : trackPreference,
      query: next.query.isNotEmpty ? next.query : query,
    );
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
    this.worshipPayload,
  });

  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final bool isStreaming;
  final String? persona;
  final ChatWorshipPayload? worshipPayload;

  bool get isUser => role == 'user';

  ChatMessage copyWith({
    String? content,
    bool? isStreaming,
    String? persona,
    ChatWorshipPayload? worshipPayload,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      persona: persona ?? this.persona,
      worshipPayload: worshipPayload ?? this.worshipPayload,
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
