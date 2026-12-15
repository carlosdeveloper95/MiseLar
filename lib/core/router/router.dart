import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/abate/presentation/ecra_abate.dart';
import '../../features/armazens/presentation/ecra_armazens.dart';
import '../../features/autenticacao/presentation/ecra_criar_conta.dart';
import '../../features/autenticacao/presentation/ecra_entrar.dart';
import '../../features/autenticacao/presentation/ecra_recuperar.dart';
import '../../features/contagem/presentation/ecra_contagem.dart';
import '../../features/custos/presentation/ecra_custos.dart';
import '../../features/inicio/presentation/ecra_inicio.dart';
import '../../features/importacao/presentation/ecra_importar.dart';
import '../../features/instituicoes/domain/sessao.dart';
import '../../features/instituicoes/presentation/ecra_a_carregar.dart';
import '../../features/instituicoes/presentation/ecra_bem_vindo.dart';
import '../../features/instituicoes/presentation/ecra_definicoes.dart';
import '../../features/instituicoes/presentation/ecra_equipa.dart';
import '../../features/instituicoes/presentation/sessao_provider.dart';
import '../../features/menus/presentation/ecra_menu.dart';
import '../../features/menus/presentation/ecra_menus.dart';
import '../../features/movimentos/presentation/ecra_movimentos.dart';
import '../../features/pratos/presentation/ecra_prato.dart';
import '../../features/pratos/presentation/ecra_pratos.dart';
import '../../features/produtos/presentation/ecra_produto.dart';
import '../../features/produtos/presentation/ecra_produtos.dart';
import '../../features/rececao/presentation/ecra_rececao.dart';
import '../../features/rececao/presentation/ecra_rececoes.dart';
import '../../features/refeicoes/presentation/ecra_refeicoes.dart';
import '../../features/refeicoes/presentation/ecra_servir_refeicao.dart';
import '../../features/stock/presentation/ecra_stock.dart';
import '../../features/transferencias/presentation/ecra_transferencia.dart';
import '../../features/transferencias/presentation/ecra_transferencias.dart';
import '../supabase/supabase_providers.dart';
import 'rotas.dart';

/// Decide para onde ir conforme a sessão. Função pura, testada à parte.
String? redirecionar({
  required String local,
  required bool autenticado,
  required AsyncValue<Sessao?> sessao,
}) {
  if (!autenticado) return Rotas.publicas.contains(local) ? null : Rotas.entrar;
  // O código de recuperação inicia a sessão antes de a palavra-passe mudar: o ecrã
  // Recuperar fica aberto para mostrar um erro nesse passo, e sai sozinho no fim.
  if (local == Rotas.recuperar) return null;

  final s = sessao.value;
  if (s == null) {
    // A carregar pela primeira vez, ou falhou: o ecrã "a carregar" trata disso.
    return local == Rotas.aCarregar ? null : Rotas.aCarregar;
  }

  if (!s.temInstituicao) return local == Rotas.bemVindo ? null : Rotas.bemVindo;

  if (Rotas.publicas.contains(local) || local == Rotas.aCarregar || local == Rotas.bemVindo) {
    return Rotas.inicio;
  }
  if (Rotas.soAdministracao.contains(local) && !s.eAdministracao) return Rotas.inicio;
  if (Rotas.soQuemRecebe.contains(local) && !s.podeReceber) return Rotas.inicio;
  if (Rotas.soPratosMenus.contains(local) && !s.podePratosMenus) return Rotas.inicio;
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final atualizar = ValueNotifier<int>(0);
  ref.listen(utilizadorIdProvider, (_, _) => atualizar.value++);
  ref.listen(sessaoProvider, (_, _) => atualizar.value++);

  final router = GoRouter(
    initialLocation: Rotas.inicio,
    refreshListenable: atualizar,
    redirect: (context, state) => redirecionar(
      local: state.matchedLocation,
      autenticado: ref.read(utilizadorIdProvider) != null,
      sessao: ref.read(sessaoProvider),
    ),
    routes: [
      GoRoute(path: Rotas.entrar, builder: (_, _) => const EcraEntrar()),
      GoRoute(path: Rotas.criarConta, builder: (_, _) => const EcraCriarConta()),
      GoRoute(path: Rotas.recuperar, builder: (_, _) => const EcraRecuperar()),
      GoRoute(path: Rotas.aCarregar, builder: (_, _) => const EcraACarregar()),
      GoRoute(path: Rotas.bemVindo, builder: (_, _) => const EcraBemVindo()),
      GoRoute(
        path: Rotas.inicio,
        builder: (_, _) => const EcraInicio(),
        routes: [
          GoRoute(
            path: 'definicoes',
            builder: (_, _) => const EcraDefinicoes(),
            routes: [
              GoRoute(path: 'equipa', builder: (_, _) => const EcraEquipa()),
              GoRoute(path: 'armazens', builder: (_, _) => const EcraArmazens()),
              GoRoute(path: 'importar', builder: (_, _) => const EcraImportar()),
            ],
          ),
          GoRoute(
            path: 'produtos',
            builder: (_, _) => const EcraProdutos(),
            routes: [
              GoRoute(path: 'novo', builder: (_, _) => const EcraProduto()),
              GoRoute(path: ':id', builder: (_, estado) => EcraProduto(produtoId: estado.pathParameters['id'])),
            ],
          ),
          GoRoute(
            path: 'rececao',
            builder: (_, _) => const EcraRececao(),
            routes: [GoRoute(path: 'historico', builder: (_, _) => const EcraRececoes())],
          ),
          GoRoute(path: 'stock', builder: (_, _) => const EcraStock()),
          GoRoute(
            path: 'transferencia',
            builder: (_, _) => const EcraTransferencia(),
            routes: [GoRoute(path: 'historico', builder: (_, _) => const EcraTransferencias())],
          ),
          GoRoute(
            path: 'refeicao',
            builder: (_, _) => const EcraServirRefeicao(),
            routes: [GoRoute(path: 'historico', builder: (_, _) => const EcraRefeicoes())],
          ),
          GoRoute(
            path: 'contagem',
            builder: (_, estado) => EcraContagem(armazemId: estado.uri.queryParameters['armazem']),
          ),
          GoRoute(
            path: 'abate',
            builder: (_, estado) => EcraAbate(
              armazemId: estado.uri.queryParameters['armazem'],
              loteId: estado.uri.queryParameters['lote'],
            ),
          ),
          GoRoute(path: 'movimentos', builder: (_, _) => const EcraMovimentos()),
          GoRoute(path: 'custos', builder: (_, _) => const EcraCustos()),
          GoRoute(
            path: 'pratos',
            builder: (_, _) => const EcraPratos(),
            routes: [
              GoRoute(path: 'novo', builder: (_, _) => const EcraPrato()),
              GoRoute(path: ':id', builder: (_, estado) => EcraPrato(pratoId: estado.pathParameters['id'])),
            ],
          ),
          GoRoute(
            path: 'menus',
            builder: (_, _) => const EcraMenus(),
            routes: [
              GoRoute(path: 'novo', builder: (_, _) => const EcraMenu()),
              GoRoute(path: ':id', builder: (_, estado) => EcraMenu(menuId: estado.pathParameters['id'])),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    atualizar.dispose();
  });
  return router;
});
