import 'privacy_policy_version.dart';

class PrivacyPolicy {
  const PrivacyPolicy({required this.metadata, required this.markdown});

  factory PrivacyPolicy.fromJson(Map<String, dynamic> json) {
    return PrivacyPolicy(
      metadata: PrivacyPolicyVersion.fromJson(json),
      markdown: json['markdown'] as String,
    );
  }

  final PrivacyPolicyVersion metadata;
  final String markdown;
}
