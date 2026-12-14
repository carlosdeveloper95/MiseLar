import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import 'alergenio.dart';
import 'unidade.dart';

class Embalagem {
  const Embalagem({this.id, required this.designacao, required this.fator, this.ativa = true});

  factory Embalagem.deMapa(Map<String, dynamic> m) => Embalagem(
        id: m['id'] as String,
        designacao: m['designacao'] as String,
        fator: decimalDeJson(m['fator'])!,
        ativa: m['ativa'] as bool,
      );

  /// null numa embalagem nova, ainda não guardada.
  final String? id;
  final String designacao;

  /// Quantas unidades base tem a embalagem.
  final Decimal fator;
  final bool ativa;

  Map<String, dynamic> paraJson() => {
        if (id != null) 'id': id,
        'designacao': designacao.trim(),
        'fator': fator.toString(),
      };
}

class Produto {
  const Produto({
    this.id,
    required this.nome,
    this.categoria,
    required this.unidadeBase,
    this.stockMinimo,
    this.alergenios = const [],
    this.ativo = true,
    this.embalagens = const [],
  });

  /// Colunas a pedir à API (numéricos como texto).
  static const colunas =
      'id, nome, categoria, unidade_base, stock_minimo::text, alergenios, ativo, '
      'embalagens(id, designacao, fator::text, ativa)';

  factory Produto.deMapa(Map<String, dynamic> m) {
    final embalagens = ((m['embalagens'] as List?) ?? const [])
        .map((e) => Embalagem.deMapa(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.fator.compareTo(b.fator));
    return Produto(
      id: m['id'] as String,
      nome: m['nome'] as String,
      categoria: m['categoria'] as String?,
      unidadeBase: Unidade.daBaseDeDados(m['unidade_base'] as String),
      stockMinimo: decimalDeJson(m['stock_minimo']),
      alergenios: Alergenio.ordenar(((m['alergenios'] as List?) ?? const []).map((a) => Alergenio.daBaseDeDados(a as String))),
      ativo: m['ativo'] as bool,
      embalagens: embalagens,
    );
  }

  final String? id;
  final String nome;
  final String? categoria;
  final Unidade unidadeBase;
  final Decimal? stockMinimo;
  final List<Alergenio> alergenios;
  final bool ativo;

  /// Todas, incluindo as desativadas.
  final List<Embalagem> embalagens;

  List<Embalagem> get embalagensAtivas => embalagens.where((e) => e.ativa).toList();

  /// Parâmetros da função `guardar_produto`.
  Map<String, dynamic> paraParametros() => {
        'p_id': id,
        'p_nome': nome.trim(),
        'p_categoria': (categoria == null || categoria!.trim().isEmpty) ? null : categoria!.trim(),
        'p_unidade_base': unidadeBase.codigo,
        'p_stock_minimo': stockMinimo?.toString(),
        'p_alergenios': Alergenio.ordenar(alergenios).map((a) => a.codigo).toList(),
        'p_embalagens': embalagensAtivas.map((e) => e.paraJson()).toList(),
      };
}
