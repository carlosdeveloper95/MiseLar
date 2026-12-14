import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../armazens/presentation/campo_armazem.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/escolher_produto.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../../stock/domain/stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_contagem.dart';
import '../domain/contagem.dart';

/// Contagem de um armazém: mostra o stock teórico de cada lote e a pessoa
/// escreve o que contou. Só se ajusta a diferença.
class EcraContagem extends ConsumerWidget {
  const EcraContagem({super.key, this.armazemId});

  /// Armazém já escolhido (ex.: vindo de um alerta).
  final String? armazemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armazens = ref.watch(armazensProvider);
    final predefinidos = ref.watch(armazensPredefinidosProvider);
    final produtos = ref.watch(produtosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Contagem')),
      body: switch ((armazens, predefinidos, produtos)) {
        (AsyncData(value: final a), AsyncData(value: final p), AsyncData(value: final pr)) => FormularioContagem(
            armazens: a,
            produtos: pr,
            armazemInicialId: armazemId ?? p.destinoTransferenciasId ?? p.rececaoId,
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

/// Um campo "contado": de um lote, ou (loteId nulo) do que se encontrou sem lote.
class CampoContado {
  CampoContado({this.lote});

  /// null = sem lote (falta por acertar ou stock encontrado).
  final StockLote? lote;
  final controlador = TextEditingController();

  Decimal get teorico => lote?.quantidade ?? Decimal.zero;
  Decimal? get contado => lerDecimal(controlador.text);
  bool get preenchido => controlador.text.trim().isNotEmpty;

  void dispose() => controlador.dispose();
}

class _ProdutoContagem {
  _ProdutoContagem(this.produto, List<StockLote> stock, {bool acrescentado = false}) {
    final ordenado = [...stock]..sort(compararFefo);
    for (final l in ordenado.where((l) => l.loteId != null)) {
      lotes.add(CampoContado(lote: l));
    }
    final falta = ordenado.where((l) => l.loteId == null).firstOrNull;
    if (falta != null || acrescentado) semLote = CampoContado(lote: falta);
  }

  final Produto produto;
  final lotes = <CampoContado>[];

  /// Campo do stock sem lote: existe se há falta por acertar ou se o produto
  /// foi acrescentado à mão (stock encontrado que não estava registado).
  CampoContado? semLote;

  Iterable<CampoContado> get campos => [...lotes, ?semLote];
  bool get contado => campos.any((c) => c.preenchido);
  Decimal get falta => semLote?.lote?.quantidade.abs() ?? Decimal.zero;

  void dispose() {
    for (final c in campos) {
      c.dispose();
    }
  }
}

class FormularioContagem extends ConsumerStatefulWidget {
  const FormularioContagem({
    super.key,
    required this.armazens,
    required this.produtos,
    this.armazemInicialId,
  });

  final List<Armazem> armazens;
  final List<Produto> produtos;
  final String? armazemInicialId;

  @override
  ConsumerState<FormularioContagem> createState() => _FormularioContagemState();
}

class _FormularioContagemState extends ConsumerState<FormularioContagem> {
  final _form = GlobalKey<FormState>();
  final _pesquisa = TextEditingController();
  late String? _armazemId = widget.armazens.any((a) => a.id == widget.armazemInicialId && a.ativo)
      ? widget.armazemInicialId
      : widget.armazens.where((a) => a.ativo).firstOrNull?.id;

  /// Produtos do armazém (por id), montados quando o stock chega.
  Map<String, _ProdutoContagem>? _produtos;
  var _ocupado = false;
  var _semContagem = false;

  late final _porId = {for (final p in widget.produtos) p.id!: p};

  @override
  void dispose() {
    _pesquisa.dispose();
    _limpar();
    super.dispose();
  }

  void _limpar() {
    for (final p in _produtos?.values ?? const <_ProdutoContagem>[]) {
      p.dispose();
    }
    _produtos = null;
  }

  String get _nomeArmazem => widget.armazens.where((a) => a.id == _armazemId).firstOrNull?.nome ?? '';

  /// Monta os campos a partir do stock (só da primeira vez, para não apagar o
  /// que já se escreveu).
  Map<String, _ProdutoContagem> _montar(List<StockLote> stock) {
    if (_produtos != null) return _produtos!;
    final grupos = <String, List<StockLote>>{};
    for (final l in stock) {
      grupos.putIfAbsent(l.produtoId, () => []).add(l);
    }
    return _produtos = {
      for (final e in grupos.entries)
        if (_porId[e.key] != null) e.key: _ProdutoContagem(_porId[e.key]!, e.value),
    };
  }

  Future<void> _mudarArmazem(String? id) async {
    if (id == _armazemId) return;
    if ((_produtos?.values.any((p) => p.contado) ?? false) &&
        !await confirmar(
          context,
          titulo: 'Mudar de armazém?',
          mensagem: 'Perde o que já escreveu nesta contagem.',
          confirmar: 'Mudar',
        )) {
      return;
    }
    setState(() {
      _limpar();
      _armazemId = id;
    });
  }

  Future<void> _acrescentar() async {
    final p = await escolherProduto(context, jaEscolhidos: _produtos?.keys.toSet() ?? {});
    if (p == null || !mounted) return;
    setState(() => _produtos![p.id!] = _ProdutoContagem(p, const [], acrescentado: true));
  }

  void _confere(_ProdutoContagem p) => setState(() {
        for (final c in p.lotes) {
          c.controlador.text = formatarDecimal(c.teorico, casas: 4);
        }
        p.semLote?.controlador.text = '0';
      });

  List<LinhaContagem> _linhas() => [
        for (final p in _produtos!.values)
          for (final c in p.campos)
            if (c.preenchido) LinhaContagem(produtoId: p.produto.id!, loteId: c.lote?.loteId, contado: c.contado!),
      ];

  Future<void> _registar() async {
    final valido = _form.currentState!.validate();
    final linhas = _produtos == null ? <LinhaContagem>[] : _linhas();
    setState(() => _semContagem = linhas.isEmpty);
    if (!valido || linhas.isEmpty) return;

    final contados = _produtos!.values.where((p) => p.contado).toList()
      ..sort((a, b) => _ordenar(a.produto, b.produto));
    final ok = await confirmar(
      context,
      titulo: 'Registar a contagem?',
      confirmar: 'Registar',
      conteudo: ResumoContagem(armazem: _nomeArmazem, diferencas: [for (final p in contados) ..._diferencas(p)]),
    );
    if (!ok || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioContagemProvider).registar(armazemId: _armazemId!, linhas: linhas);
      atualizarStock(ref);
      if (!mounted) return;
      mostrarMensagem(context, 'Contagem registada.');
      await Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// O que vai mudar num produto contado (só as linhas com diferença).
  List<DiferencaContagem> _diferencas(_ProdutoContagem p) {
    final u = p.produto.unidadeBase.codigo;
    final r = <DiferencaContagem>[];
    for (final c in p.lotes.where((c) => c.preenchido)) {
      final d = c.contado! - c.teorico;
      r.add(DiferencaContagem(
        produto: p.produto.nome,
        lote: c.lote!.loteCodigo,
        unidade: u,
        teorico: c.teorico,
        contado: c.contado!,
        diferenca: d,
      ));
    }
    // Ao contar um produto, a falta por acertar fica a zero; o que se
    // encontrou sem lote entra num lote novo.
    final encontrado = p.semLote?.contado ?? Decimal.zero;
    if (p.falta > Decimal.zero || encontrado > Decimal.zero) {
      r.add(DiferencaContagem(
        produto: p.produto.nome,
        lote: null,
        unidade: u,
        teorico: -p.falta,
        contado: encontrado,
        diferenca: encontrado + p.falta,
      ));
    }
    return r;
  }

  int _ordenar(Produto a, Produto b) => semAcentos(a.nome.toLowerCase()).compareTo(semAcentos(b.nome.toLowerCase()));

  @override
  Widget build(BuildContext context) {
    final ativos = widget.armazens.where((a) => a.ativo).toList();
    if (ativos.isEmpty) {
      return const EstadoVazio(
        icone: Icons.warehouse_outlined,
        titulo: 'Sem armazéns',
        texto: 'Crie um armazém em Definições → Armazéns.',
      );
    }
    final stock = ref.watch(stockProvider(_armazemId));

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
                  aoMudar: _mudarArmazem,
                ),
                const SizedBox(height: 12),
                Aviso('Escreva o que contou hoje (${formatarData(DateTime.now())}). '
                    'Deixe em branco o que não contou: não muda.'),
                const SizedBox(height: 4),
                ...switch (stock) {
                  AsyncData(value: final s) => _lista(context, _montar(s)),
                  AsyncError(:final error) => [
                      EstadoErro(erro: error, aoTentarOutraVez: () => ref.invalidate(stockProvider(_armazemId))),
                    ],
                  _ => [const Padding(padding: EdgeInsets.all(32), child: EstadoCarregamento())],
                },
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _lista(BuildContext context, Map<String, _ProdutoContagem> produtos) {
    final filtrados = produtos.values
        .where((p) => contemTermo('${p.produto.nome} ${p.produto.categoria ?? ''}', _pesquisa.text))
        .toList()
      ..sort((a, b) => _ordenar(a.produto, b.produto));
    final contados = produtos.values.where((p) => p.contado).length;

    return [
      if (produtos.length > 5) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _pesquisa,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Procurar produto', prefixIcon: Icon(Icons.search_rounded)),
        ),
      ],
      TituloSecao('Produtos ($contados de ${produtos.length} contados)'),
      if (produtos.isEmpty)
        const EstadoVazio(
          icone: Icons.inventory_outlined,
          titulo: 'Sem stock neste armazém',
          texto: 'Se encontrou produtos que não estão registados, acrescente-os.',
        ),
      for (final p in filtrados)
        Padding(
          key: ValueKey(p.produto.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: CartaoContagem(
            produto: p.produto,
            lotes: p.lotes,
            semLote: p.semLote,
            aoConferir: () => _confere(p),
            aoMudar: () => setState(() => _semContagem = false),
          ),
        ),
      if (_semContagem)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Indique pelo menos uma quantidade contada.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      OutlinedButton.icon(
        onPressed: _ocupado ? null : _acrescentar,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Acrescentar produto encontrado'),
      ),
      const SizedBox(height: 24),
      BotaoOcupado(
        texto: 'Registar contagem',
        icone: Icons.fact_check_outlined,
        ocupado: _ocupado,
        aoCarregar: _registar,
      ),
    ];
  }
}

/// Valida um campo "contado": vazio é "não contei"; não pode ser negativo.
String? validarContado(String? valor) {
  final t = valor?.trim() ?? '';
  if (t.isEmpty) return null;
  final q = lerDecimal(t);
  if (q == null) return 'Escreva só números, por exemplo 2,5.';
  if (q < Decimal.zero) return 'A quantidade contada não pode ser negativa.';
  return null;
}

class CartaoContagem extends StatelessWidget {
  const CartaoContagem({
    super.key,
    required this.produto,
    required this.lotes,
    required this.semLote,
    required this.aoConferir,
    required this.aoMudar,
  });

  final Produto produto;
  final List<CampoContado> lotes;
  final CampoContado? semLote;
  final VoidCallback aoConferir;
  final VoidCallback aoMudar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final u = produto.unidadeBase.codigo;
    final falta = semLote?.lote?.quantidade.abs();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(produto.nome, style: t.titleMedium)),
                if (lotes.isNotEmpty)
                  TextButton.icon(
                    onPressed: aoConferir,
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: const Text('Confere'),
                  ),
              ],
            ),
            for (final c in lotes)
              _CampoLinha(
                campo: c,
                rotulo: 'Lote ${c.lote!.loteCodigo}',
                detalhe: [
                  if (c.lote!.validade != null) 'Val. ${formatarData(c.lote!.validade!)}',
                  'Teórico ${formatarDecimal(c.teorico)} $u',
                ].join(' · '),
                unidade: u,
                aoMudar: aoMudar,
              ),
            if (semLote != null)
              _CampoLinha(
                campo: semLote!,
                rotulo: falta == null ? 'Quantidade encontrada' : 'Encontrado sem lote',
                detalhe: falta == null
                    ? 'Entra num lote novo'
                    : 'Em falta por acertar: ${formatarDecimal(falta)} $u',
                corDetalhe: falta == null ? null : Cores.tomate,
                unidade: u,
                aoMudar: aoMudar,
              ),
          ],
        ),
      ),
    );
  }
}

class _CampoLinha extends StatelessWidget {
  const _CampoLinha({
    required this.campo,
    required this.rotulo,
    required this.detalhe,
    required this.unidade,
    required this.aoMudar,
    this.corDetalhe,
  });

  final CampoContado campo;
  final String rotulo;
  final String detalhe;
  final String unidade;
  final VoidCallback aoMudar;
  final Color? corDetalhe;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = campo.contado;
    final d = (c == null || !campo.preenchido || campo.lote?.loteId == null) ? null : c - campo.teorico;
    return Padding(
      padding: const EdgeInsets.only(top: 8, right: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rotulo, style: t.bodyLarge),
                  Text(detalhe, style: t.bodySmall?.copyWith(color: corDetalhe ?? Cores.tintaSuave)),
                  if (d != null && d != Decimal.zero)
                    Text(
                      'Diferença: ${d > Decimal.zero ? '+' : '−'}${formatarDecimal(d.abs())} $unidade',
                      style: t.bodySmall?.copyWith(color: d < Decimal.zero ? Cores.tomate : Cores.erva),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: TextFormField(
              controller: campo.controlador,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Contado', suffixText: unidade),
              validator: validarContado,
              onChanged: (_) => aoMudar(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma linha do resumo antes de registar. `lote` nulo = acerto da falta.
class DiferencaContagem {
  const DiferencaContagem({
    required this.produto,
    required this.lote,
    required this.unidade,
    required this.teorico,
    required this.contado,
    required this.diferenca,
  });

  final String produto;
  final String? lote;
  final String unidade;
  final Decimal teorico;
  final Decimal contado;
  final Decimal diferenca;
}

class ResumoContagem extends StatelessWidget {
  const ResumoContagem({super.key, required this.armazem, required this.diferencas});

  final String armazem;
  final List<DiferencaContagem> diferencas;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ajustes = diferencas.where((d) => d.diferenca != Decimal.zero).toList();
    final conferem = diferencas.length - ajustes.length;
    String sinal(Decimal d) => '${d > Decimal.zero ? '+' : '−'}${formatarDecimal(d.abs())}';

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$armazem · ${formatarData(DateTime.now())}', style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
          const SizedBox(height: 12),
          if (ajustes.isEmpty)
            const Text('Tudo confere com o stock. A contagem fica registada sem ajustes.')
          else ...[
            Text('Ajustes:', style: t.titleSmall),
            const SizedBox(height: 4),
            for (final d in ajustes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  d.lote == null
                      ? (d.teorico < Decimal.zero
                          ? '• ${d.produto}: acerta a falta de ${formatarDecimal(d.teorico.abs())} ${d.unidade}'
                              '${d.contado > Decimal.zero ? ' e entra ${formatarDecimal(d.contado)} ${d.unidade} num lote novo' : ''}'
                          : '• ${d.produto}: entra ${formatarDecimal(d.contado)} ${d.unidade} num lote novo')
                      : '• ${d.produto} (lote ${d.lote}): ${formatarDecimal(d.teorico)} → '
                          '${formatarDecimal(d.contado)} ${d.unidade} (${sinal(d.diferenca)})',
                ),
              ),
          ],
          if (conferem > 0) ...[
            const SizedBox(height: 8),
            Text(conferem == 1 ? '1 lote confere.' : '$conferem lotes conferem.'),
          ],
        ],
      ),
    );
  }
}
