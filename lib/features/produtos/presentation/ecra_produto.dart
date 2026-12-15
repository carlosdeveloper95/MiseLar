import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_produtos.dart';
import '../domain/alergenio.dart';
import '../domain/produto.dart';
import '../domain/unidade.dart';
import 'produtos_providers.dart';

/// Criar ou ver/editar um produto. Para a cozinha é só de leitura.
class EcraProduto extends ConsumerWidget {
  const EcraProduto({super.key, this.produtoId});

  /// null = produto novo.
  final String? produtoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessao = ref.watch(sessaoProvider).value;
    final admin = sessao?.eAdministracao ?? false;
    // Criar um produto novo é de quem recebe; alterar um existente é da administração.
    if (produtoId == null) return FormularioProduto(soLeitura: !(sessao?.podeReceber ?? false));

    final produto = ref.watch(produtoProvider(produtoId!));
    return produto.when(
      loading: () => Scaffold(appBar: AppBar(), body: const EstadoCarregamento()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(produtoProvider(produtoId!))),
      ),
      data: (p) => FormularioProduto(key: ValueKey(p.id), produto: p, soLeitura: !admin),
    );
  }
}

class _LinhaEmbalagem {
  _LinhaEmbalagem({this.id, String designacao = '', String fator = ''})
      : designacao = TextEditingController(text: designacao),
        fator = TextEditingController(text: fator);

  final String? id;
  final TextEditingController designacao;
  final TextEditingController fator;

  void dispose() {
    designacao.dispose();
    fator.dispose();
  }
}

/// Abre o formulário de produto novo já preenchido e devolve o produto criado
/// (ou null se a pessoa voltar atrás). Nos testes troca-se por uma função falsa.
final criarProdutoProvider =
    Provider<Future<Produto?> Function(BuildContext, {required String nome, Unidade? unidade})>(
  (ref) => (context, {required nome, unidade}) => Navigator.of(context).push<Produto>(
        MaterialPageRoute(builder: (_) => FormularioProduto(nomeInicial: nome, unidadeInicial: unidade)),
      ),
);

class FormularioProduto extends ConsumerStatefulWidget {
  const FormularioProduto({super.key, this.produto, this.soLeitura = false, this.nomeInicial, this.unidadeInicial});

  final Produto? produto;
  final bool soLeitura;

  /// Só num produto novo: valores com que o formulário abre (por exemplo, lidos de uma fatura).
  final String? nomeInicial;
  final Unidade? unidadeInicial;

  @override
  ConsumerState<FormularioProduto> createState() => _FormularioProdutoState();
}

class _FormularioProdutoState extends ConsumerState<FormularioProduto> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.produto?.nome ?? widget.nomeInicial ?? '');
  late final _categoria = TextEditingController(text: widget.produto?.categoria ?? '');
  final _focoCategoria = FocusNode();
  late final _stockMinimo = TextEditingController(
    text: widget.produto?.stockMinimo == null ? '' : formatarDecimal(widget.produto!.stockMinimo!, casas: 4),
  );
  late Unidade? _unidade = widget.produto?.unidadeBase ?? widget.unidadeInicial;
  late final Set<Alergenio> _alergenios = {...?widget.produto?.alergenios};
  late final List<_LinhaEmbalagem> _embalagens = [
    for (final e in widget.produto?.embalagensAtivas ?? const <Embalagem>[])
      _LinhaEmbalagem(id: e.id, designacao: e.designacao, fator: formatarDecimal(e.fator, casas: 4)),
  ];
  bool _ocupado = false;
  bool _unidadeEmFalta = false;

  bool get _novo => widget.produto == null;
  bool get _leitura => widget.soLeitura;

  @override
  void dispose() {
    _nome.dispose();
    _categoria.dispose();
    _focoCategoria.dispose();
    _stockMinimo.dispose();
    for (final l in _embalagens) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    final valido = _form.currentState!.validate();
    setState(() => _unidadeEmFalta = _unidade == null);
    if (!valido || _unidade == null) return;

    final produto = Produto(
      id: widget.produto?.id,
      nome: _nome.text,
      categoria: _categoria.text,
      unidadeBase: _unidade!,
      stockMinimo: _stockMinimo.text.trim().isEmpty ? null : lerDecimal(_stockMinimo.text),
      alergenios: Alergenio.ordenar(_alergenios),
      embalagens: [
        for (final l in _embalagens) Embalagem(id: l.id, designacao: l.designacao.text, fator: lerDecimal(l.fator.text)!),
      ],
    );

    setState(() => _ocupado = true);
    try {
      final id = await ref.read(repositorioProdutosProvider).guardar(produto);
      ref.invalidate(produtosProvider);
      ref.invalidate(categoriasProvider);
      ref.invalidate(produtoProvider(id));
      // Um produto novo volta para quem abriu o formulário (por exemplo, a receção).
      Produto? guardado;
      if (_novo) {
        try {
          guardado = await ref.read(repositorioProdutosProvider).obter(id);
        } catch (_) {
          guardado = null;
        }
      }
      if (!mounted) return;
      mostrarMensagem(context, 'Produto "${produto.nome.trim()}" guardado.');
      Navigator.of(context).maybePop(guardado);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _alternarAtivo() async {
    final p = widget.produto!;
    if (p.ativo) {
      final sim = await confirmar(
        context,
        titulo: 'Desativar "${p.nome}"?',
        mensagem: 'O produto deixa de aparecer para escolher nas receções e nos pratos. '
            'O stock e o histórico mantêm-se. Pode reativá-lo depois.',
        confirmar: 'Desativar',
        destrutivo: true,
      );
      if (!sim) return;
    }
    try {
      await ref.read(repositorioProdutosProvider).definirAtivo(p.id!, !p.ativo);
      ref.invalidate(produtosProvider);
      ref.invalidate(produtoProvider(p.id!));
      if (mounted) mostrarMensagem(context, p.ativo ? 'Produto desativado.' : 'Produto reativado.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unidade = _unidade?.codigo;
    final categorias = ref.watch(categoriasProvider).value ?? const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_novo ? 'Novo produto' : (_leitura ? widget.produto!.nome : 'Editar produto')),
        actions: [
          if (!_novo && !_leitura)
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (_) => _alternarAtivo(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'ativo',
                  child: Text(widget.produto!.ativo ? 'Desativar produto' : 'Reativar produto'),
                ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: _leitura
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: BotaoOcupado(
                  texto: _novo ? 'Criar produto' : 'Guardar alterações',
                  ocupado: _ocupado,
                  aoCarregar: _guardar,
                ),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Conteudo(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_leitura) ...[
                      const SizedBox(height: 8),
                      const Aviso('Só a administração pode alterar produtos.'),
                    ],
                    if (!_novo && !widget.produto!.ativo) ...[
                      const SizedBox(height: 8),
                      const Aviso('Este produto está desativado.'),
                    ],
                    const TituloSecao('Produto'),
                    TextFormField(
                      controller: _nome,
                      enabled: !_leitura,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Arroz agulha'),
                      validator: (v) => validarObrigatorio(v, 'Indique o nome do produto.'),
                    ),
                    const SizedBox(height: 16),
                    RawAutocomplete<String>(
                      textEditingController: _categoria,
                      focusNode: _focoCategoria,
                      optionsBuilder: (valor) {
                        final termo = valor.text.trim().toLowerCase();
                        return categorias.where((c) => c.toLowerCase().contains(termo) && c.toLowerCase() != termo);
                      },
                      fieldViewBuilder: (context, controlador, foco, aoSubmeter) => TextFormField(
                        controller: controlador,
                        focusNode: foco,
                        enabled: !_leitura,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Categoria (opcional)',
                          hintText: 'Ex.: Mercearia, Laticínios, Carne',
                        ),
                      ),
                      optionsViewBuilder: (context, escolher, opcoes) => Align(
                        alignment: Alignment.topLeft,
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(12),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 400),
                            child: ListView(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              children: [
                                for (final o in opcoes) ListTile(title: Text(o), onTap: () => escolher(o)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text('Unidade base', style: t.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      'O stock conta-se nesta unidade.',
                      style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<Unidade>(
                      segments: [
                        for (final u in Unidade.values) ButtonSegment(value: u, label: Text('${u.rotulo} (${u.codigo})')),
                      ],
                      selected: {?_unidade},
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      onSelectionChanged: _leitura
                          ? null
                          : (s) => setState(() {
                                _unidade = s.isEmpty ? _unidade : s.first;
                                _unidadeEmFalta = false;
                              }),
                    ),
                    if (_unidadeEmFalta)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Text('Escolha a unidade base.', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
                      ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _stockMinimo,
                      enabled: !_leitura,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Stock mínimo (opcional)',
                        helperText: 'Abaixo deste valor o produto aparece nos alertas.',
                        suffixText: unidade,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final q = lerDecimal(v);
                        if (q == null) return 'Escreva só números, por exemplo 2,5.';
                        if (q < Decimal.zero) return 'O stock mínimo não pode ser negativo.';
                        return null;
                      },
                    ),
                    const TituloSecao('Embalagens'),
                    Text(
                      'Como o produto chega. Ex.: "Pacote 1 kg" equivale a 1 kg; "Caixa 12 un" equivale a 12 un.',
                      style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                    ),
                    const SizedBox(height: 12),
                    for (final (i, l) in _embalagens.indexed) ...[
                      _CampoEmbalagem(
                        linha: l,
                        unidade: unidade,
                        soLeitura: _leitura,
                        aoRemover: () => setState(() => _embalagens.removeAt(i).dispose()),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_embalagens.isEmpty && _leitura)
                      Text('Sem embalagens.', style: t.bodyLarge?.copyWith(color: Cores.tintaSuave)),
                    if (!_leitura)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _embalagens.add(_LinhaEmbalagem())),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Acrescentar embalagem'),
                      ),
                    const TituloSecao('Alergénios'),
                    Text(
                      'Marque os que o produto contém.',
                      style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in Alergenio.values)
                          FilterChip(
                            label: Text(a.rotulo),
                            selected: _alergenios.contains(a),
                            selectedColor: Cores.gemaClaro,
                            checkmarkColor: Cores.tinta,
                            onSelected: _leitura
                                ? null
                                : (v) => setState(() => v ? _alergenios.add(a) : _alergenios.remove(a)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CampoEmbalagem extends StatelessWidget {
  const _CampoEmbalagem({required this.linha, required this.unidade, required this.soLeitura, required this.aoRemover});

  final _LinhaEmbalagem linha;
  final String? unidade;
  final bool soLeitura;
  final VoidCallback aoRemover;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: TextFormField(
            controller: linha.designacao,
            enabled: !soLeitura,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Embalagem', hintText: 'Ex.: Pacote 1 kg'),
            validator: (v) => validarObrigatorio(v, 'Indique a embalagem.'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextFormField(
            controller: linha.fator,
            enabled: !soLeitura,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Equivale a', suffixText: unidade),
            validator: validarQuantidade,
          ),
        ),
        if (!soLeitura)
          IconButton(
            tooltip: 'Remover embalagem',
            padding: const EdgeInsets.only(top: 12),
            icon: const Icon(Icons.close_rounded),
            onPressed: aoRemover,
          ),
      ],
    );
  }
}
