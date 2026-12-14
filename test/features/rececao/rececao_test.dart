import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/rececao/domain/rececao.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  final pacote = Embalagem(id: 'e1', designacao: 'Pacote 1 kg', fator: d('1'));
  final saco = Embalagem(id: 'e2', designacao: 'Saco 0,5 kg', fator: d('0.5'));
  final arroz = Produto(id: 'p1', nome: 'Arroz', unidadeBase: Unidade.kg, embalagens: [pacote, saco]);

  test('6 × Pacote 1 kg dá 6 kg', () {
    final l = LinhaRececao(produto: arroz, embalagem: pacote, quantidade: d('6'));
    expect(l.quantidadeBase, d('6'));
    expect(l.resumo, '6 × Pacote 1 kg = 6 kg');
    expect(l.designacaoEmbalagem, 'Pacote 1 kg');
  });

  test('converte embalagens com fator decimal sem erros de arredondamento', () {
    final l = LinhaRececao(produto: arroz, embalagem: saco, quantidade: d('3'));
    expect(l.quantidadeBase, d('1.5'));
    expect(l.resumo, '3 × Saco 0,5 kg = 1,5 kg');
  });

  test('a granel fica na unidade base', () {
    final l = LinhaRececao(produto: arroz, quantidade: d('2.5'));
    expect(l.fator, Decimal.one);
    expect(l.quantidadeBase, d('2.5'));
    expect(l.resumo, '2,5 kg a granel');
    expect(l.designacaoEmbalagem, 'kg (a granel)');
  });

  test('paraJson envia números como texto e datas AAAA-MM-DD', () {
    final l = LinhaRececao(
      produto: arroz,
      embalagem: pacote,
      quantidade: d('6'),
      loteCodigo: '  A12 ',
      validade: DateTime(2027, 1, 10),
      precoEmbalagem: d('1.10'),
    );
    expect(l.paraJson(), {
      'produto_id': 'p1',
      'embalagem_id': 'e1',
      'quantidade': '6',
      'lote_codigo': 'A12',
      'validade': '2027-01-10',
      'preco_embalagem': '1.1',
    });
  });

  test('paraJson envia o artigo da fatura quando a linha veio de uma fatura', () {
    final l = LinhaRececao(
      produto: arroz,
      embalagem: pacote,
      quantidade: d('10'),
      artigoCodigo: 'A-12',
      artigoDescricao: 'ARROZ CAROL 1KG CX10',
      artigoUnidade: 'CX',
      quantidadeFatura: d('1'),
    );
    expect(l.paraJson(), {
      'produto_id': 'p1',
      'embalagem_id': 'e1',
      'quantidade': '10',
      'artigo_codigo': 'A-12',
      'artigo_descricao': 'ARROZ CAROL 1KG CX10',
      'artigo_unidade': 'CX',
      'quantidade_fatura': '1',
    });
  });

  test('paraJson omite o que ficou vazio', () {
    final l = LinhaRececao(produto: arroz, quantidade: d('2'), loteCodigo: '  ');
    expect(l.paraJson(), {'produto_id': 'p1', 'embalagem_id': null, 'quantidade': '2'});
  });

  test('lê uma receção registada (rececoes como lista ou objeto)', () {
    Map<String, dynamic> doc(Object rececoes) => {
          'id': 'd1',
          'data': '2026-12-14',
          'anulado_por_id': null,
          'utilizadores': {'nome': '', 'email': 'ana@lar.pt'},
          'rececoes': rececoes,
        };
    final r = {
      'origem': 'donativo',
      'fornecedor': 'Banco Alimentar',
      'armazens': {'nome': 'Armazém Geral'},
      'rececao_linhas': [
        {
          'embalagem_id': 'e1',
          'designacao_embalagem': 'Pacote 1 kg',
          'fator': '1.0000',
          'quantidade_embalagens': '6.0000',
          'preco_embalagem': '1.1000',
          'produtos': {'nome': 'Arroz', 'unidade_base': 'kg'},
          'lotes': {'codigo': 'L261214-001', 'validade': '2027-01-10'},
        },
        {
          'embalagem_id': null,
          'designacao_embalagem': 'kg (a granel)',
          'fator': '1.0000',
          'quantidade_embalagens': '2.5000',
          'preco_embalagem': null,
          'produtos': {'nome': 'Batata', 'unidade_base': 'kg'},
          'lotes': {'codigo': 'L261214-002', 'validade': null},
        },
      ],
    };
    for (final forma in [<Object>[r], r]) {
      final x = RececaoRegistada.deMapa(doc(forma));
      expect(x.origem, OrigemRececao.donativo);
      expect(x.registadaPor, 'ana@lar.pt');
      expect(x.armazem, 'Armazém Geral');
      expect(x.anulada, isFalse);
      expect(x.linhas, hasLength(2));
      expect(x.total, d('6.6'));
      expect(x.temPrecos, isTrue);
      expect(x.linhas[0].resumo, '6 × Pacote 1 kg = 6 kg');
      expect(x.linhas[1].resumo, '2,5 kg a granel');
      expect(x.linhas[1].validade, isNull);
    }
  });
}
