import 'perfil.dart';

class Membro {
  const Membro({required this.utilizadorId, required this.email, this.nome, required this.perfil});

  /// Linha de `membros` com o `utilizadores` embebido.
  factory Membro.deMapa(Map<String, dynamic> m) {
    final u = (m['utilizadores'] as Map<String, dynamic>?) ?? const {};
    return Membro(
      utilizadorId: m['utilizador_id'] as String,
      email: (u['email'] as String?) ?? '',
      nome: u['nome'] as String?,
      perfil: Perfil.daBaseDeDados(m['perfil'] as String),
    );
  }

  final String utilizadorId;
  final String email;
  final String? nome;
  final Perfil perfil;

  String get nomeVisivel => (nome == null || nome!.trim().isEmpty) ? email : nome!;
}

class Convite {
  const Convite({required this.id, required this.email, required this.perfil, required this.criadoEm});

  factory Convite.deMapa(Map<String, dynamic> m) => Convite(
        id: m['id'] as String,
        email: m['email'] as String,
        perfil: Perfil.daBaseDeDados(m['perfil'] as String),
        criadoEm: DateTime.parse(m['criado_em'] as String),
      );

  final String id;
  final String email;
  final Perfil perfil;
  final DateTime criadoEm;
}
