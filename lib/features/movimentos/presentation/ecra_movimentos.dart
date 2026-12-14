import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/widgets/campo_data.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/etiqueta_anulada.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/escolher_produto.dart';
import '../../stock/data/repositorio_stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_movimentos.dart';
import '../domain/movimento.dart';

/// Histórico de movimentos de stock, com filtros por data, produto, armazém e tipo.
class EcraMovimentos extends ConsumerStatefulWidget {
  const EcraMovimentos({super.key, this.hoje});

  /// Só para testes.
  final DateTime? hoje;

  @override
  ConsumerState<EcraMovimentos> createState() => _EcraMovimentosState();
}

class _EcraMovimentosState extends ConsumerState<EcraMovimentos> {
  late final DateTime _hoje = () {
    final h = widget.hoje ?? DateTime.now();
    return DateTime(h.year, h.month, h.day);
  }();
  late var _filtro = FiltroMovimentos(inicio: _hoje.subtract(const Duration(days: 30)), fim: _hoje);
  Produto? _produto;

  final _movimentos = <Movimento>[];
  var _pagina = 0;
  var _haMais = false;
  var _aCarregar = false;
  Object? _erro;

  /// Para ignorar respostas de pedidos antigos quando o filtro muda.
  var _pedido = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar({bool mais = false}) async {
    final pedido = ++_pedido;
    setState(() {
      _aCarregar = true;
      _erro = null;
      if (!mais) {
        _movimentos.clear();
        _pagina = 0;
      }
    });
    try {
      final r = await ref.read(repositorioMovimentosProvider).listar(_filtro, pagina: _pagina);
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _movimentos.addAll(r);
        _haMais = r.length == RepositorioMovimentos.porPagina;
        _pagina++;
      });
    } catch (e) {
      if (mounted && pedido == _pedido) setState(() => _erro = e);
    } finally {
      if (mounted && pedido == _pedido) setState(() => _aCarregar = false);
    }
  }

  void _filtrar(FiltroMovimentos f) {
    if (f == _filtro) return;
    _filtro = f;
    _carregar();
  }

  Future<void> _escolherProduto() async {
    final p = await escolherProduto(context);
    if (p == null || !mounted) return;
    _produto = p;
    _filtrar(_filtro.copiar(produtoId: () => p.id));
  }

  Future<void> _abrir(Movimento m) async {
    final anulado = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DetalheMovimento(movimento: m),
    );
    if (anulado == true && mounted) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final armazens = ref.watch(armazensProvider).value ?? const [];
    final t = Theme.of(context).textTheme;

    final porDia = <DateTime, List<Movimento>>{};
    for (final m in _movimentos) {
      porDia.putIfAbsent(m.data, () => []).add(m);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Movimentos')),
      body: RefreshIndicator(
        onRefresh: () => _carregar(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Conteudo(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: CampoData(
                          rotulo: 'De',
                          valor: _filtro.inicio,
                          ultima: _filtro.fim,
                          aoMudar: (d) => _filtrar(_filtro.copiar(inicio: d)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CampoData(
                          rotulo: 'Até',
                          valor: _filtro.fim,
                          primeira: _filtro.inicio,
                          ultima: _hoje.add(const Duration(days: 365)),
                          aoMudar: (d) => _filtrar(_filtro.copiar(fim: d)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _filtro.armazemId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Armazém'),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('Todos')),
                            for (final a in armazens) DropdownMenuItem(value: a.id, child: Text(a.nome)),
                          ],
                          onChanged: (v) => _filtrar(_filtro.copiar(armazemId: () => v)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<TipoMovimento?>(
                          initialValue: _filtro.tipo,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Tipo'),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('Todos')),
                            for (final tm in TipoMovimento.values) DropdownMenuItem(value: tm, child: Text(tm.rotulo)),
                          ],
                          onChanged: (v) => _filtrar(_filtro.copiar(tipo: () => v)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      avatar: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: Text(_produto == null ? 'Todos os produtos' : _produto!.nome),
                      onPressed: _escolherProduto,
                      onDeleted: _produto == null
                          ? null
                          : () {
                              _produto = null;
                              _filtrar(_filtro.copiar(produtoId: () => null));
                            },
                      deleteButtonTooltipMessage: 'Todos os produtos',
                    ),
                  ),
                  if (_erro != null)
                    EstadoErro(erro: _erro!, aoTentarOutraVez: () => _carregar())
                  else if (_movimentos.isEmpty && _aCarregar)
                    const Padding(padding: EdgeInsets.all(32), child: EstadoCarregamento())
                  else if (_movimentos.isEmpty)
                    const EstadoVazio(
                      icone: Icons.receipt_long_outlined,
                      titulo: 'Sem movimentos',
                      texto: 'Não há movimentos com estes filtros. Experimente alargar as datas.',
                    )
                  else ...[
                    for (final e in porDia.entries) ...[
                      TituloSecao(formatarDataExtenso(e.key)),
                      Card(
                        child: Column(
                          children: [
                            for (final (i, m) in e.value.indexed) ...[
                              if (i > 0) const Divider(height: 1),
                              LinhaMovimento(movimento: m, aoTocar: () => _abrir(m)),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_haMais)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: OutlinedButton(
                          onPressed: _aCarregar ? null : () => _carregar(mais: true),
                          child: Text(_aCarregar ? 'A carregar…' : 'Ver mais'),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          _movimentos.length == 1 ? '1 movimento' : '${_movimentos.length} movimentos',
                          textAlign: TextAlign.center,
                          style: t.bodySmall?.copyWith(color: Cores.tintaSuave),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quantidade com sinal: "+6 kg" / "−1,7 kg".
String quantidadeComSinal(Decimal q, String unidade) =>
    '${q > Decimal.zero ? '+' : '−'}${formatarDecimal(q.abs())} $unidade';

class LinhaMovimento extends StatelessWidget {
  const LinhaMovimento({super.key, required this.movimento, required this.aoTocar});

  final Movimento movimento;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = movimento;
    final cor = m.quantidade > Decimal.zero ? Cores.erva : Cores.tomate;
    return ListTile(
      onTap: aoTocar,
      title: Text(m.produto),
      subtitle: Text([
        m.descricao,
        m.loteCodigo == null ? 'sem lote (falta)' : 'lote ${m.loteCodigo}',
        m.armazem,
      ].join(' · ')),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(quantidadeComSinal(m.quantidade, m.unidade), style: t.titleSmall?.copyWith(color: cor)),
          if (m.documentoAnulado) const EtiquetaAnulada(),
        ],
      ),
    );
  }
}

/// Detalhe de um movimento; contagens e abates podem anular-se aqui.
class DetalheMovimento extends ConsumerStatefulWidget {
  const DetalheMovimento({super.key, required this.movimento});

  final Movimento movimento;

  @override
  ConsumerState<DetalheMovimento> createState() => _DetalheMovimentoState();
}

class _DetalheMovimentoState extends ConsumerState<DetalheMovimento> {
  var _ocupado = false;

  static const _ondeAnular = {
    'rececao': 'no histórico de receções',
    'transferencia': 'no histórico de transferências',
    'refeicao': 'no histórico de refeições',
  };

  Future<void> _anular() async {
    final m = widget.movimento;
    final nome = m.tipoDocumento == 'contagem' ? 'a contagem' : 'o abate';
    final motivo = await confirmarAnulacao(
      context,
      titulo: 'Anular ${nome.substring(2)}?',
      mensagem: m.tipoDocumento == 'contagem'
          ? 'Todos os ajustes desta contagem são desfeitos e o stock volta ao que estava antes.'
          : 'O stock abatido volta ao lote.',
    );
    if (motivo == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioStockProvider).anularDocumento(m.documentoId, motivo: motivo);
      atualizarStock(ref);
      if (!mounted) return;
      mostrarMensagem(context, m.tipoDocumento == 'contagem' ? 'Contagem anulada.' : 'Abate anulado.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = widget.movimento;
    final podeAnular = !m.documentoAnulado && (m.tipoDocumento == 'contagem' || m.tipoDocumento == 'abate');
    final onde = _ondeAnular[m.tipoDocumento];

    Widget linha(String rotulo, String valor) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120, child: Text(rotulo, style: t.bodyMedium?.copyWith(color: Cores.tintaSuave))),
              Expanded(child: Text(valor, style: t.bodyMedium)),
            ],
          ),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(m.produto, style: t.titleLarge)),
                if (m.documentoAnulado) const EtiquetaAnulada(),
              ],
            ),
            const SizedBox(height: 16),
            linha('Movimento', m.descricao),
            linha('Quantidade', quantidadeComSinal(m.quantidade, m.unidade)),
            linha('Lote', m.loteCodigo == null ? 'Sem lote (falta de stock)' : m.loteCodigo!),
            if (m.validade != null) linha('Validade', formatarData(m.validade!)),
            linha('Armazém', m.armazem),
            linha('Data', formatarData(m.data)),
            linha('Registado', '${formatarDataHora(m.registadoEm)} por ${m.utilizador}'),
            const SizedBox(height: 8),
            if (podeAnular)
              OutlinedButton.icon(
                onPressed: _ocupado ? null : _anular,
                style: OutlinedButton.styleFrom(foregroundColor: Cores.tomate),
                icon: const Icon(Icons.undo_rounded),
                label: Text(m.tipoDocumento == 'contagem' ? 'Anular contagem' : 'Anular abate'),
              )
            else if (!m.documentoAnulado && onde != null)
              Text('Para anular, use o botão Anular $onde.', style: t.bodySmall?.copyWith(color: Cores.tintaSuave)),
          ],
        ),
      ),
    );
  }
}
