import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/privacy_policy/privacy_policy_version.dart';
import '../../use_case/auth/bloc/auth_bloc.dart';

class PrivacyPolicyAccess extends StatelessWidget {
  const PrivacyPolicyAccess({super.key, required this.builder});

  final Widget Function(int adminId) builder;

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthBloc bloc) => bloc.state.session?.user);
    if (user == null || !user.hasPermission(privacyPolicyManagePermission)) {
      return const Center(
        child: Text('You do not have permission to manage the privacy policy.'),
      );
    }
    return KeyedSubtree(key: ValueKey(user.id), child: builder(user.id));
  }
}
