import '../../produtos/domain/alergenio.dart';

class Menu {
  const Menu({this.id, required this.nome, this.ativo = true, this.alergenios = const [], this.pratoIds = const []});

  static const colunas = 'id, nome, ativo, alergenios, menu_pratos(prato_id, ordem)';

  factory Menu.deMapa(Map<String, dynamic> m) {
    final pratos = ((m['menu_pratos'] as List?) ?? const []).cast<Map<String, dynamic>>().toList()
      ..sort((a, b) => (a['ordem'] as int).compareTo(b['ordem'] as int));
    return Menu(
      id: m['id'] as String,
      nome: m['nome'] as String,
      ativo: m['ativo'] as bool,
      alergenios: Alergenio.ordenar([for (final a in (m['alergenios'] as List? ?? const [])) Alergenio.daBaseDeDados(a as String)]),
      pratoIds: [for (final p in pratos) p['prato_id'] as String],
    );
  }

  final String? id;
  final String nome;
  final bool ativo;

  /// Calculados no servidor (união dos alergénios dos pratos).
  final List<Alergenio> alergenios;

  /// Pela ordem do menu.
  final List<String> pratoIds;
}
