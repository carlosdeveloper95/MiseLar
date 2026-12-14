import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';

/// Linha da vista `stock_lotes`: stock de um lote num armazém.
/// `loteId` nulo = falta de stock por acertar (quantidade negativa).
class StockLote {
  const StockLote({
    required this.armazemId,
    required this.produtoId,
    this.loteId,
    this.loteCodigo,
    this.validade,
    this.precoUnitario,
    required this.quantidade,
  });

  static const colunas =
      'armazem_id, produto_id, lote_id, lote_codigo, validade, preco_unitario::text, quantidade::text';

  factory StockLote.deMapa(Map<String, dynamic> m) => StockLote(
        armazemId: m['armazem_id'] as String,
        produtoId: m['produto_id'] as String,
        loteId: m['lote_id'] as String?,
        loteCodigo: m['lote_codigo'] as String?,
        validade: m['validade'] == null ? null : DateTime.parse(m['validade'] as String),
        precoUnitario: decimalDeJson(m['preco_unitario']),
        quantidade: decimalDeJson(m['quantidade'])!,
      );

  final String armazemId;
  final String produtoId;
  final String? loteId;
  final String? loteCodigo;
  final DateTime? validade;
  final Decimal? precoUnitario;
  final Decimal quantidade;

  bool get emFalta => loteId == null || quantidade < Decimal.zero;
}

/// Estado da validade de um lote, para cores e alertas.
enum EstadoValidade { semValidade, ok, aCaducar, foraDeValidade }

/// `hoje` sem horas. Caduca "em ≤ N dias" conta como a caducar; validade de
/// ontem ou antes está fora de validade (no próprio dia ainda se pode usar).
EstadoValidade estadoValidade(DateTime? validade, {required DateTime hoje, required int diasAlerta}) {
  if (validade == null) return EstadoValidade.semValidade;
  final v = DateTime(validade.year, validade.month, validade.day);
  final h = DateTime(hoje.year, hoje.month, hoje.day);
  if (v.isBefore(h)) return EstadoValidade.foraDeValidade;
  if (!v.isAfter(h.add(Duration(days: diasAlerta)))) return EstadoValidade.aCaducar;
  return EstadoValidade.ok;
}

/// Ordem FEFO: validade mais próxima primeiro; lotes sem validade no fim.
int compararFefo(StockLote a, StockLote b) {
  if (a.validade == null && b.validade == null) return (a.loteCodigo ?? '').compareTo(b.loteCodigo ?? '');
  if (a.validade == null) return 1;
  if (b.validade == null) return -1;
  final c = a.validade!.compareTo(b.validade!);
  return c != 0 ? c : (a.loteCodigo ?? '').compareTo(b.loteCodigo ?? '');
}

/// Lotes sugeridos por FEFO para tirar [quantidade]: só lotes com stock
/// positivo; se não chegar, devolve o que há.
List<(StockLote, Decimal)> sugerirFefo(Iterable<StockLote> lotes, Decimal quantidade) {
  final disponiveis = lotes.where((l) => l.loteId != null && l.quantidade > Decimal.zero).toList()
    ..sort(compararFefo);
  final resultado = <(StockLote, Decimal)>[];
  var falta = quantidade;
  for (final l in disponiveis) {
    if (falta <= Decimal.zero) break;
    final tira = l.quantidade < falta ? l.quantidade : falta;
    resultado.add((l, tira));
    falta -= tira;
  }
  return resultado;
}

/// Stock de um produto num armazém (ou em todos), com os lotes por ordem FEFO.
class StockProduto {
  StockProduto({required this.produtoId, required List<StockLote> lotes})
      : lotes = [...lotes]..sort(compararFefo);

  final String produtoId;
  final List<StockLote> lotes;

  Decimal get total => lotes.fold(Decimal.zero, (s, l) => s + l.quantidade);
  bool get temFalta => lotes.any((l) => l.emFalta);

  /// O que pode sair por FEFO: soma dos lotes com stock positivo (as faltas
  /// por acertar não contam).
  Decimal get disponivel => lotes
      .where((l) => l.loteId != null && l.quantidade > Decimal.zero)
      .fold(Decimal.zero, (s, l) => s + l.quantidade);

  /// Agrupa linhas de stock por produto.
  static Map<String, StockProduto> agrupar(Iterable<StockLote> linhas) {
    final porProduto = <String, List<StockLote>>{};
    for (final l in linhas) {
      porProduto.putIfAbsent(l.produtoId, () => []).add(l);
    }
    return {for (final e in porProduto.entries) e.key: StockProduto(produtoId: e.key, lotes: e.value)};
  }
}
