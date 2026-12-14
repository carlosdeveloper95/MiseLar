import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';

enum TipoMovimento {
  rececao('rececao', 'Receção'),
  transferenciaSaida('transferencia_saida', 'Transferência (saída)'),
  transferenciaEntrada('transferencia_entrada', 'Transferência (entrada)'),
  consumo('consumo', 'Consumo (refeição)'),
  abate('abate', 'Abate'),
  ajusteContagem('ajuste_contagem', 'Ajuste de contagem');

  const TipoMovimento(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoMovimento daBaseDeDados(String c) => TipoMovimento.values.firstWhere((t) => t.codigo == c);
}

/// Um movimento de stock (histórico).
class Movimento {
  const Movimento({
    required this.id,
    required this.data,
    required this.registadoEm,
    required this.tipo,
    required this.quantidade,
    required this.produtoId,
    required this.produto,
    required this.unidade,
    required this.armazem,
    this.loteCodigo,
    this.validade,
    required this.documentoId,
    required this.tipoDocumento,
    required this.documentoAnulado,
    required this.utilizador,
  });

  static const colunas = 'id, data, registado_em, tipo, quantidade::text, produto_id, produtos(nome, unidade_base), '
      'armazens(nome), lotes(codigo, validade), documentos(id, tipo, anulado_por_id), utilizadores(nome, email)';

  factory Movimento.deMapa(Map<String, dynamic> m) {
    final p = m['produtos'] as Map<String, dynamic>;
    final l = m['lotes'] as Map<String, dynamic>?;
    final d = m['documentos'] as Map<String, dynamic>;
    final u = m['utilizadores'] as Map<String, dynamic>?;
    final nome = (u?['nome'] as String?)?.trim();
    return Movimento(
      id: m['id'] as String,
      data: DateTime.parse(m['data'] as String),
      registadoEm: DateTime.parse(m['registado_em'] as String),
      tipo: TipoMovimento.daBaseDeDados(m['tipo'] as String),
      quantidade: decimalDeJson(m['quantidade'])!,
      produtoId: m['produto_id'] as String,
      produto: p['nome'] as String,
      unidade: p['unidade_base'] as String,
      armazem: (m['armazens'] as Map<String, dynamic>?)?['nome'] as String? ?? '',
      loteCodigo: l?['codigo'] as String?,
      validade: l?['validade'] == null ? null : DateTime.parse(l!['validade'] as String),
      documentoId: d['id'] as String,
      tipoDocumento: d['tipo'] as String,
      documentoAnulado: d['anulado_por_id'] != null,
      utilizador: (nome == null || nome.isEmpty) ? (u?['email'] as String? ?? '') : nome,
    );
  }

  final String id;
  final DateTime data;
  final DateTime registadoEm;
  final TipoMovimento tipo;

  /// Em unidade base, com sinal.
  final Decimal quantidade;
  final String produtoId;
  final String produto;
  final String unidade;
  final String armazem;

  /// Nulo = falta de stock (sem lote).
  final String? loteCodigo;
  final DateTime? validade;
  final String documentoId;
  final String tipoDocumento;
  final bool documentoAnulado;
  final String utilizador;

  bool get eAnulacao => tipoDocumento == 'anulacao';

  /// "Consumo (refeição)" ou "Anulação · Consumo (refeição)".
  String get descricao => eAnulacao ? 'Anulação · ${tipo.rotulo}' : tipo.rotulo;
}

/// Filtros do histórico de movimentos.
class FiltroMovimentos {
  const FiltroMovimentos({required this.inicio, required this.fim, this.produtoId, this.armazemId, this.tipo});

  final DateTime inicio;
  final DateTime fim;
  final String? produtoId;
  final String? armazemId;
  final TipoMovimento? tipo;

  FiltroMovimentos copiar({
    DateTime? inicio,
    DateTime? fim,
    String? Function()? produtoId,
    String? Function()? armazemId,
    TipoMovimento? Function()? tipo,
  }) =>
      FiltroMovimentos(
        inicio: inicio ?? this.inicio,
        fim: fim ?? this.fim,
        produtoId: produtoId == null ? this.produtoId : produtoId(),
        armazemId: armazemId == null ? this.armazemId : armazemId(),
        tipo: tipo == null ? this.tipo : tipo(),
      );

  @override
  bool operator ==(Object other) =>
      other is FiltroMovimentos &&
      other.inicio == inicio &&
      other.fim == fim &&
      other.produtoId == produtoId &&
      other.armazemId == armazemId &&
      other.tipo == tipo;

  @override
  int get hashCode => Object.hash(inicio, fim, produtoId, armazemId, tipo);
}
