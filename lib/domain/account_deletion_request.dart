import 'package:esketit_music_console/domain/catalog_submission.dart';

const accountDeletionManagePermission = 'account_deletion.manage';

class AccountDeletionRequest {
  const AccountDeletionRequest({
    required this.id,
    required this.dueAt,
    required this.contributions,
  });

  final int id;
  final DateTime dueAt;
  final List<AccountDeletionContribution> contributions;

  bool get hasPublishedContributions => contributions.any(
    (item) => item.status == CatalogSubmissionStatus.approved,
  );
}

class AccountDeletionContribution {
  const AccountDeletionContribution({
    required this.entityType,
    required this.entityId,
    required this.status,
    required this.description,
  });

  final CatalogSubmissionEntityType entityType;
  final int entityId;
  final CatalogSubmissionStatus status;
  final String description;
}
