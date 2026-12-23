import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:user_app/core/backend/supabase_backend.dart';

import 'support/console.dart';
import 'support/fake_auth_server.dart';

/// With the real client of supabase_flutter, from the start to the saved session.
void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const savedSessionKey = 'sb-localhost-auth-token';
  late FakeAuthServer server;

  Future<SupabaseClient> start({LocalStorage? sessionStorage}) => startSupabase(
    url: fakeServerUrl,
    publishableKey: 'sb_publishable_made_up',
    httpClient: server.client,
    sessionStorage: sessionStorage,
  );

  setUp(() {
    server = FakeAuthServer();
    SharedPreferences.setMockInitialValues({});
  });

  test('a session is saved and found again at the next start', () async {
    var client = await start();
    await client.auth.verifyOTP(
      email: anaEmail,
      token: '12345678',
      type: OtpType.email,
    );
    await pumpEventQueue();
    await Supabase.instance.dispose();

    client = await start();
    addTearDown(Supabase.instance.dispose);

    expect(client.auth.currentUser?.id, ana);
    // In a test nothing is encrypted: this is the default storage of supabase_flutter.
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString(savedSessionKey), contains(ana));
  });

  test('every request carries the public key', () async {
    final client = await start();
    addTearDown(Supabase.instance.dispose);

    await client.auth.signInWithOtp(email: anaEmail);

    expect(
      server.requests.single.headers,
      containsPair('apikey', 'sb_publishable_made_up'),
    );
  });

  test('functions are called in the schema api', () async {
    server.answers['sync_overview'] = (request) =>
        Response('{}', 200, request: request);
    final client = await start();
    addTearDown(Supabase.instance.dispose);

    await client.rpc<Object?>('sync_overview');

    expect(
      server.requestsTo('sync_overview').single.headers,
      containsPair('Content-Profile', 'api'),
    );
  });

  group('a link that carries a session', () {
    const events = EventChannel('com.llfbandit.app_links/events');
    final session = sessionOf(ben);
    final parameters = Uri(
      queryParameters: {
        'access_token': session['access_token']! as String,
        'refresh_token': session['refresh_token']! as String,
        'expires_in': '3600',
        'token_type': 'bearer',
      },
    ).query;

    /// Android and iOS hand the link to the app through this channel.
    void openLink(String link) => messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) => sink.success(link)),
    );

    setUp(() {
      server.answers['user'] = (_) => jsonResponse(200, session['user']!);
      addTearDown(() => messenger.setMockStreamHandler(events, null));
    });

    for (final link in [
      'https://app.example.com/groups#$parameters',
      'https://app.example.com/groups?$parameters',
      'com.fairnex.app://auth-callback#$parameters',
    ]) {
      test('signs nobody in: ${link.split('=').first}', () async {
        openLink(link);

        final client = await start();
        addTearDown(Supabase.instance.dispose);
        await pumpEventQueue();

        expect(client.auth.currentSession, isNull);
        expect(server.requests, isEmpty);
      });
    }

    // Without this one, the tests above would also pass with a link that never works.
    test('would sign somebody in with the settings of the library', () async {
      openLink('https://app.example.com/groups#$parameters');

      await Supabase.initialize(
        url: fakeServerUrl,
        publishableKey: 'sb_publishable_made_up',
        httpClient: server.client,
      );
      addTearDown(Supabase.instance.dispose);
      await pumpEventQueue();

      expect(Supabase.instance.client.auth.currentUser?.id, ben);
    });
  });

  test('an unreadable saved session does not stop the start', () async {
    SharedPreferences.setMockInitialValues({savedSessionKey: 'no json'});

    final client = await start();
    addTearDown(Supabase.instance.dispose);

    expect(client.auth.currentSession, isNull);
  });

  // In tests the library is silent by itself, in a debug build only because of this line.
  test('the start switches the messages of the library off', () {
    expect(
      File('lib/core/backend/supabase_backend.dart').readAsStringSync(),
      contains('\n    debug: false,\n'),
    );
  });

  test('the library writes nothing to the console', () async {
    SharedPreferences.setMockInitialValues({
      savedSessionKey: jsonEncode(sessionOf(ana, isExpired: true)),
    });
    server.answers['token'] = (_) => errorResponse(429, 'over_request_rate');

    final console = await consoleOf(() async {
      final client = await start();
      await pumpEventQueue();
      await client.auth.signInWithOtp(email: anaEmail);
      await Supabase.instance.dispose();
    });

    expect(server.requestsTo('token'), isNotEmpty);
    expect(console, isEmpty);
  });
}
