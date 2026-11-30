import 'package:esketit_music_console/domain/account_deletion_request.dart';
import 'package:esketit_music_console/domain/catalog_submission.dart';
import 'package:flutter/material.dart';

class AccountDeletionRequestTile extends StatelessWidget {
  const AccountDeletionRequestTile({
    super.key,
    required this.request,
    required this.onComplete,
  });

  final AccountDeletionRequest request;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final deadline = MaterialLocalizations.of(
      context,
    ).formatMediumDate(request.dueAt.toLocal());
    return ExpansionTile(
      title: Text('Request #${request.id}'),
      subtitle: Text('Expected by $deadline'),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final item in request.contributions) ...[
          Text(
            '${item.entityType.label} #${item.entityId}'
            '${item.description.isEmpty ? '' : ' · ${item.description}'}',
          ),
          Text(
            item.status == CatalogSubmissionStatus.approved
                ? 'Published'
                : item.status.label,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          onPressed: onComplete == null ? null : () => _confirm(context),
          child: const Text('Complete deletion'),
        ),
      ],
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Complete deletion?'),
        content: Text(
          request.hasPublishedContributions
              ? 'Confirm that you’ve removed or replaced the published contributions. '
                    'Completing the request will also clear its private submissions.'
              : 'Complete this request and clear any remaining private submissions?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Complete deletion'),
          ),
        ],
      ),
    );
    if (context.mounted && confirmed == true) onComplete?.call();
  }
}
