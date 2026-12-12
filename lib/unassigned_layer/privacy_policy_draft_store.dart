import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/privacy_policy/privacy_policy_draft.dart';

class PrivacyPolicyDraftStore {
  PrivacyPolicyDraftStore({required Uri server, required int adminId})
    : _key =
          'privacy_policy_draft_v1:${jsonEncode([server.toString(), adminId])}';

  static final _pendingWrites = <String, Future<void>>{};

  final String _key;

  Future<PrivacyPolicyDraft?> read() async {
    await _pendingWrites[_key];
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(_key);
    if (value == null) return null;
    return PrivacyPolicyDraft.fromJson(
      jsonDecode(value) as Map<String, dynamic>,
    );
  }

  Future<void> save(PrivacyPolicyDraft draft) => _write(
    (preferences) => preferences.setString(_key, jsonEncode(draft.toJson())),
  );

  Future<void> clear() => _write((preferences) => preferences.remove(_key));

  Future<void> _write(
    Future<bool> Function(SharedPreferences preferences) operation,
  ) {
    final previous = _pendingWrites[_key];
    final write = () async {
      await previous;
      final preferences = await SharedPreferences.getInstance();
      if (!await operation(preferences)) {
        throw StateError('Could not update the local privacy policy draft');
      }
    }();
    final settled = write.then<void>((_) {}, onError: (Object _) {});
    _pendingWrites[_key] = settled;
    unawaited(
      settled.then((_) {
        if (identical(_pendingWrites[_key], settled)) {
          _pendingWrites.remove(_key);
        }
      }),
    );
    return write;
  }
}
