class PrivacyPolicyDraft {
  const PrivacyPolicyDraft({
    this.markdown = '',
    this.contactEmail = '',
    this.effectiveDate = '',
  });

  factory PrivacyPolicyDraft.fromJson(Map<String, dynamic> json) {
    return PrivacyPolicyDraft(
      markdown: json['markdown'] as String,
      contactEmail: json['contactEmail'] as String,
      effectiveDate: json['effectiveDate'] as String,
    );
  }

  final String markdown;
  final String contactEmail;
  final String effectiveDate;

  Map<String, String> toJson() => {
    'markdown': markdown,
    'contactEmail': contactEmail,
    'effectiveDate': effectiveDate,
  };
}

DateTime earliestPrivacyPolicyDate(DateTime now, DateTime? lastEffectiveAt) {
  DateTime nextUtcDay(DateTime value) {
    final utc = value.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day + 1);
  }

  final tomorrow = nextUtcDay(now);
  if (lastEffectiveAt == null) return tomorrow;
  final afterLastVersion = nextUtcDay(lastEffectiveAt);
  return afterLastVersion.isAfter(tomorrow) ? afterLastVersion : tomorrow;
}

String privacyPolicyDateString(DateTime date) =>
    date.toUtc().toIso8601String().split('T').first;

DateTime? parsePrivacyPolicyDate(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
  final date = DateTime.tryParse('${value}T00:00:00Z');
  if (date == null || date.year < 1 || privacyPolicyDateString(date) != value) {
    return null;
  }
  return date;
}

bool isPrivacyPolicyContactEmail(String email) {
  final parts = email.split('@');
  if (parts.length != 2 || email.length > 254) return false;
  final [local, domain] = parts;
  final atom = RegExp(r"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+$");
  final label = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$');
  return local.length <= 64 &&
      local.split('.').every(atom.hasMatch) &&
      domain.contains('.') &&
      domain.split('.').every(label.hasMatch);
}
