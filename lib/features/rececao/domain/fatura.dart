import 'package:decimal/decimal.dart';

import '../../produtos/domain/produto.dart';

/// Lê um número vindo da leitura da fatura (número ou texto com ponto).
/// O que não for um número válido fica `null`.
Decimal? _valor(Object? v) => switch (v) {
      final int i => Decimal.fromInt(i),
      final num n when n.isFinite => Decimal.tryParse(n.toString()),
      final String s => Decimal.tryParse(s.trim()),
      _ => null,
    };

/// Como [_valor], mas os negativos também ficam `null` (quantidades, taxas).
Decimal? _numero(Object? v) {
  final r = _valor(v);
  return (r == null || r < Decimal.zero) ? null : r;
}

String? _texto(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

Decimal _dividir(Decimal a, Decimal b) => (a / b).toDecimal(scaleOnInfinitePrecision: 4);

/// Fatura lida pela função `ler-fatura`.
class FaturaLida {
  const FaturaLida({
    this.fornecedorNome,
    this.fornecedorNif,
    this.numero,
    this.data,
    this.totalSemIva,
    this.totalComIva,
    this.linhas = const [],
  });

  factory FaturaLida.deJson(Map<String, dynamic> m) {
    final fornecedor = (m['fornecedor'] as Map?) ?? const {};
    final data = _texto(m['data']);
    return FaturaLida(
      fornecedorNome: _texto(fornecedor['nome']),
      fornecedorNif: _texto(fornecedor['nif']),
      numero: _texto(m['numero']),
      data: data == null ? null : DateTime.tryParse(data),
      totalSemIva: _numero(m['total_sem_iva']),
      totalComIva: _numero(m['total_com_iva']),
      linhas: ((m['linhas'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LinhaFatura.deJson)
          .where((l) => l.descricao.isNotEmpty)
          .toList(),
    );
  }

  final String? fornecedorNome;
  final String? fornecedorNif;
  final String? numero;
  final DateTime? data;
  final Decimal? totalSemIva;
  final Decimal? totalComIva;
  final List<LinhaFatura> linhas;

  /// Pedido para `associacoes_fatura`.
  Map<String, dynamic> paraAssociacoes() => {
        'fornecedor_nif': fornecedorNif,
        'fornecedor_nome': fornecedorNome,
        'linhas': [
          for (final l in linhas) {'codigo': l.codigoArtigo, 'descricao': l.descricao, 'unidade': l.unidadeFatura},
        ],
      };

  /// `p_fatura` de `registar_rececao` (de onde se tira a chave do fornecedor).
  Map<String, dynamic> paraRegisto() => {'fornecedor_nif': fornecedorNif, 'fornecedor_nome': fornecedorNome};
}

class LinhaFatura {
  const LinhaFatura({
    this.codigoArtigo,
    required this.descricao,
    this.quantidadeFatura,
    this.unidadeFatura,
    this.totalSemIva,
    this.taxaIva,
    this.totalComIva,
    this.produtoId,
    this.embalagemId,
    this.quantidadeBase,
    this.confiancaAlta = false,
  });

  factory LinhaFatura.deJson(Map<String, dynamic> m) => LinhaFatura(
        codigoArtigo: _texto(m['codigo_artigo']),
        descricao: _texto(m['descricao']) ?? '',
        quantidadeFatura: _numero(m['quantidade_fatura']),
        unidadeFatura: _texto(m['unidade_fatura']),
        totalSemIva: _valor(m['total_sem_iva']),
        taxaIva: _numero(m['taxa_iva']),
        totalComIva: _valor(m['total_com_iva']),
        produtoId: _texto(m['produto_id']),
        embalagemId: _texto(m['embalagem_id']),
        quantidadeBase: _numero(m['quantidade_base']),
        confiancaAlta: m['confianca'] == 'alta',
      );

  final String? codigoArtigo;
  final String descricao;
  final Decimal? quantidadeFatura;
  final String? unidadeFatura;
  final Decimal? totalSemIva;
  final Decimal? taxaIva;
  final Decimal? totalComIva;
  final String? produtoId;
  final String? embalagemId;
  final Decimal? quantidadeBase;
  final bool confiancaAlta;

  /// Total da linha com IVA: o da fatura, ou o sem IVA mais a taxa (2 casas).
  Decimal? get totalComIvaCalculado {
    if (totalComIva != null) return totalComIva!.round(scale: 2);
    if (totalSemIva != null && taxaIva != null) {
      final taxa = (taxaIva! / Decimal.fromInt(100)).toDecimal(scaleOnInfinitePrecision: 6);
      return (totalSemIva! * (Decimal.one + taxa)).round(scale: 2);
    }
    return null;
  }

  /// Desconto ou acerto (total negativo): nunca é um produto.
  bool get negativa => (totalComIva ?? totalSemIva ?? Decimal.zero) < Decimal.zero;
}

/// Associação aprendida "artigo deste fornecedor -> produto".
class AssociacaoArtigo {
  const AssociacaoArtigo({required this.produtoId, this.embalagemId, required this.basePorUnidade});

  factory AssociacaoArtigo.deJson(Map<String, dynamic> m) => AssociacaoArtigo(
        produtoId: m['produto_id'] as String,
        embalagemId: m['embalagem_id'] as String?,
        basePorUnidade: _numero(m['base_por_unidade'])!,
      );

  final String produtoId;
  final String? embalagemId;

  /// Quantidade em unidade base por cada unidade faturada.
  final Decimal basePorUnidade;
}

enum EstadoLinhaFatura { aprendido, sugerido, porAssociar }

/// Proposta de linha da receção a partir de uma linha da fatura.
class PropostaLinha {
  const PropostaLinha({
    required this.origem,
    required this.estado,
    this.produto,
    this.embalagem,
    this.quantidade,
    this.preco,
  });

  final LinhaFatura origem;
  final EstadoLinhaFatura estado;
  final Produto? produto;
  final Embalagem? embalagem;

  /// Em embalagens, ou na unidade base a granel.
  final Decimal? quantidade;

  /// Preço com IVA por embalagem (ou por unidade base a granel).
  final Decimal? preco;
}

/// Converte uma quantidade em unidade base para embalagens inteiras da
/// embalagem [sugerida]; se não der um número inteiro, fica a granel.
({Embalagem? embalagem, Decimal quantidade, Decimal? preco}) converterQuantidade(
  Produto produto,
  Embalagem? sugerida,
  Decimal base,
  Decimal? totalComIva,
) {
  if (sugerida != null && sugerida.fator > Decimal.zero) {
    final n = (base / sugerida.fator).toDecimal(scaleOnInfinitePrecision: 6);
    if (n > Decimal.zero && n == n.truncate()) {
      return (embalagem: sugerida, quantidade: n, preco: totalComIva == null ? null : _dividir(totalComIva, n));
    }
  }
  return (
    embalagem: null,
    quantidade: base,
    preco: (totalComIva == null || base <= Decimal.zero) ? null : _dividir(totalComIva, base),
  );
}

PropostaLinha _proposta(LinhaFatura l, EstadoLinhaFatura estado, Produto p, String? embalagemId, Decimal base) {
  final emb = p.embalagensAtivas.where((e) => e.id == embalagemId).firstOrNull;
  final r = converterQuantidade(p, emb, base, l.totalComIvaCalculado);
  return PropostaLinha(origem: l, estado: estado, produto: p, embalagem: r.embalagem, quantidade: r.quantidade, preco: r.preco);
}

/// Junta a leitura da IA com as associações aprendidas: a aprendida ganha;
/// depois a sugestão da IA com confiança alta; o resto fica por associar.
List<PropostaLinha> juntarFatura(FaturaLida f, List<AssociacaoArtigo?> associacoes, List<Produto> produtos) {
  final ativos = {for (final p in produtos.where((p) => p.ativo)) p.id: p};
  return [
    for (var i = 0; i < f.linhas.length; i++)
      () {
        final l = f.linhas[i];
        if (l.negativa) return PropostaLinha(origem: l, estado: EstadoLinhaFatura.porAssociar);
        final a = i < associacoes.length ? associacoes[i] : null;
        final aprendido = a == null ? null : ativos[a.produtoId];
        if (a != null && aprendido != null && l.quantidadeFatura != null && l.quantidadeFatura! > Decimal.zero) {
          return _proposta(l, EstadoLinhaFatura.aprendido, aprendido, a.embalagemId,
              (l.quantidadeFatura! * a.basePorUnidade).round(scale: 4));
        }
        final sugerido = ativos[l.produtoId];
        if (l.confiancaAlta && sugerido != null && l.quantidadeBase != null && l.quantidadeBase! > Decimal.zero) {
          return _proposta(l, EstadoLinhaFatura.sugerido, sugerido, l.embalagemId, l.quantidadeBase!);
        }
        return PropostaLinha(origem: l, estado: EstadoLinhaFatura.porAssociar);
      }(),
  ];
}

/// Diferença entre a soma das linhas (com IVA) e o total da fatura, quando
/// passa de 0,50 €; `null` se batem ou se não há total.
Decimal? diferencaTotais(FaturaLida f) {
  if (f.totalComIva == null) return null;
  final soma = f.linhas.fold(Decimal.zero, (s, l) => s + (l.totalComIvaCalculado ?? Decimal.zero));
  final diferenca = (soma - f.totalComIva!).abs();
  return diferenca > Decimal.parse('0.5') ? diferenca : null;
}
