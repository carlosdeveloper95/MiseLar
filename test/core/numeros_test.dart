import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/utils/numeros.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  group('lerDecimal', () {
    test('aceita vírgula decimal', () {
      expect(lerDecimal('0,080'), d('0.08'));
      expect(lerDecimal('3,6'), d('3.6'));
    });

    test('aceita ponto como decimal quando não há vírgula', () {
      expect(lerDecimal('0.080'), d('0.08'));
    });

    test('com vírgula, os pontos são separadores de milhares', () {
      expect(lerDecimal('1.234,5'), d('1234.5'));
    });

    test('ignora espaços (incluindo os de milhares)', () {
      expect(lerDecimal(' 12 345,25 '), d('12345.25'));
      expect(lerDecimal('12 345'), d('12345'));
    });

    test('inteiros e negativos', () {
      expect(lerDecimal('6'), d('6'));
      expect(lerDecimal('-1,4'), d('-1.4'));
    });

    test('devolve null para texto inválido ou vazio', () {
      expect(lerDecimal(''), isNull);
      expect(lerDecimal('   '), isNull);
      expect(lerDecimal('abc'), isNull);
      expect(lerDecimal('1,2,3'), isNull);
      expect(lerDecimal('1e5'), isNull);
    });

    test('não perde precisão (sem double)', () {
      expect(lerDecimal('0,1')! + lerDecimal('0,2')!, d('0.3'));
    });
  });

  group('formatarDecimal', () {
    test('usa vírgula e retira zeros à direita', () {
      expect(formatarDecimal(d('3.600')), '3,6');
      expect(formatarDecimal(d('6')), '6');
      expect(formatarDecimal(d('0.08')), '0,08');
    });

    test('arredonda às casas pedidas', () {
      expect(formatarDecimal(d('1.23456')), '1,235');
      expect(formatarDecimal(d('1.23456'), casas: 1), '1,2');
    });

    test('casas fixas', () {
      expect(formatarDecimal(d('2.5'), casas: 2, fixas: true), '2,50');
    });

    test('separa milhares a partir de 5 algarismos (regra pt-PT)', () {
      expect(formatarDecimal(d('1234.5')), '1234,5');
      expect(formatarDecimal(d('12345.5')), '12 345,5');
      expect(formatarDecimal(d('-1234567')), '-1 234 567');
    });

    test('negativos', () {
      expect(formatarDecimal(d('-1.4')), '-1,4');
    });
  });

  test('formatarEuros', () {
    expect(formatarEuros(d('12.5')), '12,50 €');
    expect(formatarEuros(d('0.125')), '0,13 €');
  });
}
