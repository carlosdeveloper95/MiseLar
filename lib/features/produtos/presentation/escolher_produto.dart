import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/widgets/estados.dart';
import '../domain/produto.dart';
import 'ecra_produtos.dart';
import 'produtos_providers.dart';

/// Abre uma lista pesquisável de produtos ativos e devolve o escolhido.
Future<Produto?> escolherProduto(BuildContext context, {Set<String> jaEscolhidos = const {}}) {
  return showModalBottomSheet<Produto>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _EscolherProduto(jaEscolhidos: jaEscolhidos)),
  );
}

class _EscolherProduto extends ConsumerStatefulWidget {
  const _EscolherProduto({required this.jaEscolhidos});

  final Set<String> jaEscolhidos;

  @override
  ConsumerState<_EscolherProduto> createState() => _EscolherProdutoState();
}

class _EscolherProdutoState extends ConsumerState<_EscolherProduto> {
  final _pesquisa = TextEditingController();

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final produtos = ref.watch(produtosProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Escolher produto', style: Theme.of(context).textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _pesquisa,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Procurar produto', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: produtos.when(
              loading: () => const EstadoCarregamento(),
              error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(produtosProvider)),
              data: (todos) {
                final lista = agruparProdutos(todos, pesquisa: _pesquisa.text).values.expand((g) => g).toList()
                  ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
                if (lista.isEmpty) {
                  return EstadoVazio(
                    icone: Icons.search_off_rounded,
                    titulo: todos.isEmpty ? 'Ainda não há produtos' : 'Nenhum produto encontrado',
                    texto: todos.isEmpty ? 'Crie os produtos em Início → Produtos.' : 'Experimente escrever só parte do nome.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                  itemCount: lista.length,
                  separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
                  itemBuilder: (context, i) {
                    final p = lista[i];
                    final ja = widget.jaEscolhidos.contains(p.id);
                    return ListTile(
                      title: Text(p.nome),
                      subtitle: ja
                          ? const Text('Já está na lista')
                          : (p.categoria == null ? null : Text(p.categoria!)),
                      trailing: EtiquetaUnidade(p.unidadeBase.codigo),
                      leading: ja ? const Icon(Icons.check_rounded, color: Cores.erva) : null,
                      onTap: () => Navigator.pop(context, p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
