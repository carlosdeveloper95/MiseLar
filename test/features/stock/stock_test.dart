import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/stock/domain/stock.dart';

Decimal d(String s) => Decimal.parse(s);

StockLote lote(String codigo, String? validade, String qtd, {String? id = 'x', String produto = 'p1'}) => StockLote(
      armazemId: 'a1',
      produtoId: produto,
      loteId: id,
      loteCodigo: codigo,
      validade: validade == null ? null : DateTime.parse(validade),
      quantidade: d(qtd),
    );

void main() {
  test('lê uma linha de stock_lotes sem passar por double', () {
    final l = StockLote.deMapa({
      'armazem_id': 'a1',
      'produto_id': 'p1',
      'lote_id': 'l1',
      'lote_codigo': 'L261214-001',
      'validade': '2027-01-10',
      'preco_unitario': '1.100000',
      'quantidade': '6.0000',
    });
    expect(l.quantidade, d('6'));
    expect(l.precoUnitario, d('1.1'));
    expect(l.validade, DateTime(2027, 1, 10));
    expect(l.emFalta, isFalse);
  });

  test('falta de stock: lote nulo ou quantidade negativa', () {
    expect(lote('', null, '-1.4', id: null).emFalta, isTrue);
    expect(lote('A', null, '-1').emFalta, isTrue);
  });

  test('estado da validade', () {
    final hoje = DateTime(2026, 12, 14, 15, 30);
    EstadoValidade e(DateTime? v) => estadoValidade(v, hoje: hoje, diasAlerta: 7);
    expect(e(null), EstadoValidade.semValidade);
    expect(e(DateTime(2026, 12, 13)), EstadoValidade.foraDeValidade);
    expect(e(DateTime(2026, 12, 14)), EstadoValidade.aCaducar);
    expect(e(DateTime(2026, 12, 21)), EstadoValidade.aCaducar);
    expect(e(DateTime(2026, 12, 22)), EstadoValidade.ok);
  });

  test('FEFO: validade mais próxima primeiro, sem validade no fim', () {
    final lotes = [
      lote('C', null, '1'),
      lote('B', '2027-01-10', '6'),
      lote('A', '2027-01-05', '2'),
      lote('D', '2027-01-05', '1'),
    ]..sort(compararFefo);
    expect(lotes.map((l) => l.loteCodigo), ['A', 'D', 'B', 'C']);
  });

  test('agrupa por produto e soma o total (com faltas)', () {
    final g = StockProduto.agrupar([
      lote('B', '2027-01-10', '6'),
      lote('A', '2027-01-05', '2'),
      lote('', null, '-1.4', id: null),
      lote('Z', null, '3', produto: 'p2'),
    ]);
    expect(g.keys, unorderedEquals(['p1', 'p2']));
    expect(g['p1']!.total, d('6.6'));
    expect(g['p1']!.temFalta, isTrue);
    expect(g['p1']!.lotes.first.loteCodigo, 'A');
    expect(g['p2']!.temFalta, isFalse);
  });

  test('sugestão FEFO: tira do lote que caduca primeiro e só usa o que é preciso', () {
    final lotes = [lote('B', '2027-01-10', '6'), lote('A', '2027-01-05', '3'), lote('C', null, '2'), lote('', null, '-1', id: null)];
    final s = sugerirFefo(lotes, d('4'));
    expect(s.map((e) => (e.$1.loteCodigo, e.$2)), [('A', d('3')), ('B', d('1'))]);
    final tudo = sugerirFefo(lotes, d('20'));
    expect(tudo.map((e) => (e.$1.loteCodigo, e.$2)), [('A', d('3')), ('B', d('6')), ('C', d('2'))]);
  });
}
