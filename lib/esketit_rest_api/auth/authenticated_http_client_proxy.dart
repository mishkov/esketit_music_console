import 'dart:convert';

import 'package:esketit_music_console/domain/auth/auth_session.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/esketit_rest_api/http_client.dart';
import 'package:esketit_music_console/esketit_rest_api/http_response.dart';
import 'package:esketit_music_console/use_case/privacy_policy/privacy_policy_consent.dart';

class AuthenticatedHttpClientProxy implements HttpClient {
  const AuthenticatedHttpClientProxy({
    required HttpClient httpClient,
    required this.refreshSession,
    this.privacyConsent,
  }) : _httpClient = httpClient;

  final HttpClient _httpClient;
  final PrivacyPolicyConsent? privacyConsent;
  final Future<AuthSession?> Function({bool forceRefresh}) refreshSession;

  @override
  Future<HttpResponse> get(String path, {Map<String, String>? headers}) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) => _httpClient.get(path, headers: mergedHeaders),
    );
  }

  @override
  Future<BinaryHttpResponse> getBinary(
    String path, {
    Map<String, String>? headers,
  }) {
    return _sendBinaryAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) =>
          _httpClient.getBinary(path, headers: mergedHeaders),
    );
  }

  @override
  Future<HttpResponse> post(
    String path, {
    Map<String, String>? headers,
    Object? body,
  }) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) =>
          _httpClient.post(path, headers: mergedHeaders, body: body),
    );
  }

  @override
  Future<HttpResponse> patch(
    String path, {
    Map<String, String>? headers,
    Object? body,
  }) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) =>
          _httpClient.patch(path, headers: mergedHeaders, body: body),
    );
  }

  @override
  Future<HttpResponse> put(
    String path, {
    Map<String, String>? headers,
    Object? body,
  }) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) =>
          _httpClient.put(path, headers: mergedHeaders, body: body),
    );
  }

  @override
  Future<HttpResponse> delete(String path, {Map<String, String>? headers}) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) => _httpClient.delete(path, headers: mergedHeaders),
    );
  }

  @override
  Future<HttpResponse> postMultipart(
    String path, {
    Map<String, String>? headers,
    required String fieldName,
    required String fileName,
    required List<int> bytes,
  }) {
    return _sendAuthenticated(
      path: path,
      headers: headers,
      send: (mergedHeaders) => _httpClient.postMultipart(
        path,
        headers: mergedHeaders,
        fieldName: fieldName,
        fileName: fileName,
        bytes: bytes,
      ),
    );
  }

  Future<HttpResponse> _sendAuthenticated({
    required String path,
    required Map<String, String>? headers,
    required Future<HttpResponse> Function(Map<String, String> headers) send,
  }) => _send(
    path: path,
    headers: headers,
    send: send,
    status: (response) => response.statusCode,
    body: (response) => response.response,
  );

  Future<BinaryHttpResponse> _sendBinaryAuthenticated({
    required String path,
    required Map<String, String>? headers,
    required Future<BinaryHttpResponse> Function(Map<String, String> headers)
    send,
  }) => _send(
    path: path,
    headers: headers,
    send: send,
    status: (response) => response.statusCode,
    body: (response) => response.statusCode == 428 ? response.bytes : null,
  );

  Future<T> _send<T>({
    required String path,
    required Map<String, String>? headers,
    required Future<T> Function(Map<String, String> headers) send,
    required int Function(T) status,
    required Object? Function(T) body,
  }) async {
    final consent = privacyConsent;
    final epoch = consent?.sessionEpoch;
    final initialSession = await refreshSession();
    if (initialSession == null || consent?.sessionEpoch != epoch) {
      throw UnauthorizedAppError(path: path);
    }
    var session = initialSession;
    var retriedUnauthorized = false;

    while (true) {
      final revision = consent?.revision;
      final response = await send({
        ...?headers,
        'Authorization': 'Bearer ${session.accessToken}',
      });
      final statusCode = status(response);

      if (statusCode == 401 && !retriedUnauthorized) {
        retriedUnauthorized = true;
        session = await _sessionForRetry(
          path,
          initialSession,
          epoch,
          forceRefresh: true,
        );
        continue;
      }
      if (statusCode == 401) {
        throw UnauthorizedAppError(path: path, responseBody: body(response));
      }
      if (statusCode == 403) {
        throw ForbiddenAppError(path: path, responseBody: body(response));
      }
      if (statusCode != 428 ||
          consent == null ||
          path == '/privacy-policy' ||
          path.startsWith('/privacy-policy/') ||
          path == '/privacy-policies' ||
          path.startsWith('/privacy-policies/') ||
          !_requiresPrivacyConsent(body(response))) {
        return response;
      }

      final accepted = await consent.waitForAgreement(
        session: session,
        requestRevision: revision!,
        requestEpoch: epoch!,
      );
      if (!accepted) {
        throw HttpAppError(
          message: 'Privacy policy agreement is required',
          path: path,
          statusCode: 428,
          responseBody: body(response),
        );
      }
      session = await _sessionForRetry(path, initialSession, epoch);
      retriedUnauthorized = false;
    }
  }

  Future<AuthSession> _sessionForRetry(
    String path,
    AuthSession initialSession,
    int? epoch, {
    bool forceRefresh = false,
  }) async {
    if (privacyConsent?.sessionEpoch != epoch) {
      throw UnauthorizedAppError(path: path);
    }
    final session = await refreshSession(forceRefresh: forceRefresh);
    if (session?.user.id != initialSession.user.id ||
        privacyConsent?.sessionEpoch != epoch) {
      throw UnauthorizedAppError(path: path);
    }
    return session!;
  }

  static bool _requiresPrivacyConsent(Object? body) {
    try {
      final decoded = switch (body) {
        List<int>() => jsonDecode(utf8.decode(body)),
        String() => jsonDecode(body),
        _ => body,
      };
      return decoded is Map &&
          decoded['code'] == 'privacy_policy_acceptance_required' &&
          decoded['policyVersion'] is int &&
          (decoded['policyVersion'] as int) > 0;
    } on FormatException {
      return false;
    }
  }
}
