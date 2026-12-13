import 'package:esketit_music_console/esketit_rest_api/esketit_rest_api_media_client.dart';
import 'package:esketit_music_console/ui/shared/protected_media_image_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

Image buildMediaImage(
  BuildContext context,
  String url, {
  Key? key,
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
  ImageFrameBuilder? frameBuilder,
  String? semanticLabel,
  double? width,
  double? height,
}) {
  final client = context.read<EsketitRestApiMediaClient?>();
  final uri = client?.protectedMediaUri(url);
  return Image(
    key: key,
    image: uri == null
        ? NetworkImage(url)
        : ProtectedMediaImageProvider(uri, client!),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: errorBuilder,
    frameBuilder: frameBuilder,
    semanticLabel: semanticLabel,
  );
}
