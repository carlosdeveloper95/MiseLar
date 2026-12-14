import 'instituicao.dart';
import 'perfil.dart';

/// Quem está a usar a app e em que instituição.
class Sessao {
  const Sessao({
    required this.utilizadorId,
    required this.email,
    this.nome,
    this.instituicao,
    this.perfil,
    this.instituicoes = const [],
  });

  final String utilizadorId;
  final String email;
  final String? nome;

  /// Instituição atual (null se ainda não pertence a nenhuma).
  final Instituicao? instituicao;
  final Perfil? perfil;

  /// Todas as instituições de que é membro.
  final List<Instituicao> instituicoes;

  bool get temInstituicao => instituicao != null && perfil != null;
  bool get eAdministracao => perfil == Perfil.administracao;

  String get primeiroNome {
    final n = nome?.trim() ?? '';
    if (n.isEmpty) return '';
    return n.split(RegExp(r'\s+')).first;
  }
}
