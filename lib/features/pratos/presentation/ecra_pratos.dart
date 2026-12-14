import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/texto.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../produtos/presentation/etiquetas_alergenios.dart';
import '../domain/prato.dart';
import '../domain/tipo_prato.dart';
import 'pratos_providers.dart';

/// Filtra (nome ou ingrediente) e agrupa por tipo, pela ordem Sopa, Prato, Sobremesa, Outro.
Map<TipoPrato, List<Prato>> agruparPratos(List<Prato> pratos, {String pesquisa = '', bool desativados = false}) {
  final grupos = <TipoPrato, List<Prato>>{};
  for (final tipo in TipoPrato.values) {
    final lista = pratos
        .where((p) => p.tipo == tipo && (desativados || p.ativo))
        .where((p) => contemTermo('${p.nome} ${p.ingredientes.map((i) => i.produtoNome).join(' ')}', pesquisa))
        .toList()
      ..sort((a, b) => semAcentos(a.nome.toLowerCase()).compareTo(semAcentos(b.nome.toLowerCase())));
    if (lista.isNotEmpty) grupos[tipo] = lista;
  }
  return grupos;
}

class EcraPratos extends ConsumerStatefulWidget {
  const EcraPratos({super.key});

  @override
  ConsumerState<EcraPratos> createState() => _EcraPratosState();
}

class _EcraPratosState extends ConsumerState<EcraPratos> {
  final _pesquisa = TextEditingController();
  var _desativados = false;

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(sessaoProvider).value?.eAdministracao ?? false;
    final pratos = ref.watch(pratosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pratos')),
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Rotas.pratoNovo),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo prato'),
            )
          : null,
      body: pratos.when(
        loading: () => const EstadoCarregamento(),
        error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(pratosProvider)),
        data: (todos) {
          if (todos.isEmpty) {
            return EstadoVazio(
              icone: Icons.restaurant_menu_rounded,
              titulo: 'Ainda não há pratos',
              texto: admin
                  ? 'Crie as fichas técnicas: ingredientes e quantidade por pessoa.'
                  : 'A administração ainda não criou pratos.',
            );
          }
          final grupos = agruparPratos(todos, pesquisa: _pesquisa.text, desativados: _desativados);
          final nDesativados = todos.where((p) => !p.ativo).length;
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(pratosProvider);
              await ref.read(pratosProvider.future);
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
                          hintText: 'Procurar prato ou ingrediente',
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
                      if (grupos.isEmpty)
                        const EstadoVazio(
                          icone: Icons.search_off_rounded,
                          titulo: 'Nenhum prato encontrado',
                          texto: 'Experimente escrever só parte do nome.',
                        ),
                      for (final MapEntry(key: tipo, value: lista) in grupos.entries) ...[
                        TituloSecao(tipo.rotulo),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (final (i, p) in lista.indexed) ...[
                                if (i > 0) const Divider(),
                                LinhaPrato(prato: p, aoTocar: () => context.push(Rotas.prato(p.id!))),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Um prato numa lista: nome, ingredientes e alergénios.
class LinhaPrato extends StatelessWidget {
  const LinhaPrato({super.key, required this.prato, this.aoTocar, this.trailing});

  final Prato prato;
  final VoidCallback? aoTocar;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ingredientes = prato.ingredientes.map((i) => i.produtoNome).join(', ');
    return ListTile(
      onTap: aoTocar,
      title: Text(prato.nome, style: prato.ativo ? null : const TextStyle(color: Cores.tintaSuave)),
      trailing: trailing ?? (aoTocar == null ? null : const Icon(Icons.chevron_right_rounded)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!prato.ativo) const Text('Desativado'),
          if (ingredientes.isNotEmpty)
            Text(ingredientes, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
          if (prato.alergenios.isNotEmpty) ...[
            const SizedBox(height: 6),
            EtiquetasAlergenios(prato.alergenios),
          ],
        ],
      ),
    );
  }
}
