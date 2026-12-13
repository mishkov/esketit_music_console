import 'dart:async';
import 'dart:convert';

import 'package:esketit_music_console/domain/auth/app_user.dart';
import 'package:esketit_music_console/domain/auth/auth_session.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/esketit_rest_api/auth/authenticated_http_client_proxy.dart';
import 'package:esketit_music_console/esketit_rest_api/esketit_rest_api_media_client.dart';
import 'package:esketit_music_console/ui/catalog_submission/album_cover_preview.dart';
import 'package:esketit_music_console/ui/catalog_submission/audio_object_url.dart';
import 'package:esketit_music_console/ui/shared/media_audio_source.dart';
import 'package:esketit_music_console/unassigned_layer/http_package_http_client.dart';
import 'package:esketit_music_console/use_case/privacy_policy/privacy_policy_consent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late PrivacyPolicyConsent consent;
  final baseUri = Uri.parse('https://api.example.org/api/');

  EsketitRestApiMediaClient mediaClient(MockClientHandler handle) {
    final httpClient = MockClient(handle);
    addTearDown(httpClient.close);
    return EsketitRestApiMediaClient(
      baseUri: baseUri,
      consent: consent,
      authenticatedHttpClient: AuthenticatedHttpClientProxy(
        httpClient: HttpPackageHttpClient(baseUri: baseUri, client: httpClient),
        privacyConsent: consent,
        refreshSession: ({forceRefresh = false}) async =>
            _session(forceRefresh ? 'refreshed-token' : 'access-token'),
      ),
    );
  }

  setUp(() {
    consent = PrivacyPolicyConsent();
    addTearDown(consent.dispose);
  });

  testWidgets('renders an accepted account’s album cover and full-size image', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final cover = baseUri.resolve('album-covers/cover%20one.png');
    final client = mediaClient((request) async {
      requests.add(request);
      if (request.headers['authorization'] != 'Bearer access-token') {
        return _policyRequired();
      }
      return http.Response.bytes(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGMwnhkKAAIkASKf9wedAAAAAElFTkSuQmCC',
        ),
        200,
        headers: {'content-type': 'image/png'},
      );
    });

    await tester.pumpWidget(
      RepositoryProvider.value(
        value: client,
        child: MaterialApp(
          home: Scaffold(
            body: AlbumCoverPreview(url: cover.toString(), size: 96),
          ),
        ),
      ),
    );
    final element = tester.element(find.byType(Image));
    final image = tester.widget<Image>(find.byType(Image));
    await tester.runAsync(() => precacheImage(image.image, element));
    await tester.pumpAndSettle();
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 1);
    expect(consent.isRequired, isFalse);

    await tester.tap(find.byKey(const ValueKey('open-album-image')));
    await tester.pumpAndSettle();
    final dialog = find.byKey(const ValueKey('full-screen-album-image'));
    final fullSize = find.descendant(
      of: dialog,
      matching: find.byType(RawImage),
    );
    expect(tester.widget<RawImage>(fullSize).image?.width, 1);
    expect(requests.single.url, cover);
    expect(requests.single.headers['authorization'], 'Bearer access-token');
    expect(requests.single.followRedirects, isFalse);
  });

  test(
    'refreshes media credentials and retries after a new agreement',
    () async {
      final requests = <http.Request>[];
      final client = mediaClient((request) async {
        requests.add(request);
        return switch (requests.length) {
          1 => http.Response('', 401),
          2 => _policyRequired(),
          _ => http.Response.bytes([1, 2, 3], 200),
        };
      });
      final uri = client.protectedMediaUri('/api/author-photos/artist.png')!;
      final response = client.load(uri);
      await Future<void>.delayed(Duration.zero);
      expect(consent.isRequired, isTrue);
      expect(requests, hasLength(2));

      consent.accept(consent.sessionEpoch);
      expect((await response).bytes, [1, 2, 3]);
      expect(requests.map((request) => request.url), everyElement(uri));
      expect(requests.map((request) => request.headers['authorization']), [
        'Bearer access-token',
        'Bearer refreshed-token',
        'Bearer access-token',
      ]);
    },
  );

  test('only authenticates URLs on the configured server API origin', () async {
    final client = mediaClient((_) async => fail('Unexpected API request'));
    expect(
      client.protectedMediaUri('/api/album-covers/a%20b.png?v=2#preview'),
      baseUri.resolve('album-covers/a%20b.png?v=2'),
    );

    for (final url in [
      'https://other.example.org/api/album-covers/image.png',
      '//other.example.org/api/album-covers/image.png',
      'http://api.example.org/api/album-covers/image.png',
      'https://api.example.org:8443/api/album-covers/image.png',
      'https://api.example.org@other.example.org/api/album-covers/image.png',
      'https://api.example.org/privacy-policy/image.png',
      'blob:https://api.example.org/image',
    ]) {
      expect(client.protectedMediaUri(url), isNull, reason: url);
      await expectLater(client.load(Uri.parse(url)), throwsArgumentError);
    }
  });

  test('discards in-flight media when the account session ends', () async {
    final requestReceived = Completer<void>();
    final response = Completer<http.Response>();
    final client = mediaClient((_) {
      requestReceived.complete();
      return response.future;
    });

    final pending = client.load(baseUri.resolve('album-covers/cover.png'));
    final outcome = expectLater(pending, throwsA(isA<UnauthorizedAppError>()));
    await requestReceived.future;
    consent.reset();
    response.complete(http.Response.bytes([1, 2, 3], 200));
    await outcome;
  });

  test(
    'plays protected audio from authenticated bytes and releases its URL',
    () async {
      final urls = _AudioUrls();
      final playerUrls = <String>[];
      final client = mediaClient((request) async {
        expect(request.url, baseUri.resolve('songs/track.mp3'));
        expect(request.headers['authorization'], 'Bearer access-token');
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'audio/mpeg'},
        );
      });
      final source = MediaAudioSource(
        (url) async => playerUrls.add(url),
        urls: urls,
      );
      const external = 'https://other.example.org/stream.mp3';

      expect(
        await source.setUrl('/api/songs/track.mp3', media: client),
        isTrue,
      );
      expect(urls.bytes, [1, 2, 3]);
      expect(urls.contentType, 'audio/mpeg');

      expect(await source.setUrl(external, media: client), isTrue);
      expect(playerUrls, ['blob:preview', external]);
      expect(urls.revoked, ['blob:preview']);
      source.clear();
      expect(urls.revoked, hasLength(1));
    },
  );
}

AuthSession _session(String token) => AuthSession(
  user: AppUser(
    id: 7,
    email: 'admin@example.org',
    createdAt: DateTime.utc(2026),
    roles: const [],
    permissions: const [],
  ),
  accessToken: token,
  accessTokenExpiresAt: DateTime.utc(2099),
  refreshToken: 'refresh-token',
  refreshTokenExpiresAt: DateTime.utc(2099),
);

http.Response _policyRequired() => http.Response(
  '{"code":"privacy_policy_acceptance_required","policyVersion":3}',
  428,
  headers: {'content-type': 'application/json'},
);

class _AudioUrls implements AudioObjectUrlFactory {
  List<int>? bytes;
  String? contentType;
  final revoked = <String>[];

  @override
  String create(List<int> bytes, {String? contentType}) {
    this.bytes = bytes;
    this.contentType = contentType;
    return 'blob:preview';
  }

  @override
  void revoke(String url) => revoked.add(url);
}
