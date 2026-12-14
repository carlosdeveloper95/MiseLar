/// Caminhos da aplicação.
abstract final class Rotas {
  static const entrar = '/entrar';
  static const criarConta = '/criar-conta';
  static const aCarregar = '/a-carregar';
  static const bemVindo = '/bem-vindo';
  static const inicio = '/';
  static const definicoes = '/definicoes';
  static const equipa = '/definicoes/equipa';
  static const armazens = '/definicoes/armazens';
  static const produtos = '/produtos';
  static const produtoNovo = '/produtos/novo';
  static String produto(String id) => '/produtos/$id';
  static const rececao = '/rececao';
  static const rececoes = '/rececao/historico';
  static const stock = '/stock';
  static const transferencia = '/transferencia';
  static const transferencias = '/transferencia/historico';
  static const refeicao = '/refeicao';
  static const refeicoes = '/refeicao/historico';
  static const pratos = '/pratos';
  static const pratoNovo = '/pratos/novo';
  static String prato(String id) => '/pratos/$id';
  static const menus = '/menus';
  static const menuNovo = '/menus/novo';
  static String menu(String id) => '/menus/$id';

  /// Rotas que se podem ver sem sessão iniciada.
  static const publicas = {entrar, criarConta};

  /// Rotas só para o perfil administracao (o servidor também o impõe).
  static const soAdministracao = {equipa, produtoNovo, rececao, rececoes, pratoNovo, menuNovo};
}
