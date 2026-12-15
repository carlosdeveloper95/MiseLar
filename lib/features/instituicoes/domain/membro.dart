import 'perfil.dart';

class Membro {
  const Membro({
    required this.utilizadorId,
    required this.email,
    this.nome,
    required this.perfil,
    this.podeReceber = false,
    this.podePratosMenus = false,
    this.ultimoAcessoEm,
  });

  /// Linha de `membros` com o `utilizadores` embebido.
  factory Membro.deMapa(Map<String, dynamic> m) {
    final u = (m['utilizadores'] as Map<String, dynamic>?) ?? const {};
    final acesso = u['ultimo_acesso_em'] as String?;
    return Membro(
      utilizadorId: m['utilizador_id'] as String,
      email: (u['email'] as String?) ?? '',
      nome: u['nome'] as String?,
      perfil: Perfil.daBaseDeDados(m['perfil'] as String),
      podeReceber: (m['pode_receber'] as bool?) ?? false,
      podePratosMenus: (m['pode_pratos_menus'] as bool?) ?? false,
      ultimoAcessoEm: acesso == null ? null : DateTime.parse(acesso),
    );
  }

  final String utilizadorId;
  final String email;
  final String? nome;
  final Perfil perfil;

  /// Extras (só contam no perfil cozinha).
  final bool podeReceber;
  final bool podePratosMenus;

  final DateTime? ultimoAcessoEm;

  String get nomeVisivel => (nome == null || nome!.trim().isEmpty) ? email : nome!;
}

class Convite {
  const Convite({
    required this.id,
    required this.email,
    required this.perfil,
    required this.criadoEm,
    this.podeReceber = false,
    this.podePratosMenus = false,
  });

  factory Convite.deMapa(Map<String, dynamic> m) => Convite(
    id: m['id'] as String,
    email: m['email'] as String,
    perfil: Perfil.daBaseDeDados(m['perfil'] as String),
    criadoEm: DateTime.parse(m['criado_em'] as String),
    podeReceber: (m['pode_receber'] as bool?) ?? false,
    podePratosMenus: (m['pode_pratos_menus'] as bool?) ?? false,
  );

  final String id;
  final String email;
  final Perfil perfil;
  final DateTime criadoEm;
  final bool podeReceber;
  final bool podePratosMenus;
}

/// Os extras ligados, pelos nomes que aparecem na app.
List<String> rotulosExtras({required Perfil perfil, required bool receber, required bool pratosMenus}) => [
  if (perfil == Perfil.cozinha && receber) 'Receber mercadoria',
  if (perfil == Perfil.cozinha && pratosMenus) 'Pratos e menus',
];
