import 'package:esketit_music_console/domain/privacy_policy/privacy_policy_draft.dart';
import 'package:esketit_music_console/unassigned_layer/privacy_policy_draft_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'recovers the latest edit and isolates drafts by server and admin',
    () async {
      SharedPreferences.setMockInitialValues({});
      final firstServer = Uri.parse('https://first.example/api/');
      final otherServer = Uri.parse('https://second.example/api/');
      final store = PrivacyPolicyDraftStore(server: firstServer, adminId: 7);
      final reopened = PrivacyPolicyDraftStore(server: firstServer, adminId: 7);
      final otherAdmin = PrivacyPolicyDraftStore(
        server: firstServer,
        adminId: 9,
      );
      final otherInstance = PrivacyPolicyDraftStore(
        server: otherServer,
        adminId: 7,
      );

      final firstSave = store.save(
        const PrivacyPolicyDraft(markdown: 'First edit'),
      );
      const draft = PrivacyPolicyDraft(
        markdown: 'Last edit',
        contactEmail: 'privacy@example.org',
        effectiveDate: '2099-12-30',
      );
      final lastSave = store.save(draft);
      expect((await reopened.read())?.toJson(), draft.toJson());
      await Future.wait([firstSave, lastSave]);
      expect(await otherAdmin.read(), isNull);
      expect(await otherInstance.read(), isNull);

      await otherAdmin.save(const PrivacyPolicyDraft(markdown: 'Other admin'));
      await otherInstance.save(
        const PrivacyPolicyDraft(markdown: 'Other server'),
      );
      await reopened.clear();
      expect(await store.read(), isNull);
      expect((await otherAdmin.read())?.markdown, 'Other admin');
      expect((await otherInstance.read())?.markdown, 'Other server');
    },
  );
}
