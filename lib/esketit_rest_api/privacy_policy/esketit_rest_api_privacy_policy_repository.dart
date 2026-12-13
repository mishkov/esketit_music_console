import 'dart:convert';

import '../../domain/privacy_policy/privacy_policy.dart';
import '../../domain/privacy_policy/privacy_policy_draft.dart';
import '../../domain/privacy_policy/privacy_policy_version.dart';
import '../../errors/http_app_error.dart';
import '../http_client.dart';
import '../http_response.dart';

class EsketitRestApiPrivacyPolicyRepository {
  const EsketitRestApiPrivacyPolicyRepository({
    required HttpClient httpClient,
    required this.server,
  }) : _httpClient = httpClient;

  static const _historyPath = '/privacy-policies';
  static const _activePath = '/privacy-policy';

  final HttpClient _httpClient;
  final Uri server;

  Uri resolvePublicUrl(String publicUrl) =>
      Uri.parse(server.origin).resolve(publicUrl);

  Future<List<PrivacyPolicyVersion>> listVersions() async {
    final response = await _httpClient.get(_historyPath);
    _expectStatus(response, _historyPath, 200);
    final versions = (_decode(response.response) as List)
        .cast<Map<String, dynamic>>()
        .map(PrivacyPolicyVersion.fromJson)
        .toList();
    return versions..sort((a, b) => b.version.compareTo(a.version));
  }

  Future<PrivacyPolicy> getVersion(int version) =>
      _getPolicy('$_historyPath/$version');

  Future<PrivacyPolicy> getActivePolicy() => _getPolicy(_activePath);

  Future<PrivacyPolicy> publish(PrivacyPolicyDraft draft) async {
    final response = await _httpClient.post(_historyPath, body: draft.toJson());
    _expectStatus(response, _historyPath, 201);
    return PrivacyPolicy.fromJson(
      _decode(response.response) as Map<String, dynamic>,
    );
  }

  Future<void> accept(int version) async {
    const path = '$_activePath/acceptance';
    final response = await _httpClient.post(path, body: {'version': version});
    _expectStatus(response, path, 204);
  }

  Future<BinaryHttpResponse> download(int version) async {
    final path = '$_historyPath/$version/download';
    final response = await _httpClient.getBinary(path);
    if (response.statusCode != 200) {
      throw HttpAppError(
        message: 'Could not download the privacy policy',
        path: path,
        statusCode: response.statusCode,
      );
    }
    return response;
  }

  Future<PrivacyPolicy> _getPolicy(String path) async {
    final response = await _httpClient.get(path);
    _expectStatus(response, path, 200);
    return PrivacyPolicy.fromJson(
      _decode(response.response) as Map<String, dynamic>,
    );
  }

  static Object? _decode(Object? body) =>
      body is String ? jsonDecode(body) : body;

  static void _expectStatus(HttpResponse response, String path, int expected) {
    if (response.statusCode == expected) return;
    throw HttpAppError(
      message: 'Privacy policy request failed',
      path: path,
      statusCode: response.statusCode,
      responseBody: response.response,
    );
  }
}
