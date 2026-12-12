const privacyPolicyManagePermission = 'privacy_policy.manage';

class PrivacyPolicyVersion {
  const PrivacyPolicyVersion({
    required this.version,
    required this.effectiveAt,
    required this.publishedAt,
    required this.publicUrl,
    this.contactEmail,
  });

  factory PrivacyPolicyVersion.fromJson(Map<String, dynamic> json) {
    return PrivacyPolicyVersion(
      version: json['version'] as int,
      effectiveAt: DateTime.parse(json['effectiveAt'] as String).toUtc(),
      publishedAt: DateTime.parse(json['publishedAt'] as String).toUtc(),
      publicUrl: json['publicUrl'] as String,
      contactEmail: json['contactEmail'] as String?,
    );
  }

  final int version;
  final DateTime effectiveAt;
  final DateTime publishedAt;
  final String publicUrl;
  final String? contactEmail;
}
