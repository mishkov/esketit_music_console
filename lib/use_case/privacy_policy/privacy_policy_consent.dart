import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/auth/auth_session.dart';

class PrivacyPolicyConsent extends ChangeNotifier {
  AuthSession? _blockedSession;
  Completer<bool>? _agreement;
  int _revision = 0;
  int _sessionEpoch = 0;

  AuthSession? get blockedSession => _blockedSession;
  bool get isRequired => _agreement != null;
  int get revision => _revision;
  int get sessionEpoch => _sessionEpoch;

  Future<bool> waitForAgreement({
    required AuthSession session,
    required int requestRevision,
    required int requestEpoch,
  }) {
    if (requestEpoch != _sessionEpoch) return Future.value(false);
    if (requestRevision != _revision) return Future.value(true);
    if (_agreement != null) return _agreement!.future;

    final agreement = _agreement = Completer<bool>();
    _blockedSession = session;
    notifyListeners();
    return agreement.future;
  }

  void accept(int epoch) {
    if (epoch != _sessionEpoch) return;
    _revision++;
    _finish(accepted: true);
  }

  void reset() {
    _sessionEpoch++;
    _finish(accepted: false);
  }

  void _finish({required bool accepted}) {
    final agreement = _agreement;
    if (agreement == null) return;
    _agreement = null;
    _blockedSession = null;
    agreement.complete(accepted);
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionEpoch++;
    _agreement?.complete(false);
    _agreement = null;
    _blockedSession = null;
    super.dispose();
  }
}
