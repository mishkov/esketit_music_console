import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../esketit_rest_api/privacy_policy/esketit_rest_api_privacy_policy_repository.dart';
import '../../use_case/privacy_policy/privacy_policy_consent.dart';
import 'privacy_policy_consent_page.dart';

class PrivacyPolicyConsentNotice extends StatefulWidget {
  const PrivacyPolicyConsentNotice({
    super.key,
    required this.navigatorKey,
    required this.consent,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final PrivacyPolicyConsent consent;
  final Widget child;

  @override
  State<PrivacyPolicyConsentNotice> createState() =>
      _PrivacyPolicyConsentNoticeState();
}

class _PrivacyPolicyConsentNoticeState
    extends State<PrivacyPolicyConsentNotice> {
  PrivacyPolicyConsent get _consent => widget.consent;
  bool _reviewOpen = false;

  @override
  void initState() {
    super.initState();
    _consent.addListener(_onConsentChange);
    if (_consent.isRequired) _onConsentChange();
  }

  @override
  void dispose() {
    _consent.removeListener(_onConsentChange);
    super.dispose();
  }

  void _onConsentChange() {
    setState(() {});
    if (_consent.isRequired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _review();
      });
    }
  }

  Future<void> _review() async {
    final navigator = widget.navigatorKey.currentState;
    if (_reviewOpen || !_consent.isRequired || navigator == null) return;
    final repository = context.read<EsketitRestApiPrivacyPolicyRepository>();
    setState(() => _reviewOpen = true);
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PrivacyPolicyConsentPage(repository: repository, consent: _consent),
      ),
    );
    if (mounted) setState(() => _reviewOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_consent.isRequired && !_reviewOpen)
          SafeArea(
            bottom: false,
            child: MaterialBanner(
              content: const Text('Agree to the privacy policy to continue.'),
              actions: [
                TextButton(
                  onPressed: _review,
                  child: const Text('Review policy'),
                ),
              ],
            ),
          ),
        Expanded(child: widget.child),
      ],
    );
  }
}
