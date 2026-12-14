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
import '../../menus/presentation/menus_providers.dart';
import '../../produtos/domain/alergenio.dart';
import '../../produtos/domain/unidade.dart';
import '../../produtos/presentation/escolher_produto.dart';
import '../../produtos/presentation/etiquetas_alergenios.dart';
import '../data/repositorio_pratos.dart';
import '../domain/prato.dart';
import '../domain/quantidade_por_pessoa.dart';
import '../domain/tipo_prato.dart';
import 'pratos_providers.dart';

/// Criar ou ver/editar um prato (ficha técnica). Para a cozinha é só de leitura.
class EcraPrato extends ConsumerWidget {
  const EcraPrato({super.key, this.pratoId});

  /// null = prato novo.
  final String? pratoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(sessaoProvider).value?.eAdministracao ?? false;
    if (pratoId == null) return FormularioPrato(soLeitura: !admin);

    return ref.watch(pratosProvider).when(
          loading: () => Scaffold(appBar: AppBar(), body: const EstadoCarregamento()),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(pratosProvider)),
          ),
          data: (pratos) {
            final p = pratos.where((p) => p.id == pratoId).firstOrNull;
            if (p == null) {
              return Scaffold(
                appBar: AppBar(),
                body: const EstadoVazio(
                  icone: Icons.search_off_rounded,
                  titulo: 'Prato não encontrado',
                  texto: 'Pode ter sido apagado por outra pessoa.',
                ),
              );
            }
            return FormularioPrato(key: ValueKey(p.id), prato: p, soLeitura: !admin);
          },
        );
  }
}

class _LinhaIngrediente {
  _LinhaIngrediente({
    required this.produtoId,
    required this.nome,
    required this.unidadeBase,
    required this.alergenios,
    required this.ativo,
    required this.unidade,
    String quantidade = '',
  }) : quantidade = TextEditingController(text: quantidade);

  final String produtoId;
  final String nome;
  final Unidade unidadeBase;
  final List<Alergenio> alergenios;
  final bool ativo;
  String unidade;
  final TextEditingController quantidade;
}

class FormularioPrato extends ConsumerStatefulWidget {
  const FormularioPrato({super.key, this.prato, this.soLeitura = false});

  final Prato? prato;
  final bool soLeitura;

  @override
  ConsumerState<FormularioPrato> createState() => _FormularioPratoState();
}

class _FormularioPratoState extends ConsumerState<FormularioPrato> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.prato?.nome ?? '');
  late TipoPrato? _tipo = widget.prato?.tipo;
  late final List<_LinhaIngrediente> _linhas = [
    for (final i in widget.prato?.ingredientes ?? const <Ingrediente>[])
      _LinhaIngrediente(
        produtoId: i.produtoId,
        nome: i.produtoNome,
        unidadeBase: i.unidadeBase,
        alergenios: i.alergenios,
        ativo: i.produtoAtivo,
        unidade: i.unidadeIndicada,
        quantidade: formatarDecimal(deBase(i.quantidade, i.unidadeIndicada), casas: 6),
      ),
  ];
  bool _ocupado = false;
  bool _tipoEmFalta = false;
  bool _semIngredientes = false;

  bool get _novo => widget.prato == null;
  bool get _leitura => widget.soLeitura;

  /// União dos alergénios dos ingredientes escolhidos (o servidor calcula o mesmo).
  List<Alergenio> get _alergenios => Alergenio.ordenar({for (final l in _linhas) ...l.alergenios});

  @override
  void dispose() {
    _nome.dispose();
    for (final l in _linhas) {
      l.quantidade.dispose();
    }
    super.dispose();
  }

  Future<void> _acrescentar() async {
    final p = await escolherProduto(context, jaEscolhidos: {for (final l in _linhas) l.produtoId});
    if (p == null || !mounted) return;
    setState(() {
      _semIngredientes = false;
      _linhas.add(_LinhaIngrediente(
        produtoId: p.id!,
        nome: p.nome,
        unidadeBase: p.unidadeBase,
        alergenios: p.alergenios,
        ativo: p.ativo,
        unidade: unidadesPossiveis(p.unidadeBase).first,
      ));
    });
  }

  Future<void> _guardar() async {
    final valido = _form.currentState!.validate();
    setState(() {
      _tipoEmFalta = _tipo == null;
      _semIngredientes = _linhas.isEmpty;
    });
    if (!valido || _tipo == null || _linhas.isEmpty) return;

    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioPratosProvider).guardar(
            id: widget.prato?.id,
            nome: _nome.text,
            tipo: _tipo!,
            ingredientes: [
              for (final l in _linhas)
                IngredienteEscrito(produtoId: l.produtoId, quantidade: lerDecimal(l.quantidade.text)!, unidade: l.unidade),
            ],
          );
      ref.invalidate(pratosProvider);
      ref.invalidate(menusProvider);
      if (!mounted) return;
      mostrarMensagem(context, 'Prato "${_nome.text.trim()}" guardado.');
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _alternarAtivo() async {
    final p = widget.prato!;
    if (p.ativo) {
      final sim = await confirmar(
        context,
        titulo: 'Desativar "${p.nome}"?',
        mensagem: 'O prato deixa de aparecer para escolher nos menus novos. '
            'Os menus que já o têm mantêm-no. Pode reativá-lo depois.',
        confirmar: 'Desativar',
        destrutivo: true,
      );
      if (!sim) return;
    }
    try {
      await ref.read(repositorioPratosProvider).definirAtivo(p.id!, !p.ativo);
      ref.invalidate(pratosProvider);
      ref.invalidate(menusProvider);
      if (mounted) mostrarMensagem(context, p.ativo ? 'Prato desativado.' : 'Prato reativado.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_novo ? 'Novo prato' : (_leitura ? widget.prato!.nome : 'Editar prato')),
        actions: [
          if (!_novo && !_leitura)
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (_) => _alternarAtivo(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'ativo',
                  child: Text(widget.prato!.ativo ? 'Desativar prato' : 'Reativar prato'),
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
                  texto: _novo ? 'Criar prato' : 'Guardar alterações',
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
                      const Aviso('Só a administração pode alterar pratos.'),
                    ],
                    if (!_novo && !widget.prato!.ativo) ...[
                      const SizedBox(height: 8),
                      const Aviso('Este prato está desativado.'),
                    ],
                    const TituloSecao('Prato'),
                    TextFormField(
                      controller: _nome,
                      enabled: !_leitura,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Arroz de frango'),
                      validator: (v) => validarObrigatorio(v, 'Indique o nome do prato.'),
                    ),
                    const SizedBox(height: 20),
                    Text('Tipo', style: t.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tipo in TipoPrato.values)
                          ChoiceChip(
                            label: Text(tipo.rotulo),
                            selected: _tipo == tipo,
                            onSelected: _leitura
                                ? null
                                : (_) => setState(() {
                                      _tipo = tipo;
                                      _tipoEmFalta = false;
                                    }),
                          ),
                      ],
                    ),
                    if (_tipoEmFalta)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Text('Escolha o tipo de prato.', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
                      ),
                    const TituloSecao('Alergénios do prato'),
                    Text(
                      'Calculados a partir dos ingredientes.',
                      style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                    ),
                    const SizedBox(height: 8),
                    EtiquetasAlergenios(
                      _alergenios,
                      vazio: _linhas.isEmpty ? 'Acrescente ingredientes para ver os alergénios.' : 'Sem alergénios declarados',
                    ),
                    const TituloSecao('Ingredientes por pessoa'),
                    if (!_leitura) ...[
                      Text(
                        'Quanto leva cada pessoa. Ex.: 80 g de arroz, 1 un de ovo.',
                        style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                      ),
                      const SizedBox(height: 12),
                    ],
                    for (final (i, l) in _linhas.indexed) ...[
                      _CartaoIngrediente(
                        key: ObjectKey(l),
                        linha: l,
                        soLeitura: _leitura,
                        aoMudarUnidade: (u) => setState(() => l.unidade = u),
                        aoRemover: () => setState(() => _linhas.removeAt(i).quantidade.dispose()),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_semIngredientes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12, left: 4),
                        child: Text(
                          'Acrescente pelo menos um ingrediente.',
                          style: t.bodyMedium?.copyWith(color: Cores.tomate),
                        ),
                      ),
                    if (!_leitura)
                      OutlinedButton.icon(
                        onPressed: _acrescentar,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Acrescentar ingrediente'),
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

class _CartaoIngrediente extends StatelessWidget {
  const _CartaoIngrediente({
    super.key,
    required this.linha,
    required this.soLeitura,
    required this.aoMudarUnidade,
    required this.aoRemover,
  });

  final _LinhaIngrediente linha;
  final bool soLeitura;
  final ValueChanged<String> aoMudarUnidade;
  final VoidCallback aoRemover;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unidades = unidadesPossiveis(linha.unidadeBase);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(linha.nome, style: t.titleMedium)),
                if (!soLeitura)
                  IconButton(
                    tooltip: 'Remover ingrediente',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: aoRemover,
                  ),
              ],
            ),
            if (!linha.ativo)
              Text('Produto desativado', style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
            if (linha.alergenios.isNotEmpty) ...[
              const SizedBox(height: 4),
              EtiquetasAlergenios(linha.alergenios),
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: linha.quantidade,
                      enabled: !soLeitura,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Por pessoa', suffixText: unidades.length == 1 ? linha.unidade : null),
                      validator: validarQuantidade,
                    ),
                  ),
                  if (unidades.length > 1) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: DropdownButtonFormField<String>(
                        initialValue: linha.unidade,
                        decoration: const InputDecoration(labelText: 'Unidade'),
                        items: [for (final u in unidades) DropdownMenuItem(value: u, child: Text(u))],
                        onChanged: soLeitura ? null : (u) => aoMudarUnidade(u!),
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
