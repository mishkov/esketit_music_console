import 'package:esketit_music_console/domain/account_deletion_request.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/ui/account_deletion/account_deletion_request_tile.dart';
import 'package:esketit_music_console/use_case/account_deletion/account_deletion_requests_repository.dart';
import 'package:esketit_music_console/use_case/auth/bloc/auth_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AccountDeletionRequestsScreen extends StatelessWidget {
  const AccountDeletionRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthBloc bloc) => bloc.state.session?.user);
    if (user == null || !user.hasPermission(accountDeletionManagePermission)) {
      return const Center(
        child: Text('You do not have permission to manage account deletion.'),
      );
    }

    return _AccountDeletionRequestsQueue(key: ValueKey(user.id));
  }
}

class _AccountDeletionRequestsQueue extends StatefulWidget {
  const _AccountDeletionRequestsQueue({super.key});

  @override
  State<_AccountDeletionRequestsQueue> createState() =>
      _AccountDeletionRequestsQueueState();
}

class _AccountDeletionRequestsQueueState
    extends State<_AccountDeletionRequestsQueue> {
  List<AccountDeletionRequest> _requests = const [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    await _run((repository) => repository.listPending());
  }

  Future<void> _complete(AccountDeletionRequest request) async {
    if (_busy) return;
    await _run((repository) async {
      await repository.complete(
        request.id,
        publishedContributionsResolved: request.hasPublishedContributions,
      );
      if (mounted) {
        setState(() {
          _requests = _requests.where((item) => item.id != request.id).toList();
        });
      }
      return repository.listPending();
    });
  }

  Future<void> _run(
    Future<List<AccountDeletionRequest>> Function(
      AccountDeletionRequestsRepository repository,
    )
    operation,
  ) async {
    final repository = context.read<AccountDeletionRequestsRepository>();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final requests = await operation(repository);
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      final statusCode = error is HttpAppError ? error.statusCode : null;
      setState(() {
        _busy = false;
        _error = switch (statusCode) {
          403 => 'You do not have permission to manage account deletion.',
          409 =>
            'Resolve the published contributions or related catalog '
                'entries before completing this request.',
          _ => 'Could not update account deletion requests. Try again.',
        };
        if (statusCode == 403) _requests = const [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Spacer(),
            IconButton(
              onPressed: _busy ? null : _loadRequests,
              tooltip: 'Refresh requests',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (!_busy && error == null && _requests.isEmpty)
          const Text('No pending account deletion requests.'),
        for (final request in _requests)
          AccountDeletionRequestTile(
            key: ValueKey(request.id),
            request: request,
            onComplete: _busy ? null : () => _complete(request),
          ),
      ],
    );
  }
}
