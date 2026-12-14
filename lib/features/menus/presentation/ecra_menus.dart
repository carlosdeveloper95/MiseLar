import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/texto.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../pratos/domain/prato.dart';
import '../../pratos/presentation/pratos_providers.dart';
import '../../produtos/presentation/etiquetas_alergenios.dart';
import '../domain/menu.dart';
import 'menus_providers.dart';

class EcraMenus extends ConsumerStatefulWidget {
  const EcraMenus({super.key});

  @override
  ConsumerState<EcraMenus> createState() => _EcraMenusState();
}

class _EcraMenusState extends ConsumerState<EcraMenus> {
  final _pesquisa = TextEditingController();
  var _desativados = false;

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  void _recarregar() {
    ref.invalidate(menusProvider);
    ref.invalidate(pratosProvider);
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(sessaoProvider).value?.eAdministracao ?? false;
    final menus = ref.watch(menusProvider);
    final pratos = ref.watch(pratosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Menus')),
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Rotas.menuNovo),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo menu'),
            )
          : null,
      body: switch ((menus, pratos)) {
        (AsyncError(:final error), _) || (_, AsyncError(:final error)) =>
          EstadoErro(erro: error, aoTentarOutraVez: _recarregar),
        (AsyncData(value: final todos), AsyncData(value: final listaPratos)) => _lista(admin, todos, listaPratos),
        _ => const EstadoCarregamento(),
      },
    );
  }

  Widget _lista(bool admin, List<Menu> todos, List<Prato> listaPratos) {
    if (todos.isEmpty) {
      return EstadoVazio(
        icone: Icons.menu_book_outlined,
        titulo: 'Ainda não há menus',
        texto: admin
            ? 'Um menu junta pratos: ex. "Menu normal", "Dieta mole", "Diabético".'
            : 'A administração ainda não criou menus.',
      );
    }
    final porId = {for (final p in listaPratos) p.id!: p};
    String nomesPratos(Menu m) => m.pratoIds.map((id) => porId[id]?.nome).nonNulls.join(' · ');
    final visiveis = todos
        .where((m) => _desativados || m.ativo)
        .where((m) => contemTermo('${m.nome} ${nomesPratos(m)}', _pesquisa.text))
        .toList();
    final nDesativados = todos.where((m) => !m.ativo).length;
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () async {
        _recarregar();
        await ref.read(menusProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Conteudo(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _pesquisa,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Procurar menu ou prato',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                if (nDesativados > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: FilterChip(
                        label: Text('Mostrar desativados ($nDesativados)'),
                        selected: _desativados,
                        onSelected: (v) => setState(() => _desativados = v),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (visiveis.isEmpty)
                  const EstadoVazio(
                    icone: Icons.search_off_rounded,
                    titulo: 'Nenhum menu encontrado',
                    texto: 'Experimente escrever só parte do nome.',
                  ),
                for (final m in visiveis)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: () => context.push(Rotas.menu(m.id!)),
                      title: Text(m.nome, style: m.ativo ? null : const TextStyle(color: Cores.tintaSuave)),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!m.ativo) const Text('Desativado'),
                          Text(nomesPratos(m), style: t.bodyMedium),
                          const SizedBox(height: 6),
                          EtiquetasAlergenios(m.alergenios),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
