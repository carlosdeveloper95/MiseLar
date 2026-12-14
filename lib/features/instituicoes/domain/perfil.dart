/// Perfis de acesso (iguais ao enum `perfil` da base de dados).
enum Perfil {
  administracao('Administração', 'Tudo, incluindo produtos, pratos, menus, definições e equipa.'),
  cozinha('Cozinha', 'Servir refeições, transferências, contagens, abates e consultas.');

  const Perfil(this.rotulo, this.descricao);

  final String rotulo;
  final String descricao;

  static Perfil daBaseDeDados(String valor) =>
      Perfil.values.firstWhere((p) => p.name == valor, orElse: () => throw ArgumentError('Perfil desconhecido: $valor'));
}
