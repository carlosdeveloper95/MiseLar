/// Caminhos da aplicação.
abstract final class Rotas {
  static const entrar = '/entrar';
  static const criarConta = '/criar-conta';
  static const recuperar = '/recuperar';
  static const aCarregar = '/a-carregar';
  static const bemVindo = '/bem-vindo';
  static const inicio = '/';
  static const definicoes = '/definicoes';
  static const equipa = '/definicoes/equipa';
  static const armazens = '/definicoes/armazens';
  static const importar = '/definicoes/importar';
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
  static const contagem = '/contagem';
  static const abate = '/abate';
  static const movimentos = '/movimentos';
  static const custos = '/custos';

  /// Contagem de um armazém (vinda de um alerta de falta).
  static String contagemDe(String armazemId) => '$contagem?armazem=$armazemId';

  /// Abate de um lote (vindo de um alerta ou do stock).
  static String abateDe({required String armazemId, required String loteId}) =>
      '$abate?armazem=$armazemId&lote=$loteId';

  /// Rotas que se podem ver sem sessão iniciada.
  static const publicas = {entrar, criarConta, recuperar};

  /// Rotas só para o perfil administracao (o servidor também o impõe).
  static const soAdministracao = {equipa, importar};

  /// Rotas de quem pode receber mercadoria (Administração ou extra "Receber mercadoria").
  static const soQuemRecebe = {rececao, rececoes, produtoNovo};

  /// Rotas de quem pode alterar pratos e menus (Administração ou extra "Pratos e menus").
  static const soPratosMenus = {pratoNovo, menuNovo};
}
