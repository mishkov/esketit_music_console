import 'dart:convert';

import 'package:esketit_music_console/domain/auth/app_user.dart';
import 'package:esketit_music_console/domain/auth/auth_session.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/esketit_rest_api/auth/authenticated_http_client_proxy.dart';
import 'package:esketit_music_console/unassigned_layer/http_package_http_client.dart';
import 'package:esketit_music_console/use_case/privacy_policy/privacy_policy_consent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'replays a mutation and binary request with their original payloads',
    () async {
      final consent = PrivacyPolicyConsent();
      addTearDown(consent.dispose);
      final requests = <http.Request>[];
      var accepted = false;
      final client = _client(consent, (request) async {
        requests.add(request);
        if (!accepted) return _precondition();
        return request.method == 'POST'
            ? http.Response('', 201)
            : http.Response.bytes([1, 200, 255], 200);
      });

      final mutation = client.post(
        '/tracks',
        headers: {'Idempotency-Key': 'track-draft'},
        body: {'name': 'Song'},
      );
      final binary = client.getBinary('/files/source');
      await Future<void>.delayed(Duration.zero);
      expect(consent.isRequired, isTrue);
      expect(requests, hasLength(2));

      accepted = true;
      consent.accept(consent.sessionEpoch);
      expect((await mutation).statusCode, 201);
      expect((await binary).bytes, [1, 200, 255]);
      final posts = requests.where((request) => request.method == 'POST');
      expect(posts, hasLength(2));
      for (final request in posts) {
        expect(request.headers['idempotency-key'], 'track-draft');
        expect(request.headers['authorization'], 'Bearer test-access');
        expect(jsonDecode(request.body), {'name': 'Song'});
      }
    },
  );

  test('cancels a queued request when the console session ends', () async {
    final consent = PrivacyPolicyConsent();
    addTearDown(consent.dispose);
    var requests = 0;
    final client = _client(consent, (_) async {
      requests++;
      return _precondition();
    });

    final pending = client.get('/tracks');
    final outcome = expectLater(
      pending,
      throwsA(
        isA<HttpAppError>().having((error) => error.statusCode, 'status', 428),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final priorEpoch = consent.sessionEpoch;
    consent.reset();
    consent.accept(priorEpoch);
    await outcome;
    expect(consent.isRequired, isFalse);
    expect(requests, 1);
  });

  test('passes unrelated HTTP 428 responses through to the caller', () async {
    final consent = PrivacyPolicyConsent();
    addTearDown(consent.dispose);
    final client = _client(
      consent,
      (_) async => http.Response('Different precondition', 428),
    );
    expect((await client.get('/tracks')).statusCode, 428);
    expect(consent.isRequired, isFalse);
  });
}

AuthenticatedHttpClientProxy _client(
  PrivacyPolicyConsent consent,
  MockClientHandler handle,
) {
  final session = AuthSession(
    user: AppUser(
      id: 7,
      email: 'admin@example.org',
      createdAt: DateTime.utc(2026),
      roles: const [],
      permissions: const [],
    ),
    accessToken: 'test-access',
    accessTokenExpiresAt: DateTime.utc(2099),
    refreshToken: 'test-refresh',
    refreshTokenExpiresAt: DateTime.utc(2099),
  );
  return AuthenticatedHttpClientProxy(
    httpClient: HttpPackageHttpClient(
      baseUri: Uri.parse('https://api.example.org/api/'),
      client: MockClient(handle),
    ),
    privacyConsent: consent,
    refreshSession: ({forceRefresh = false}) async => session,
  );
}

http.Response _precondition() => http.Response(
  '{"code":"privacy_policy_acceptance_required","policyVersion":3}',
  428,
  headers: {'content-type': 'application/json'},
);
