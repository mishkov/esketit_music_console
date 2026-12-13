import 'dart:convert';
import 'dart:typed_data';

import 'package:esketit_music_console/domain/access_control.dart';
import 'package:esketit_music_console/domain/auth/app_user.dart';
import 'package:esketit_music_console/domain/auth/auth_session.dart';
import 'package:esketit_music_console/esketit_rest_api/auth/authenticated_http_client_proxy.dart';
import 'package:esketit_music_console/esketit_rest_api/auth/esketit_rest_api_auth_repository.dart';
import 'package:esketit_music_console/esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import 'package:esketit_music_console/esketit_rest_api/track/esketit_rest_api_tracks_storage.dart';
import 'package:esketit_music_console/main.dart';
import 'package:esketit_music_console/unassigned_layer/http_package_http_client.dart';
import 'package:esketit_music_console/unassigned_layer/privacy_policy_draft_store.dart';
import 'package:esketit_music_console/unassigned_layer/shared_preferences_auth_session_storage.dart';
import 'package:esketit_music_console/use_case/auth/bloc/auth_bloc.dart';
import 'package:esketit_music_console/use_case/privacy_policy/privacy_policy_consent.dart';
import 'package:esketit_music_console/use_case/settings/app_theme_mode_cubit.dart';
import 'package:esketit_music_console/use_case/track/storage/tracks_storage.dart';
import 'package:esketit_music_console/use_case/track/tracks_list/bloc/track_list_bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('hides the destination for users without permission', (
    tester,
  ) async {
    final server = _PolicyServer(canManage: false);
    await _mountConsole(tester, server);

    expect(find.text('Privacy Policy'), findsNothing);
    expect(
      server.requests.where((r) => r.url.path.contains('privacy-policies')),
      isEmpty,
    );
  });

  testWidgets(
    'lists scheduled policies and downloads the original attachment',
    (tester) async {
      final server = _PolicyServer();
      final picker = _RecordingFilePicker();
      FilePicker.platform = picker;
      await _mountConsole(tester, server);
      await _tap(tester, 'Privacy Policy');

      expect(
        tester.getTopLeft(find.text('Version 2')).dy,
        lessThan(tester.getTopLeft(find.text('Version 1')).dy),
      );
      expect(find.text('Effective 2099-02-10 UTC · Scheduled'), findsOneWidget);
      await _tap(tester, 'Version 2');
      expect(find.text('Privacy policy version 2'), findsOneWidget);
      expect(find.text('Effective 2099-02-10 UTC'), findsOneWidget);
      expect(
        find.text('Public contact email: scheduled@example.org'),
        findsOneWidget,
      );
      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(find.text('Scheduled policy'), findsOneWidget);
      expect(find.text('Open public policy'), findsOneWidget);

      await _tap(tester, 'Download Markdown');
      expect(picker.fileName, 'privacy-policy-v2.md');
      expect(picker.bytes, _attachmentBytes);
      final download = server.requests.singleWhere(
        (r) => r.url.path == '/api/privacy-policies/2/download',
      );
      expect(download.headers['authorization'], 'Bearer console-access');

      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      String? launched;
      messenger.setMockMethodCallHandler(launcher, (call) async {
        expect(call.method, 'launch');
        launched = call.arguments['url'] as String;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      await _tap(tester, 'Open public policy');
      expect(launched, 'https://policy.example.org:8443/privacy-policy/2');
    },
  );

  testWidgets(
    'restores a draft and recovers from publish errors and a conflict',
    (tester) async {
      final server = _PolicyServer();
      final store = PrivacyPolicyDraftStore(server: _serverUri, adminId: 7);
      await _mountConsole(tester, server);
      await _tap(tester, 'Privacy Policy');
      await _tap(tester, 'Create');

      expect(_field(tester, 'Policy Markdown').text, '# Scheduled policy');
      expect(
        _field(tester, 'Public contact email').text,
        'scheduled@example.org',
      );
      expect(_field(tester, 'Effective date (UTC)').text, isEmpty);
      expect(
        find.text('Earliest effective date: 2099-02-11 UTC'),
        findsOneWidget,
      );
      await _enter(tester, 'Policy Markdown', '# Amended policy');
      await _enter(tester, 'Public contact email', 'invalid');
      await _enter(tester, 'Effective date (UTC)', '2099-02-10');
      await _tap(tester, 'Preview');
      expect(find.text('Amended policy'), findsOneWidget);
      await _tap(tester, 'Publish');
      expect(find.text('Enter a valid public email address.'), findsOneWidget);
      expect(find.text('Choose 2099-02-11 UTC or later.'), findsOneWidget);
      expect(server.publications, isEmpty);

      await _enter(tester, 'Public contact email', 'amended@example.org');
      await _enter(tester, 'Effective date (UTC)', '2099-02-11');
      await tester.pageBack();
      await _settle(tester);
      await _tap(tester, 'Create');
      expect(_field(tester, 'Policy Markdown').text, '# Amended policy');
      expect(_field(tester, 'Effective date (UTC)').text, '2099-02-11');

      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      await _mountConsole(tester, server);
      await _tap(tester, 'Privacy Policy');
      await _tap(tester, 'Create');
      expect(
        _field(tester, 'Public contact email').text,
        'amended@example.org',
      );
      expect(_field(tester, 'Policy Markdown').text, '# Amended policy');

      server.publishStatus = 500;
      await _tap(tester, 'Publish');
      expect(
        find.text('Could not publish the privacy policy. Try again.'),
        findsOneWidget,
      );
      expect((await store.read())?.markdown, '# Amended policy');

      server.publishStatus = 409;
      server.versions.add(_version(3, '2099-02-14', '# Concurrent policy'));
      await _tap(tester, 'Publish');
      expect(
        find.text('Earliest effective date: 2099-02-15 UTC'),
        findsOneWidget,
      );
      expect(find.text('Choose 2099-02-15 UTC or later.'), findsOneWidget);
      expect((await store.read())?.effectiveDate, '2099-02-11');

      await _enter(tester, 'Effective date (UTC)', '2099-02-15');
      server.publishStatus = 201;
      await _tap(tester, 'Publish');
      expect(server.publications.last, {
        'markdown': '# Amended policy',
        'contactEmail': 'amended@example.org',
        'effectiveDate': '2099-02-15',
      });
      expect(find.text('Privacy policy version 4'), findsOneWidget);
      expect(find.text('Amended policy'), findsOneWidget);
      expect(await store.read(), isNull);
    },
  );

  testWidgets(
    'keeps management reachable and retries blocked requests after agreement',
    (tester) async {
      final server = _PolicyServer(needsConsent: true);
      await _mountConsole(tester, server);
      expect(find.text('Initial policy'), findsOneWidget);
      expect(server.agreements, isEmpty);
      expect(server.count('/api/auth/me'), 1);
      expect(server.count('/api/tracks'), 1);

      await _tap(tester, 'Review later');
      await _tap(tester, 'Privacy Policy');
      expect(find.text('Version 2'), findsOneWidget);
      await _tap(tester, 'Version 2');
      expect(find.text('Scheduled policy'), findsOneWidget);

      server.activeVersion = 2;
      await _tap(tester, 'Review policy');
      expect(find.text('Scheduled policy'), findsOneWidget);
      server.versions.add(_version(3, '2099-02-12', '# New active policy'));
      server.activeVersion = 3;
      await _tap(tester, 'I agree');
      expect(server.agreements, [2]);
      expect(
        find.text(
          'The active privacy policy changed. Review it and agree again.',
        ),
        findsOneWidget,
      );
      expect(find.text('New active policy'), findsOneWidget);
      expect(server.count('/api/tracks'), 1);

      await _tap(tester, 'I agree');
      expect(server.agreements, [2, 3]);
      expect(server.count('/api/auth/me'), 2);
      expect(server.count('/api/tracks'), 2);
      expect(find.text('Privacy policy version 2'), findsOneWidget);
      expect(find.text('Review policy'), findsNothing);
    },
  );
}

final _serverUri = Uri.parse('https://policy.example.org:8443/api/');
final _attachmentBytes = utf8.encode('# Original\r\n\r\nCafé\r\n');

Future<void> _mountConsole(WidgetTester tester, _PolicyServer server) async {
  final session = server.session;
  final sessionStorage = SharedPreferencesAuthSessionStorage();
  await sessionStorage.write(session);
  final transport = HttpPackageHttpClient(
    baseUri: _serverUri,
    client: MockClient(server.handle),
  );
  final consent = PrivacyPolicyConsent();
  addTearDown(consent.dispose);
  late final EsketitRestApiAuthRepository authRepository;
  final client = AuthenticatedHttpClientProxy(
    httpClient: transport,
    privacyConsent: consent,
    refreshSession: ({forceRefresh = false}) =>
        authRepository.refreshSession(forceRefresh: forceRefresh),
  );
  authRepository = EsketitRestApiAuthRepository(
    unauthenticatedHttpClient: transport,
    authenticatedHttpClient: client,
    sessionStorage: sessionStorage,
  );

  final storage = EsketitRestApiTracksStorage(
    authenticatedHttpClient: client,
    baseUri: _serverUri,
  );
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TracksStorage>.value(value: storage),
        RepositoryProvider.value(
          value: EsketitRestApiPrivacyPolicyRepository(
            httpClient: client,
            server: _serverUri,
          ),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => AuthBloc(
              authRepository: authRepository,
              privacyConsent: consent,
            )..add(const AuthSessionRestoreRequested()),
          ),
          BlocProvider(
            create: (_) => TrackListBloc(
              const TrackListState(tracks: []),
              storage: storage,
            ),
          ),
          BlocProvider(create: (_) => AppThemeModeCubit()),
        ],
        child: MainApp(privacyConsent: consent),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 5; frame++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).first;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await _settle(tester);
}

Finder _findField(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

TextEditingController _field(WidgetTester tester, String label) =>
    tester.widget<TextField>(_findField(label)).controller!;

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _findField(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await _settle(tester);
}

Map<String, dynamic> _version(
  int version,
  String date,
  String markdown, {
  String? email,
}) => {
  'version': version,
  'effectiveAt': '${date}T00:00:00Z',
  'publishedAt': '2026-01-01T00:00:00Z',
  'publicUrl': 'privacy-policy/$version',
  'markdown': markdown,
  'contactEmail': ?email,
};

class _PolicyServer {
  _PolicyServer({bool canManage = true, this.needsConsent = false})
    : user = AppUser(
        id: 7,
        email: 'admin@example.org',
        createdAt: DateTime.utc(2026),
        roles: const [],
        permissions: [
          if (canManage)
            AccessPermission(
              id: 1,
              code: 'privacy_policy.manage',
              description: 'Manage privacy policy',
              createdAt: DateTime.utc(2026),
            ),
        ],
      );

  final AppUser user;
  bool needsConsent;
  int activeVersion = 1;
  int publishStatus = 201;
  final requests = <http.Request>[];
  final agreements = <int>[];
  final publications = <Map<String, dynamic>>[];
  final versions = [
    _version(1, '2026-01-01', '# Initial policy'),
    _version(
      2,
      '2099-02-10',
      '# Scheduled policy',
      email: 'scheduled@example.org',
    ),
  ];

  AuthSession get session => AuthSession(
    user: user,
    accessToken: 'console-access',
    accessTokenExpiresAt: DateTime.utc(2099),
    refreshToken: 'console-refresh',
    refreshTokenExpiresAt: DateTime.utc(2099),
  );

  int count(String path) => requests.where((r) => r.url.path == path).length;

  Map<String, dynamic> _policy(int version) =>
      versions.singleWhere((policy) => policy['version'] == version);

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    expect(request.headers['authorization'], 'Bearer console-access');

    if (path == '/api/privacy-policy') {
      return _json({..._policy(activeVersion), 'acceptedAt': null});
    }
    if (path == '/api/privacy-policy/acceptance') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final version = body['version'] as int;
      agreements.add(version);
      if (version != activeVersion) {
        return _json({
          'code': 'privacy_policy_version_changed',
          'policyVersion': activeVersion,
        }, 409);
      }
      needsConsent = false;
      return http.Response('', 204);
    }
    if (path == '/api/privacy-policies' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      publications.add(body);
      if (publishStatus != 201) {
        return http.Response('Publication failed', publishStatus);
      }
      final policy = _version(
        versions.length + 1,
        body['effectiveDate'] as String,
        body['markdown'] as String,
        email: body['contactEmail'] as String,
      );
      versions.add(policy);
      return _json(policy, 201);
    }
    if (path == '/api/privacy-policies') {
      return _json(
        versions.map((policy) => {...policy}..remove('markdown')).toList(),
      );
    }
    if (path == '/api/privacy-policies/2/download') {
      return http.Response.bytes(
        _attachmentBytes,
        200,
        headers: {'content-type': 'text/markdown'},
      );
    }
    if (path.startsWith('/api/privacy-policies/')) {
      return _json(_policy(int.parse(request.url.pathSegments.last)));
    }
    if (needsConsent) {
      return _json({
        'code': 'privacy_policy_acceptance_required',
        'policyVersion': activeVersion,
      }, 428);
    }
    return switch (path) {
      '/api/auth/me' => _json({
        'id': user.id,
        'email': user.email,
        'createdAt': user.createdAt.toIso8601String(),
        'roles': [],
        'permissions': user.permissions
            .map((permission) => permission.toJson())
            .toList(),
      }),
      '/api/tracks' || '/api/albums' => _json({'items': []}),
      '/api/authors' => _json([]),
      _ => throw StateError('Unexpected request: ${request.url}'),
    };
  }

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
}

class _RecordingFilePicker extends FilePicker {
  String? fileName;
  Uint8List? bytes;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    this.fileName = fileName;
    this.bytes = bytes;
    return null;
  }
}
