import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/utils/autor.dart';

void main() {
  test('quem apagou a conta aparece como "Conta apagada"', () {
    expect(nomeDoAutor({'nome': null, 'apagada': true}), 'Conta apagada');
  });

  test('sem nome (saiu da equipa) aparece como "Antigo membro"', () {
    expect(nomeDoAutor({'nome': null, 'apagada': false}), 'Antigo membro');
    expect(nomeDoAutor({'nome': '  ', 'apagada': false}), 'Antigo membro');
    expect(nomeDoAutor(null), 'Antigo membro');
  });

  test('com nome, o nome aparado', () {
    expect(nomeDoAutor({'nome': ' Carla Sousa ', 'apagada': false}), 'Carla Sousa');
  });
}
