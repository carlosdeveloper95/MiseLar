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
import '../../../core/widgets/campo_data.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../armazens/presentation/campo_armazem.dart';
import '../../produtos/domain/produto.dart';
import '../../produtos/presentation/ecra_produto.dart';
import '../../produtos/presentation/escolher_produto.dart';
import '../../stock/presentation/stock_providers.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../data/leitor_faturas.dart';
import '../data/repositorio_rececao.dart';
import '../domain/fatura.dart';
import '../domain/produto_da_fatura.dart';
import '../domain/rececao.dart';
import 'escolher_fatura.dart';
import 'rececao_providers.dart';

/// Nova receção de mercadoria (compra ou donativo).
class EcraRececao extends ConsumerWidget {
  const EcraRececao({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armazens = ref.watch(armazensProvider);
    final predefinidos = ref.watch(armazensPredefinidosProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receber mercadoria'),
        actions: [
          IconButton(
            tooltip: 'Receções registadas',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(Rotas.rececoes),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch ((armazens, predefinidos)) {
        (AsyncData(value: final lista), AsyncData(value: final p)) =>
          FormularioRececao(armazens: lista, armazemPredefinidoId: p.rececaoId),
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

/// Linha enquanto está a ser preenchida.
class _Linha {
  _Linha(Produto this.produto)
      : proposta = null,
        embalagem = produto.embalagensAtivas.firstOrNull;

  /// Linha vinda da fatura; sem produto fica "por associar" (amarela).
  _Linha.daFatura(PropostaLinha this.proposta)
      : produto = proposta.produto,
        embalagem = proposta.embalagem {
    if (proposta!.quantidade != null) quantidade.text = formatarDecimal(proposta!.quantidade!, casas: 4);
    if (proposta!.preco != null) preco.text = _formatarPreco(proposta!.preco!);
  }

  final Key chave = UniqueKey();
  Produto? produto;
  final PropostaLinha? proposta;
  Embalagem? embalagem;
  DateTime? validade;
  final quantidade = TextEditingController();
  final lote = TextEditingController();
  final preco = TextEditingController();

  bool get porAssociar => produto == null;

  /// O produto foi escolhido pela pessoa (linha amarela ou trocada).
  var escolhidoAMao = false;

  void escolher(Produto p) {
    produto = p;
    escolhidoAMao = true;
    embalagem = p.embalagensAtivas.firstOrNull;
    quantidade.clear();
    preco.clear();
  }

  void dispose() {
    quantidade.dispose();
    lote.dispose();
    preco.dispose();
  }

  LinhaRececao paraLinha() {
    final o = proposta?.origem;
    return LinhaRececao(
      produto: produto!,
      embalagem: embalagem,
      quantidade: lerDecimal(quantidade.text)!,
      loteCodigo: lote.text.trim().isEmpty ? null : lote.text.trim(),
      validade: validade,
      precoEmbalagem: preco.text.trim().isEmpty ? null : lerDecimal(preco.text),
      artigoCodigo: o?.codigoArtigo,
      artigoDescricao: o?.descricao,
      artigoUnidade: o?.unidadeFatura,
      quantidadeFatura: o?.quantidadeFatura,
    );
  }
}

/// Preço com 2 casas quando é exato ao cêntimo; senão até 4 casas.
String _formatarPreco(Decimal p) =>
    p == p.round(scale: 2) ? formatarDecimal(p, casas: 2, fixas: true) : formatarDecimal(p, casas: 4);

String? validarPreco(String? valor) {
  final t = valor?.trim() ?? '';
  if (t.isEmpty) return null;
  final p = lerDecimal(t);
  if (p == null) return 'Escreva só números, por exemplo 1,25.';
  if (p < Decimal.zero) return 'O preço não pode ser negativo.';
  return null;
}

class FormularioRececao extends ConsumerStatefulWidget {
  const FormularioRececao({super.key, required this.armazens, this.armazemPredefinidoId, this.hoje});

  final List<Armazem> armazens;
  final String? armazemPredefinidoId;

  /// Para os testes; por omissão, a data de hoje.
  final DateTime? hoje;

  @override
  ConsumerState<FormularioRececao> createState() => _FormularioRececaoState();
}

class _FormularioRececaoState extends ConsumerState<FormularioRececao> {
  final _form = GlobalKey<FormState>();
  final _fornecedor = TextEditingController();
  final _linhas = <_Linha>[];
  late final DateTime _hoje;
  late String? _armazemId;
  late DateTime _data;
  var _origem = OrigemRececao.compra;
  var _ocupado = false;
  var _semLinhas = false;
  var _porAssociar = false;
  var _aLer = false;
  FaturaLida? _fatura;

  @override
  void initState() {
    super.initState();
    final h = widget.hoje ?? DateTime.now();
    _hoje = DateTime(h.year, h.month, h.day);
    _data = _hoje;
    _armazemId = widget.armazemPredefinidoId;
  }

  @override
  void dispose() {
    _fornecedor.dispose();
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _acrescentar() async {
    final produto = await escolherProduto(context, jaEscolhidos: {
      for (final l in _linhas)
        if (l.produto != null) l.produto!.id!,
    });
    if (produto == null || !mounted) return;
    setState(() {
      _linhas.add(_Linha(produto));
      _semLinhas = false;
    });
  }

  Future<void> _associar(_Linha l) async {
    final produto = await escolherProduto(context);
    if (produto == null || !mounted) return;
    setState(() {
      l.escolher(produto);
      _porAssociar = _linhas.any((x) => x.porAssociar);
    });
  }

  Future<void> _criar(_Linha l) async {
    final rascunho = rascunhoDaFatura(l.proposta!.origem);
    final produto = await ref.read(criarProdutoProvider)(context, nome: rascunho.nome, unidade: rascunho.unidade);
    if (produto == null || !mounted) return;
    setState(() {
      l.escolher(produto);
      _porAssociar = _linhas.any((x) => x.porAssociar);
    });
  }

  Future<void> _lerFatura() async {
    final ficheiro = await ref.read(escolherFaturaProvider)(context);
    if (ficheiro == null || !mounted) return;
    setState(() => _aLer = true);
    try {
      final leitor = ref.read(leitorFaturasProvider);
      final fatura = await leitor.ler(ficheiro.bytes, ficheiro.tipo);
      final associacoes = await leitor.associacoes(fatura);
      final produtos = await ref.read(produtosProvider.future);
      final propostas = juntarFatura(fatura, associacoes, produtos);
      if (!mounted) return;
      setState(() {
        _origem = OrigemRececao.compra;
        if (_fornecedor.text.trim().isEmpty && fatura.fornecedorNome != null) {
          _fornecedor.text = fatura.fornecedorNome!;
        }
        _fatura = fatura;
        _linhas.addAll(propostas.map(_Linha.daFatura));
        _semLinhas = false;
      });
    } on ErroLeituraFatura catch (e) {
      if (mounted) mostrarMensagem(context, e.mensagem);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _aLer = false);
    }
  }

  void _remover(_Linha l) {
    setState(() {
      _linhas.remove(l);
      _porAssociar = _porAssociar && _linhas.any((x) => x.porAssociar);
    });
    l.dispose();
  }

  Future<void> _registar() async {
    final valido = _form.currentState!.validate();
    setState(() {
      _semLinhas = _linhas.isEmpty;
      _porAssociar = _linhas.any((l) => l.porAssociar);
    });
    if (!valido || _linhas.isEmpty || _porAssociar) return;

    final linhas = [for (final l in _linhas) l.paraLinha()];
    final armazem = widget.armazens.firstWhere((a) => a.id == _armazemId);
    final fornecedor = _fornecedor.text.trim();

    final ok = await confirmar(
      context,
      titulo: 'Registar receção?',
      confirmar: 'Registar receção',
      conteudo: _Resumo(
        armazem: armazem.nome,
        data: _data,
        origem: _origem,
        fornecedor: fornecedor.isEmpty ? null : fornecedor,
        linhas: linhas,
        hoje: _hoje,
      ),
    );
    if (!ok || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioRececaoProvider).registar(
            armazemId: armazem.id,
            data: _data,
            origem: _origem,
            fornecedor: fornecedor.isEmpty ? null : fornecedor,
            linhas: linhas,
            fatura: _fatura,
          );
      ref.invalidate(stockProvider);
      ref.invalidate(rececoesProvider);
      if (!mounted) return;
      mostrarMensagem(context, 'Receção registada.');
      await Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.armazens.any((a) => a.ativo)) {
      return const EstadoVazio(
        icone: Icons.warehouse_outlined,
        titulo: 'Não há armazéns ativos',
        texto: 'Crie ou reative um armazém em Definições → Armazéns.',
      );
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
                  aoMudar: (v) => setState(() => _armazemId = v),
                ),
                const SizedBox(height: 16),
                CampoData(
                  rotulo: 'Data da receção',
                  valor: _data,
                  primeira: _hoje.subtract(const Duration(days: 365)),
                  ultima: _hoje,
                  aoMudar: (d) => setState(() => _data = d ?? _hoje),
                ),
                const SizedBox(height: 16),
                SegmentedButton<OrigemRececao>(
                  segments: [
                    for (final o in OrigemRececao.values)
                      ButtonSegment(
                        value: o,
                        label: Text(o.rotulo),
                        icon: Icon(o == OrigemRececao.compra ? Icons.shopping_cart_outlined : Icons.volunteer_activism_outlined),
                      ),
                  ],
                  selected: {_origem},
                  onSelectionChanged: (s) => setState(() => _origem = s.first),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _fornecedor,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 120,
                  decoration: InputDecoration(labelText: '${_origem.rotuloEntidade} (opcional)', counterText: ''),
                ),
                const SizedBox(height: 16),
                if (_aLer)
                  const _ALer()
                else
                  OutlinedButton.icon(
                    onPressed: _ocupado ? null : _lerFatura,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Ler fatura'),
                  ),
                if (_fatura != null) ...[
                  const SizedBox(height: 12),
                  _CartaoFatura(fatura: _fatura!),
                ],
                TituloSecao('Produtos (${_linhas.length})'),
                for (final l in _linhas)
                  Padding(
                    key: l.chave,
                    padding: const EdgeInsets.only(bottom: 12),
                    child: l.porAssociar
                        ? _CartaoPorAssociar(
                            linha: l,
                            aoEscolher: _ocupado ? null : () => _associar(l),
                            aoCriar: _ocupado ? null : () => _criar(l),
                            aoRemover: () => _remover(l),
                          )
                        : _CartaoLinha(
                            linha: l,
                            hoje: _hoje,
                            aoMudar: () => setState(() {}),
                            aoRemover: () => _remover(l),
                            aoTrocar: l.proposta == null || _ocupado ? null : () => _associar(l),
                          ),
                  ),
                if (_porAssociar)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Associe ou tire as linhas a amarelo.',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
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
                  texto: 'Registar receção',
                  icone: Icons.check_rounded,
                  ocupado: _ocupado,
                  aoCarregar: _registar,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _granel = '_granel';

/// Quantidade e unidade tal como vêm na fatura: "6 UN".
String? _quantidadeFatura(LinhaFatura o) {
  if (o.quantidadeFatura == null) return null;
  final q = formatarDecimal(o.quantidadeFatura!, casas: 4);
  return o.unidadeFatura == null ? q : '$q ${o.unidadeFatura}';
}

/// "Na fatura: ARROZ · 1 CX · Total 12,00 €" (o total só quando não há preço).
String _naFatura(LinhaFatura o, {required bool comDescricao, required bool comTotal}) {
  final total = o.totalComIvaCalculado;
  final quantidade = _quantidadeFatura(o);
  final partes = [
    if (comDescricao) [if (o.codigoArtigo != null) o.codigoArtigo!, o.descricao].join(' '),
    ?quantidade,
    if (comTotal && total != null) 'Total ${formatarEuros(total)}',
  ];
  return 'Na fatura: ${partes.join(' · ')}';
}

class _ALer extends StatelessWidget {
  const _ALer();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
        const SizedBox(width: 12),
        Flexible(child: Text('A ler a fatura… pode demorar até meio minuto.', style: Theme.of(context).textTheme.bodyMedium)),
      ],
    );
  }
}

class _CartaoFatura extends StatelessWidget {
  const _CartaoFatura({required this.fatura});

  final FaturaLida fatura;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final partes = [
      'Fatura${fatura.numero == null ? '' : ' ${fatura.numero}'}',
      if (fatura.data != null) formatarData(fatura.data!),
      if (fatura.totalComIva != null) 'Total ${formatarEuros(fatura.totalComIva!)}',
    ];
    final diferenca = diferencaTotais(fatura);
    final soma = fatura.linhas.fold(Decimal.zero, (s, l) => s + (l.totalComIvaCalculado ?? Decimal.zero));
    return Card(
      color: Cores.cobaltoClaro,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_outlined, color: Cores.cobalto),
                const SizedBox(width: 8),
                Expanded(child: Text(partes.join(' · '), style: t.titleSmall)),
              ],
            ),
            if (diferenca != null) ...[
              const SizedBox(height: 8),
              Text(
                'A soma das linhas (${formatarEuros(soma)}) não bate com o total da fatura '
                '(${formatarEuros(fatura.totalComIva!)}). Confirme os preços.',
                style: t.bodyMedium?.copyWith(color: Cores.tomate),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Linha da fatura que a app não sabe a que produto corresponde.
class _CartaoPorAssociar extends StatelessWidget {
  const _CartaoPorAssociar({
    required this.linha,
    required this.aoEscolher,
    required this.aoCriar,
    required this.aoRemover,
  });

  final _Linha linha;
  final VoidCallback? aoEscolher;
  final VoidCallback? aoCriar;
  final VoidCallback aoRemover;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = linha.proposta!.origem;
    return Card(
      color: Cores.gemaClaro,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Cores.gema, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([if (o.codigoArtigo != null) o.codigoArtigo!, o.descricao].join(' '), style: t.titleMedium),
            const SizedBox(height: 4),
            Text('Por associar', style: t.labelLarge?.copyWith(color: Cores.tinta)),
            if (_quantidadeFatura(o) != null || o.totalComIvaCalculado != null)
              Text(_naFatura(o, comDescricao: false, comTotal: true), style: t.bodyMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: aoEscolher,
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Associar a produto'),
                ),
                TextButton.icon(
                  onPressed: aoCriar,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Criar produto'),
                ),
                TextButton.icon(
                  onPressed: aoRemover,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Tirar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoLinha extends StatelessWidget {
  const _CartaoLinha({
    required this.linha,
    required this.hoje,
    required this.aoMudar,
    required this.aoRemover,
    this.aoTrocar,
  });

  final _Linha linha;
  final DateTime hoje;
  final VoidCallback aoMudar;
  final VoidCallback aoRemover;

  /// Só nas linhas lidas da fatura: trocar o produto mantém o artigo da fatura,
  /// para a app aprender a associação certa.
  final VoidCallback? aoTrocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = linha.produto!;
    final u = p.unidadeBase.codigo;
    final proposta = linha.proposta;
    final emb = linha.embalagem;
    final q = lerDecimal(linha.quantidade.text);
    final previsao = (q != null && q > Decimal.zero && emb != null)
        ? '= ${formatarDecimal((q * emb.fator).round(scale: 4))} $u'
        : null;
    final foraDeValidade = linha.validade != null && linha.validade!.isBefore(hoje);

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
            if (proposta != null)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _naFatura(proposta.origem, comDescricao: true, comTotal: linha.preco.text.trim().isEmpty),
                      style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                    ),
                    if (linha.escolhidoAMao)
                      const SizedBox.shrink()
                    else if (proposta.estado == EstadoLinhaFatura.aprendido)
                      Text('Como da última vez', style: t.bodySmall?.copyWith(color: Cores.erva))
                    else if (proposta.estado == EstadoLinhaFatura.sugerido)
                      Text('Sugestão: confirme o produto', style: t.bodySmall?.copyWith(color: Cores.tinta, fontWeight: FontWeight.w600)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: aoTrocar,
                        icon: const Icon(Icons.swap_horiz_rounded),
                        label: const Text('Trocar produto'),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  DropdownButtonFormField<String>(
                    initialValue: emb?.id ?? _granel,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Embalagem'),
                    items: [
                      for (final e in p.embalagensAtivas)
                        DropdownMenuItem(
                          value: e.id,
                          child: Text('${e.designacao} (${formatarDecimal(e.fator)} $u)', overflow: TextOverflow.ellipsis),
                        ),
                      DropdownMenuItem(value: _granel, child: Text('$u a granel')),
                    ],
                    onChanged: (id) {
                      linha.embalagem = p.embalagensAtivas.where((e) => e.id == id).firstOrNull;
                      aoMudar();
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: linha.quantidade,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: emb == null ? 'Quantidade ($u)' : 'Quantidade (embalagens)',
                      helperText: previsao,
                    ),
                    validator: validarQuantidade,
                    onChanged: (_) => aoMudar(),
                  ),
                  const SizedBox(height: 16),
                  CampoData(
                    rotulo: 'Validade',
                    valor: linha.validade,
                    opcional: true,
                    textoVazio: 'Sem validade',
                    primeira: hoje.subtract(const Duration(days: 365)),
                    ultima: DateTime(hoje.year + 10, 12, 31),
                    ajuda: foraDeValidade ? 'Atenção: já passou da validade.' : null,
                    aoMudar: (d) {
                      linha.validade = d;
                      aoMudar();
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: linha.preco,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: emb == null ? 'Preço por $u com IVA (opcional)' : 'Preço por embalagem com IVA (opcional)',
                      suffixText: '€',
                    ),
                    validator: validarPreco,
                    onChanged: proposta == null ? null : (_) => aoMudar(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: linha.lote,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Lote (opcional)',
                      helperText: 'Vazio: a app cria um código.',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resumo mostrado na confirmação.
class _Resumo extends StatelessWidget {
  const _Resumo({
    required this.armazem,
    required this.data,
    required this.origem,
    this.fornecedor,
    required this.linhas,
    required this.hoje,
  });

  final String armazem;
  final DateTime data;
  final OrigemRececao origem;
  final String? fornecedor;
  final List<LinhaRececao> linhas;
  final DateTime hoje;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final total = linhas.fold<Decimal?>(null, (s, l) {
      if (l.precoEmbalagem == null) return s;
      return (s ?? Decimal.zero) + l.precoEmbalagem! * l.quantidade;
    });
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Entra em $armazem, a ${formatarData(data)}.', style: t.bodyLarge),
          Text(fornecedor == null ? origem.rotulo : '${origem.rotulo} · $fornecedor', style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
          const SizedBox(height: 12),
          for (final l in linhas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.produto.nome, style: t.titleSmall),
                  Text(l.resumo, style: t.bodyMedium),
                  if (l.validade != null)
                    Text(
                      l.validade!.isBefore(hoje)
                          ? 'Validade ${formatarData(l.validade!)} (já passou)'
                          : 'Validade ${formatarData(l.validade!)}',
                      style: t.bodySmall?.copyWith(color: l.validade!.isBefore(hoje) ? Cores.tomate : Cores.tintaSuave),
                    ),
                ],
              ),
            ),
          if (total != null) ...[
            const Divider(),
            Text('Valor: ${formatarEuros(total)}', style: t.titleSmall),
          ],
        ],
      ),
    );
  }
}
