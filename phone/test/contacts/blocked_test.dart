import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/block.dart';
import 'package:suite_phone/contacts/blocked_page.dart';
import 'package:suite_phone/contacts/blocked_store.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';

void main() {
  late FakeAndroid android;

  setUp(() {
    android = FakeAndroid()
      ..isDialer = true
      ..tables[blockedUri] = [
        {'_id': 3, 'original_number': '700 800 900'},
      ];
  });

  Future<void> page(WidgetTester tester, {Look look = Look.portrait}) => tester
      .open(android, (services) => BlockedPage(services: services), look: look);

  group('the list', () {
    testWidgets('only the default phone app may see it', (tester) async {
      android
        ..isDialer = false
        ..acceptsRole = false;
      await page(tester);
      expect(find.byTooltip('Block'), findsNothing);
      await tester.tapText('Default');
      expect(find.text('Default?'), findsOneWidget);
      android.acceptsRole = true;
      await tester.tapText('Default');
      expect(find.text('700 800 900'), findsOneWidget);
      expect(find.byTooltip('Block'), findsOneWidget);
    });

    testWidgets('says how to add the first number', (tester) async {
      android.tables.clear();
      await page(tester);
      expect(find.text('Empty'), findsOneWidget);
      expect(find.byTooltip('Block'), findsOneWidget);
    });

    testWidgets('says what to do when it cannot be read', (tester) async {
      android.failing.add('query');
      await page(tester);
      expect(find.text('Unreadable'), findsOneWidget);
      expect(find.text('query failed'), findsOneWidget);
    });

    testWidgets('unblocks a number', (tester) async {
      await page(tester);
      android.tables.clear();
      await tester.tapTip('Unblock: 700 800 900');
      expect(android.ops.single.type, 'delete');
      expect(android.ops.single.uri, '$blockedUri/3');
      expect(find.text('Empty'), findsOneWidget);
    });

    testWidgets('says so when unblocking fails, and keeps the number', (
      tester,
    ) async {
      android.failing.add('batch');
      await page(tester);
      await tester.tapTip('Unblock: 700 800 900');
      expect(find.text('✕ Unblock: batch failed'), findsOneWidget);
      expect(find.text('700 800 900'), findsOneWidget);
    });

    testWidgets('the last of many numbers can be unblocked', (tester) async {
      android.tables[blockedUri] = [
        for (var i = 10; i < 50; i++) {'_id': i, 'original_number': '$i'},
      ];
      await page(tester);
      await tester.fling(find.text('15'), const Offset(0, -9000), 9000);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Unblock: 49'));
      await tester.pumpAndSettle();
      expect(android.ops.single.uri, '$blockedUri/49');
    });
  });

  group('adding a number', () {
    Future<void> type(WidgetTester tester, String number) async {
      await page(tester);
      await tester.tapTip('Block');
      await tester.enterText(find.bySemanticsLabel('Number'), number);
    }

    testWidgets('with the button', (tester) async {
      await type(tester, ' 600 ');
      await tester.tapOn(find.widgetWithText(FilledButton, 'Block'));
      expect(android.ops.single.values, {'original_number': '600'});
    });

    testWidgets('with the keyboard', (tester) async {
      await type(tester, '601');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(android.ops.single.values, {'original_number': '601'});
    });

    testWidgets('blank or cancelled blocks nothing', (tester) async {
      await type(tester, ' ');
      await tester.tapOn(find.widgetWithText(FilledButton, 'Block'));
      await tester.tapTip('Block');
      await tester.enterText(find.bySemanticsLabel('Number'), '602');
      await tester.tapText('Cancel');
      expect(android.batches, isEmpty);
    });
  });

  group('blocking from a contact or a call', () {
    Future<void> go(WidgetTester tester) async {
      await tester.openAction(
        android,
        (context, services) => blockNumber(context, services, '600'),
      );
      await tester.tapText('go');
    }

    testWidgets('asks first', (tester) async {
      await go(tester);
      expect(find.text('Block 600?'), findsOneWidget);
      await tester.tapText('Cancel');
      expect(android.batches, isEmpty);
      await tester.tapText('go');
      await tester.tapText('Block');
      expect(android.ops.single.values, {'original_number': '600'});
      expect(find.text('Blocked: 600'), findsOneWidget);
    });

    testWidgets('says what is missing when Phone is not the default', (
      tester,
    ) async {
      android.isDialer = false;
      await go(tester);
      expect(find.text('⚠ Default'), findsOneWidget);
      expect(android.batches, isEmpty);
    });

    testWidgets('never claims a number is blocked when it is not', (
      tester,
    ) async {
      android.failing.add('batch');
      await go(tester);
      await tester.tapText('Block');
      expect(find.text('✕ Block: batch failed'), findsOneWidget);
      expect(find.text('Blocked: 600'), findsNothing);
    });
  });
}
