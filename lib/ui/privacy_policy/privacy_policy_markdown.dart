import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class PrivacyPolicyMarkdown extends StatelessWidget {
  const PrivacyPolicyMarkdown({
    super.key,
    required this.markdown,
    required this.baseUri,
  });

  final String markdown;
  final Uri baseUri;

  @override
  Widget build(BuildContext context) => MarkdownBody(
    data: markdown,
    selectable: true,
    imageBuilder: (uri, _, description) {
      final imageUri = baseUri.resolveUri(uri);
      final fallback = Text(description ?? '');
      if (imageUri.scheme != 'https' && imageUri.scheme != 'http') {
        return fallback;
      }
      return Image.network(
        imageUri.toString(),
        semanticLabel: description,
        errorBuilder: (_, _, _) => fallback,
      );
    },
    onTapLink: (_, href, _) {
      final uri = Uri.tryParse(href ?? '');
      if (uri != null && href != null && href.isNotEmpty) {
        openPrivacyPolicyLink(context, baseUri.resolveUri(uri));
      }
    },
  );
}

Future<void> openPrivacyPolicyLink(BuildContext context, Uri uri) async {
  try {
    if (['https', 'http', 'mailto'].contains(uri.scheme) &&
        await launchUrl(uri, webOnlyWindowName: '_blank')) {
      return;
    }
  } catch (_) {
    // The launcher can fail on platforms without a handler.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }
}
