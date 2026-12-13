import 'dart:async';
import 'dart:ui' as ui;

import 'package:esketit_music_console/esketit_rest_api/esketit_rest_api_media_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

class ProtectedMediaImageProvider
    extends ImageProvider<ProtectedMediaImageProvider> {
  ProtectedMediaImageProvider(this.uri, this.client)
    : _sessionEpoch = client.sessionEpoch;

  final Uri uri;
  final EsketitRestApiMediaClient client;
  final int _sessionEpoch;

  @override
  Future<ProtectedMediaImageProvider> obtainKey(
    ImageConfiguration configuration,
  ) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    ProtectedMediaImageProvider key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _decode(key, decode), scale: 1);

  static Future<ui.Codec> _decode(
    ProtectedMediaImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    try {
      if (key._sessionEpoch != key.client.sessionEpoch) {
        throw StateError('The media session ended');
      }
      final response = await key.client.load(key.uri);
      final bytes = response.bytes;
      return await decode(
        await ui.ImmutableBuffer.fromUint8List(
          bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        ),
      );
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ProtectedMediaImageProvider &&
      other.uri == uri &&
      other.client == client &&
      other._sessionEpoch == _sessionEpoch;

  @override
  int get hashCode => Object.hash(uri, client, _sessionEpoch);
}
