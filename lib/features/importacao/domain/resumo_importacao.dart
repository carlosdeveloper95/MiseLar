import 'catalogo_lido.dart';

/// Resposta de `importar_catalogo`: quantos se criam e atualizam em cada folha,
/// os erros por linha, se ficou gravado e o stock que entra (lotes, armazéns e os
/// armazéns que já tinham stock, porque a importação soma).
class ResumoImportacao {
  const ResumoImportacao({
    required this.contagens,
    required this.erros,
    required this.gravado,
    this.stock = (lotes: 0, armazens: 0),
    this.armazensComStock = const [],
  });

  factory ResumoImportacao.fromJson(Map<String, dynamic> j) {
    ({int criar, int atualizar}) contagem(String chave) {
      final c = j[chave] as Map<String, dynamic>? ?? const {};
      return (criar: (c['criar'] as num?)?.toInt() ?? 0, atualizar: (c['atualizar'] as num?)?.toInt() ?? 0);
    }

    final stock = j['stock'] as Map<String, dynamic>? ?? const {};
    return ResumoImportacao(
      contagens: {for (final chave in chaves) chave: contagem(chave)},
      erros: [
        for (final e in j['erros'] as List? ?? const []) ErroImportacao.fromJson(e as Map<String, dynamic>),
      ],
      gravado: j['gravado'] as bool? ?? false,
      stock: (lotes: (stock['lotes'] as num?)?.toInt() ?? 0, armazens: (stock['armazens'] as num?)?.toInt() ?? 0),
      armazensComStock: [for (final a in stock['com_stock'] as List? ?? const []) '$a'],
    );
  }

  /// As folhas, pela ordem em que se mostram.
  static const chaves = ['armazens', 'produtos', 'pratos', 'menus'];

  final Map<String, ({int criar, int atualizar})> contagens;
  final List<ErroImportacao> erros;
  final bool gravado;
  final ({int lotes, int armazens}) stock;
  final List<String> armazensComStock;
}
