import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/utils/numeros.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  test('os códigos dos alergénios são os do enum da base de dados, pela mesma ordem', () {
    expect(Alergenio.values.map((a) => a.codigo).toList(), [
      'gluten', 'crustaceos', 'ovos', 'peixes', 'amendoins', 'soja', 'leite',
      'frutos_casca_rija', 'aipo', 'mostarda', 'sementes_sesamo', 'sulfitos', 'tremoco', 'moluscos',
    ]);
  });

  test('os códigos das unidades são os da base de dados', () {
    expect(Unidade.values.map((u) => u.codigo).toList(), ['kg', 'L', 'un']);
    expect(Unidade.daBaseDeDados('L'), Unidade.l);
  });

  test('Alergenio.descrever ordena pelo regulamento e tira repetidos', () {
    expect(Alergenio.descrever([Alergenio.leite, Alergenio.gluten, Alergenio.leite]), 'Glúten, Leite');
  });

  test('decimalDeJson lê texto sem perder precisão', () {
    expect(decimalDeJson('12345678901234.5678'), d('12345678901234.5678'));
    expect(decimalDeJson(5), d('5'));
    expect(decimalDeJson(null), isNull);
  });

  test('Produto.deMapa lê a resposta da API', () {
    final p = Produto.deMapa({
      'id': 'p1',
      'nome': 'Arroz agulha',
      'categoria': 'Mercearia',
      'unidade_base': 'kg',
      'stock_minimo': '5.0000',
      'alergenios': ['leite', 'gluten'],
      'ativo': true,
      'embalagens': [
        {'id': 'e2', 'designacao': 'Saco 5 kg', 'fator': '5.0000', 'ativa': false},
        {'id': 'e1', 'designacao': 'Pacote 1 kg', 'fator': '1.0000', 'ativa': true},
      ],
    });
    expect(p.unidadeBase, Unidade.kg);
    expect(p.stockMinimo, d('5'));
    expect(p.alergenios, [Alergenio.gluten, Alergenio.leite]);
    expect(p.embalagens.map((e) => e.designacao), ['Pacote 1 kg', 'Saco 5 kg']);
    expect(p.embalagensAtivas.map((e) => e.id), ['e1']);
  });

  test('paraParametros envia números como texto e só as embalagens ativas', () {
    final p = Produto(
      id: 'p1',
      nome: ' Leite ',
      categoria: '  ',
      unidadeBase: Unidade.l,
      stockMinimo: d('2.5'),
      alergenios: const [Alergenio.leite],
      embalagens: [
        Embalagem(id: 'e1', designacao: 'Pacote 1 L ', fator: d('1')),
        Embalagem(designacao: 'Caixa 6 L', fator: d('6')),
        Embalagem(id: 'e3', designacao: 'Velha', fator: d('2'), ativa: false),
      ],
    );
    expect(p.paraParametros(), {
      'p_id': 'p1',
      'p_nome': 'Leite',
      'p_categoria': null,
      'p_unidade_base': 'L',
      'p_stock_minimo': '2.5',
      'p_alergenios': ['leite'],
      'p_embalagens': [
        {'id': 'e1', 'designacao': 'Pacote 1 L', 'fator': '1'},
        {'designacao': 'Caixa 6 L', 'fator': '6'},
      ],
    });
  });
}
