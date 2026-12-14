import 'package:decimal/decimal.dart';

import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';

enum TipoAlerta {
  stockNegativo('stock_negativo', 'Em falta por acertar'),
  foraValidade('fora_validade', 'Fora de validade'),
  aCaducar('a_caducar', 'A caducar'),
  abaixoMinimo('abaixo_minimo', 'Abaixo do mínimo');

  const TipoAlerta(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoAlerta daBaseDeDados(String c) => TipoAlerta.values.firstWhere((t) => t.codigo == c);
}

/// Uma linha de `alertas()`.
class Alerta {
  const Alerta({
    required this.tipo,
    required this.produtoId,
    required this.produtoNome,
    required this.unidade,
    this.armazemId,
    this.armazemNome,
    this.loteId,
    this.loteCodigo,
    this.validade,
    required this.quantidade,
    this.minimo,
  });

  static const colunas = 'tipo, produto_id, produto_nome, unidade, armazem_id, armazem_nome, lote_id, lote_codigo, '
      'validade, quantidade::text, minimo::text';

  factory Alerta.deMapa(Map<String, dynamic> m) => Alerta(
        tipo: TipoAlerta.daBaseDeDados(m['tipo'] as String),
        produtoId: m['produto_id'] as String,
        produtoNome: m['produto_nome'] as String,
        unidade: m['unidade'] as String,
        armazemId: m['armazem_id'] as String?,
        armazemNome: m['armazem_nome'] as String?,
        loteId: m['lote_id'] as String?,
        loteCodigo: m['lote_codigo'] as String?,
        validade: m['validade'] == null ? null : DateTime.parse(m['validade'] as String),
        quantidade: decimalDeJson(m['quantidade'])!,
        minimo: decimalDeJson(m['minimo']),
      );

  final TipoAlerta tipo;
  final String produtoId;
  final String produtoNome;
  final String unidade;
  final String? armazemId;
  final String? armazemNome;
  final String? loteId;
  final String? loteCodigo;
  final DateTime? validade;
  final Decimal quantidade;
  final Decimal? minimo;
}

/// Textos de um alerta, em português simples (testados à parte).
extension TextosAlerta on Alerta {
  String get titulo => loteCodigo == null ? produtoNome : '$produtoNome · lote $loteCodigo';

  String descricao(DateTime hoje) {
    final q = '${formatarDecimal(quantidade.abs())} $unidade';
    final onde = armazemNome == null ? '' : ' em $armazemNome';
    switch (tipo) {
      case TipoAlerta.stockNegativo:
        return 'Faltam $q$onde. Acerte com uma contagem.';
      case TipoAlerta.foraValidade:
        return 'Caducou a ${formatarData(validade!)} · $q$onde';
      case TipoAlerta.aCaducar:
        return '${quandoCaduca(validade!, hoje)} · $q$onde';
      case TipoAlerta.abaixoMinimo:
        return 'Há $q · mínimo ${formatarDecimal(minimo ?? Decimal.zero)} $unidade';
    }
  }
}

/// "Caduca hoje", "Caduca amanhã" ou "Caduca a 18/12/2026 (daqui a 4 dias)".
String quandoCaduca(DateTime validade, DateTime hoje) {
  final v = DateTime(validade.year, validade.month, validade.day);
  final h = DateTime(hoje.year, hoje.month, hoje.day);
  final dias = DateTime.utc(v.year, v.month, v.day).difference(DateTime.utc(h.year, h.month, h.day)).inDays;
  if (dias <= 0) return 'Caduca hoje';
  if (dias == 1) return 'Caduca amanhã';
  return 'Caduca a ${formatarData(v)} (daqui a $dias dias)';
}
