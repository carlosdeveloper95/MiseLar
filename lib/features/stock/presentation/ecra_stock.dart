import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../domain/stock.dart';
import 'stock_providers.dart';

/// Consulta de stock por armazém, com os lotes por ordem FEFO.
class EcraStock extends ConsumerStatefulWidget {
  const EcraStock({super.key});

  @override
  ConsumerState<EcraStock> createState() => _EcraStockState();
}

class _EcraStockState extends ConsumerState<EcraStock> {
  final _pesquisa = TextEditingController();

  /// null = todos os armazéns.
  String? _armazemId;

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  Future<void> _atualizar() async {
    ref.invalidate(stockProvider(_armazemId));
    ref.invalidate(produtosProvider);
    await ref.read(stockProvider(_armazemId).future);
  }

  @override
  Widget build(BuildContext context) {
    final armazens = ref.watch(armazensProvider);
    final produtos = ref.watch(produtosProvider);
    final stock = ref.watch(stockProvider(_armazemId));
    final diasAlerta = ref.watch(instituicaoAtualProvider.select((i) => i?.diasAlertaValidade ?? 7));

    return Scaffold(
      appBar: AppBar(title: const Text('Stock')),
      body: switch ((armazens, produtos, stock)) {
        (AsyncData(value: final a), AsyncData(value: final p), AsyncData(value: final s)) => RefreshIndicator(
            onRefresh: _atualizar,
            child: _conteudo(context, a, p, s, diasAlerta),
          ),
        (AsyncError(:final error), _, _) || (_, AsyncError(:final error), _) || (_, _, AsyncError(:final error)) =>
          EstadoErro(
            erro: error,
            aoTentarOutraVez: () {
              ref.invalidate(armazensProvider);
              _atualizar();
            },
          ),
        _ => const EstadoCarregamento(),
      },
    );
  }

  Widget _conteudo(BuildContext context, List<Armazem> armazens, List<Produto> produtos, List<StockLote> linhas, int diasAlerta) {
    final porId = {for (final p in produtos) p.id!: p};
    final nomesArmazens = {for (final a in armazens) a.id: a.nome};
    final grupos = StockProduto.agrupar(linhas).values.where((g) {
      final p = porId[g.produtoId];
      if (p == null) return false;
      return contemTermo('${p.nome} ${p.categoria ?? ''}', _pesquisa.text);
    }).toList()
      ..sort((a, b) => semAcentos(porId[a.produtoId]!.nome.toLowerCase())
          .compareTo(semAcentos(porId[b.produtoId]!.nome.toLowerCase())));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Conteudo(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (id, nome) in [(null, 'Todos'), for (final a in armazens.where((a) => a.ativo)) (a.id, a.nome)])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(nome),
                          selected: _armazemId == id,
                          onSelected: (_) => setState(() => _armazemId = id),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pesquisa,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Procurar produto', prefixIcon: Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 12),
              if (grupos.isEmpty)
                linhas.isEmpty
                    ? const EstadoVazio(
                        icone: Icons.inventory_outlined,
                        titulo: 'Sem stock',
                        texto: 'O stock aparece aqui depois de registar uma receção.',
                      )
                    : const EstadoVazio(
                        icone: Icons.search_off_rounded,
                        titulo: 'Nenhum produto encontrado',
                        texto: 'Experimente escrever só parte do nome.',
                      )
              else
                for (final g in grupos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: CartaoStockProduto(
                      produto: porId[g.produtoId]!,
                      stock: g,
                      nomesArmazens: _armazemId == null ? nomesArmazens : null,
                      diasAlerta: diasAlerta,
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Um produto com o total e os lotes (FEFO).
class CartaoStockProduto extends StatelessWidget {
  const CartaoStockProduto({
    super.key,
    required this.produto,
    required this.stock,
    this.nomesArmazens,
    required this.diasAlerta,
    this.hoje,
  });

  final Produto produto;
  final StockProduto stock;

  /// Com valor, mostra o armazém de cada lote (vista "Todos").
  final Map<String, String>? nomesArmazens;
  final int diasAlerta;
  final DateTime? hoje;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final u = produto.unidadeBase.codigo;
    final negativo = stock.total < Decimal.zero;
    final hoje = this.hoje ?? DateTime.now();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(produto.nome, style: t.titleMedium)),
                Text(
                  '${formatarDecimal(stock.total)} $u',
                  style: t.titleMedium?.copyWith(color: negativo ? Cores.tomate : null),
                ),
              ],
            ),
            for (final l in stock.lotes) ...[
              const SizedBox(height: 8),
              _LinhaLote(lote: l, unidade: u, armazem: nomesArmazens?[l.armazemId], hoje: hoje, diasAlerta: diasAlerta),
            ],
          ],
        ),
      ),
    );
  }
}

class _LinhaLote extends StatelessWidget {
  const _LinhaLote({
    required this.lote,
    required this.unidade,
    this.armazem,
    required this.hoje,
    required this.diasAlerta,
  });

  final StockLote lote;
  final String unidade;
  final String? armazem;
  final DateTime hoje;
  final int diasAlerta;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final suave = t.bodyMedium?.copyWith(color: Cores.tintaSuave);
    final quantidade = Text(
      '${formatarDecimal(lote.quantidade)} $unidade',
      style: t.bodyLarge?.copyWith(color: lote.emFalta ? Cores.tomate : null),
    );

    if (lote.loteId == null) {
      return Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 20, color: Cores.tomate),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              armazem == null ? 'Em falta (por acertar)' : 'Em falta (por acertar) · $armazem',
              style: t.bodyMedium?.copyWith(color: Cores.tomate),
            ),
          ),
          quantidade,
        ],
      );
    }

    final estado = estadoValidade(lote.validade, hoje: hoje, diasAlerta: diasAlerta);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(armazem == null ? 'Lote ${lote.loteCodigo}' : 'Lote ${lote.loteCodigo} · $armazem', style: suave),
              const SizedBox(height: 2),
              EtiquetaValidade(validade: lote.validade, estado: estado),
            ],
          ),
        ),
        quantidade,
      ],
    );
  }
}

/// Validade com cor: vermelho fora de validade, amarelo a caducar.
class EtiquetaValidade extends StatelessWidget {
  const EtiquetaValidade({super.key, required this.validade, required this.estado});

  final DateTime? validade;
  final EstadoValidade estado;

  @override
  Widget build(BuildContext context) {
    final (texto, fundo, cor, icone) = switch (estado) {
      EstadoValidade.semValidade => ('Sem validade', null, Cores.tintaSuave, null),
      EstadoValidade.ok => ('Validade ${formatarData(validade!)}', null, Cores.tinta, null),
      EstadoValidade.aCaducar => ('A caducar: ${formatarData(validade!)}', Cores.gemaClaro, Cores.tinta, Icons.schedule_rounded),
      EstadoValidade.foraDeValidade =>
        ('Fora de validade: ${formatarData(validade!)}', Cores.tomateClaro, Cores.tomate, Icons.warning_amber_rounded),
    };
    final estilo = Theme.of(context).textTheme.bodyMedium?.copyWith(color: cor);
    if (fundo == null) return Text(texto, style: estilo);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: cor),
          const SizedBox(width: 4),
          Flexible(child: Text(texto, style: estilo)),
        ],
      ),
    );
  }
}
