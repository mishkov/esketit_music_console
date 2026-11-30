import 'package:esketit_music_console/domain/access_control.dart';
import 'package:esketit_music_console/domain/account_deletion_request.dart';
import 'package:esketit_music_console/domain/auth/app_user.dart';
import 'package:esketit_music_console/domain/auth/auth_session.dart';
import 'package:esketit_music_console/esketit_rest_api/account_deletion/esketit_rest_api_account_deletion_requests_repository.dart';
import 'package:esketit_music_console/esketit_rest_api/http_client.dart';
import 'package:esketit_music_console/esketit_rest_api/http_response.dart';
import 'package:esketit_music_console/ui/account_deletion/account_deletion_requests_screen.dart';
import 'package:esketit_music_console/use_case/account_deletion/account_deletion_requests_repository.dart';
import 'package:esketit_music_console/use_case/auth/auth_repository.dart';
import 'package:esketit_music_console/use_case/auth/bloc/auth_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('does not fetch requests without the deletion permission', (
    tester,
  ) async {
    final http = _DeletionHttpClient();
    await _pumpScreen(tester, http, canManage: false);

    expect(find.textContaining('do not have permission'), findsOneWidget);
    expect(http.reads, 0);
  });

  testWidgets('requires confirmation before completing published cleanup', (
    tester,
  ) async {
    final http = _DeletionHttpClient();
    await _pumpScreen(tester, http, canManage: true);
    await tester.tap(find.text('Request #7'));
    await tester.pumpAndSettle();

    expect(find.text('Track update #9 · Reviewed edit'), findsOneWidget);
    expect(find.text('Published'), findsOneWidget);
    await tester.tap(find.text('Complete deletion'));
    await tester.pumpAndSettle();
    expect(http.completion, isNull);
    expect(find.textContaining('removed or replaced'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Complete deletion'));
    await tester.pumpAndSettle();

    expect(http.completion, {'publishedContributionsResolved': true});
    expect(http.reads, 2);
    expect(find.text('No pending account deletion requests.'), findsOneWidget);
  });

  testWidgets('keeps the request visible when catalog cleanup is blocked', (
    tester,
  ) async {
    final http = _DeletionHttpClient(completeStatus: 409);
    await _pumpScreen(tester, http, canManage: true);
    await tester.tap(find.text('Request #7'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete deletion'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Complete deletion'));
    await tester.pumpAndSettle();

    expect(find.textContaining('related catalog'), findsOneWidget);
    expect(find.text('Request #7'), findsOneWidget);
  });
}

Future<void> _pumpScreen(
  WidgetTester tester,
  _DeletionHttpClient http, {
  required bool canManage,
}) async {
  final createdAt = DateTime.utc(2026);
  final permissions = [
    if (canManage)
      AccessPermission(
        id: 1,
        code: accountDeletionManagePermission,
        description: '',
        createdAt: createdAt,
      ),
  ];
  final auth = _DeletionAuthRepository(
    AuthSession(
      user: AppUser(
        id: 1,
        email: 'test@example.test',
        createdAt: createdAt,
        roles: const [],
        permissions: permissions,
      ),
      accessToken: 'access',
      accessTokenExpiresAt: createdAt,
      refreshToken: 'refresh',
      refreshTokenExpiresAt: createdAt,
    ),
  );

  await tester.pumpWidget(
    RepositoryProvider<AccountDeletionRequestsRepository>.value(
      value: EsketitRestApiAccountDeletionRequestsRepository(httpClient: http),
      child: BlocProvider(
        create: (_) =>
            AuthBloc(authRepository: auth)
              ..add(const AuthSessionRestoreRequested()),
        child: const MaterialApp(
          home: Scaffold(body: AccountDeletionRequestsScreen()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _DeletionAuthRepository extends Fake implements AuthRepository {
  _DeletionAuthRepository(this.session);

  final AuthSession session;

  @override
  Future<AuthSession?> restoreSession() async => session;
}

class _DeletionHttpClient extends Fake implements HttpClient {
  _DeletionHttpClient({this.completeStatus = 200});

  final int completeStatus;
  int reads = 0;
  Object? completion;

  @override
  Future<HttpResponse> get(String path, {Map<String, String>? headers}) async {
    expect(path, '/account-deletion-requests');
    reads += 1;
    if (completion != null && completeStatus == 200) {
      return const HttpResponse(statusCode: 200, response: '[]');
    }
    return const HttpResponse(
      statusCode: 200,
      response: '''
        [{"id":7,"dueAt":"2026-12-06T00:00:00Z","submissions":[
          {"entityType":"track_update","entityId":9,"status":"approved",
           "snapshot":{"after":{"name":"Reviewed edit"}}}
        ]}]
      ''',
    );
  }

  @override
  Future<HttpResponse> post(
    String path, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    expect(path, '/account-deletion-requests/7/complete');
    completion = body;
    return HttpResponse(statusCode: completeStatus, response: '');
  }
}
