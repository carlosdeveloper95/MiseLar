import 'catalogo_lido.dart';

/// Resposta de `importar_catalogo`: quantos se criam e atualizam em cada folha,
/// os erros por linha e se ficou gravado.
class ResumoImportacao {
  const ResumoImportacao({required this.contagens, required this.erros, required this.gravado});

  factory ResumoImportacao.fromJson(Map<String, dynamic> j) {
    ({int criar, int atualizar}) contagem(String chave) {
      final c = j[chave] as Map<String, dynamic>? ?? const {};
      return (criar: (c['criar'] as num?)?.toInt() ?? 0, atualizar: (c['atualizar'] as num?)?.toInt() ?? 0);
    }

    return ResumoImportacao(
      contagens: {for (final chave in chaves) chave: contagem(chave)},
      erros: [
        for (final e in j['erros'] as List? ?? const []) ErroImportacao.fromJson(e as Map<String, dynamic>),
      ],
      gravado: j['gravado'] as bool? ?? false,
    );
  }

  /// As folhas, pela ordem em que se mostram.
  static const chaves = ['armazens', 'produtos', 'pratos', 'menus'];

  final Map<String, ({int criar, int atualizar})> contagens;
  final List<ErroImportacao> erros;
  final bool gravado;
}
