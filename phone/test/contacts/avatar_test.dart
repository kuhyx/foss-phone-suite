import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/contacts/avatar.dart';

import '../support/fake_android.dart';
import '../support/pump.dart';
import '../support/sample.dart';

/// Answers when the test says so.
class SlowFiles extends FakeAndroid {
  final waiting = <String, Completer<Uint8List?>>{};

  @override
  Future<Uint8List?> readBytes(String uri) =>
      (waiting[uri] = Completer()).future;
}

void main() {
  Uint8List? shown(WidgetTester tester) {
    final image = tester
        .widget<CircleAvatar>(find.byType(CircleAvatar))
        .foregroundImage;
    return (image as MemoryImage?)?.bytes;
  }

  Future<void> show(
    WidgetTester tester,
    FakeAndroid android,
    String name, [
    String? uri,
  ]) => tester.open(
    android,
    (services) => Avatar(android: android, name: name, photoUri: uri),
  );

  testWidgets('shows the first letter, or a person without one', (
    tester,
  ) async {
    await show(tester, FakeAndroid(), ' łukasz');
    expect(find.text('Ł'), findsOneWidget);
    await show(tester, FakeAndroid(), '+48 600');
    expect(find.byIcon(Icons.person), findsOneWidget);
    await show(tester, FakeAndroid(), '');
    expect(find.byIcon(Icons.person), findsOneWidget);
  });

  testWidgets('shows the photo, or the letter when it cannot be read', (
    tester,
  ) async {
    final android = FakeAndroid()..files['a'] = pixel;
    await show(tester, android, 'Anna', 'a');
    expect(shown(tester), pixel);
    android.failing.add('readBytes');
    await show(tester, android, 'Bob', 'b');
    expect(shown(tester), isNull);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets('never shows the face of another contact', (tester) async {
    final android = SlowFiles();
    await show(tester, android, 'Anna', 'a');
    android.waiting['a']!.complete(pixel);
    await tester.pumpAndSettle();
    expect(shown(tester), pixel);

    // The row is reused for Bob, whose photo is still loading.
    await show(tester, android, 'Bob', 'b');
    expect(shown(tester), isNull);

    // Then for Celina, whose photo arrives before Bob's.
    await show(tester, android, 'Celina', 'c');
    final celina = Uint8List.fromList(pixel);
    android.waiting['c']!.complete(celina);
    await tester.pumpAndSettle();
    android.waiting['b']!.complete(pixel);
    await tester.pumpAndSettle();
    expect(shown(tester), same(celina));
  });
}
