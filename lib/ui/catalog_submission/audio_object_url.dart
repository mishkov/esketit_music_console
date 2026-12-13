import 'dart:async';

export 'audio_object_url_stub.dart'
    if (dart.library.html) 'audio_object_url_web.dart'
    if (dart.library.io) 'audio_object_url_io.dart';

abstract class AudioObjectUrlFactory {
  FutureOr<String> create(List<int> bytes, {String? contentType});

  void revoke(String url);
}
