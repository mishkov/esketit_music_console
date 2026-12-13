import 'package:flutter/material.dart';

import '../../domain/privacy_policy/privacy_policy_draft.dart';
import '../../errors/http_app_error.dart';
import '../../esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import '../../unassigned_layer/privacy_policy_draft_store.dart';
import 'privacy_policy_markdown.dart';

class PrivacyPolicyDraftPage extends StatefulWidget {
  const PrivacyPolicyDraftPage({
    super.key,
    required this.repository,
    required this.adminId,
  });

  final EsketitRestApiPrivacyPolicyRepository repository;
  final int adminId;

  @override
  State<PrivacyPolicyDraftPage> createState() => _PrivacyPolicyDraftPageState();
}

class _PrivacyPolicyDraftPageState extends State<PrivacyPolicyDraftPage> {
  late final _store = PrivacyPolicyDraftStore(
    server: widget.repository.server,
    adminId: widget.adminId,
  );
  final _form = GlobalKey<FormState>();
  final _markdown = TextEditingController();
  final _email = TextEditingController();
  final _date = TextEditingController();
  bool _draftReady = false;
  bool _loading = true;
  bool _publishing = false;
  bool _preview = false;
  bool _markdownRequired = false;
  DateTime? _lastEffectiveAt;
  String? _loadError;
  String? _publishError;
  String? _storageError;
  Future<void> _pendingSave = Future.value();

  DateTime get _earliestDate =>
      earliestPrivacyPolicyDate(DateTime.now(), _lastEffectiveAt);

  PrivacyPolicyDraft get _draft => PrivacyPolicyDraft(
    markdown: _markdown.text,
    contactEmail: _email.text,
    effectiveDate: _date.text,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _markdown.dispose();
    _email.dispose();
    _date.dispose();
    super.dispose();
  }

  void _fill(PrivacyPolicyDraft draft) {
    _markdown.text = draft.markdown;
    _email.text = draft.contactEmail;
    _date.text = draft.effectiveDate;
    _draftReady = true;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      if (!_draftReady) {
        final savedDraft = await _store.read();
        if (!mounted) return;
        if (savedDraft != null) setState(() => _fill(savedDraft));
      }

      final versions = await widget.repository.listVersions();
      if (!mounted) return;
      final latest = versions.firstOrNull;
      if (!_draftReady) {
        final policy = latest == null
            ? null
            : await widget.repository.getVersion(latest.version);
        if (!mounted) return;
        _fill(
          PrivacyPolicyDraft(
            markdown: policy?.markdown ?? '',
            contactEmail: policy?.metadata.contactEmail ?? '',
          ),
        );
        _saveDraft();
      }
      _lastEffectiveAt = latest?.effectiveAt;
    } catch (_) {
      if (!mounted) return;
      _loadError = _draftReady
          ? 'Could not refresh the earliest effective date.'
          : 'Could not load the privacy policy draft.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _saveDraft() {
    _pendingSave = _store
        .save(_draft)
        .then(
          (_) {
            if (mounted && _storageError != null) {
              setState(() => _storageError = null);
            }
          },
          onError: (Object _) {
            if (mounted) {
              setState(
                () => _storageError = 'Could not save this draft locally.',
              );
            }
          },
        );
  }

  Future<void> _pickDate() async {
    final earliest = _earliestDate;
    final today = DateTime.now().toUtc();
    final selected = parsePrivacyPolicyDate(_date.text);
    final date = await showDatePicker(
      context: context,
      firstDate: earliest,
      lastDate: DateTime(9999, 12, 31),
      currentDate: DateTime(today.year, today.month, today.day),
      initialDate: selected != null && !selected.isBefore(earliest)
          ? selected
          : earliest,
      helpText: 'Effective date (UTC)',
    );
    if (date == null || !mounted) return;
    _date.text = privacyPolicyDateString(
      DateTime.utc(date.year, date.month, date.day),
    );
    _saveDraft();
  }

  Future<void> _publish() async {
    if (_publishing || _loading || _loadError != null) return;
    final validForm = _form.currentState!.validate();
    final hasMarkdown = _markdown.text.trim().isNotEmpty;
    setState(() => _markdownRequired = !hasMarkdown);
    if (!validForm || !hasMarkdown) return;

    _saveDraft();
    setState(() {
      _publishing = true;
      _publishError = null;
    });
    int? publishedVersion;
    try {
      await _pendingSave;
      if (!mounted) return;
      final policy = await widget.repository.publish(
        PrivacyPolicyDraft(
          markdown: _markdown.text,
          contactEmail: _email.text.trim(),
          effectiveDate: _date.text,
        ),
      );
      publishedVersion = policy.metadata.version;
    } on HttpAppError catch (error) {
      if (!mounted) return;
      if (error.statusCode == 409) {
        _publishError =
            'Another version was submitted. Check the earliest effective date.';
        await _load();
        if (mounted) _form.currentState?.validate();
      } else {
        _publishError = switch (error.statusCode) {
          403 => 'You do not have permission to publish this policy.',
          413 => 'The policy exceeds the server’s upload limit.',
          400 when error.responseBody is String =>
            'Publication failed. ${(error.responseBody as String).trim()}',
          _ => 'Could not publish the privacy policy. Try again.',
        };
      }
    } catch (_) {
      if (mounted) {
        _publishError = 'Could not publish the privacy policy. Try again.';
      }
    }

    if (publishedVersion == null) {
      if (mounted) setState(() => _publishing = false);
      return;
    }
    try {
      await _store.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not clear the local draft.')),
        );
      }
    }
    if (mounted) Navigator.of(context).pop(publishedVersion);
  }

  String? _validateDate(String? value) {
    final date = parsePrivacyPolicyDate(value ?? '');
    if (date == null) return 'Enter a valid date in YYYY-MM-DD format.';
    if (date.isBefore(_earliestDate)) {
      return 'Choose ${privacyPolicyDateString(_earliestDate)} UTC or later.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);
    return PopScope(
      canPop: !_publishing,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading) const LinearProgressIndicator(),
              if (_loadError case final error?)
                Row(
                  children: [
                    Expanded(child: Text(error, style: errorStyle)),
                    TextButton(
                      onPressed: _loading ? null : _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              if (_draftReady) ...[
                TextFormField(
                  controller: _email,
                  readOnly: _publishing,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Public contact email',
                  ),
                  onChanged: (_) => _saveDraft(),
                  validator: (value) =>
                      isPrivacyPolicyContactEmail(value!.trim())
                      ? null
                      : 'Enter a valid public email address.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _date,
                  readOnly: _publishing,
                  onChanged: (_) => _saveDraft(),
                  decoration: InputDecoration(
                    labelText: 'Effective date (UTC)',
                    hintText: 'YYYY-MM-DD',
                    suffixIcon: IconButton(
                      tooltip: 'Choose effective date',
                      onPressed: _publishing || _loading || _loadError != null
                          ? null
                          : _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined),
                    ),
                  ),
                  validator: _validateDate,
                ),
                if (!_loading && _loadError == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Earliest effective date: ${privacyPolicyDateString(_earliestDate)} UTC',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Edit Markdown')),
                      ButtonSegment(value: true, label: Text('Preview')),
                    ],
                    selected: {_preview},
                    onSelectionChanged: (value) =>
                        setState(() => _preview = value.single),
                  ),
                ),
                const SizedBox(height: 12),
                if (_preview)
                  PrivacyPolicyMarkdown(
                    markdown: _markdown.text,
                    baseUri: widget.repository.resolvePublicUrl(
                      '/privacy-policy',
                    ),
                  )
                else
                  TextField(
                    controller: _markdown,
                    readOnly: _publishing,
                    minLines: 12,
                    maxLines: 24,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      labelText: 'Policy Markdown',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    onChanged: (_) {
                      _saveDraft();
                      if (_markdownRequired) {
                        setState(() => _markdownRequired = false);
                      }
                    },
                  ),
                if (_markdownRequired)
                  Text('Enter the policy Markdown.', style: errorStyle),
                if (_storageError case final error?)
                  Text(error, style: errorStyle),
                if (_publishError case final error?)
                  Text(error, style: errorStyle),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _publishing || _loading || _loadError != null
                        ? null
                        : _publish,
                    child: Text(_publishing ? 'Publishing…' : 'Publish'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
