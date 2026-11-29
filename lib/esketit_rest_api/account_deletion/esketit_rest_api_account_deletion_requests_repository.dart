import 'dart:convert';

import 'package:esketit_music_console/domain/account_deletion_request.dart';
import 'package:esketit_music_console/domain/catalog_submission.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/esketit_rest_api/http_client.dart';
import 'package:esketit_music_console/esketit_rest_api/http_response.dart';
import 'package:esketit_music_console/use_case/account_deletion/account_deletion_requests_repository.dart';

class EsketitRestApiAccountDeletionRequestsRepository
    implements AccountDeletionRequestsRepository {
  const EsketitRestApiAccountDeletionRequestsRepository({
    required HttpClient httpClient,
  }) : _httpClient = httpClient;

  static const _requestsPath = '/account-deletion-requests';
  final HttpClient _httpClient;

  @override
  Future<List<AccountDeletionRequest>> listPending() async {
    final response = await _httpClient.get(_requestsPath);
    _requireSuccess(response, _requestsPath);
    final body = response.response;
    final requests =
        (body is String ? jsonDecode(body) : body) as List<Object?>;

    return [
      for (final item in requests) _parseRequest(item as Map<String, Object?>),
    ];
  }

  @override
  Future<void> complete(
    int requestId, {
    required bool publishedContributionsResolved,
  }) async {
    final path = '$_requestsPath/$requestId/complete';
    final response = await _httpClient.post(
      path,
      body: {'publishedContributionsResolved': publishedContributionsResolved},
    );
    _requireSuccess(response, path);
  }

  void _requireSuccess(HttpResponse response, String path) {
    if (response.statusCode != 200) {
      throw HttpAppError(
        message: 'Account deletion request failed',
        path: path,
        statusCode: response.statusCode,
      );
    }
  }

  AccountDeletionRequest _parseRequest(Map<String, Object?> json) {
    final submissions = json['submissions']! as List<Object?>;
    return AccountDeletionRequest(
      id: json['id']! as int,
      dueAt: DateTime.parse(json['dueAt']! as String),
      contributions: [
        for (final item in submissions)
          _parseContribution(item as Map<String, Object?>),
      ],
    );
  }

  AccountDeletionContribution _parseContribution(Map<String, Object?> json) {
    final snapshot = json['snapshot'] as Map<String, Object?>? ?? const {};
    final after = snapshot['after'];
    final entity = after is Map<String, Object?> ? after : snapshot;
    return AccountDeletionContribution(
      entityType: CatalogSubmissionEntityType.fromJson(json['entityType']),
      entityId: json['entityId']! as int,
      status: CatalogSubmissionStatus.fromJson(json['status']),
      description:
          (entity['name'] ?? entity['currentName'] ?? entity['title'])
              as String? ??
          '',
    );
  }
}
