import 'dart:convert';

import 'package:elapp_flutter/app.dart';
import 'package:elapp_flutter/core/config/app_config.dart';
import 'package:elapp_flutter/core/l10n/app_language.dart';
import 'package:elapp_flutter/core/l10n/bidi_text.dart';
import 'package:elapp_flutter/core/network/elapp_api_client.dart';
import 'package:elapp_flutter/core/network/sse_stream_parser.dart';
import 'package:elapp_flutter/core/widgets/el_app_logo.dart';
import 'package:elapp_flutter/features/auth/auth_controller.dart';
import 'package:elapp_flutter/features/auth/clerk_auth_models.dart';
import 'package:elapp_flutter/features/auth/clerk_auth_service.dart';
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
          'elapp://oauth-callback?ticket=tkt_live_abc&state=st_valid_nonce',
        ),
      );
      expect(result.sessionId, 'sess_101');
      expect(result.user.displayName, 'Burhan');
      expect(result.user.email, 'burhan@elapp.ai');

      final jwt = await service.getValidSessionJwt();
      expect(jwt, 'eyJhbGciOiJSUzI1NiJ9.e30.sig');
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

      // Navigate to Bible tab and verify verse rendering
      await tester.tap(find.text('Bible'));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.textContaining('John 1'), findsOneWidget);

      // Navigate to Account tab and switch language to Arabic (RTL)
      await tester.tap(find.text('Account'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Guest Session Active'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ElApp)),
      );
      await container
          .read(appLanguageProvider.notifier)
          .setLanguage(AppLanguage.ar);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ال أپ'), findsWidgets);
      expect(find.text('وضع الزائر النشط'), findsOneWidget);

      // Unmount cleanly so no pending 8s logo replay timer leaks
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
