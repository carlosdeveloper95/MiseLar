import 'package:decimal/decimal.dart';

import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../produtos/domain/produto.dart';

enum OrigemRececao {
  compra('compra', 'Compra', 'Fornecedor'),
  donativo('donativo', 'Donativo', 'Doador');

  const OrigemRececao(this.codigo, this.rotulo, this.rotuloEntidade);

  final String codigo;
  final String rotulo;

  /// "Fornecedor" ou "Doador".
  final String rotuloEntidade;

  static OrigemRececao daBaseDeDados(String c) => OrigemRececao.values.firstWhere((o) => o.codigo == c);
}

/// Uma linha da receção, tal como o utilizador a preenche.
class LinhaRececao {
  const LinhaRececao({
    required this.produto,
    this.embalagem,
    required this.quantidade,
    this.loteCodigo,
    this.validade,
    this.precoEmbalagem,
    this.artigoCodigo,
    this.artigoDescricao,
    this.artigoUnidade,
    this.quantidadeFatura,
  });

  final Produto produto;

  /// null = a granel, na unidade base.
  final Embalagem? embalagem;

  /// Número de embalagens (ou quantidade na unidade base, a granel).
  final Decimal quantidade;
  final String? loteCodigo;
  final DateTime? validade;
  final Decimal? precoEmbalagem;

  /// Artigo tal como vem na fatura lida (para a app aprender a associação).
  final String? artigoCodigo;
  final String? artigoDescricao;
  final String? artigoUnidade;
  final Decimal? quantidadeFatura;

  Decimal get fator => embalagem?.fator ?? Decimal.one;

  /// Quantidade que entra em stock, em unidade base.
  Decimal get quantidadeBase => (quantidade * fator).round(scale: 4);

  String get designacaoEmbalagem => embalagem?.designacao ?? '${produto.unidadeBase.codigo} (a granel)';

  /// "6 × Pacote 1 kg = 6 kg" ou "2,5 kg a granel".
  String get resumo {
    final u = produto.unidadeBase.codigo;
    if (embalagem == null) return '${formatarDecimal(quantidade)} $u a granel';
    return '${formatarDecimal(quantidade)} × ${embalagem!.designacao} = ${formatarDecimal(quantidadeBase)} $u';
  }

  Map<String, dynamic> paraJson() => {
        'produto_id': produto.id,
        'embalagem_id': embalagem?.id,
        'quantidade': quantidade.toString(),
        if (loteCodigo != null && loteCodigo!.trim().isNotEmpty) 'lote_codigo': loteCodigo!.trim(),
        if (validade != null) 'validade': dataIso(validade!),
        if (precoEmbalagem != null) 'preco_embalagem': precoEmbalagem.toString(),
        if (artigoCodigo != null) 'artigo_codigo': artigoCodigo,
        if (artigoDescricao != null) 'artigo_descricao': artigoDescricao,
        if (artigoUnidade != null) 'artigo_unidade': artigoUnidade,
        if (quantidadeFatura != null) 'quantidade_fatura': quantidadeFatura.toString(),
      };
}

/// Receção já registada (para o histórico).
class RececaoRegistada {
  const RececaoRegistada({
    required this.documentoId,
    required this.data,
    required this.origem,
    this.fornecedor,
    required this.armazem,
    required this.registadaPor,
    required this.anulada,
    required this.linhas,
  });

  /// Colunas a pedir a partir de `documentos` (tipo = rececao).
  static const colunas = 'id, data, anulado_por_id, utilizadores(nome, email), '
      'rececoes!inner(origem, fornecedor, armazens(nome), '
      'rececao_linhas(embalagem_id, designacao_embalagem, fator::text, quantidade_embalagens::text, preco_embalagem::text, '
      'produtos(nome, unidade_base), lotes(codigo, validade)))';

  factory RececaoRegistada.deMapa(Map<String, dynamic> doc) {
    final r0 = doc['rececoes'];
    final r = (r0 is List ? r0.first : r0) as Map<String, dynamic>;
    final u = doc['utilizadores'] as Map<String, dynamic>?;
    final nome = (u?['nome'] as String?)?.trim();
    return RececaoRegistada(
      documentoId: doc['id'] as String,
      data: DateTime.parse(doc['data'] as String),
      origem: OrigemRececao.daBaseDeDados(r['origem'] as String),
      fornecedor: r['fornecedor'] as String?,
      armazem: (r['armazens'] as Map<String, dynamic>?)?['nome'] as String? ?? '',
      registadaPor: (nome == null || nome.isEmpty) ? (u?['email'] as String? ?? '') : nome,
      anulada: doc['anulado_por_id'] != null,
      linhas: [
        for (final l in (r['rececao_linhas'] as List? ?? const []))
          LinhaRececaoRegistada.deMapa(l as Map<String, dynamic>),
      ],
    );
  }

  final String documentoId;
  final DateTime data;
  final OrigemRececao origem;
  final String? fornecedor;
  final String armazem;
  final String registadaPor;
  final bool anulada;
  final List<LinhaRececaoRegistada> linhas;

  bool get temPrecos => linhas.any((l) => l.precoEmbalagem != null);

  Decimal get total =>
      linhas.fold(Decimal.zero, (s, l) => s + (l.precoEmbalagem == null ? Decimal.zero : l.precoEmbalagem! * l.quantidadeEmbalagens));
}

class LinhaRececaoRegistada {
  const LinhaRececaoRegistada({
    required this.produto,
    required this.unidade,
    this.aGranel = false,
    required this.designacaoEmbalagem,
    required this.fator,
    required this.quantidadeEmbalagens,
    this.precoEmbalagem,
    required this.loteCodigo,
    this.validade,
  });

  factory LinhaRececaoRegistada.deMapa(Map<String, dynamic> m) {
    final p = m['produtos'] as Map<String, dynamic>;
    final l = m['lotes'] as Map<String, dynamic>;
    return LinhaRececaoRegistada(
      produto: p['nome'] as String,
      unidade: p['unidade_base'] as String,
      aGranel: m['embalagem_id'] == null,
      designacaoEmbalagem: m['designacao_embalagem'] as String,
      fator: decimalDeJson(m['fator'])!,
      quantidadeEmbalagens: decimalDeJson(m['quantidade_embalagens'])!,
      precoEmbalagem: decimalDeJson(m['preco_embalagem']),
      loteCodigo: l['codigo'] as String,
      validade: l['validade'] == null ? null : DateTime.parse(l['validade'] as String),
    );
  }

  final String produto;
  final String unidade;
  final bool aGranel;
  final String designacaoEmbalagem;
  final Decimal fator;
  final Decimal quantidadeEmbalagens;
  final Decimal? precoEmbalagem;
  final String loteCodigo;
  final DateTime? validade;

  Decimal get quantidadeBase => (quantidadeEmbalagens * fator).round(scale: 4);

  /// "6 × Pacote 1 kg = 6 kg" ou "2,5 kg a granel".
  String get resumo => aGranel
      ? '${formatarDecimal(quantidadeBase)} $unidade a granel'
      : '${formatarDecimal(quantidadeEmbalagens)} × $designacaoEmbalagem = ${formatarDecimal(quantidadeBase)} $unidade';
}
