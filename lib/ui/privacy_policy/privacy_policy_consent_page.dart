import 'package:flutter/material.dart';

import '../../domain/privacy_policy/privacy_policy.dart';
import '../../domain/privacy_policy/privacy_policy_draft.dart';
import '../../errors/http_app_error.dart';
import '../../esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import '../../use_case/privacy_policy/privacy_policy_consent.dart';
import 'privacy_policy_markdown.dart';

class PrivacyPolicyConsentPage extends StatefulWidget {
  const PrivacyPolicyConsentPage({
    super.key,
    required this.repository,
    required this.consent,
  });

  final EsketitRestApiPrivacyPolicyRepository repository;
  final PrivacyPolicyConsent consent;

  @override
  State<PrivacyPolicyConsentPage> createState() =>
      _PrivacyPolicyConsentPageState();
}

class _PrivacyPolicyConsentPageState extends State<PrivacyPolicyConsentPage> {
  late final int _epoch;
  late Future<PrivacyPolicy> _policy = widget.repository.getActivePolicy();
  bool _submitting = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _epoch = widget.consent.sessionEpoch;
  }

  Future<void> _agree(int version) async {
    if (_submitting ||
        !widget.consent.isRequired ||
        _epoch != widget.consent.sessionEpoch) {
      return;
    }
    setState(() {
      _submitting = true;
      _notice = null;
    });
    try {
      await widget.repository.accept(version);
      widget.consent.accept(_epoch);
      if (mounted) Navigator.of(context).pop();
    } on HttpAppError catch (error) {
      if (!mounted) return;
      if (error.statusCode == 409) {
        _notice =
            'The active privacy policy changed. Review it and agree again.';
        _policy = widget.repository.getActivePolicy();
      } else {
        _notice = 'Could not record your agreement. Try again.';
      }
    } catch (_) {
      if (mounted) _notice = 'Could not record your agreement. Try again.';
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _policy,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final policy = loading ? null : snapshot.data;
      return PopScope(
        canPop: !_submitting,
        child: Scaffold(
          appBar: AppBar(title: const Text('Review the privacy policy')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_notice case final notice?) Text(notice),
              if (loading) const LinearProgressIndicator(),
              if (snapshot.hasError && !loading) ...[
                const Text('Could not load the active privacy policy.'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() {
                      _policy = widget.repository.getActivePolicy();
                    }),
                    child: const Text('Retry'),
                  ),
                ),
              ],
              if (policy != null) ...[
                Text(
                  'Version ${policy.metadata.version} · Effective '
                  '${privacyPolicyDateString(policy.metadata.effectiveAt)} UTC',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                PrivacyPolicyMarkdown(
                  markdown: policy.markdown,
                  baseUri: widget.repository.resolvePublicUrl(
                    policy.metadata.publicUrl,
                  ),
                ),
              ],
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Review later'),
                  ),
                  FilledButton(
                    onPressed: _submitting || policy == null
                        ? null
                        : () => _agree(policy.metadata.version),
                    child: Text(
                      _submitting ? 'Recording agreement…' : 'I agree',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
