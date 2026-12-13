import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/privacy_policy/privacy_policy.dart';
import '../../domain/privacy_policy/privacy_policy_draft.dart';
import '../../esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import '../../unassigned_layer/browser_file_download.dart';
import 'privacy_policy_markdown.dart';

class PrivacyPolicyDetailPage extends StatefulWidget {
  const PrivacyPolicyDetailPage({
    super.key,
    required this.repository,
    required this.version,
  });

  final EsketitRestApiPrivacyPolicyRepository repository;
  final int version;

  @override
  State<PrivacyPolicyDetailPage> createState() =>
      _PrivacyPolicyDetailPageState();
}

class _PrivacyPolicyDetailPageState extends State<PrivacyPolicyDetailPage> {
  late Future<PrivacyPolicy> _policy = widget.repository.getVersion(
    widget.version,
  );
  bool _downloading = false;

  Future<void> _download() async {
    setState(() => _downloading = true);
    try {
      final attachment = await widget.repository.download(widget.version);
      if (!mounted) return;
      await saveBytesAsFile(
        bytes: Uint8List.fromList(attachment.bytes),
        fileName: 'privacy-policy-v${widget.version}.md',
        contentType: attachment.contentType ?? 'text/markdown',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not download the Markdown.')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _policy,
      builder: (context, snapshot) {
        final policy = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (policy == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load this privacy policy version.'),
                TextButton(
                  onPressed: () => setState(() {
                    _policy = widget.repository.getVersion(widget.version);
                  }),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final metadata = policy.metadata;
        final publicUri = widget.repository.resolvePublicUrl(
          metadata.publicUrl,
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Effective ${privacyPolicyDateString(metadata.effectiveAt)} UTC',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (metadata.contactEmail case final email? when email.isNotEmpty)
              SelectableText('Public contact email: $email'),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => openPrivacyPolicyLink(context, publicUri),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open public policy'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _downloading ? null : _download,
                    icon: const Icon(Icons.download),
                    label: const Text('Download Markdown'),
                  ),
                ],
              ),
            ),
            const Divider(),
            PrivacyPolicyMarkdown(
              markdown: policy.markdown,
              baseUri: publicUri,
            ),
          ],
        );
      },
    );
  }
}
