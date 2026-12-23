import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/settings_page.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

import '../support/pump.dart';
import 'support/bench.dart';

void main() {
  Future<Bench> openSettings(
    WidgetTester tester, {
    bool isDefault = true,
    List<String>? answers,
  }) async {
    final bench = Bench(isDefault: isDefault);
    if (answers != null) bench.sms.stored['answers'] = jsonEncode(answers);
    await tester.openSms(bench, (sms) => SmsSettingsPage(sms: sms));
    return bench;
  }

  testWidgets('keeps what is switched on', (tester) async {
    final bench = await openSettings(tester);
    await tester.tapText('Delivery reports');
    await tester.tapText('Groups by separate SMS');
    expect(bench.sms.stored, {'delivery_reports': '1', 'group_sms': '1'});
    for (final tile in tester.widgetList<SwitchListTile>(
      find.byType(SwitchListTile),
    )) {
      expect(tile.value, isTrue);
    }
    await tester.tapText('Delivery reports');
    expect(bench.sms.stored, {'group_sms': '1'});
  });

  testWidgets('leads to the sounds of Android', (tester) async {
    final bench = await openSettings(tester);
    await tester.tapText('Notifications');
    expect(bench.android.log, contains('openAppSettings'));
  });

  testWidgets('explains the missing role until it is given', (tester) async {
    await openSettings(tester, isDefault: false);
    await tester.tapText('Set as default');
    expect(find.text('Set as default'), findsNothing);
    expect(find.text('Delivery reports'), findsOneWidget);
  });

  group('quick answers', () {
    testWidgets('are the usual ones at first', (tester) async {
      await openSettings(tester);
      for (final answer in defaultAnswers) {
        expect(find.text(answer), findsOneWidget);
      }
    });

    testWidgets('can be added', (tester) async {
      final bench = await openSettings(tester, answers: ['Later']);
      await tester.tapTip('Add an answer');
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.enterText(find.byType(TextField), '  ');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextField), ' In a meeting ');
      await tester.pump();
      await tester.tapOn(save);
      expect(find.text('In a meeting'), findsOneWidget);
      expect(bench.sms.stored['answers'], '["Later","In a meeting"]');
    });

    testWidgets('can be changed', (tester) async {
      final bench = await openSettings(tester, answers: ['Later', 'No']);
      await tester.tapText('Later');
      expect(find.widgetWithText(TextField, 'Later'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Tomorrow');
      await tester.pump();
      await tester.tapText('Save');
      expect(bench.sms.stored['answers'], '["Tomorrow","No"]');
    });

    testWidgets('stay when the user backs out', (tester) async {
      final bench = await openSettings(tester, answers: ['Later']);
      await tester.tapText('Later');
      await tester.enterText(find.byType(TextField), 'Tomorrow');
      await tester.tapText('Cancel');
      expect(find.text('Later'), findsOneWidget);
      expect(bench.sms.stored['answers'], '["Later"]');
    });

    testWidgets('can be removed', (tester) async {
      final bench = await openSettings(tester, answers: ['Later', 'No']);
      await tester.tapTip('Remove "Later"');
      expect(find.text('Later'), findsNothing);
      expect(bench.sms.stored['answers'], '["No"]');
    });
  });
}
