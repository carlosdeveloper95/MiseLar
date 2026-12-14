import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../domain/alergenio.dart';
import '../domain/produto.dart';
import 'produtos_providers.dart';

/// Texto usado para produtos sem categoria.
const semCategoria = 'Sem categoria';

/// Filtra e agrupa por categoria (ordem alfabética; "Sem categoria" no fim).
Map<String, List<Produto>> agruparProdutos(List<Produto> produtos, {String pesquisa = '', bool desativados = false}) {
  final termo = _semAcentos(pesquisa.trim().toLowerCase());
  final filtrados = produtos.where((p) {
    if (!desativados && !p.ativo) return false;
    if (termo.isEmpty) return true;
    return _semAcentos('${p.nome} ${p.categoria ?? ''}'.toLowerCase()).contains(termo);
  }).toList()
    ..sort((a, b) => _semAcentos(a.nome.toLowerCase()).compareTo(_semAcentos(b.nome.toLowerCase())));

  final grupos = <String, List<Produto>>{};
  for (final p in filtrados) {
    grupos.putIfAbsent(p.categoria ?? semCategoria, () => []).add(p);
  }
  final chaves = grupos.keys.toList()
    ..sort((a, b) {
      if (a == semCategoria) return 1;
      if (b == semCategoria) return -1;
      return _semAcentos(a.toLowerCase()).compareTo(_semAcentos(b.toLowerCase()));
    });
  return {for (final c in chaves) c: grupos[c]!};
}

String _semAcentos(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString();
}

class EcraProdutos extends ConsumerStatefulWidget {
  const EcraProdutos({super.key});

  @override
  ConsumerState<EcraProdutos> createState() => _EcraProdutosState();
}

class _EcraProdutosState extends ConsumerState<EcraProdutos> {
  final _pesquisa = TextEditingController();
  bool _desativados = false;

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(sessaoProvider).value?.eAdministracao ?? false;
    final produtos = ref.watch(produtosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Produtos')),
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Rotas.produtoNovo),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo produto'),
            )
          : null,
      body: SafeArea(
        child: produtos.when(
          loading: () => const EstadoCarregamento(),
          error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(produtosProvider)),
          data: (todos) {
            if (todos.isEmpty) {
              return EstadoVazio(
                icone: Icons.inventory_2_outlined,
                titulo: 'Ainda não há produtos',
                texto: admin
                    ? 'Crie os produtos que entram na despensa: arroz, leite, frango…'
                    : 'A administração ainda não criou produtos.',
                acao: admin
                    ? FilledButton.icon(
                        onPressed: () => context.push(Rotas.produtoNovo),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Criar produto'),
                      )
                    : null,
              );
            }
            final grupos = agruparProdutos(todos, pesquisa: _pesquisa.text, desativados: _desativados);
            final nDesativados = todos.where((p) => !p.ativo).length;
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(produtosProvider);
                await ref.read(produtosProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                children: [
                  Conteudo(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _pesquisa,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Procurar produto',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _pesquisa.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Limpar',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () => setState(_pesquisa.clear),
                                  ),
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
                          const Padding(
                            padding: EdgeInsets.only(top: 24),
                            child: EstadoVazio(
                              icone: Icons.search_off_rounded,
                              titulo: 'Nenhum produto encontrado',
                              texto: 'Experimente escrever só parte do nome.',
                            ),
                          ),
                        for (final MapEntry(key: categoria, value: lista) in grupos.entries) ...[
                          TituloSecao(categoria),
                          Card(
                            child: Column(
                              children: [
                                for (final (i, p) in lista.indexed) ...[
                                  if (i > 0) const Divider(),
                                  _LinhaProduto(produto: p),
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
      ),
    );
  }
}

class _LinhaProduto extends StatelessWidget {
  const _LinhaProduto({required this.produto});

  final Produto produto;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final embalagens = produto.embalagensAtivas.map((e) => e.designacao).join(', ');
    return ListTile(
      onTap: () => context.push(Rotas.produto(produto.id!)),
      title: Text(produto.nome, style: produto.ativo ? null : const TextStyle(color: Cores.tintaSuave)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!produto.ativo) const Text('Desativado'),
          if (embalagens.isNotEmpty) Text(embalagens),
          if (produto.alergenios.isNotEmpty)
            Text(
              'Contém ${Alergenio.descrever(produto.alergenios).toLowerCase()}',
              style: t.bodyMedium?.copyWith(color: Cores.tinta, fontWeight: FontWeight.w600),
            ),
        ],
      ),
      trailing: EtiquetaUnidade(produto.unidadeBase.codigo),
    );
  }
}

/// Pequena etiqueta com a unidade base (kg, L, un).
class EtiquetaUnidade extends StatelessWidget {
  const EtiquetaUnidade(this.codigo, {super.key});

  final String codigo;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Cores.cobaltoClaro, borderRadius: BorderRadius.circular(8)),
      child: Text(codigo, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Cores.cobalto)),
    );
  }
}
