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
    this.extraReceber = false,
    this.extraPratosMenus = false,
  });

  final String utilizadorId;
  final String email;
  final String? nome;

  /// Instituição atual (null se ainda não pertence a nenhuma).
  final Instituicao? instituicao;
  final Perfil? perfil;

  /// Todas as instituições de que é membro.
  final List<Instituicao> instituicoes;

  /// Extras ligados a quem é Cozinha (na Administração não contam).
  final bool extraReceber;
  final bool extraPratosMenus;

  bool get temInstituicao => instituicao != null && perfil != null;
  bool get eAdministracao => perfil == Perfil.administracao;

  /// Registar receções, ler faturas e criar produtos novos.
  bool get podeReceber => eAdministracao || (perfil == Perfil.cozinha && extraReceber);

  /// Criar, alterar, ativar e desativar pratos e menus.
  bool get podePratosMenus => eAdministracao || (perfil == Perfil.cozinha && extraPratosMenus);

  String get primeiroNome {
    final n = nome?.trim() ?? '';
    if (n.isEmpty) return '';
    return n.split(RegExp(r'\s+')).first;
  }
}
