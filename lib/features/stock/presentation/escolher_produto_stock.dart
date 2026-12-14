import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../../core/widgets/estados.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../domain/stock.dart';
import 'stock_providers.dart';

/// Abre a lista dos produtos com stock no armazém e devolve o escolhido.
Future<Produto?> escolherProdutoComStock(
  BuildContext context, {
  required String armazemId,
  required String armazemNome,
  Set<String> jaEscolhidos = const {},
}) {
  return showModalBottomSheet<Produto>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: _EscolherProdutoStock(armazemId: armazemId, armazemNome: armazemNome, jaEscolhidos: jaEscolhidos),
    ),
  );
}

/// Produtos com stock disponível num armazém, por ordem alfabética.
List<(Produto, Decimal)> produtosComStock(List<Produto> produtos, List<StockLote> stock) {
  final porId = {for (final p in produtos) p.id!: p};
  final lista = [
    for (final g in StockProduto.agrupar(stock).values)
      if (porId[g.produtoId] != null && g.disponivel > Decimal.zero) (porId[g.produtoId]!, g.disponivel),
  ]..sort((a, b) => semAcentos(a.$1.nome.toLowerCase()).compareTo(semAcentos(b.$1.nome.toLowerCase())));
  return lista;
}

class _EscolherProdutoStock extends ConsumerStatefulWidget {
  const _EscolherProdutoStock({required this.armazemId, required this.armazemNome, required this.jaEscolhidos});

  final String armazemId;
  final String armazemNome;
  final Set<String> jaEscolhidos;

  @override
  ConsumerState<_EscolherProdutoStock> createState() => _EscolherProdutoStockState();
}

class _EscolherProdutoStockState extends ConsumerState<_EscolherProdutoStock> {
  final _pesquisa = TextEditingController();

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final produtos = ref.watch(produtosProvider);
    final stock = ref.watch(stockProvider(widget.armazemId));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Produtos em ${widget.armazemNome}', style: Theme.of(context).textTheme.titleLarge),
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
            child: switch ((produtos, stock)) {
              (AsyncData(value: final p), AsyncData(value: final s)) => _lista(context, produtosComStock(p, s)),
              (AsyncError(:final error), _) || (_, AsyncError(:final error)) => EstadoErro(
                  erro: error,
                  aoTentarOutraVez: () {
                    ref.invalidate(produtosProvider);
                    ref.invalidate(stockProvider(widget.armazemId));
                  },
                ),
              _ => const EstadoCarregamento(),
            },
          ),
        ],
      ),
    );
  }

  Widget _lista(BuildContext context, List<(Produto, Decimal)> todos) {
    final lista = todos.where((e) => contemTermo('${e.$1.nome} ${e.$1.categoria ?? ''}', _pesquisa.text)).toList();
    if (lista.isEmpty) {
      return EstadoVazio(
        icone: Icons.search_off_rounded,
        titulo: todos.isEmpty ? 'Não há stock neste armazém' : 'Nenhum produto encontrado',
        texto: todos.isEmpty ? 'Escolha outro armazém de origem.' : 'Experimente escrever só parte do nome.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
      itemCount: lista.length,
      separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
      itemBuilder: (context, i) {
        final (p, disponivel) = lista[i];
        final ja = widget.jaEscolhidos.contains(p.id);
        return ListTile(
          enabled: !ja,
          title: Text(p.nome),
          subtitle: ja ? const Text('Já está na lista') : null,
          leading: ja ? const Icon(Icons.check_rounded, color: Cores.erva) : null,
          trailing: Text('${formatarDecimal(disponivel)} ${p.unidadeBase.codigo}',
              style: Theme.of(context).textTheme.titleMedium),
          onTap: () => Navigator.pop(context, p),
        );
      },
    );
  }
}
