import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/abate/presentation/ecra_abate.dart';
import 'package:stocklar/features/stock/domain/stock.dart';

StockLote _l(String codigo, String q, DateTime? validade, {bool semLote = false}) => StockLote(
      armazemId: 'c',
      produtoId: 'p',
      loteId: semLote ? null : codigo,
      loteCodigo: semLote ? null : codigo,
      validade: validade,
      quantidade: Decimal.parse(q),
    );

void main() {
  test('lotes para abate: os fora de validade primeiro, depois FEFO; sem faltas', () {
    final hoje = DateTime(2026, 12, 14);
    final r = lotesParaAbate([
      _l('B', '2', DateTime(2026, 12, 20)),
      _l('SEM', '1', null),
      _l('A', '1', DateTime(2026, 12, 16)),
      _l('VELHO', '3', DateTime(2026, 12, 13)),
      _l('HOJE', '1', DateTime(2026, 12, 14)),
      _l('', '-1.4', null, semLote: true),
    ], hoje: hoje);
    expect(r.map((l) => l.loteCodigo), ['VELHO', 'HOJE', 'A', 'B', 'SEM']);
  });
}
