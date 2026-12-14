import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('acepta 13 dígitos, con espacios o guiones', () {
    expect(Ruc.isValid('1790012345001'), isTrue);
    expect(Ruc.isValid('1790012345-001'), isTrue);
    expect(Ruc.isValid(' 1790012345 001 '), isTrue);
  });

  test('rechaza longitudes incorrectas o letras', () {
    expect(Ruc.isValid('179001234500'), isFalse);
    expect(Ruc.isValid('17900123450011'), isFalse);
    expect(Ruc.isValid('17900123450A1'), isFalse);
    expect(Ruc.isValid(''), isFalse);
  });
}
