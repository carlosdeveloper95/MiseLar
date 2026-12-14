import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/stock/domain/stock.dart';
import 'package:stocklar/features/stock/presentation/escolher_produto_stock.dart';
import 'package:stocklar/features/transferencias/domain/transferencia.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  final saco = Embalagem(id: 'e2', designacao: 'Saco 0,5 kg', fator: d('0.5'));
  final arroz = Produto(id: 'p1', nome: 'Arroz', unidadeBase: Unidade.kg, embalagens: [saco]);

  test('linha na unidade base e com embalagem', () {
    final base = LinhaTransferencia(produto: arroz, quantidade: d('4'));
    expect(base.quantidadeBase, d('4'));
    expect(base.resumo, '4 kg');
    expect(base.paraJson(), {'produto_id': 'p1', 'embalagem_id': null, 'quantidade': '4'});

    final emb = LinhaTransferencia(produto: arroz, embalagem: saco, quantidade: d('3'));
    expect(emb.quantidadeBase, d('1.5'));
    expect(emb.resumo, '3 × Saco 0,5 kg = 1,5 kg');
    expect(emb.paraJson()['embalagem_id'], 'e2');

    final escolhidos = LinhaTransferencia(
      produto: arroz,
      quantidade: d('4'),
      lotes: [LoteEscolhido(loteId: 'lB', quantidade: d('4'))],
    );
    expect(escolhidos.paraJson()['lotes'], [
      {'lote_id': 'lB', 'quantidade': '4'},
    ]);
  });

  test('lê a pré-visualização FEFO, incluindo a falta', () {
    final lote = SaidaLote.deMapa({
      'produto_id': 'p1',
      'lote_id': 'l1',
      'lote_codigo': 'A',
      'validade': '2027-01-05',
      'quantidade': '3.0000',
    });
    expect(lote.emFalta, isFalse);
    expect(lote.quantidade, d('3'));
    final falta = SaidaLote.deMapa(
        {'produto_id': 'p1', 'lote_id': null, 'lote_codigo': null, 'validade': null, 'quantidade': '1.5000'});
    expect(falta.emFalta, isTrue);
    expect(falta.quantidade, d('1.5'));
  });

  test('lê uma transferência registada com os lotes que entraram no destino', () {
    final t = TransferenciaRegistada.deMapa({
      'id': 'd1',
      'data': '2026-12-14',
      'anulado_por_id': 'x',
      'utilizadores': {'nome': 'Carla Sousa', 'email': 'carla@lar.pt'},
      'transferencias': [
        {
          'origem': {'nome': 'Armazém Geral'},
          'destino': {'nome': 'Cozinha'},
          'transferencia_linhas': [
            {
              'produto_id': 'p1',
              'embalagem_id': null,
              'designacao_embalagem': 'kg (a granel)',
              'fator': '1.0000',
              'quantidade_embalagens': '4.0000',
              'quantidade': '4.0000',
              'produtos': {'nome': 'Arroz', 'unidade_base': 'kg'},
            },
          ],
        },
      ],
      'movimentos': [
        {'tipo': 'transferencia_saida', 'produto_id': 'p1', 'quantidade': '-3.0000', 'lotes': {'codigo': 'A', 'validade': '2027-01-05'}},
        {'tipo': 'transferencia_entrada', 'produto_id': 'p1', 'quantidade': '3.0000', 'lotes': {'codigo': 'A', 'validade': '2027-01-05'}},
        {'tipo': 'transferencia_saida', 'produto_id': 'p1', 'quantidade': '-1.0000', 'lotes': {'codigo': 'B', 'validade': null}},
        {'tipo': 'transferencia_entrada', 'produto_id': 'p1', 'quantidade': '1.0000', 'lotes': {'codigo': 'B', 'validade': null}},
      ],
    });
    expect(t.origem, 'Armazém Geral');
    expect(t.destino, 'Cozinha');
    expect(t.registadaPor, 'Carla Sousa');
    expect(t.anulada, isTrue);
    expect(t.linhas.single.resumo, '4 kg');
    expect(t.lotes['p1']!.map((l) => (l.codigo, l.quantidade)), [('A', d('3')), ('B', d('1'))]);
  });

  test('disponível só conta lotes com stock positivo; a lista para escolher só tem produtos com stock', () {
    StockLote l(String produto, String? lote, String q) =>
        StockLote(armazemId: 'a1', produtoId: produto, loteId: lote, loteCodigo: lote, quantidade: d(q));
    final stock = [l('p1', 'A', '3'), l('p1', null, '-1.4'), l('p2', null, '-2')];
    final g = StockProduto.agrupar(stock);
    expect(g['p1']!.total, d('1.6'));
    expect(g['p1']!.disponivel, d('3'));
    expect(g['p2']!.disponivel, Decimal.zero);

    const leite = Produto(id: 'p2', nome: 'Leite', unidadeBase: Unidade.l);
    final lista = produtosComStock([leite, arroz], stock);
    expect(lista.map((e) => (e.$1.nome, e.$2)), [('Arroz', d('3'))]);
  });
}
