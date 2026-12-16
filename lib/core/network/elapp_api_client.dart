import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../l10n/app_language.dart';
import 'sse_stream_parser.dart';

/// Resolves authentication credentials (`Bearer <clerk_jwt>` + `X-Guest-Id`) for every API call.
typedef AuthCredentialResolver = Future<({String? bearerToken, String guestId})>
    Function();

/// Complete typed HTTP + SSE + Multipart client for `https://elapp.ai/api/*`.
class ElAppApiClient {
  ElAppApiClient({
    required AuthCredentialResolver credentialResolver,
    http.Client? httpClient,
    String? baseUrlOverride,
  })  : _credentialResolver = credentialResolver,
        _http = httpClient ?? http.Client(),
        _baseUrl = baseUrlOverride ?? AppConfig.apiBaseUrl;

  final AuthCredentialResolver _credentialResolver;
  final http.Client _http;
  final String _baseUrl;

  Future<Map<String, String>> _buildHeaders({
    Map<String, String>? extra,
    bool jsonContent = false,
  }) async {
    final creds = await _credentialResolver();
    return <String, String>{
      'Accept': 'application/json',
      'X-Guest-Id': creds.guestId,
      if (creds.bearerToken != null && creds.bearerToken!.isNotEmpty)
        'Authorization': 'Bearer ${creds.bearerToken}',
      if (jsonContent) 'Content-Type': 'application/json',
      ...?extra,
    };
  }

  Uri _uri(String path, [Map<String, String?>? query]) {
    final raw = Uri.parse('$_baseUrl$path');
    if (query == null || query.isEmpty) return raw;
    final clean = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.isNotEmpty) clean[key] = value;
    });
    return raw.replace(queryParameters: clean);
  }

  dynamic _decodeResponse(http.Response response) {
    final decodedBody =
        response.bodyBytes.isEmpty ? '' : utf8.decode(response.bodyBytes);
    if (response.statusCode >= 400) {
      String message = 'Request failed (${response.statusCode})';
      if (decodedBody.isNotEmpty) {
        try {
          final parsed = jsonDecode(decodedBody);
          if (parsed is Map && parsed['error'] is String) {
            message = parsed['error'] as String;
          } else {
            message = decodedBody;
          }
        } catch (_) {
          message = decodedBody;
        }
      }
      throw ElAppApiException(message, statusCode: response.statusCode);
    }
    if (decodedBody.isEmpty) return null;
    return jsonDecode(decodedBody);
  }

  // ---------------------------------------------------------------------------
  // 1. Streaming AI Theological Chat & Conversation History
  // ---------------------------------------------------------------------------

  Future<String?> streamChat({
    required List<Map<String, dynamic>> uiMessages,
    required AppLanguage language,
    String? conversationId,
    String? tradition,
    String persona = 'theologian',
    String? focusedPersona,
    String mode = 'general',
    String? bookTitle,
    String? bookId,
    required void Function(String textDelta) onDelta,
    void Function(Map<String, dynamic> worshipOutput)? onWorshipToolOutput,
  }) async {
    final creds = await _credentialResolver();
    final request = http.Request('POST', _uri('/api/chat'));
    request.headers.addAll({
      'Accept': 'text/event-stream',
      'Content-Type': 'application/json',
      'X-Guest-Id': creds.guestId,
      if (creds.bearerToken != null && creds.bearerToken!.isNotEmpty)
        'Authorization': 'Bearer ${creds.bearerToken}',
    });

    request.body = jsonEncode({
      'messages': uiMessages,
      'conversationId': conversationId,
      'language': language.code,
      'persona': persona.isNotEmpty ? persona : 'theologian',
      'mode': mode,
      if (focusedPersona != null && focusedPersona.isNotEmpty)
        'focusedPersona': focusedPersona,
      if (bookTitle != null && bookTitle.isNotEmpty) 'bookTitle': bookTitle,
      if (bookId != null && bookId.isNotEmpty) 'bookId': bookId,
      if (tradition != null && tradition.isNotEmpty) 'tradition': tradition,
      if (creds.bearerToken == null) 'guestId': creds.guestId,
    });

    final streamed = await _http.send(request);
    final resolvedConvId =
        streamed.headers['x-conversation-id'] ?? conversationId;

    if (streamed.statusCode >= 400) {
      final errBody = await streamed.stream.bytesToString();
      throw ElAppApiException(
        errBody.isNotEmpty ? errBody : 'Chat request failed (${streamed.statusCode})',
        statusCode: streamed.statusCode,
      );
    }

    var buffer = '';
    await for (final chunk in streamed.stream.transform(utf8.decoder)) {
      buffer += chunk;
      buffer = SseStreamParser.drainBuffer(
        buffer,
        onDelta,
        onWorshipToolOutput: onWorshipToolOutput,
      );
    }
    SseStreamParser.drainBuffer(
      buffer,
      onDelta,
      onWorshipToolOutput: onWorshipToolOutput,
      flush: true,
    );
    return resolvedConvId;
  }

  Future<List<Map<String, dynamic>>> fetchHistory() async {
    final creds = await _credentialResolver();
    final res = await _http.get(
      _uri('/api/history', {
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => e['type'] == 'chat' || e['type'] == null)
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> fetchConversation(String id) async {
    final creds = await _credentialResolver();
    final res = await _http.get(
      _uri('/api/history', {
        'id': id,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<void> deleteConversation(String id) async {
    final creds = await _credentialResolver();
    final res = await _http.delete(
      _uri('/api/history', {
        'id': id,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
      headers: await _buildHeaders(),
    );
    _decodeResponse(res);
  }

  // ---------------------------------------------------------------------------
  // 2. Bible Chapters, Citation Lookup & Multi-Source Scripture Search
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> fetchBibleChapter({
    required String book,
    required int chapter,
    required String version,
  }) async {
    final res = await _http.get(
      _uri('/api/bible', {
        'book': book,
        'chapter': '$chapter',
        'version': version,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> searchScripture({
    required String query,
    required AppLanguage language,
    String scope = 'all',
    String? bibleVersion,
  }) async {
    final res = await _http.get(
      _uri('/api/search', {
        'q': query,
        'scope': scope,
        'lang': language.code,
        'bibleVersion':
            bibleVersion ?? (language == AppLanguage.ar ? 'SVD' : 'ESV'),
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>?> lookupCitation({
    required String citation,
    required AppLanguage language,
    String? bibleVersion,
  }) async {
    final res = await _http.get(
      _uri('/api/lookup', {
        'citation': citation,
        'lang': language.code,
        'bibleVersion':
            bibleVersion ?? (language == AppLanguage.ar ? 'SVD' : 'ESV'),
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : null;
  }

  // ---------------------------------------------------------------------------
  // 3. Personal Bible Study Journey & Comparative Theology
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> fetchBibleStudy({
    required AppLanguage language,
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.get(
      _uri('/api/bible-study', {
        'lang': language.code,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> updateBibleStudyProgress({
    required Map<String, dynamic> payload,
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.post(
      _uri('/api/bible-study'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        ...payload,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> generateBibleStudyLesson({
    required AppLanguage language,
    String customTopic = '',
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.post(
      _uri('/api/bible-study/generate'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'lang': language.code,
        'customTopic': customTopic,
        'forceNew': customTopic.trim().isNotEmpty,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<String> askBibleStudyTopicQuestion({
    required AppLanguage language,
    required String lessonId,
    required String topicTitle,
    required String question,
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.post(
      _uri('/api/bible-study/ask-topic'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'lang': language.code,
        'lessonId': lessonId,
        'topicTitle': topicTitle,
        'question': question,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic>) {
      return (data['answer'] as String?) ??
          (data['response'] as String?) ??
          '';
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> fetchComparativeTopics({
    required AppLanguage language,
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.get(
      _uri('/api/comparative/topics', {
        'lang': language.code,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['topics'] is List) {
      return (data['topics'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<void> markComparativeTopicRead(String topicId) async {
    final creds = await _credentialResolver();
    await _http.post(
      _uri('/api/comparative/read'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'topicId': topicId,
        'interacted': true,
        if (creds.bearerToken == null) 'guestId': creds.guestId,
      }),
    );
  }

  Future<Map<String, dynamic>> generatePersonalComparativeStudy({
    required AppLanguage language,
    String? conversationId,
  }) async {
    final creds = await _credentialResolver();
    final isGuest = creds.bearerToken == null || creds.bearerToken!.isEmpty;
    final res = await _http.post(
      _uri('/api/comparative/generate-personal'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'lang': language.code,
        'isGuest': isGuest,
        if (isGuest) 'guestId': creds.guestId,
        if (conversationId != null && conversationId.isNotEmpty)
          'conversationId': conversationId,
      }),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<List<Map<String, dynamic>>> searchRelatedVideos({
    required String question,
    required String answerQuery,
    required AppLanguage language,
    String? conversationId,
    String? messageId,
    int limit = 4,
  }) async {
    final res = await _http.post(
      _uri('/api/youtube/search'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'question': question,
        'query': answerQuery,
        'uiLanguage': language.code,
        'limit': limit,
        'trigger': 'related_panel',
        if (conversationId != null && conversationId.isNotEmpty)
          'conversationId': conversationId,
        if (messageId != null && messageId.isNotEmpty) 'messageId': messageId,
      }),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['results'] is List) {
      return (data['results'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  // ---------------------------------------------------------------------------
  // 4. Library Sources, Articles, Worship Music & Edge-TTS Audio
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> fetchLibrarySources({
    String? category,
    String? search,
  }) async {
    final res = await _http.get(
      _uri('/api/sources', {
        'category': category,
        'search': search,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['sources'] is List) {
      return (data['sources'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> readLibrarySource({
    required String sourceId,
    int page = 1,
    String? search,
  }) async {
    final res = await _http.get(
      _uri('/api/sources/read', {
        'id': sourceId,
        'page': '$page',
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<List<Map<String, dynamic>>> fetchArticles() async {
    final res = await _http.get(
      _uri('/api/articles'),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['articles'] is List) {
      return (data['articles'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> fetchWorshipAlbums({
    String query = '',
    int limit = 100,
    String? artistId,
    String? sort,
  }) async {
    final res = await _http.get(
      _uri('/api/music/albums', {
        'q': query,
        'limit': '$limit',
        if (artistId != null && artistId.isNotEmpty) 'artistId': artistId,
        if (sort != null && sort.isNotEmpty) 'sort': sort,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['albums'] is List) {
      return (data['albums'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> searchWorshipCatalog({
    String query = '',
    String type = 'all',
    int limit = 40,
    int offset = 0,
    String? artistId,
    String? artistFilter,
    String? genre,
    String? sort,
    bool onlyInstrumental = false,
    bool onlyVocals = false,
    bool onlyLyrics = false,
    bool onlyChords = false,
  }) async {
    final res = await _http.get(
      _uri('/api/music/search', {
        'q': query,
        'type': type,
        'limit': '$limit',
        'offset': '$offset',
        if (artistId != null && artistId.isNotEmpty) 'artistId': artistId,
        if (artistFilter != null && artistFilter.isNotEmpty)
          'artist': artistFilter,
        if (genre != null && genre.isNotEmpty) 'genre': genre,
        if (sort != null && sort.isNotEmpty) 'sort': sort,
        if (onlyInstrumental) 'instrumental': '1',
        if (onlyVocals) 'vocals': '1',
        if (onlyLyrics) 'lyrics': '1',
        if (onlyChords) 'chords': '1',
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<List<Map<String, dynamic>>> fetchWorshipSongsByIds(
    List<String> ids,
  ) async {
    final clean = ids.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (clean.isEmpty) return const [];
    final res = await _http.get(
      _uri('/api/music/songs', {'ids': clean.join(',')}),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['songs'] is List) {
      return (data['songs'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> fetchAutoplayRecommendations({
    String? seedSongId,
    String? artistId,
    String? albumId,
    String? genre,
    String trackMode = 'full',
    List<String> excludeIds = const [],
    int limit = 14,
  }) async {
    final cleanExcludes = excludeIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(45)
        .join(',');
    final res = await _http.get(
      _uri('/api/music/songs', {
        'autoplay': '1',
        'limit': '$limit',
        'trackMode': trackMode,
        if (seedSongId != null && seedSongId.isNotEmpty)
          'seedSongId': seedSongId,
        if (artistId != null && artistId.isNotEmpty) 'artistId': artistId,
        if (albumId != null && albumId.isNotEmpty) 'albumId': albumId,
        if (genre != null && genre.isNotEmpty) 'genre': genre,
        if (cleanExcludes.isNotEmpty) 'excludeIds': cleanExcludes,
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['songs'] is List) {
      return (data['songs'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> recordMusicAnalytics({
    required String songId,
    required String event,
    int listenSeconds = 0,
    String trackMode = 'full',
    String source = 'explore',
    String platform = 'mobile',
  }) async {
    final creds = await _credentialResolver();
    final res = await _http.post(
      _uri('/api/music/analytics'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'songId': songId,
        'event': event,
        'listenSeconds': listenSeconds,
        'trackMode': trackMode,
        'source': source,
        'platform': platform,
        'guestId': creds.guestId,
      }),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> fetchMusicCharts({
    String chart = 'all',
    int limit = 20,
  }) async {
    final res = await _http.get(
      _uri('/api/music/analytics', {
        'chart': chart,
        'limit': '$limit',
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> fetchWorshipPlaylists() async {
    final res = await _http.get(
      _uri('/api/music/playlists'),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<void> saveWorshipPlaylists({
    List<Map<String, dynamic>>? playlists,
    List<Map<String, dynamic>>? queue,
  }) async {
    final res = await _http.post(
      _uri('/api/music/playlists'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        if (playlists != null) 'playlists': playlists,
        if (queue != null) 'queue': queue,
      }),
    );
    _decodeResponse(res);
  }

  Future<String> fetchOrGenerateSongChords({
    required String songId,
    String? title,
    String? artist,
    String? lyrics,
  }) async {
    final res = await _http.post(
      _uri('/api/music/chords'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'songId': songId,
        if (title != null) 'title': title,
        if (artist != null) 'artist': artist,
        if (lyrics != null) 'lyrics': lyrics,
      }),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['chords'] is String) {
      return data['chords'] as String;
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> fetchWorshipAlbumSongs(
    String albumId,
  ) async {
    final res = await _http.get(
      _uri('/api/music/albums', {'albumId': albumId}),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['songs'] is List) {
      return (data['songs'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  /// Synthesizes theological or scripture text into MP3 bytes using `/api/audio/speech`.
  Future<Uint8List> synthesizeSpeech({
    required String text,
    required AppLanguage language,
    String voice = 'cedar',
  }) async {
    final res = await _http.post(
      _uri('/api/audio/speech'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({
        'text': text,
        'language': language.code,
        'lang': language.code,
        'voice': voice,
      }),
    );

    if (res.statusCode >= 400) {
      throw ElAppApiException(
        'Speech synthesis failed (${res.statusCode})',
        statusCode: res.statusCode,
      );
    }

    final contentType = res.headers['content-type'] ?? '';
    if (contentType.contains('audio/')) {
      return res.bodyBytes;
    }

    final data = jsonDecode(res.body);
    if (data is Map<String, dynamic>) {
      final b64 = (data['audio'] as String?) ??
          (data['base64Audio'] as String?) ??
          '';
      if (b64.isNotEmpty) {
        final clean = b64.contains(',') ? b64.split(',').last : b64;
        return base64Decode(clean);
      }
    }
    throw const ElAppApiException('No synthesized audio returned.');
  }

  // ---------------------------------------------------------------------------
  // 5. User Preferences, Profile, Personal Files RAG & Account Deletion
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> fetchPreferences() async {
    final res = await _http.get(
      _uri('/api/preferences'),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<void> savePreferences(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _uri('/api/preferences'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode(payload),
    );
    _decodeResponse(res);
  }

  Future<Map<String, dynamic>> fetchProfile() async {
    final res = await _http.get(
      _uri('/api/profile'),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> saveProfile(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _uri('/api/profile'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode(payload),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<String?> uploadProfileAvatar({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final creds = await _credentialResolver();
    final request = http.MultipartRequest('POST', _uri('/api/profile/upload'));
    request.headers['X-Guest-Id'] = creds.guestId;
    if (creds.bearerToken != null && creds.bearerToken!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer ${creds.bearerToken}';
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
      ),
    );
    final streamed = await _http.send(request);
    final response = await http.Response.fromStream(streamed);
    final data = _decodeResponse(response);
    if (data is Map<String, dynamic> && data['imageUrl'] is String) {
      return data['imageUrl'] as String;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchPersonalFiles() async {
    final res = await _http.get(
      _uri('/api/profile/files'),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    if (data is Map<String, dynamic> && data['documents'] is List) {
      return (data['documents'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<void> uploadPersonalFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final creds = await _credentialResolver();
    final request = http.MultipartRequest('POST', _uri('/api/profile/files'));
    request.headers['X-Guest-Id'] = creds.guestId;
    if (creds.bearerToken != null && creds.bearerToken!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer ${creds.bearerToken}';
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
      ),
    );
    final streamed = await _http.send(request);
    final response = await http.Response.fromStream(streamed);
    _decodeResponse(response);
  }

  Future<void> deletePersonalFile(String id) async {
    final res = await _http.delete(
      _uri('/api/profile/files', {'id': id}),
      headers: await _buildHeaders(),
    );
    _decodeResponse(res);
  }

  Future<void> deleteAccountPermanently() async {
    final res = await _http.delete(
      _uri('/api/mobile/account'),
      headers: await _buildHeaders(jsonContent: true),
      body: jsonEncode({'confirm': 'DELETE'}),
    );
    _decodeResponse(res);
  }

  /// Checks `/api/mobile/version` for available or required app updates.
  Future<Map<String, dynamic>> fetchMobileVersionInfo({
    required String platform,
    String version = AppConfig.appVersion,
    int buildNumber = AppConfig.appBuildNumber,
  }) async {
    final res = await _http.get(
      _uri('/api/mobile/version', {
        'platform': platform,
        'version': version,
        'build': '$buildNumber',
      }),
      headers: await _buildHeaders(),
    );
    final data = _decodeResponse(res);
    return data is Map<String, dynamic> ? data : const {};
  }
}

class ElAppApiException implements Exception {
  const ElAppApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
