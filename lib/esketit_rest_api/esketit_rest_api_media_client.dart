import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/esketit_rest_api/http_client.dart';
import 'package:esketit_music_console/esketit_rest_api/http_response.dart';
import 'package:esketit_music_console/use_case/privacy_policy/privacy_policy_consent.dart';

class EsketitRestApiMediaClient {
  const EsketitRestApiMediaClient({
    required this.baseUri,
    required HttpClient authenticatedHttpClient,
    required PrivacyPolicyConsent consent,
  }) : _httpClient = authenticatedHttpClient,
       _consent = consent;

  final Uri baseUri;
  final HttpClient _httpClient;
  final PrivacyPolicyConsent _consent;

  int get sessionEpoch => _consent.sessionEpoch;

  Uri? protectedMediaUri(String url) {
    final reference = Uri.tryParse(url);
    if (reference == null ||
        (!reference.hasScheme &&
            !reference.hasAuthority &&
            !reference.path.startsWith('/'))) {
      return null;
    }

    final uri = baseUri.resolveUri(reference);
    if ((uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.userInfo.isEmpty &&
        uri.origin == baseUri.origin &&
        uri.path.startsWith('/api/')) {
      return uri.removeFragment();
    }
    return null;
  }

  Future<BinaryHttpResponse> load(Uri uri) async {
    if (protectedMediaUri(uri.toString()) != uri) {
      throw ArgumentError.value(uri, 'uri', 'Expected a server API media URL');
    }
    final epoch = sessionEpoch;
    final path = uri.toString();
    final response = await _httpClient.getBinary(path);
    if (epoch != sessionEpoch) throw UnauthorizedAppError(path: path);
    if (response.statusCode != 200) {
      throw HttpAppError(
        message: 'Could not load media',
        path: path,
        statusCode: response.statusCode,
      );
    }
    return response;
  }
}
