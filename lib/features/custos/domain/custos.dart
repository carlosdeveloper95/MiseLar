import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import '../../refeicoes/domain/refeicao.dart';

/// Custo de uma refeição (linha de `custos_refeicoes`).
class CustoRefeicao {
  const CustoRefeicao({
    required this.documentoId,
    required this.data,
    required this.refeicao,
    required this.armazem,
    required this.pessoas,
    required this.custo,
    required this.consumosSemPreco,
  });

  static const colunas = 'documento_id, data, refeicao, armazem_nome, pessoas, custo::text, consumos_sem_preco';

  factory CustoRefeicao.deMapa(Map<String, dynamic> m) => CustoRefeicao(
        documentoId: m['documento_id'] as String,
        data: DateTime.parse(m['data'] as String),
        refeicao: TipoRefeicao.daBaseDeDados(m['refeicao'] as String),
        armazem: m['armazem_nome'] as String,
        pessoas: m['pessoas'] as int,
        custo: decimalDeJson(m['custo'])!,
        consumosSemPreco: m['consumos_sem_preco'] as int,
      );

  final String documentoId;
  final DateTime data;
  final TipoRefeicao refeicao;
  final String armazem;
  final int pessoas;
  final Decimal custo;
  final int consumosSemPreco;

  Decimal get custoPorPessoa => custoPorPessoaDe(custo, pessoas);
}

/// Custo ÷ pessoas, a 2 casas (0 se não houver pessoas).
Decimal custoPorPessoaDe(Decimal custo, int pessoas) =>
    pessoas == 0 ? Decimal.zero : (custo / Decimal.fromInt(pessoas)).toDecimal(scaleOnInfinitePrecision: 4).round(scale: 2);

/// Soma de várias refeições (um dia ou um mês).
class ResumoCusto {
  const ResumoCusto({
    required this.inicio,
    required this.refeicoes,
    required this.pessoas,
    required this.custo,
    required this.consumosSemPreco,
  });

  /// Dia, ou primeiro dia do mês.
  final DateTime inicio;
  final int refeicoes;

  /// Soma das pessoas servidas em todas as refeições.
  final int pessoas;
  final Decimal custo;
  final int consumosSemPreco;

  /// Custo médio por pessoa servida (por refeição).
  Decimal get custoPorPessoa => custoPorPessoaDe(custo, pessoas);
}

List<ResumoCusto> _agrupar(List<CustoRefeicao> custos, DateTime Function(DateTime) chave) {
  final grupos = <DateTime, List<CustoRefeicao>>{};
  for (final c in custos) {
    grupos.putIfAbsent(chave(c.data), () => []).add(c);
  }
  final chaves = grupos.keys.toList()..sort();
  return [for (final k in chaves) resumirCustos(k, grupos[k]!)];
}

/// Soma de um conjunto de refeições.
ResumoCusto resumirCustos(DateTime inicio, List<CustoRefeicao> custos) => ResumoCusto(
      inicio: inicio,
      refeicoes: custos.length,
      pessoas: custos.fold(0, (s, c) => s + c.pessoas),
      custo: custos.fold(Decimal.zero, (s, c) => s + c.custo),
      consumosSemPreco: custos.fold(0, (s, c) => s + c.consumosSemPreco),
    );

List<ResumoCusto> custosPorDia(List<CustoRefeicao> custos) =>
    _agrupar(custos, (d) => DateTime(d.year, d.month, d.day));

List<ResumoCusto> custosPorMes(List<CustoRefeicao> custos) => _agrupar(custos, (d) => DateTime(d.year, d.month));
