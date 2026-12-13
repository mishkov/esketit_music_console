import 'package:esketit_music_console/domain/privacy_policy/privacy_policy_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the later next calendar day in UTC', () {
    final now = DateTime.parse('2026-12-31T23:15:00-03:00');
    expect(earliestPrivacyPolicyDate(now, null), DateTime.utc(2027, 1, 2));
    expect(
      earliestPrivacyPolicyDate(now, DateTime.utc(2026, 12, 31)),
      DateTime.utc(2027, 1, 2),
    );
    expect(
      earliestPrivacyPolicyDate(
        now,
        DateTime.parse('2027-01-03T02:45:00+05:00'),
      ),
      DateTime.utc(2027, 1, 3),
    );
  });

  test('requires a valid UTC calendar date and public email', () {
    expect(parsePrivacyPolicyDate('2028-02-29'), DateTime.utc(2028, 2, 29));
    for (final date in [
      '2027-02-29',
      '2027-2-01',
      '0000-02-01',
      '2027-13-01',
    ]) {
      expect(parsePrivacyPolicyDate(date), isNull, reason: date);
    }
    expect(isPrivacyPolicyContactEmail('privacy+policy@example.org'), isTrue);
    for (final email in [
      '',
      'privacy',
      'p@host',
      'p..x@example.org',
      'p@-example.org',
    ]) {
      expect(isPrivacyPolicyContactEmail(email), isFalse, reason: email);
    }
  });
}
