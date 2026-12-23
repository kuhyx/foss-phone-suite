import 'package:flutter_test/flutter_test.dart';
import 'package:suite_phone/sms/drafts.dart';
import 'package:suite_phone/sms/sms_android.dart';
import 'package:suite_phone/sms/sms_prefs.dart';

import 'support/fake_sms_android.dart';

void main() {
  final android = FakeSmsAndroid();
  final drafts = Drafts(SmsPrefs(android));
  const file = (
    uri: 'content://media/1',
    info: FileInfo(type: 'image/jpeg', name: 'a.jpg', size: 9),
  );

  setUp(android.stored.clear);

  test('a conversation opened while drafts are saved does no harm', () async {
    drafts.of(1).addText('one');
    drafts.of(2).addText('two');
    final saving = drafts.saveAll();
    drafts.of(3).addText('three');
    await saving;
    expect(android.stored, {'draft.1': 'one', 'draft.2': 'two'});
  });

  test('shared text goes behind what is already typed', () {
    final draft = Draft('Look at this:')..addText('https://example.org');
    expect(draft.field.text, 'Look at this:\nhttps://example.org');
    expect(draft.field.selection.baseOffset, draft.field.text.length);
    draft.addText('');
    expect(draft.field.text, 'Look at this:\nhttps://example.org');
  });

  test('a picture alone is worth keeping until it is taken off', () {
    var changes = 0;
    final draft = Draft('')
      ..addListener(() => changes++)
      ..addFiles([file]);
    expect(draft.isEmpty, isFalse);
    draft.removeFile(file);
    expect(draft.isEmpty, isTrue);
    expect(changes, 2);
    draft
      ..addText('Hi')
      ..addFiles([file])
      ..clear();
    expect(draft.isEmpty, isTrue);
  });

  test('a deleted conversation leaves no draft behind', () async {
    drafts.of(7).addText('Hello');
    await drafts.save(7);
    expect(android.stored, {'draft.7': 'Hello'});
    await drafts.forget(7);
    expect(android.stored, isEmpty);
    expect(drafts.of(7).isEmpty, isTrue);
  });
}
