/// Caminhos da aplicação.
abstract final class Rotas {
  static const entrar = '/entrar';
  static const criarConta = '/criar-conta';
  static const aCarregar = '/a-carregar';
  static const bemVindo = '/bem-vindo';
  static const inicio = '/';
  static const definicoes = '/definicoes';
  static const equipa = '/definicoes/equipa';

  /// Rotas que se podem ver sem sessão iniciada.
  static const publicas = {entrar, criarConta};

  /// Rotas só para o perfil administracao (o servidor também o impõe).
  static const soAdministracao = {equipa};
}
