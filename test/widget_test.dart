import 'dart:convert';

import 'package:elapp_flutter/app.dart';
import 'package:elapp_flutter/core/config/app_config.dart';
import 'package:elapp_flutter/core/l10n/app_language.dart';
import 'package:elapp_flutter/core/l10n/bidi_text.dart';
import 'package:elapp_flutter/core/l10n/html_content_normalizer.dart';
import 'package:elapp_flutter/core/network/elapp_api_client.dart';
import 'package:elapp_flutter/core/network/sse_stream_parser.dart';
import 'package:elapp_flutter/core/update/app_update_controller.dart';
import 'package:elapp_flutter/core/widgets/el_app_logo.dart';
import 'package:elapp_flutter/core/widgets/el_media_image.dart';
import 'package:elapp_flutter/features/auth/auth_controller.dart';
import 'package:elapp_flutter/features/auth/clerk_auth_models.dart';
import 'package:elapp_flutter/features/auth/clerk_auth_service.dart';
import 'package:elapp_flutter/features/bible/bible_controller.dart';
import 'package:elapp_flutter/features/bible/scripture_context_explorer_sheet.dart';
import 'package:elapp_flutter/features/chat/biblical_characters_data.dart';
import 'package:elapp_flutter/features/chat/chat_controller.dart';
import 'package:elapp_flutter/features/chat/chat_models.dart';
import 'package:elapp_flutter/features/chat/chat_screen.dart';
import 'package:elapp_flutter/features/chat/chat_worship_showcase.dart';
import 'package:elapp_flutter/features/explore/audio_dock_controller.dart';
import 'package:elapp_flutter/features/explore/worship_library_controller.dart';
import 'package:elapp_flutter/features/study/study_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class InMemorySecureKeyStore implements SecureKeyStore {
  final Map<String, String> _map = {};

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

void main() {
  group('AppConfig & Clerk Publishable Key Security', () {
    test('decodes valid Clerk publishable key host and rejects malformed inputs', () {
      final encoded = base64.encode(utf8.encode(r'clerk.elapp.ai$'));
      final pk = 'pk_live_$encoded';
      expect(AppConfig.decodeClerkFrontendApiHost(pk), 'clerk.elapp.ai');

      expect(AppConfig.decodeClerkFrontendApiHost(''), isNull);
      expect(
        AppConfig.decodeClerkFrontendApiHost('pk_live_replace_with_key'),
        isNull,
      );
      expect(AppConfig.decodeClerkFrontendApiHost('sk_live_secret'), isNull);

      final malicious = base64.encode(utf8.encode(r'evil.com/path$'));
      expect(AppConfig.decodeClerkFrontendApiHost('pk_test_$malicious'), isNull);

      expect(AppConfig.hasClerkPublishableKey, isTrue);
      expect(AppConfig.clerkFrontendApiBaseUrl, 'https://clerk.elapp.ai');
    });
  });

  group('SseStreamParser (Vercel AI SDK & UI Message Stream)', () {
    test('parses chunked Vercel 0: lines and SSE data: lines across boundaries', () {
      final emitted = <String>[];
      var rest = SseStreamParser.drainBuffer(
        '0:"In the "\ndata: {"type":"text-delta","delta":"beginning',
        emitted.add,
      );
      expect(emitted, ['In the ']);
      expect(rest, 'data: {"type":"text-delta","delta":"beginning');

      rest = SseStreamParser.drainBuffer(
        '$rest was the Word."}\n8:[{"meta":true}]\ndata: [DONE]\n',
        emitted.add,
        flush: true,
      );
      expect(rest, '');
      expect(emitted.join(), 'In the beginning was the Word.');
    });

    test('throws SseStreamException on server error event', () {
      expect(
        () => SseStreamParser.extractTextDelta(
          'data: {"type":"error","errorText":"Quota exceeded"}',
        ),
        throwsA(isA<SseStreamException>()),
      );
    });
  });

  group('BidiUtils RTL/LTR & Citation Extraction', () {
    test('detects Arabic RTL vs English LTR paragraphs accurately', () {
      expect(
        BidiUtils.isParagraphRtl('في البدء كان الكلمة، والكلمة كان عند الله.'),
        isTrue,
      );
      expect(
        BidiUtils.isParagraphRtl('In the beginning was the Word (John 1:1).'),
        isFalse,
      );
    });

    test('extracts canonical scripture citations without duplicates', () {
      final cites = BidiUtils.extractCitations(
        'Compare John 1:1 and Romans 8:28-30 alongside John 1:1 and Quran 3:45.',
      );
      expect(cites, containsAll(['John 1:1', 'Romans 8:28-30', 'Quran 3:45']));
      expect(cites.where((c) => c == 'John 1:1').length, 1);
    });
  });

  group('ClerkAuthService CSRF & Native Session Lifecycle', () {
    test('generates stable guest_<id> and rejects OAuth callback with mismatched CSRF state', () async {
      final store = InMemorySecureKeyStore();
      final mockHttp = MockClient((req) async {
        return http.Response('{}', 200);
      });

      final service = ClerkAuthService(
        keyStore: store,
        httpClient: mockHttp,
        clerkFapiBaseUrlOverride: 'https://clerk.elapp.ai',
      );

      final guest1 = await service.getOrCreateGuestId();
      final guest2 = await service.getOrCreateGuestId();
      expect(guest1, startsWith('guest_'));
      expect(guest1, equals(guest2));

      await store.write('elapp_clerk_oauth_state_v1', 'st_expected_nonce');

      // Mismatched state must be rejected before any network ticket exchange
      await expectLater(
        service.completeOAuthTicketHandoff(
          Uri.parse('elapp://oauth-callback?ticket=tkt_123&state=st_tampered'),
        ),
        throwsA(isA<ClerkAuthException>()),
      );
    });

    test('exchanges valid OAuth ticket and mints session JWT', () async {
      final store = InMemorySecureKeyStore();
      await store.write('elapp_clerk_oauth_state_v1', 'st_valid_nonce');

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/v1/client/sign_ins') {
          expect(req.url.queryParameters['_is_native'], '1');
          expect(req.body, contains('strategy=ticket'));
          expect(req.body, contains('ticket=tkt_live_abc'));
          return http.Response(
            jsonEncode({
              'response': {'status': 'complete'},
              'client': {
                'last_active_session_id': 'sess_101',
                'sessions': [
                  {
                    'id': 'sess_101',
                    'status': 'active',
                    'user': {
                      'id': 'user_99',
                      'first_name': 'Burhan',
                      'email_addresses': [
                        {'id': 'idn_1', 'email_address': 'burhan@elapp.ai'},
                      ],
                      'primary_email_address_id': 'idn_1',
                    },
                  },
                ],
              },
            }),
            200,
            headers: {'authorization': 'native_client_token_xyz'},
          );
        }

        if (req.url.path == '/v1/client/sessions/sess_101/tokens') {
          expect(req.headers['Authorization'], 'native_client_token_xyz');
          return http.Response(jsonEncode({'jwt': 'eyJhbGciOiJSUzI1NiJ9.e30.sig'}), 200);
        }

        return http.Response('{}', 404);
      });

      final service = ClerkAuthService(
        keyStore: store,
        httpClient: mockHttp,
        clerkFapiBaseUrlOverride: 'https://clerk.elapp.ai',
      );

      final result = await service.completeOAuthTicketHandoff(
        Uri.parse(
          'https://elapp.ai/oauth-callback?ticket=tkt_live_abc&state=st_valid_nonce',
        ),
      );
      expect(result.sessionId, 'sess_101');
      expect(result.user.displayName, 'Burhan');
      expect(result.user.email, 'burhan@elapp.ai');

      final jwt = await service.getValidSessionJwt();
      expect(jwt, 'eyJhbGciOiJSUzI1NiJ9.e30.sig');
    });

    test('validates verified HTTPS App Links and rejects untrusted hosts', () {
      expect(
        AppConfig.isOAuthCallbackUri(
          Uri.parse('https://elapp.ai/oauth-callback?ticket=tkt_1&state=st_1'),
        ),
        isTrue,
      );
      expect(
        AppConfig.isOAuthCallbackUri(
          Uri.parse('https://www.elapp.ai/oauth-callback?ticket=tkt_1&state=st_1'),
        ),
        isTrue,
      );
      expect(
        AppConfig.isOAuthCallbackUri(
          Uri.parse('elapp://oauth-callback?ticket=tkt_1&state=st_1'),
        ),
        isTrue,
      );
      expect(
        AppConfig.isOAuthCallbackUri(
          Uri.parse('https://evil.example.com/oauth-callback?ticket=tkt_1'),
        ),
        isFalse,
      );
      expect(
        AppConfig.isChatDeepLinkUri(
          Uri.parse('https://elapp.ai/chat?song=song_42'),
        ),
        isTrue,
      );
      expect(
        AppConfig.isChatDeepLinkUri(
          Uri.parse('https://www.elapp.ai/chat?tab=music'),
        ),
        isTrue,
      );
      expect(
        AppConfig.isChatDeepLinkUri(
          Uri.parse('https://elapp.ai/mobile-auth?state=st_1'),
        ),
        isFalse,
      );
    });
  });

  group('EL App Widget & Animated Logo Verification', () {
    testWidgets('renders animated 5-path EL App logo, switches tabs, and flips to Arabic RTL', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final keyStore = InMemorySecureKeyStore();

      final mockApiHttp = MockClient((req) async {
        if (req.url.path == '/api/bible') {
          return http.Response(
            jsonEncode([
              {'verse': 1, 'text': 'In the beginning was the Word.'},
            ]),
            200,
          );
        }
        if (req.url.path == '/api/history') {
          return http.Response('[]', 200);
        }
        if (req.url.path == '/api/bible-study') {
          return http.Response(jsonEncode({'lessons': []}), 200);
        }
        if (req.url.path == '/api/comparative/topics') {
          return http.Response(jsonEncode({'topics': []}), 200);
        }
        if (req.url.path == '/api/sources') {
          return http.Response(jsonEncode({'sources': []}), 200);
        }
        if (req.url.path == '/api/articles') {
          return http.Response(jsonEncode({'articles': []}), 200);
        }
        if (req.url.path == '/api/music/albums') {
          return http.Response(jsonEncode({'albums': []}), 200);
        }
        if (req.url.path == '/api/music/search') {
          return http.Response(
            jsonEncode({'songs': [], 'albums': [], 'artists': []}),
            200,
          );
        }
        if (req.url.path == '/api/profile') {
          return http.Response(jsonEncode({'name': 'Guest'}), 200);
        }
        return http.Response('{}', 200);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureKeyStoreProvider.overrideWithValue(keyStore),
            elAppApiClientProvider.overrideWith(
              (ref) => ElAppApiClient(
                credentialResolver: () async =>
                    (bearerToken: null, guestId: 'guest_test_12345678'),
                httpClient: mockApiHttp,
                baseUrlOverride: 'https://elapp.ai',
              ),
            ),
          ],
          child: const ElApp(),
        ),
      );

      // Advance through animated logo timeline without leaks
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.byType(ElAppAnimatedLogo), findsWidgets);
      expect(find.text('EL APP'), findsOneWidget);

      // Verify dedicated Music button and Hamburger Menu item in bottom NavigationBar
      expect(find.text('Music'), findsOneWidget);
      expect(find.text('Menu'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.menu_rounded),
        ),
        findsOneWidget,
      );

      // Navigate to Bible tab and verify verse rendering
      await tester.tap(find.text('Bible'));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.textContaining('John 1'), findsOneWidget);

      // Navigate to dedicated Music tab
      await tester.tap(find.text('Music'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Worship Music'), findsOneWidget);

      // Navigate to Hamburger Menu tab and verify top User Card + website sections
      await tester.tap(find.text('Menu'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Guest Session Active'), findsOneWidget);
      expect(find.text('Book Library'), findsOneWidget);
      expect(find.text('Theological Articles'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ElApp)),
      );
      await container
          .read(appLanguageProvider.notifier)
          .setLanguage(AppLanguage.ar);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ال أپ'), findsWidgets);
      expect(find.text('ترانيم'), findsOneWidget);
      expect(find.text('القائمة'), findsOneWidget);
      expect(find.text('وضع الزائر النشط'), findsOneWidget);

      // Unmount cleanly so no pending 8s logo replay timer leaks
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('renders semantic HTML AI responses visibly and strips HTML tags when sharing', (tester) async {
      const sampleAiHtml = '''
<h2>مقارنة أكاديمية بين مفهوم «الكلمة» في المسيحية والقرآن</h2>

<p><strong>الخلاصة المركزية:</strong> التشابه اللفظي لا يعني التطابق العقائدي. في المسيحية <strong>«الكلمة» هو أقنوم الابن الأزلي</strong>. أما في القرآن، فوصف عيسى بأنه «كلمة» يُفهم غالباً باعتباره <strong>مخلوقاً بأمر الله: «كن»</strong>.</p>

<table>
  <tr><th>المحور</th><th>المسيحية</th><th>الإسلام</th></tr>
  <tr><td>الطبيعة</td><td>أقنوم أزلي [يوحنا 1: 1]</td><td>كلمة تكوينية [القرآن 3: 45]</td></tr>
</table>

<div class="suggested-questions">
  <h4>متابعة البحث:</h4>
  <a className="messageButton" data-question="true">كيف استخدم يوحنا مصطلح اللوغوس؟</a>
</div>
''';

      final parsed = HtmlContentNormalizer.parseRichContent(sampleAiHtml);
      expect(parsed.isEmpty, isFalse);
      expect(parsed.suggestedQuestions, ['كيف استخدم يوحنا مصطلح اللوغوس؟']);

      final shareText = HtmlContentNormalizer.buildAiShareText(
        rawAnswer: sampleAiHtml,
        userQuestion: 'قارن بشكل أكاديمي مفهوم الكلمة في المسيحية والقرآن',
        isArabic: true,
      );
      expect(shareText, isNot(contains('<h2>')));
      expect(shareText, isNot(contains('<p>')));
      expect(shareText, isNot(contains('<strong>')));
      expect(shareText, isNot(contains('<table>')));
      expect(shareText, isNot(contains('data-question')));
      expect(shareText, contains('مقارنة أكاديمية بين مفهوم «الكلمة»'));
      expect(shareText, contains('الخلاصة المركزية:'));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BidiMarkdown(
                data: sampleAiHtml,
                fallbackRtl: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.textContaining('مقارنة أكاديمية بين مفهوم «الكلمة»'),
        findsOneWidget,
      );
      expect(find.textContaining('المحور'), findsOneWidget);
    });

    test('preserves base64 book cover data URIs and resolves 3 worship audio modes', () {
      const tinyPngDataUri =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
      expect(AppConfig.resolveUrl(tinyPngDataUri), equals(tinyPngDataUri));
      expect(ElMediaImage.decodeDataUri(tinyPngDataUri), isNotNull);

      final song = WorshipSongItem.fromJson(const {
        'id': 'song_1',
        'title': 'Amazing Grace',
        'title_ar': 'نعمة عجيبة',
        'song_url': 'https://cdn.elapp.ai/songs/full track.mp3',
        'instrumental_url': 'https://cdn.elapp.ai/songs/instrumental.mp3',
        'vocals_url': 'https://cdn.elapp.ai/songs/vocals.mp3',
        'lyrics_ar': 'نعمة الله العجيبة خلصت مثلي أنا',
      });

      expect(song.hasLyrics, isTrue);
      expect(song.hasMix, isTrue);
      expect(song.displayLyrics(true), contains('نعمة الله العجيبة'));
      expect(song.availableModes, [
        WorshipTrackMode.full,
        WorshipTrackMode.instrumental,
        WorshipTrackMode.vocals,
        WorshipTrackMode.mix,
      ]);
      expect(
        song.resolvedUrlForMode(WorshipTrackMode.full),
        'https://cdn.elapp.ai/songs/full%20track.mp3',
      );
      expect(
        song.resolvedUrlForMode(WorshipTrackMode.instrumental),
        'https://cdn.elapp.ai/songs/instrumental.mp3',
      );
      expect(
        song.resolvedUrlForMode(WorshipTrackMode.vocals),
        'https://cdn.elapp.ai/songs/vocals.mp3',
      );
      expect(
        song.resolvedUrlForMode(WorshipTrackMode.mix),
        'https://cdn.elapp.ai/songs/instrumental.mp3',
      );
      expect(WorshipTrackMode.mix.analyticsMode, 'full');
      expect(WorshipTrackMode.fromName('mix'), WorshipTrackMode.mix);

      final instOnly = computeMixGains(0.0);
      expect(instOnly.instrumental, 1.0);
      expect(instOnly.vocals, 0.0);

      final practice = computeMixGains(0.25);
      expect(practice.instrumental, 1.0);
      expect(practice.vocals, closeTo(0.5, 0.001));

      final fullMix = computeMixGains(0.5);
      expect(fullMix.instrumental, 1.0);
      expect(fullMix.vocals, 1.0);

      final vocalBoost = computeMixGains(0.75);
      expect(vocalBoost.instrumental, closeTo(0.5, 0.001));
      expect(vocalBoost.vocals, 1.0);

      final vocalsOnly = computeMixGains(1.0);
      expect(vocalsOnly.instrumental, 0.0);
      expect(vocalsOnly.vocals, 1.0);

      final singleStemSong = WorshipSongItem.fromJson(const {
        'id': 'song_2',
        'title': 'Solo Hymn',
        'song_url': 'https://cdn.elapp.ai/songs/solo.mp3',
        'vocals_url': 'https://cdn.elapp.ai/songs/solo_vocals.mp3',
      });
      expect(singleStemSong.hasMix, isFalse);
      expect(singleStemSong.hasMode(WorshipTrackMode.mix), isFalse);
    });

    test('evaluates mobile app semver and build updates accurately', () async {
      expect(
        AppUpdateEvaluator.compareRelease(
          versionA: '1.0.0',
          buildA: 1,
          versionB: '1.0.1',
          buildB: 2,
        ),
        -1,
      );
      expect(
        AppUpdateEvaluator.compareRelease(
          versionA: '1.0.1',
          buildA: 2,
          versionB: '1.0.1',
          buildB: 2,
        ),
        0,
      );
      expect(
        AppUpdateEvaluator.compareRelease(
          versionA: '1.1.0',
          buildA: 3,
          versionB: '1.0.9',
          buildB: 12,
        ),
        1,
      );

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/mobile/version') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'success': true,
                'latestVersion': '1.0.2',
                'latestBuildNumber': 3,
                'minRequiredVersion': '1.0.0',
                'minRequiredBuildNumber': 1,
                'releaseNotes': {
                  'en': 'New worship lyrics studio',
                  'ar': 'تحديث مشغل الترانيم',
                },
                'evaluation': {
                  'recommendedUrl':
                      'https://play.google.com/store/apps/details?id=ai.elapp.app',
                },
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_test_123'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final found = await container
          .read(appUpdateControllerProvider.notifier)
          .checkForUpdates(
            currentVersion: '1.0.1',
            currentBuildNumber: 2,
          );
      expect(found, isTrue);

      final state = container.read(appUpdateControllerProvider);
      expect(state.updateAvailable, isTrue);
      expect(state.forceUpdate, isFalse);
      expect(state.latestVersion, '1.0.2');
      expect(state.releaseNotes(true), 'تحديث مشغل الترانيم');
    });

    test('synchronizes Bible version and Study modules reactively when user language switches to Arabic', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final requestedBibleVersions = <String>[];
      final requestedStudyLangs = <String>[];
      final requestedCompLangs = <String>[];

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/bible') {
          final ver = req.url.queryParameters['version'] ?? 'ESV';
          requestedBibleVersions.add(ver);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                {
                  'verse': 1,
                  'text': ver == 'SVD'
                      ? 'في البدء كان الكلمة.'
                      : 'In the beginning was the Word.',
                },
              ]),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path == '/api/bible-study') {
          final lang = req.url.queryParameters['lang'] ?? 'en';
          requestedStudyLangs.add(lang);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'lessons': [
                  {
                    'id': 'lesson_1_$lang',
                    'title': lang == 'ar' ? 'درس الكلمة' : 'The Word Lesson',
                  },
                ],
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path == '/api/comparative/topics') {
          final lang = req.url.queryParameters['lang'] ?? 'en';
          requestedCompLangs.add(lang);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'topics': [
                  {
                    'id': 'comp_1_$lang',
                    'title': lang == 'ar' ? 'مفهوم الكلمة' : 'Concept of Logos',
                  },
                ],
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_sync_test'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Initialize Bible & Study controllers in default English
      expect(container.read(bibleControllerProvider).version, 'ESV');
      container.read(studyControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(requestedBibleVersions, contains('ESV'));
      expect(requestedStudyLangs, contains('en'));
      expect(requestedCompLangs, contains('en'));

      // Simulate sign-in preference sync switching interface language to Arabic
      await container
          .read(appLanguageProvider.notifier)
          .setLanguage(AppLanguage.ar);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(container.read(bibleControllerProvider).version, 'SVD');
      expect(
        container.read(bibleControllerProvider).verses.first.text,
        'في البدء كان الكلمة.',
      );
      expect(
        container.read(studyControllerProvider).lessons.first['title'],
        'درس الكلمة',
      );
      expect(
        container.read(studyControllerProvider).comparativeTopics.first['title'],
        'مفهوم الكلمة',
      );
    });

    test('parses multi-character dialogue turns and sends Character & Book Mode payloads to /api/chat', () async {
      final blocks = parseCharacterDialogueBlocks(
        '<p><strong>[paul]:</strong> النعمة بالإيمان في المسيح.</p>\n<p>[peter]: ونحن شهود لقيامته.</p>',
      );
      expect(blocks.length, 2);
      expect(blocks[0].character?.id, 'paul');
      expect(blocks[0].content, contains('النعمة بالإيمان'));
      expect(blocks[1].character?.id, 'peter');
      expect(blocks[1].content, contains('شهود لقيامته'));

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final chatPayloads = <Map<String, dynamic>>[];

      final mockHttp = MockClient.streaming((req, bodyStream) async {
        final bodyBytes = await bodyStream.toBytes();
        if (req.url.path == '/api/chat') {
          chatPayloads.add(
            jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>,
          );
          const sse =
              'data: {"type":"text-delta","delta":"<p>[paul]: السلام لكم.</p>"}\n\n'
              'data: [DONE]\n\n';
          return http.StreamedResponse(
            Stream.value(utf8.encode(sse)),
            200,
            headers: const {
              'content-type': 'text/event-stream',
              'x-conversation-id': 'conv_char_1',
            },
          );
        }
        return http.StreamedResponse(Stream.value(utf8.encode('[]')), 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_chat_modes'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1. Test Biblical Character Mode
      final chatNotifier = container.read(chatControllerProvider.notifier);
      chatNotifier.setCharacters(const ['paul', 'peter']);
      chatNotifier.toggleFocusedCharacter('paul');
      await chatNotifier.sendPrompt('اشرحا مفهوم النعمة');

      expect(chatPayloads.length, 1);
      expect(chatPayloads[0]['persona'], 'paul,peter');
      expect(chatPayloads[0]['focusedPersona'], 'paul');
      expect(chatPayloads[0]['mode'], 'general');

      // 2. Test "Chat with a Book" RAG Mode
      chatNotifier.startBookChat(
        ActiveBookContext.fromBookMap(const {
          'id': 'book_rag_42',
          'title': 'Mere Christianity',
          'author': 'C.S. Lewis',
          'translations': {
            'ar': {'title': 'المسيحية المجردة'},
          },
        }),
      );
      expect(container.read(chatControllerProvider).isBookMode, isTrue);
      expect(
        container
            .read(chatControllerProvider)
            .activeBook!
            .localizedTitle(AppLanguage.ar),
        'المسيحية المجردة',
      );

      await chatNotifier.sendPrompt('Summarize chapter 1');
      expect(chatPayloads.length, 2);
      expect(chatPayloads[1]['mode'], 'book');
      expect(chatPayloads[1]['bookTitle'], 'Mere Christianity');
      expect(chatPayloads[1]['bookId'], 'book_rag_42');
      expect(chatPayloads[1]['persona'], 'theologian');
    });

    test('persists chosen theological doctrine (e.g. MBB) across app restarts and history loads', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/history' &&
            req.url.queryParameters['id'] == 'conv_old') {
          return http.Response(
            jsonEncode({
              'id': 'conv_old',
              'title': 'Old Thread',
              'tradition': 'generic_protestant',
              'messages': [
                {'id': 'm1', 'role': 'user', 'content': 'Hello'},
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      // Session 1: User selects MBB
      final container1 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_trad_test'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      await container1
          .read(chatControllerProvider.notifier)
          .setTradition(TheologicalTradition.mbb);
      expect(
        container1.read(chatControllerProvider).tradition,
        TheologicalTradition.mbb,
      );
      container1.dispose();

      // Session 2: Fresh app restart restores MBB immediately and keeps it when opening old threads
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_trad_test'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container2.dispose);

      expect(
        container2.read(chatControllerProvider).tradition,
        TheologicalTradition.mbb,
      );

      await container2
          .read(chatControllerProvider.notifier)
          .loadConversation('conv_old');
      expect(
        container2.read(chatControllerProvider).tradition,
        TheologicalTradition.mbb,
      );
    });

    test('manages Liked Songs, custom Playlists, Recently Played, and neural TTS voice payloads', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final requestedSearchArtist = <String?>[];
      final ttsBodies = <Map<String, dynamic>>[];

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/music/search') {
          requestedSearchArtist.add(req.url.queryParameters['artist']);
          return http.Response(
            jsonEncode({'songs': [], 'artists': [], 'albums': []}),
            200,
          );
        }
        if (req.url.path == '/api/audio/speech') {
          ttsBodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response.bytes(
            const [0x49, 0x44, 0x33],
            200,
            headers: const {'content-type': 'audio/mpeg'},
          );
        }
        return http.Response('{}', 200);
      });

      final container1 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_music_lib'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );

      final songA = WorshipSongItem.fromJson(const {
        'id': 'song_alpha',
        'title': 'How Great Thou Art',
        'title_ar': 'ما أعظمك',
        'artist_name': 'Better Life',
        'song_url': 'https://cdn.elapp.ai/songs/a.mp3',
      });
      final songB = WorshipSongItem.fromJson(const {
        'id': 'song_beta',
        'title': 'Cornerstone',
        'artist_name': 'Hillsong',
        'song_url': 'https://cdn.elapp.ai/songs/b.mp3',
      });

      final lib = container1.read(worshipLibraryControllerProvider.notifier);

      // 1. Toggle Liked Songs
      expect(await lib.toggleLike(songA), isTrue);
      expect(container1.read(worshipLibraryControllerProvider).isLiked('song_alpha'), isTrue);
      expect(container1.read(worshipLibraryControllerProvider).likedSongs.length, 1);

      // 2. Create custom Playlist & add tracks without duplicates
      final created = await lib.createPlaylist(
        name: 'Sunday Morning',
        description: 'Acoustic worship',
        initialSongs: [songA],
      );
      expect(created.name, 'Sunday Morning');
      final added = await lib.addSongsToPlaylist(created.id, [songA, songB]);
      expect(added, isTrue);
      expect(
        container1
            .read(worshipLibraryControllerProvider)
            .customPlaylists
            .single
            .songs
            .length,
        2,
      );

      // 3. Record Recently Played
      await lib.recordRecentlyPlayed(songB);
      await lib.recordRecentlyPlayed(songA);
      expect(
        container1
            .read(worshipLibraryControllerProvider)
            .recentlyPlayed
            .map((s) => s.id)
            .toList(),
        ['song_alpha', 'song_beta'],
      );

      // 4. Select Neural Reading Voice & verify API payload + Artist filter query
      await container1
          .read(ttsVoiceProvider.notifier)
          .setVoice(TtsVoiceProfile.nova);
      await container1.read(elAppApiClientProvider).synthesizeSpeech(
            text: 'سلام لكم',
            language: AppLanguage.ar,
            voice: container1.read(ttsVoiceProvider).id,
          );
      expect(ttsBodies.single['language'], 'ar');
      expect(ttsBodies.single['voice'], 'nova');

      await container1.read(elAppApiClientProvider).searchWorshipCatalog(
            query: 'grace',
            type: 'songs',
            artistFilter: 'Better Life',
          );
      expect(requestedSearchArtist.single, 'Better Life');

      container1.dispose();

      // 5. Verify full persistence across app restart
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_music_lib'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container2.dispose);

      final restored = container2.read(worshipLibraryControllerProvider);
      expect(restored.isLiked('song_alpha'), isTrue);
      expect(restored.customPlaylists.single.name, 'Sunday Morning');
      expect(restored.customPlaylists.single.songs.length, 2);
      expect(restored.recentlyPlayed.first.id, 'song_alpha');
      expect(container2.read(ttsVoiceProvider), TtsVoiceProfile.nova);
    });

    testWidgets('renders ScriptureContextExplorerSheet commentary and Greek/Hebrew Strong’s lexicon', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/lookup') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'title': 'John 1:1',
                'subtitle': 'Gospel of John',
                'type': 'bible',
                'versionOrCollection': 'ESV',
                'textPrimary': 'In the beginning was the Word.',
                'commentary': 'Prologue introducing the eternal Logos.',
                'crossReferences': ['Genesis 1:1', 'Colossians 1:17'],
                'characters': ['John the Apostle'],
                'lexicon': [
                  {
                    'word': 'Word',
                    'translit': 'logos',
                    'strongs': 'G3056',
                    'original': 'λόγος',
                    'definition': 'Divine expression, reason, and speech.',
                  },
                ],
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('[]', 200);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
            elAppApiClientProvider.overrideWith(
              (ref) => ElAppApiClient(
                credentialResolver: () async =>
                    (bearerToken: null, guestId: 'guest_ctx_test'),
                httpClient: mockHttp,
                baseUrlOverride: 'https://elapp.ai',
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: ScriptureContextExplorerSheet(initialCitation: 'John 1:1'),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Prologue introducing the eternal Logos.'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Genesis 1:1'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ask John the Apostle'), findsOneWidget);
      expect(find.text('Genesis 1:1'), findsOneWidget);

      // Switch to Original Lexicon tab
      await tester.tap(find.textContaining('Original Lexicon'));
      await tester.pumpAndSettle();

      expect(find.text('G3056'), findsOneWidget);
      expect(find.text('λόγος'), findsOneWidget);
      expect(find.text('Divine expression, reason, and speech.'), findsOneWidget);
    });

    test('parses live searchWorshipMusic tool frames and strips [worship-songs:...] tokens from prose & sharing', () {
      final toolLine =
          'data: ${jsonEncode({
            'type': 'tool-output-available',
            'toolCallId': 'call_music_1',
            'output': {
              'found': true,
              'requestType': 'popular_chart',
              'trackPreference': 'instrumental',
              'viewPreference': 'lyrics',
              'songs': [
                {
                  'id': 'song_z1',
                  'title': 'Oceans of Grace',
                  'title_ar': 'بحور النعمة',
                  'artist_name': 'Ziad Shehadeh',
                  'song_url': 'https://cdn.elapp.ai/songs/z1.mp3',
                  'instrumental_url': 'https://cdn.elapp.ai/songs/z1_inst.mp3',
                  'play_count': 42,
                  'like_count': 15,
                  'save_count': 6,
                },
              ],
            },
          })}';

      final parsedFrame = SseStreamParser.parseLineFrame(toolLine);
      expect(parsedFrame.textDelta, isEmpty);
      expect(parsedFrame.worshipToolOutput, isNotNull);
      expect(parsedFrame.worshipToolOutput!['requestType'], 'popular_chart');
      expect(
        (parsedFrame.worshipToolOutput!['songs'] as List).single['id'],
        'song_z1',
      );

      const savedHistoryContent =
          '[worship-songs:song_z1,song_z2]\n\n<p>إليك أشهر ترانيم التعزية والسلام.</p>';
      expect(
        HtmlContentNormalizer.extractWorshipSongIds(savedHistoryContent),
        ['song_z1', 'song_z2'],
      );
      expect(
        HtmlContentNormalizer.toPlainText(savedHistoryContent),
        isNot(contains('worship-songs')),
      );
      expect(
        HtmlContentNormalizer.toPlainText(savedHistoryContent),
        contains('إليك أشهر ترانيم التعزية والسلام.'),
      );
      final shared = HtmlContentNormalizer.buildAiShareText(
        rawAnswer: savedHistoryContent,
        userQuestion: 'اقترح ترانيم تعزية',
        isArabic: true,
      );
      expect(shared, isNot(contains('[worship-songs')));
      expect(shared, contains('إليك أشهر ترانيم التعزية والسلام.'));
    });

    testWidgets('streams searchWorshipMusic tool output into playable ChatWorshipMusicShowcase and hydrates saved [worship-songs:...]', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/chat' && req.method == 'POST') {
          final sseBody = [
            'data: ${jsonEncode({
              'type': 'tool-output-available',
              'toolCallId': 'tc_worship_99',
              'output': {
                'found': true,
                'requestType': 'artist',
                'trackPreference': 'full',
                'viewPreference': 'player',
                'artists': [
                  {
                    'id': 'art_better_life',
                    'name': 'Better Life Team',
                    'name_ar': 'فريق الحياة الأفضل',
                    'song_count': 120,
                    'album_count': 12,
                  },
                ],
                'songs': [
                  {
                    'id': 'song_bl_1',
                    'title': 'Lord You Are Good',
                    'title_ar': 'صالح أنت يا رب',
                    'artist_name': 'Better Life Team',
                    'artist_name_ar': 'فريق الحياة الأفضل',
                    'song_url': 'https://cdn.elapp.ai/songs/bl1.mp3',
                    'instrumental_url': 'https://cdn.elapp.ai/songs/bl1_inst.mp3',
                    'play_count': 88,
                    'like_count': 24,
                    'save_count': 9,
                  },
                ],
              },
            })}',
            'data: ${jsonEncode({
              'type': 'text-delta',
              'delta': '<p>Here are top worship hymns by Better Life Team.</p>',
            })}',
            'data: [DONE]',
            '',
          ].join('\n');
          return http.Response.bytes(
            utf8.encode(sseBody),
            200,
            headers: const {'content-type': 'text/event-stream; charset=utf-8'},
          );
        }
        if (req.url.path == '/api/music/songs') {
          expect(req.url.queryParameters['ids'], 'hist_song_1');
          return http.Response(
            jsonEncode({
              'songs': [
                {
                  'id': 'hist_song_1',
                  'title': 'Abide With Me',
                  'artist_name': 'Classic Hymns',
                  'song_url': 'https://cdn.elapp.ai/songs/hist1.mp3',
                  'play_count': 19,
                  'like_count': 7,
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/api/history') {
          return http.Response('[]', 200);
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_chat_music'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(chatControllerProvider.notifier)
          .sendPrompt('Play songs by Better Life Team');

      final messages = container.read(chatControllerProvider).messages;
      expect(messages.length, 2);
      final assistantMsg = messages.last;
      expect(assistantMsg.worshipPayload, isNotNull);
      expect(assistantMsg.worshipPayload!.hasContent, isTrue);
      expect(assistantMsg.worshipPayload!.songs.single['id'], 'song_bl_1');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ChatScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ChatWorshipMusicShowcase), findsOneWidget);
      expect(find.text('Better Life Team'), findsWidgets);
      expect(find.text('Lord You Are Good'), findsOneWidget);
      expect(
        find.textContaining('Here are top worship hymns by Better Life Team.'),
        findsOneWidget,
      );

      // Also verify historical [worship-songs:hist_song_1] hydration
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: ChatWorshipMusicShowcase(
                embeddedSongIds: ['hist_song_1'],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Abide With Me'), findsOneWidget);
    });

    test('tracks live play/like/save popularity analytics and restores persistent Spotify autoplay queue session', () async {
      final savedSessionJson = jsonEncode({
        'queue': [
          {
            'id': 'q_song_1',
            'title': 'Psalm 23',
            'title_ar': 'الرب راعي',
            'artist_name': 'Fairouz Worship',
            'song_url': 'https://cdn.elapp.ai/songs/q1.mp3',
            'instrumental_url': 'https://cdn.elapp.ai/songs/q1_inst.mp3',
            'duration': 245,
            'play_count': 10,
            'like_count': 4,
            'save_count': 2,
          },
          {
            'id': 'q_song_2',
            'title': 'Peace Like a River',
            'artist_name': 'Better Life',
            'song_url': 'https://cdn.elapp.ai/songs/q2.mp3',
            'duration': 210,
          },
        ],
        'currentIndex': 1,
        'trackMode': 'full',
        'repeatMode': 'all',
        'isShuffled': false,
      });

      SharedPreferences.setMockInitialValues({
        'elapp_worship_autoplay_v1': true,
        'elapp_saved_worship_queue_session_v1': savedSessionJson,
      });
      final prefs = await SharedPreferences.getInstance();

      final analyticsEvents = <Map<String, dynamic>>[];
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/music/analytics' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          analyticsEvents.add(body);
          return http.Response(
            jsonEncode({
              'ok': true,
              'stats': {
                'playCount': 10,
                'likeCount': body['event'] == 'like' ? 5 : 4,
                'saveCount': body['event'] == 'save' ? 3 : 2,
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          elAppApiClientProvider.overrideWith(
            (ref) => ElAppApiClient(
              credentialResolver: () async =>
                  (bearerToken: null, guestId: 'guest_analytics_test'),
              httpClient: mockHttp,
              baseUrlOverride: 'https://elapp.ai',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1. Verify persistent multi-track queue & autoplay restoration on startup
      final restoredAudio = container.read(audioDockControllerProvider);
      expect(restoredAudio.autoplayEnabled, isTrue);
      expect(restoredAudio.queue.length, 2);
      expect(restoredAudio.currentIndex, 1);
      expect(restoredAudio.currentSong?.id, 'q_song_2');
      expect(restoredAudio.repeatMode, AudioRepeatMode.all);

      // Toggle Continuous Autoplay off and verify persistence to SharedPreferences
      container.read(audioDockControllerProvider.notifier).toggleAutoplay();
      expect(container.read(audioDockControllerProvider).autoplayEnabled, isFalse);
      expect(prefs.getBool('elapp_worship_autoplay_v1'), isFalse);

      // 2. Verify live optimistic + server analytics sync on Like & Playlist Save
      final trackedSong = restoredAudio.queue.first;
      final lib = container.read(worshipLibraryControllerProvider.notifier);

      await lib.toggleLike(trackedSong);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final afterLike = container.read(liveSongStatsProvider)['q_song_1'];
      expect(afterLike, isNotNull);
      expect(afterLike!.likeCount, 5);

      final pl = await lib.createPlaylist(
        name: 'Evening Prayer',
        initialSongs: [trackedSong],
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final afterSave = container.read(liveSongStatsProvider)['q_song_1'];
      expect(afterSave!.saveCount, 3);
      expect(afterSave.popularityScore, (5 * 10) + (3 * 8) + (10 * 3));

      await lib.removeSongFromPlaylist(pl.id, trackedSong.id);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        analyticsEvents.map((e) => e['event']).toList(),
        containsAll(['like', 'save', 'unsave']),
      );
    });
  });
}
