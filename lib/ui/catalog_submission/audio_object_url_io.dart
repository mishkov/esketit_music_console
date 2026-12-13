import 'dart:io';

import 'package:esketit_music_console/ui/catalog_submission/audio_object_url.dart';

class PlatformAudioObjectUrlFactory implements AudioObjectUrlFactory {
  final _directories = <String, Directory>{};

  @override
  Future<String> create(List<int> bytes, {String? contentType}) async {
    final directory = await Directory.systemTemp.createTemp('esketit-audio-');
    final file = File.fromUri(directory.uri.resolve('preview.mp3'));
    try {
      await file.writeAsBytes(bytes);
    } catch (_) {
      _delete(directory);
      rethrow;
    }

    final url = file.uri.toString();
    _directories[url] = directory;
    return url;
  }

  @override
  void revoke(String url) {
    final directory = _directories.remove(url);
    if (directory != null) _delete(directory);
  }

  void _delete(Directory directory) {
    try {
      directory.deleteSync(recursive: true);
    } on PathNotFoundException {
      // The OS may have already cleared the temporary directory.
    }
  }
}
