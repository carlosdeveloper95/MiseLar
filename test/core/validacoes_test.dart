import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/utils/validacoes.dart';

void main() {
  group('validarEmail', () {
    test('aceita emails válidos', () {
      expect(validarEmail('ana@lar.pt'), isNull);
      expect(validarEmail('  Ana.Silva@Lar-Sao-Jose.pt '), isNull);
    });
    test('recusa vazio e emails mal escritos', () {
      expect(validarEmail(''), 'Indique o email.');
      expect(validarEmail(null), 'Indique o email.');
      expect(validarEmail('ana@lar'), 'Este email não parece válido.');
      expect(validarEmail('ana lar.pt'), 'Este email não parece válido.');
    });
  });

  test('normalizarEmail', () {
    expect(normalizarEmail('  Ana@Lar.PT '), 'ana@lar.pt');
  });

  group('validarPalavraPasse', () {
    test('mínimo de 8 caracteres', () {
      expect(validarPalavraPasse('1234567'), 'Use pelo menos 8 caracteres.');
      expect(validarPalavraPasse('12345678'), isNull);
      expect(validarPalavraPasse(''), 'Indique a palavra-passe.');
    });
  });

  group('validarObrigatorio', () {
    test('recusa texto vazio ou só com espaços', () {
      expect(validarObrigatorio('  ', 'Indique o nome.'), 'Indique o nome.');
      expect(validarObrigatorio('Lar', 'Indique o nome.'), isNull);
    });
  });

  group('validarInteiro', () {
    test('aceita inteiros dentro do intervalo', () {
      expect(validarInteiro('7', minimo: 0, maximo: 365), isNull);
      expect(validarInteiro(' 0 ', minimo: 0, maximo: 365), isNull);
    });
    test('recusa vazio, decimais e fora do intervalo', () {
      expect(validarInteiro('', minimo: 0, maximo: 365), 'Indique um número.');
      expect(validarInteiro('7,5', minimo: 0, maximo: 365), 'Indique um número inteiro.');
      expect(validarInteiro('400', minimo: 0, maximo: 365), 'Indique um número entre 0 e 365.');
    });
  });

  group('validarQuantidade', () {
    test('aceita quantidades positivas com vírgula', () {
      expect(validarQuantidade('0,080'), isNull);
    });
    test('recusa zero, negativos e texto', () {
      expect(validarQuantidade(''), 'Indique a quantidade.');
      expect(validarQuantidade('0'), 'A quantidade tem de ser maior do que zero.');
      expect(validarQuantidade('-2'), 'A quantidade tem de ser maior do que zero.');
      expect(validarQuantidade('dois'), 'Escreva só números, por exemplo 2,5.');
    });
  });
}
