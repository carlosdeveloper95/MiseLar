import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import '../../produtos/domain/alergenio.dart';
import '../../produtos/domain/unidade.dart';
import 'quantidade_por_pessoa.dart';
import 'tipo_prato.dart';

/// Ingrediente de um prato: quantidade por pessoa (guardada em unidade base).
class Ingrediente {
  const Ingrediente({
    required this.produtoId,
    required this.produtoNome,
    required this.unidadeBase,
    this.alergenios = const [],
    this.produtoAtivo = true,
    required this.quantidade,
    required this.unidadeIndicada,
  });

  factory Ingrediente.deMapa(Map<String, dynamic> m) {
    final p = m['produtos'] as Map<String, dynamic>;
    return Ingrediente(
      produtoId: m['produto_id'] as String,
      produtoNome: p['nome'] as String,
      unidadeBase: Unidade.daBaseDeDados(p['unidade_base'] as String),
      alergenios: [for (final a in (p['alergenios'] as List? ?? const [])) Alergenio.daBaseDeDados(a as String)],
      produtoAtivo: p['ativo'] as bool? ?? true,
      quantidade: decimalDeJson(m['quantidade'])!,
      unidadeIndicada: m['unidade_indicada'] as String,
    );
  }

  final String produtoId;
  final String produtoNome;
  final Unidade unidadeBase;
  final List<Alergenio> alergenios;
  final bool produtoAtivo;

  /// Por pessoa, em unidade base.
  final Decimal quantidade;

  /// Unidade em que foi escrita (g, kg, ml, L, un).
  final String unidadeIndicada;

  /// "80 g".
  String get porPessoa => formatarPorPessoa(quantidade, unidadeIndicada);
}

class Prato {
  const Prato({
    this.id,
    required this.nome,
    required this.tipo,
    this.ativo = true,
    this.alergenios = const [],
    this.ingredientes = const [],
  });

  static const colunas = 'id, nome, tipo, ativo, alergenios, '
      'prato_ingredientes(produto_id, quantidade::text, unidade_indicada, ordem, '
      'produtos(nome, unidade_base, alergenios, ativo))';

  factory Prato.deMapa(Map<String, dynamic> m) {
    final ingredientes = ((m['prato_ingredientes'] as List?) ?? const []).cast<Map<String, dynamic>>().toList()
      ..sort((a, b) => (a['ordem'] as int).compareTo(b['ordem'] as int));
    return Prato(
      id: m['id'] as String,
      nome: m['nome'] as String,
      tipo: TipoPrato.daBaseDeDados(m['tipo'] as String),
      ativo: m['ativo'] as bool,
      alergenios: Alergenio.ordenar([for (final a in (m['alergenios'] as List? ?? const [])) Alergenio.daBaseDeDados(a as String)]),
      ingredientes: [for (final i in ingredientes) Ingrediente.deMapa(i)],
    );
  }

  final String? id;
  final String nome;
  final TipoPrato tipo;
  final bool ativo;

  /// Calculados no servidor (união dos alergénios dos ingredientes).
  final List<Alergenio> alergenios;
  final List<Ingrediente> ingredientes;
}

/// Ingrediente tal como o utilizador o escreve no formulário.
class IngredienteEscrito {
  const IngredienteEscrito({required this.produtoId, required this.quantidade, required this.unidade});

  final String produtoId;

  /// Na unidade indicada (ex.: 80 com "g").
  final Decimal quantidade;
  final String unidade;

  Map<String, dynamic> paraJson() => {'produto_id': produtoId, 'quantidade': quantidade.toString(), 'unidade': unidade};
}

/// Parâmetros de `guardar_prato`.
Map<String, dynamic> parametrosPrato({
  String? id,
  required String nome,
  required TipoPrato tipo,
  required List<IngredienteEscrito> ingredientes,
}) =>
    {
      'p_id': id,
      'p_nome': nome.trim(),
      'p_tipo': tipo.codigo,
      'p_ingredientes': [for (final i in ingredientes) i.paraJson()],
    };
