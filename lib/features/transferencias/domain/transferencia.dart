import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import '../../produtos/domain/produto.dart';

/// Uma linha da transferência: produto e quantidade (em embalagens ou na unidade base).
class LinhaTransferencia {
  const LinhaTransferencia({required this.produto, this.embalagem, required this.quantidade, this.lotes});

  final Produto produto;

  /// null = quantidade na unidade base.
  final Embalagem? embalagem;
  final Decimal quantidade;

  /// Lotes escolhidos à mão (em unidade base). null = o servidor usa FEFO.
  final List<LoteEscolhido>? lotes;

  Decimal get fator => embalagem?.fator ?? Decimal.one;

  /// Quantidade em unidade base.
  Decimal get quantidadeBase => (quantidade * fator).round(scale: 4);

  /// "4 kg" ou "3 × Saco 0,5 kg = 1,5 kg".
  String get resumo {
    final u = produto.unidadeBase.codigo;
    if (embalagem == null) return '${formatarDecimal(quantidade)} $u';
    return '${formatarDecimal(quantidade)} × ${embalagem!.designacao} = ${formatarDecimal(quantidadeBase)} $u';
  }

  Map<String, dynamic> paraJson() => {
        'produto_id': produto.id,
        'embalagem_id': embalagem?.id,
        'quantidade': quantidade.toString(),
        if (lotes != null && lotes!.isNotEmpty)
          'lotes': [
            for (final l in lotes!) {'lote_id': l.loteId, 'quantidade': l.quantidade.toString()},
          ],
      };
}

/// Lote escolhido pelo utilizador e quanto sai dele.
class LoteEscolhido {
  const LoteEscolhido({required this.loteId, required this.quantidade});

  final String loteId;
  final Decimal quantidade;
}

/// Lote que vai sair (pré-visualização FEFO). `loteId` nulo = quantidade em falta.
class SaidaLote {
  const SaidaLote({
    required this.produtoId,
    this.loteId,
    this.loteCodigo,
    this.validade,
    required this.quantidade,
  });

  static const colunas = 'produto_id, lote_id, lote_codigo, validade, quantidade::text';

  factory SaidaLote.deMapa(Map<String, dynamic> m) => SaidaLote(
        produtoId: m['produto_id'] as String,
        loteId: m['lote_id'] as String?,
        loteCodigo: m['lote_codigo'] as String?,
        validade: m['validade'] == null ? null : DateTime.parse(m['validade'] as String),
        quantidade: decimalDeJson(m['quantidade'])!,
      );

  final String produtoId;
  final String? loteId;
  final String? loteCodigo;
  final DateTime? validade;
  final Decimal quantidade;

  bool get emFalta => loteId == null;
}

/// Transferência já registada (histórico).
class TransferenciaRegistada {
  const TransferenciaRegistada({
    required this.documentoId,
    required this.data,
    required this.origem,
    required this.destino,
    required this.registadaPor,
    required this.anulada,
    required this.linhas,
    required this.lotes,
  });

  /// A partir de `documentos` (tipo = transferencia).
  static const colunas = 'id, data, anulado_por_id, utilizadores(nome, email), '
      'transferencias!inner('
      'origem:armazens!transferencias_armazem_origem_id_instituicao_id_fkey(nome), '
      'destino:armazens!transferencias_armazem_destino_id_instituicao_id_fkey(nome), '
      'transferencia_linhas(produto_id, embalagem_id, designacao_embalagem, fator::text, '
      'quantidade_embalagens::text, quantidade::text, produtos(nome, unidade_base))), '
      'movimentos(tipo, produto_id, quantidade::text, lotes(codigo, validade))';

  factory TransferenciaRegistada.deMapa(Map<String, dynamic> doc) {
    final t0 = doc['transferencias'];
    final t = (t0 is List ? t0.first : t0) as Map<String, dynamic>;
    final u = doc['utilizadores'] as Map<String, dynamic>?;
    final nome = (u?['nome'] as String?)?.trim();
    final lotes = <String, List<LoteTransferido>>{};
    for (final m in (doc['movimentos'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      // Só as entradas no destino (as saídas são o mesmo, com sinal trocado).
      if (m['tipo'] != 'transferencia_entrada') continue;
      final l = m['lotes'] as Map<String, dynamic>?;
      lotes.putIfAbsent(m['produto_id'] as String, () => []).add(LoteTransferido(
            codigo: l?['codigo'] as String? ?? '',
            validade: l?['validade'] == null ? null : DateTime.parse(l!['validade'] as String),
            quantidade: decimalDeJson(m['quantidade'])!,
          ));
    }
    return TransferenciaRegistada(
      documentoId: doc['id'] as String,
      data: DateTime.parse(doc['data'] as String),
      origem: (t['origem'] as Map<String, dynamic>?)?['nome'] as String? ?? '',
      destino: (t['destino'] as Map<String, dynamic>?)?['nome'] as String? ?? '',
      registadaPor: (nome == null || nome.isEmpty) ? (u?['email'] as String? ?? '') : nome,
      anulada: doc['anulado_por_id'] != null,
      linhas: [
        for (final l in (t['transferencia_linhas'] as List? ?? const []))
          LinhaTransferenciaRegistada.deMapa(l as Map<String, dynamic>),
      ],
      lotes: lotes,
    );
  }

  final String documentoId;
  final DateTime data;
  final String origem;
  final String destino;
  final String registadaPor;
  final bool anulada;
  final List<LinhaTransferenciaRegistada> linhas;

  /// Lotes que entraram no destino, por produto.
  final Map<String, List<LoteTransferido>> lotes;
}

class LinhaTransferenciaRegistada {
  const LinhaTransferenciaRegistada({
    required this.produtoId,
    required this.produto,
    required this.unidade,
    required this.aGranel,
    required this.designacaoEmbalagem,
    required this.quantidadeEmbalagens,
    required this.quantidade,
  });

  factory LinhaTransferenciaRegistada.deMapa(Map<String, dynamic> m) {
    final p = m['produtos'] as Map<String, dynamic>;
    return LinhaTransferenciaRegistada(
      produtoId: m['produto_id'] as String,
      produto: p['nome'] as String,
      unidade: p['unidade_base'] as String,
      aGranel: m['embalagem_id'] == null,
      designacaoEmbalagem: m['designacao_embalagem'] as String,
      quantidadeEmbalagens: decimalDeJson(m['quantidade_embalagens'])!,
      quantidade: decimalDeJson(m['quantidade'])!,
    );
  }

  final String produtoId;
  final String produto;
  final String unidade;
  final bool aGranel;
  final String designacaoEmbalagem;
  final Decimal quantidadeEmbalagens;

  /// Em unidade base.
  final Decimal quantidade;

  String get resumo => aGranel
      ? '${formatarDecimal(quantidade)} $unidade'
      : '${formatarDecimal(quantidadeEmbalagens)} × $designacaoEmbalagem = ${formatarDecimal(quantidade)} $unidade';
}

class LoteTransferido {
  const LoteTransferido({required this.codigo, this.validade, required this.quantidade});

  final String codigo;
  final DateTime? validade;
  final Decimal quantidade;
}
