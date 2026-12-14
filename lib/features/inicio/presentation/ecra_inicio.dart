import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/widgets/atalho.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';

/// Ecrã inicial: atalhos para as tarefas e, na fase 7, os alertas de
/// validade e de stock.
class EcraInicio extends ConsumerWidget {
  const EcraInicio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessao = ref.watch(sessaoProvider).value;
    if (sessao == null || !sessao.temInstituicao) return const Scaffold();
    final t = Theme.of(context).textTheme;
    final agora = DateTime.now();
    final nome = sessao.primeiroNome;

    return Scaffold(
      appBar: AppBar(
        title: Text(sessao.instituicao!.nome),
        actions: [
          IconButton(
            tooltip: 'Definições',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Rotas.definicoes),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(sessaoProvider.notifier).recarregar(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Conteudo(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nome.isEmpty ? cumprimento(agora) : '${cumprimento(agora)}, $nome',
                            style: t.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _primeiraMaiuscula(formatarDataExtenso(agora)),
                            style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
                          ),
                        ],
                      ),
                    ),
                    const TituloSecao('Tarefas'),
                    GrelhaAtalhos(
                      atalhos: [
                        Atalho(
                          icone: Icons.restaurant_rounded,
                          titulo: 'Servir refeição',
                          subtitulo: 'Sai da cozinha',
                          aoTocar: () => context.push(Rotas.refeicao),
                        ),
                        if (sessao.eAdministracao)
                          Atalho(
                            icone: Icons.local_shipping_outlined,
                            titulo: 'Receber mercadoria',
                            subtitulo: 'Compras e donativos',
                            aoTocar: () => context.push(Rotas.rececao),
                          ),
                        Atalho(
                          icone: Icons.swap_horiz_rounded,
                          titulo: 'Transferir',
                          subtitulo: 'Entre armazéns',
                          aoTocar: () => context.push(Rotas.transferencia),
                        ),
                        Atalho(
                          icone: Icons.inventory_outlined,
                          titulo: 'Stock',
                          subtitulo: 'O que há e onde',
                          aoTocar: () => context.push(Rotas.stock),
                        ),
                      ],
                    ),
                    const TituloSecao('Catálogo'),
                    GrelhaAtalhos(
                      atalhos: [
                        Atalho(
                          icone: Icons.inventory_2_outlined,
                          titulo: 'Produtos',
                          subtitulo: 'Embalagens e alergénios',
                          aoTocar: () => context.push(Rotas.produtos),
                        ),
                        Atalho(
                          icone: Icons.restaurant_menu_rounded,
                          titulo: 'Pratos',
                          subtitulo: 'Ingredientes por pessoa',
                          aoTocar: () => context.push(Rotas.pratos),
                        ),
                        Atalho(
                          icone: Icons.menu_book_outlined,
                          titulo: 'Menus',
                          subtitulo: 'Pratos e alergénios',
                          aoTocar: () => context.push(Rotas.menus),
                        ),
                        Atalho(
                          icone: Icons.warehouse_outlined,
                          titulo: 'Armazéns',
                          subtitulo: 'Onde se guarda o stock',
                          aoTocar: () => context.push(Rotas.armazens),
                        ),
                      ],
                    ),
                    const TituloSecao('Alertas'),
                    const Card(
                      child: EstadoVazio(
                        icone: Icons.check_circle_outline_rounded,
                        titulo: 'Sem alertas',
                        texto: 'Aqui aparecem os produtos a caducar, fora de validade, '
                            'abaixo do mínimo ou em falta.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _primeiraMaiuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
