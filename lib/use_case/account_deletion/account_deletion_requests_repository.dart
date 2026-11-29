import 'package:esketit_music_console/domain/account_deletion_request.dart';

abstract interface class AccountDeletionRequestsRepository {
  Future<List<AccountDeletionRequest>> listPending();

  Future<void> complete(
    int requestId, {
    required bool publishedContributionsResolved,
  });
}
