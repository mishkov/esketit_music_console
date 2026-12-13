import 'package:esketit_music_console/esketit_rest_api/esketit_rest_api_media_client.dart';
import 'package:esketit_music_console/ui/catalog_submission/audio_object_url.dart';

class MediaAudioSource {
  MediaAudioSource(this._setPlayerUrl, {AudioObjectUrlFactory? urls})
    : _urls = urls ?? PlatformAudioObjectUrlFactory();

  final Future<void> Function(String) _setPlayerUrl;
  final AudioObjectUrlFactory _urls;
  String? _objectUrl;
  int _generation = 0;

  Future<bool> setUrl(
    String url, {
    required EsketitRestApiMediaClient? media,
  }) async {
    final generation = ++_generation;
    final uri = media?.protectedMediaUri(url);
    String? objectUrl;
    try {
      if (uri != null) {
        final response = await media!.load(uri);
        if (generation != _generation) return false;
        objectUrl = await _urls.create(
          response.bytes,
          contentType: response.contentType,
        );
        if (generation != _generation) {
          _urls.revoke(objectUrl);
          return false;
        }
      }

      final previousUrl = _objectUrl;
      _objectUrl = objectUrl;
      try {
        await _setPlayerUrl(objectUrl ?? url);
      } finally {
        if (previousUrl != null) _urls.revoke(previousUrl);
      }
      return generation == _generation;
    } catch (_) {
      if (generation != _generation) return false;
      if (objectUrl != null) clear();
      rethrow;
    }
  }

  void clear() {
    _generation++;
    final url = _objectUrl;
    _objectUrl = null;
    if (url != null) _urls.revoke(url);
  }
}
