import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suite_camera/main.dart' as app;

void main() {
  testWidgets('the app starts and asks Android for the camera', (tester) async {
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('suite_camera'),
      (call) async {
        asked.add('${call.method} ${call.arguments}');
        return switch (call.method) {
          'launchKind' => 'normal',
          'request' => false,
          'listMedia' => <Object?>[],
          _ => null,
        };
      },
    );
    app.main();
    await tester.pump();
    await tester.pump();
    expect(asked, contains('request {permission: camera}'));
    expect(find.text('No camera access'), findsOneWidget);
  });
}
