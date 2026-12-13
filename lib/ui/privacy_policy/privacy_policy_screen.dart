import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/privacy_policy/privacy_policy_draft.dart';
import '../../domain/privacy_policy/privacy_policy_version.dart';
import '../../esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import 'privacy_policy_access.dart';
import 'privacy_policy_detail_page.dart';
import 'privacy_policy_draft_page.dart';

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  late final _repository = context
      .read<EsketitRestApiPrivacyPolicyRepository>();
  late Future<List<PrivacyPolicyVersion>> _history = _repository.listVersions();

  void _refresh() {
    setState(() {
      _history = _repository.listVersions();
    });
  }

  Future<void> _create() async {
    final version = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Create privacy policy')),
          body: PrivacyPolicyAccess(
            builder: (adminId) => PrivacyPolicyDraftPage(
              repository: _repository,
              adminId: adminId,
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    _refresh();
    if (version != null) _openVersion(version);
  }

  void _openVersion(int version) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text('Privacy policy version $version')),
          body: PrivacyPolicyAccess(
            builder: (_) => PrivacyPolicyDetailPage(
              repository: _repository,
              version: version,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    return FutureBuilder(
      future: _history,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final versions = snapshot.data ?? const <PrivacyPolicyVersion>[];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh history',
                  onPressed: loading ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
                FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('Create'),
                ),
              ],
            ),
            if (loading) const LinearProgressIndicator(),
            if (snapshot.hasError && !loading)
              const Text(
                'Could not load the policy history. Refresh to retry.',
              ),
            if (versions.isEmpty && !loading && !snapshot.hasError)
              const Text('No privacy policy versions have been submitted.'),
            for (final (index, version) in versions.indexed)
              ListTile(
                title: Text('Version ${version.version}'),
                subtitle: Text(
                  'Effective ${privacyPolicyDateString(version.effectiveAt)} UTC'
                  ' · ${version.effectiveAt.isAfter(now) ? 'Scheduled' : _status(versions, index, now)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openVersion(version.version),
              ),
          ],
        );
      },
    );
  }

  String _status(
    List<PrivacyPolicyVersion> versions,
    int index,
    DateTime now,
  ) => index == 0 || versions[index - 1].effectiveAt.isAfter(now)
      ? 'Active'
      : 'Previous';
}
