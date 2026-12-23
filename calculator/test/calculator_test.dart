import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_calculator/src/calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Calculator calculator;

  Future<Calculator> open() async => Calculator(await SharedPreferences.getInstance());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    calculator = await open();
  });

  void press(String keys) => keys.split(' ').forEach(calculator.type);

  test('previews once there is something to work out', () {
    press('1 2');
    expect(calculator.preview, isNull);
    press('+');
    expect(calculator.preview, isNull);
    press('3');
    expect((calculator.text, calculator.preview), ('12+3', '15'));
  });

  test('operators replace each other, but a minus may be a sign', () {
    press('+ × 2 + ×');
    expect(calculator.text, '2×');
    press('−');
    expect(calculator.text, '2×−');
    press('+ 3 ^2 ^−1');
    expect(calculator.text, '2+3^2^−1');
    calculator.clear();
    press('− ( × − 1');
    expect(calculator.text, '−(−1');
  });

  test('one point per number', () {
    press('1 . 5 . 2 + . 5');
    expect(calculator.text, '1.52+.5');
  });

  test('the bracket key opens or closes', () {
    calculator.typeBracket();
    press('2 + 3');
    calculator
      ..typeBracket()
      ..typeBracket();
    expect(calculator.text, '(2+3)(');
  });

  test('equals keeps the result exact, records it, and starts afresh on a digit', () {
    press('1 ÷ 3');
    calculator
      ..equals()
      ..equals();
    expect(calculator.text, '0.333333333333333');
    expect(calculator.preview, isNull);
    press('× 3');
    calculator.equals();
    expect(calculator.text, '1');
    press('7');
    calculator.equals();
    expect(calculator.text, '7');
    expect(calculator.history.map((e) => '${e.expression} ${e.result}'), [
      '0.333333333333333×3 1',
      '1÷3 0.333333333333333',
    ]);
    calculator.equals();
    press('^2');
    calculator
      ..equals()
      ..typeBracket();
    expect(calculator.text, '(');
  });

  test('an error stays until the next key', () {
    press('1 ÷ 0');
    calculator.equals();
    expect(calculator.error, "Can't divide by 0");
    expect(calculator.preview, isNull);
    calculator.backspace();
    expect((calculator.error, calculator.text), (null, '1÷'));
  });

  test('types and deletes at the cursor, functions as a whole', () {
    press('1 3');
    calculator.moveCursor(1);
    press('2');
    expect((calculator.text, calculator.cursor), ('123', 2));
    calculator.clear();
    press('sin⁻¹( 1');
    calculator
      ..backspace()
      ..backspace()
      ..backspace();
    expect(calculator.text, '');
  });

  test('history and angle unit survive a restart, capped at 200', () async {
    calculator.toggleDegrees();
    for (var i = 0; i < 201; i++) {
      calculator
        ..clear()
        ..type('$i')
        ..type('+')
        ..type('1')
        ..equals();
    }
    final again = await open();
    expect(again.degrees, isFalse);
    expect(again.history, hasLength(200));
    expect(again.history.first.expression, '200+1');
    again.clearHistory();
    expect((await open()).history, isEmpty);
  });
}
