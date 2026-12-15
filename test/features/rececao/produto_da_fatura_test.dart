import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/rececao/domain/fatura.dart';
import 'package:stocklar/features/rececao/domain/produto_da_fatura.dart';

({String nome, Unidade? unidade}) r(String descricao, [String? unidade]) =>
    rascunhoDaFatura(LinhaFatura(descricao: descricao, unidadeFatura: unidade));

void main() {
  test('descrição em maiúsculas passa a primeira maiúscula', () {
    expect(r('ARROZ CAROLINO 1KG', 'KG'), (nome: 'Arroz carolino 1kg', unidade: Unidade.kg));
  });

  test('descrição com minúsculas fica como está; espaços a mais saem', () {
    expect(r('  Leite UHT   meio-gordo ', 'Lt'), (nome: 'Leite UHT meio-gordo', unidade: Unidade.l));
  });

  test('unidades da fatura', () {
    expect(r('IOGURTE', 'UN').unidade, Unidade.un);
    expect(r('IOGURTE', 'Unid.').unidade, Unidade.un);
    expect(r('AZEITE', 'litros').unidade, Unidade.l);
    expect(r('FARINHA', 'Kgs').unidade, Unidade.kg);
    expect(r('OVOS', 'CX').unidade, isNull);
    expect(r('OVOS').unidade, isNull);
  });
}
