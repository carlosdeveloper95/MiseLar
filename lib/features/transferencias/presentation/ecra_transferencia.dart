import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../armazens/presentation/campo_armazem.dart';
import '../../produtos/domain/produto.dart';
import '../../stock/domain/stock.dart';
import '../../stock/presentation/escolher_produto_stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_transferencias.dart';
import '../domain/transferencia.dart';
import 'transferencias_providers.dart';

/// Transferir stock entre armazéns. Os lotes saem por FEFO.
class EcraTransferencia extends ConsumerWidget {
  const EcraTransferencia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armazens = ref.watch(armazensProvider);
    final predefinidos = ref.watch(armazensPredefinidosProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transferir'),
        actions: [
          IconButton(
            tooltip: 'Transferências registadas',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(Rotas.transferencias),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch ((armazens, predefinidos)) {
        (AsyncData(value: final lista), AsyncData(value: final p)) => FormularioTransferencia(
            armazens: lista,
            origemPredefinidaId: p.rececaoId,
            destinoPredefinidoId: p.destinoTransferenciasId,
          ),
        (AsyncError(:final error), _) || (_, AsyncError(:final error)) => EstadoErro(
            erro: error,
            aoTentarOutraVez: () {
              ref.invalidate(armazensProvider);
              ref.invalidate(armazensPredefinidosProvider);
            },
          ),
        _ => const EstadoCarregamento(),
      },
    );
  }
}

class _Linha {
  _Linha(this.produto);

  final Key chave = UniqueKey();
  final Produto produto;

  /// null = na unidade base.
  Embalagem? embalagem;
  final quantidade = TextEditingController();

  /// Lotes escolhidos à mão; null = sugestão FEFO.
  List<LoteEscolhido>? lotes;

  void dispose() => quantidade.dispose();

  Decimal? get quantidadeBase {
    final q = lerDecimal(quantidade.text);
    if (q == null) return null;
    return (q * (embalagem?.fator ?? Decimal.one)).round(scale: 4);
  }

  LinhaTransferencia paraLinha() => LinhaTransferencia(
        produto: produto,
        embalagem: embalagem,
        quantidade: lerDecimal(quantidade.text)!,
        lotes: lotes,
      );
}

class FormularioTransferencia extends ConsumerStatefulWidget {
  const FormularioTransferencia({
    super.key,
    required this.armazens,
    this.origemPredefinidaId,
    this.destinoPredefinidoId,
  });

  final List<Armazem> armazens;
  final String? origemPredefinidaId;
  final String? destinoPredefinidoId;

  @override
  ConsumerState<FormularioTransferencia> createState() => _FormularioTransferenciaState();
}

class _FormularioTransferenciaState extends ConsumerState<FormularioTransferencia> {
  final _form = GlobalKey<FormState>();
  final _linhas = <_Linha>[];
  late String? _origemId = widget.origemPredefinidaId;
  late String? _destinoId =
      widget.destinoPredefinidoId == widget.origemPredefinidaId ? null : widget.destinoPredefinidoId;
  var _ocupado = false;
  var _semLinhas = false;

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  String _nomeArmazem(String? id) => widget.armazens.where((a) => a.id == id).firstOrNull?.nome ?? '';

  Future<void> _acrescentar() async {
    if (_origemId == null) {
      mostrarMensagem(context, 'Escolha primeiro o armazém de origem.');
      return;
    }
    final produto = await escolherProdutoComStock(
      context,
      armazemId: _origemId!,
      armazemNome: _nomeArmazem(_origemId),
      jaEscolhidos: {for (final l in _linhas) l.produto.id!},
    );
    if (produto == null || !mounted) return;
    setState(() {
      _linhas.add(_Linha(produto));
      _semLinhas = false;
    });
  }

  void _remover(_Linha l) {
    setState(() => _linhas.remove(l));
    l.dispose();
  }

  /// Os lotes escolhidos à mão só valem para a origem onde foram escolhidos.
  void _esquecerLotes() {
    for (final l in _linhas) {
      l.lotes = null;
    }
  }

  void _trocar() => setState(() {
        final o = _origemId;
        _origemId = _destinoId;
        _destinoId = o;
        _esquecerLotes();
      });

  Future<void> _transferir() async {
    final valido = _form.currentState!.validate();
    setState(() => _semLinhas = _linhas.isEmpty);
    if (!valido || _linhas.isEmpty) return;

    final linhas = [for (final l in _linhas) l.paraLinha()];
    final repo = ref.read(repositorioTransferenciasProvider);
    setState(() => _ocupado = true);
    List<SaidaLote> saidas;
    try {
      saidas = await repo.previsualizar(armazemOrigemId: _origemId!, linhas: linhas);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
      return;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    if (!mounted) return;

    final faltas = saidas.where((s) => s.emFalta).toList();
    if (faltas.isNotEmpty) return _avisarFalta(linhas, faltas);

    final ok = await confirmar(
      context,
      titulo: 'Transferir?',
      confirmar: 'Transferir',
      conteudo: _Resumo(
        origem: _nomeArmazem(_origemId),
        destino: _nomeArmazem(_destinoId),
        linhas: linhas,
        saidas: saidas,
      ),
    );
    if (!ok || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await repo.registar(armazemOrigemId: _origemId!, armazemDestinoId: _destinoId!, linhas: linhas);
      ref.invalidate(stockProvider);
      ref.invalidate(transferenciasProvider);
      if (!mounted) return;
      mostrarMensagem(context, 'Transferência registada.');
      await Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// O stock mudou entretanto (outra pessoa usou-o): explica o que falta.
  Future<void> _avisarFalta(List<LinhaTransferencia> linhas, List<SaidaLote> faltas) {
    final porId = {for (final l in linhas) l.produto.id: l.produto};
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Não há stock suficiente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Em ${_nomeArmazem(_origemId)} faltam:'),
            const SizedBox(height: 8),
            for (final f in faltas)
              Text('• ${porId[f.produtoId]?.nome ?? ''}: ${formatarDecimal(f.quantidade)} '
                  '${porId[f.produtoId]?.unidadeBase.codigo ?? ''}'),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Corrigir'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ativos = widget.armazens.where((a) => a.ativo).toList();
    if (ativos.length < 2) {
      return const EstadoVazio(
        icone: Icons.warehouse_outlined,
        titulo: 'São precisos dois armazéns',
        texto: 'Para transferir, tem de haver pelo menos dois armazéns ativos (Definições → Armazéns).',
      );
    }
    final stock = _origemId == null ? null : ref.watch(stockProvider(_origemId!)).value;
    final disponiveis = stock == null
        ? null
        : {for (final g in StockProduto.agrupar(stock).values) g.produtoId: g.disponivel};

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Conteudo(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CampoArmazem(
                  rotulo: 'De',
                  armazens: widget.armazens,
                  valor: _origemId,
                  aoMudar: (v) => setState(() {
                    _origemId = v;
                    _esquecerLotes();
                  }),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Trocar origem e destino',
                    icon: const Icon(Icons.swap_vert_rounded),
                    onPressed: _ocupado ? null : _trocar,
                  ),
                ),
                CampoArmazem(
                  rotulo: 'Para',
                  armazens: widget.armazens,
                  valor: _destinoId,
                  aoMudar: (v) => setState(() => _destinoId = v),
                  validator: (v) {
                    if (v == null) return 'Escolha o armazém de destino.';
                    if (v == _origemId) return 'Escolha um destino diferente da origem.';
                    return null;
                  },
                ),
                TituloSecao('Produtos (${_linhas.length})'),
                for (final l in _linhas)
                  Padding(
                    key: l.chave,
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CartaoLinha(
                      linha: l,
                      disponivel: disponiveis == null ? null : (disponiveis[l.produto.id] ?? Decimal.zero),
                      lotesStock: stock?.where((s) => s.produtoId == l.produto.id).toList(),
                      origem: _nomeArmazem(_origemId),
                      aoMudar: () => setState(() {}),
                      aoRemover: () => _remover(l),
                    ),
                  ),
                if (_semLinhas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Acrescente pelo menos um produto.',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _ocupado ? null : _acrescentar,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Acrescentar produto'),
                ),
                const SizedBox(height: 24),
                BotaoOcupado(
                  texto: 'Transferir',
                  icone: Icons.swap_horiz_rounded,
                  ocupado: _ocupado,
                  aoCarregar: _transferir,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _unidadeBase = '_base';

class _CartaoLinha extends StatelessWidget {
  const _CartaoLinha({
    required this.linha,
    required this.disponivel,
    required this.lotesStock,
    required this.origem,
    required this.aoMudar,
    required this.aoRemover,
  });

  final _Linha linha;

  /// null enquanto o stock da origem carrega.
  final Decimal? disponivel;

  /// Stock deste produto na origem, por lote (null enquanto carrega).
  final List<StockLote>? lotesStock;
  final String origem;
  final VoidCallback aoMudar;
  final VoidCallback aoRemover;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = linha.produto;
    final u = p.unidadeBase.codigo;
    final emb = linha.embalagem;
    final base = linha.quantidadeBase;
    final ajuda = [
      if (emb != null && base != null && base > Decimal.zero) '= ${formatarDecimal(base)} $u',
      if (disponivel != null) 'Há ${formatarDecimal(disponivel!)} $u em $origem',
    ].join(' · ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(p.nome, style: t.titleMedium)),
                IconButton(
                  tooltip: 'Tirar ${p.nome}',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: aoRemover,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: linha.quantidade,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Quantidade',
                        helperText: ajuda.isEmpty ? null : ajuda,
                        helperMaxLines: 2,
                      ),
                      validator: (v) {
                        final erro = validarQuantidade(v);
                        if (erro != null) return erro;
                        final b = linha.quantidadeBase!;
                        if (disponivel != null && b > disponivel!) {
                          return 'Só há ${formatarDecimal(disponivel!)} $u em $origem.';
                        }
                        return null;
                      },
                      onChanged: (_) {
                        linha.lotes = null;
                        aoMudar();
                      },
                    ),
                  ),
                  if (p.embalagensAtivas.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: emb?.id ?? _unidadeBase,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Em'),
                        items: [
                          DropdownMenuItem(value: _unidadeBase, child: Text(u)),
                          for (final e in p.embalagensAtivas)
                            DropdownMenuItem(value: e.id, child: Text(e.designacao, overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (id) {
                          linha.embalagem = p.embalagensAtivas.where((e) => e.id == id).firstOrNull;
                          linha.lotes = null;
                          aoMudar();
                        },
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(u, style: t.titleMedium),
                    ),
                  ],
                ],
              ),
            ),
            if (base != null && base > Decimal.zero && lotesStock != null && disponivel != null && base <= disponivel!)
              _Lotes(linha: linha, base: base, lotesStock: lotesStock!, aoMudar: aoMudar),
          ],
        ),
      ),
    );
  }
}

/// Lotes de onde sai a linha: sugestão FEFO, que se pode alterar.
class _Lotes extends StatelessWidget {
  const _Lotes({required this.linha, required this.base, required this.lotesStock, required this.aoMudar});

  final _Linha linha;
  final Decimal base;
  final List<StockLote> lotesStock;
  final VoidCallback aoMudar;

  Future<void> _alterar(BuildContext context, List<(StockLote, Decimal)> atuais) async {
    final escolhidos = await showModalBottomSheet<List<LoteEscolhido>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => EscolherLotes(
        produto: linha.produto,
        quantidade: base,
        lotes: lotesStock,
        iniciais: {for (final (l, q) in atuais) l.loteId!: q},
      ),
    );
    if (escolhidos == null) return;
    linha.lotes = escolhidos;
    aoMudar();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final u = linha.produto.unidadeBase.codigo;
    final porId = {for (final l in lotesStock) l.loteId: l};
    final manual = linha.lotes != null;
    final atuais = manual
        ? [for (final e in linha.lotes!) if (porId[e.loteId] != null) (porId[e.loteId]!, e.quantidade)]
        : sugerirFefo(lotesStock, base);

    return Padding(
      padding: const EdgeInsets.only(top: 12, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(manual ? 'Lotes escolhidos' : 'Lotes (sugestão por validade)',
              style: t.labelLarge?.copyWith(color: Cores.tintaSuave)),
          for (final (l, q) in atuais)
            Text(
              'Lote ${l.loteCodigo}'
              '${l.validade == null ? ' (sem validade)' : ' (val. ${formatarData(l.validade!)})'}'
              ': ${formatarDecimal(q)} $u',
              style: t.bodyMedium,
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => _alterar(context, atuais),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Alterar lotes'),
              ),
              if (manual)
                TextButton(
                  onPressed: () {
                    linha.lotes = null;
                    aoMudar();
                  },
                  child: const Text('Repor sugestão'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Escolher de que lotes sai a quantidade (em unidade base).
class EscolherLotes extends StatefulWidget {
  const EscolherLotes({
    super.key,
    required this.produto,
    required this.quantidade,
    required this.lotes,
    this.iniciais = const {},
  });

  final Produto produto;
  final Decimal quantidade;
  final List<StockLote> lotes;
  final Map<String, Decimal> iniciais;

  @override
  State<EscolherLotes> createState() => _EscolherLotesState();
}

class _EscolherLotesState extends State<EscolherLotes> {
  late final List<StockLote> _lotes =
      widget.lotes.where((l) => l.loteId != null && l.quantidade > Decimal.zero).toList()..sort(compararFefo);
  late final Map<String, TextEditingController> _campos = {
    for (final l in _lotes)
      l.loteId!: TextEditingController(
        text: widget.iniciais[l.loteId] == null ? '' : formatarDecimal(widget.iniciais[l.loteId]!, casas: 4),
      ),
  };

  @override
  void dispose() {
    for (final c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Decimal? _valor(String loteId) {
    final t = _campos[loteId]!.text.trim();
    if (t.isEmpty) return Decimal.zero;
    return lerDecimal(t);
  }

  String? _erro(StockLote l) {
    final v = _valor(l.loteId!);
    if (v == null) return 'Escreva só números.';
    if (v < Decimal.zero) return 'Não pode ser negativo.';
    if (v > l.quantidade) return 'Este lote só tem ${formatarDecimal(l.quantidade)} ${widget.produto.unidadeBase.codigo}.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final u = widget.produto.unidadeBase.codigo;
    final erros = _lotes.any((l) => _erro(l) != null);
    final total = erros
        ? null
        : _lotes.fold(Decimal.zero, (s, l) => s + _valor(l.loteId!)!);
    final certo = total != null && total == widget.quantidade;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          Text('Lotes de ${widget.produto.nome}', style: t.titleLarge),
          const SizedBox(height: 4),
          Text('Distribua ${formatarDecimal(widget.quantidade)} $u pelos lotes. Os primeiros caducam mais cedo.',
              style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
          const SizedBox(height: 16),
          for (final l in _lotes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _campos[l.loteId!],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Lote ${l.loteCodigo}',
                  helperText: '${l.validade == null ? 'Sem validade' : 'Validade ${formatarData(l.validade!)}'}'
                      ' · há ${formatarDecimal(l.quantidade)} $u',
                  errorText: _erro(l),
                  suffixText: u,
                ),
              ),
            ),
          Text(
            total == null
                ? 'Corrija as quantidades.'
                : 'Total: ${formatarDecimal(total)} de ${formatarDecimal(widget.quantidade)} $u',
            style: t.titleMedium?.copyWith(color: certo ? Cores.erva : Cores.tomate),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: certo
                ? () => Navigator.pop(context, [
                      for (final l in _lotes)
                        if (_valor(l.loteId!)! > Decimal.zero)
                          LoteEscolhido(loteId: l.loteId!, quantidade: _valor(l.loteId!)!),
                    ])
                : null,
            child: const Text('Usar estes lotes'),
          ),
        ],
      ),
    );
  }
}

/// Resumo da confirmação: o que vai e de que lotes sai (FEFO).
class _Resumo extends StatelessWidget {
  const _Resumo({required this.origem, required this.destino, required this.linhas, required this.saidas});

  final String origem;
  final String destino;
  final List<LinhaTransferencia> linhas;
  final List<SaidaLote> saidas;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final suave = t.bodySmall?.copyWith(color: Cores.tintaSuave);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('De $origem para $destino.', style: t.bodyLarge),
          const SizedBox(height: 12),
          for (final l in linhas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.produto.nome, style: t.titleSmall),
                  Text(l.resumo, style: t.bodyMedium),
                  for (final s in saidas.where((s) => s.produtoId == l.produto.id))
                    Text(
                      'Lote ${s.loteCodigo}'
                      '${s.validade == null ? ' (sem validade)' : ' (val. ${formatarData(s.validade!)})'}'
                      ': ${formatarDecimal(s.quantidade)} ${l.produto.unidadeBase.codigo}',
                      style: suave,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
