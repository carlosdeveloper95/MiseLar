import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';

/// Ecrã inicial. Na fase 7 passa a mostrar os alertas de validade e de stock;
/// as fases seguintes acrescentam as ações (receber, transferir, servir…).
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
