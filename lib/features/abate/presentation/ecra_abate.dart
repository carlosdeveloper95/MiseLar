import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../armazens/presentation/campo_armazem.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../../stock/domain/stock.dart';
import '../../stock/presentation/ecra_stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_abate.dart';
import '../domain/abate.dart';

/// Abate: retira do stock um lote estragado ou fora de validade.
class EcraAbate extends ConsumerWidget {
  const EcraAbate({super.key, this.armazemId, this.loteId});

  /// Armazém e lote já escolhidos (ex.: vindos de um alerta).
  final String? armazemId;
  final String? loteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armazens = ref.watch(armazensProvider);
    final predefinidos = ref.watch(armazensPredefinidosProvider);
    final produtos = ref.watch(produtosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Abater')),
      body: switch ((armazens, predefinidos, produtos)) {
        (AsyncData(value: final a), AsyncData(value: final p), AsyncData(value: final pr)) => FormularioAbate(
            armazens: a,
            produtos: pr,
            armazemInicialId: armazemId ?? p.destinoTransferenciasId ?? p.rececaoId,
            loteInicialId: loteId,
          ),
        (AsyncError(:final error), _, _) || (_, AsyncError(:final error), _) || (_, _, AsyncError(:final error)) =>
          EstadoErro(
            erro: error,
            aoTentarOutraVez: () {
              ref.invalidate(armazensProvider);
              ref.invalidate(armazensPredefinidosProvider);
              ref.invalidate(produtosProvider);
            },
          ),
        _ => const EstadoCarregamento(),
      },
    );
  }
}

/// Lotes que se podem abater, os fora de validade primeiro e depois por FEFO.
List<StockLote> lotesParaAbate(Iterable<StockLote> stock, {required DateTime hoje}) {
  final h = DateTime(hoje.year, hoje.month, hoje.day);
  bool caducado(StockLote l) => l.validade != null && l.validade!.isBefore(h);
  return stock.where((l) => l.loteId != null && l.quantidade > Decimal.zero).toList()
    ..sort((a, b) {
      final c = (caducado(a) ? 0 : 1).compareTo(caducado(b) ? 0 : 1);
      return c != 0 ? c : compararFefo(a, b);
    });
}

class FormularioAbate extends ConsumerStatefulWidget {
  const FormularioAbate({
    super.key,
    required this.armazens,
    required this.produtos,
    this.armazemInicialId,
    this.loteInicialId,
    this.hoje,
  });

  final List<Armazem> armazens;
  final List<Produto> produtos;
  final String? armazemInicialId;
  final String? loteInicialId;

  /// Só para testes.
  final DateTime? hoje;

  @override
  ConsumerState<FormularioAbate> createState() => _FormularioAbateState();
}

class _FormularioAbateState extends ConsumerState<FormularioAbate> {
  final _form = GlobalKey<FormState>();
  final _quantidade = TextEditingController();
  final _observacao = TextEditingController();
  late String? _armazemId = widget.armazens.any((a) => a.id == widget.armazemInicialId && a.ativo)
      ? widget.armazemInicialId
      : widget.armazens.where((a) => a.ativo).firstOrNull?.id;
  late String? _loteId = widget.loteInicialId;
  MotivoAbate? _motivo;
  var _ocupado = false;
  var _semLote = false;
  var _semMotivo = false;

  /// O lote vindo de um alerta já foi aplicado (quantidade e motivo)?
  var _inicialAplicado = false;

  late final _porId = {for (final p in widget.produtos) p.id!: p};
  DateTime get _hoje => widget.hoje ?? DateTime.now();

  @override
  void dispose() {
    _quantidade.dispose();
    _observacao.dispose();
    super.dispose();
  }

  String get _nomeArmazem => widget.armazens.where((a) => a.id == _armazemId).firstOrNull?.nome ?? '';

  bool _caducado(StockLote l) =>
      estadoValidade(l.validade, hoje: _hoje, diasAlerta: 0) == EstadoValidade.foraDeValidade;

  void _escolherLote(StockLote l) => setState(() {
        _loteId = l.loteId;
        _semLote = false;
        _quantidade.text = formatarDecimal(l.quantidade, casas: 4);
        _motivo ??= _caducado(l) ? MotivoAbate.foraValidade : null;
      });

  Future<void> _abrirLotes(List<StockLote> lotes) async {
    final l = await showModalBottomSheet<StockLote>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EscolherLote(lotes: lotes, produtos: _porId, hoje: _hoje, armazem: _nomeArmazem),
    );
    if (l != null && mounted) _escolherLote(l);
  }

  Future<void> _abater(StockLote? lote) async {
    final valido = _form.currentState!.validate();
    setState(() {
      _semLote = lote == null;
      _semMotivo = _motivo == null;
    });
    if (!valido || lote == null || _motivo == null) return;

    final p = _porId[lote.produtoId]!;
    final q = lerDecimal(_quantidade.text)!;
    final u = p.unidadeBase.codigo;
    final ok = await confirmar(
      context,
      titulo: 'Abater?',
      mensagem: 'Sai ${formatarDecimal(q)} $u de ${p.nome} (lote ${lote.loteCodigo}) de $_nomeArmazem.\n'
          'Motivo: ${_motivo!.rotulo}.',
      confirmar: 'Abater',
      destrutivo: true,
    );
    if (!ok || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioAbateProvider).abater(
            armazemId: _armazemId!,
            loteId: lote.loteId!,
            quantidade: q,
            motivo: _motivo!,
            observacao: _observacao.text,
          );
      atualizarStock(ref);
      if (!mounted) return;
      mostrarMensagem(context, 'Abate registado.');
      await Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!widget.armazens.any((a) => a.ativo)) {
      return const EstadoVazio(
        icone: Icons.warehouse_outlined,
        titulo: 'Sem armazéns',
        texto: 'Crie um armazém em Definições → Armazéns.',
      );
    }
    final stock = ref.watch(stockProvider(_armazemId));
    final diasAlerta = ref.watch(instituicaoAtualProvider.select((i) => i?.diasAlertaValidade ?? 7));
    final lotes = stock.value == null ? null : lotesParaAbate(stock.value!, hoje: _hoje);
    final lote = lotes?.where((l) => l.loteId == _loteId).firstOrNull;
    final produto = lote == null ? null : _porId[lote.produtoId];
    final u = produto?.unidadeBase.codigo ?? '';
    if (lote != null && !_inicialAplicado && lote.loteId == widget.loteInicialId) {
      _inicialAplicado = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _escolherLote(lote);
      });
    }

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
                  rotulo: 'Armazém',
                  armazens: widget.armazens,
                  valor: _armazemId,
                  aoMudar: (v) => setState(() {
                    _armazemId = v;
                    _loteId = null;
                    _quantidade.clear();
                  }),
                ),
                const TituloSecao('Lote'),
                if (stock is AsyncError)
                  EstadoErro(erro: stock.error!, aoTentarOutraVez: () => ref.invalidate(stockProvider(_armazemId)))
                else if (lotes == null)
                  const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
                else if (lotes.isEmpty)
                  const EstadoVazio(
                    icone: Icons.inventory_outlined,
                    titulo: 'Sem stock neste armazém',
                    texto: 'Escolha outro armazém.',
                  )
                else
                  Card(
                    child: ListTile(
                      title: Text(lote == null ? 'Escolher lote' : '${produto!.nome} · lote ${lote.loteCodigo}'),
                      subtitle: lote == null
                          ? Text('${lotes.length} lotes com stock em $_nomeArmazem')
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text('Há ${formatarDecimal(lote.quantidade)} $u'),
                                  EtiquetaValidade(
                                    validade: lote.validade,
                                    estado: estadoValidade(lote.validade, hoje: _hoje, diasAlerta: diasAlerta),
                                  ),
                                ],
                              ),
                            ),
                      trailing: const Icon(Icons.unfold_more_rounded),
                      onTap: () => _abrirLotes(lotes),
                    ),
                  ),
                if (_semLote)
                  Padding(
                    padding: const EdgeInsets.only(left: 16, top: 4),
                    child: Text('Escolha o lote a abater.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _quantidade,
                  enabled: lote != null,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Quantidade',
                    suffixText: u,
                    suffixIcon: lote == null
                        ? null
                        : TextButton(
                            onPressed: () => setState(() => _quantidade.text = formatarDecimal(lote.quantidade, casas: 4)),
                            child: const Text('Tudo'),
                          ),
                  ),
                  validator: (v) {
                    if (lote == null) return null;
                    final erro = validarQuantidade(v);
                    if (erro != null) return erro;
                    if (lerDecimal(v!)! > lote.quantidade) {
                      return 'Só há ${formatarDecimal(lote.quantidade)} $u neste lote.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text('Motivo', style: t.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in MotivoAbate.values)
                      ChoiceChip(
                        label: Text(m.rotulo),
                        selected: _motivo == m,
                        onSelected: (_) => setState(() {
                          _motivo = m;
                          _semMotivo = false;
                        }),
                      ),
                  ],
                ),
                if (_semMotivo)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Indique o motivo do abate.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _observacao,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _motivo == MotivoAbate.outro ? 'Observação (diga o motivo)' : 'Observação (opcional)',
                  ),
                ),
                const SizedBox(height: 16),
                BotaoOcupado(
                  texto: 'Abater',
                  icone: Icons.delete_sweep_outlined,
                  ocupado: _ocupado,
                  aoCarregar: () => _abater(lote),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EscolherLote extends StatefulWidget {
  const _EscolherLote({required this.lotes, required this.produtos, required this.hoje, required this.armazem});

  final List<StockLote> lotes;
  final Map<String, Produto> produtos;
  final DateTime hoje;
  final String armazem;

  @override
  State<_EscolherLote> createState() => _EscolherLoteState();
}

class _EscolherLoteState extends State<_EscolherLote> {
  final _pesquisa = TextEditingController();

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lotes = widget.lotes.where((l) {
      final p = widget.produtos[l.produtoId];
      return p != null && contemTermo('${p.nome} ${l.loteCodigo ?? ''}', _pesquisa.text);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, controlador) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Lotes em ${widget.armazem}', style: t.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _pesquisa,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Procurar produto ou lote', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controlador,
              children: [
                for (final l in lotes)
                  ListTile(
                    title: Text('${widget.produtos[l.produtoId]!.nome} · lote ${l.loteCodigo}'),
                    subtitle: Text([
                      '${formatarDecimal(l.quantidade)} ${widget.produtos[l.produtoId]!.unidadeBase.codigo}',
                      if (l.validade != null) 'val. ${formatarData(l.validade!)}',
                    ].join(' · ')),
                    trailing: estadoValidade(l.validade, hoje: widget.hoje, diasAlerta: 0) ==
                            EstadoValidade.foraDeValidade
                        ? const Text('Fora de validade', style: TextStyle(color: Cores.tomate))
                        : null,
                    onTap: () => Navigator.of(context).pop(l),
                  ),
                if (lotes.isEmpty)
                  const EstadoVazio(
                    icone: Icons.search_off_rounded,
                    titulo: 'Nenhum lote encontrado',
                    texto: 'Experimente escrever só parte do nome.',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
