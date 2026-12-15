import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/campo_data.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../armazens/domain/armazem.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../armazens/presentation/campo_armazem.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../menus/domain/menu.dart';
import '../../menus/presentation/menus_providers.dart';
import '../../pratos/domain/prato.dart';
import '../../pratos/presentation/pratos_providers.dart';
import '../../produtos/presentation/etiquetas_alergenios.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_refeicoes.dart';
import '../domain/refeicao.dart';
import 'refeicoes_providers.dart';

/// Servir refeição: o que se gastou sai do stock da cozinha por FEFO.
class EcraServirRefeicao extends ConsumerWidget {
  const EcraServirRefeicao({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armazens = ref.watch(armazensProvider);
    final predefinidos = ref.watch(armazensPredefinidosProvider);
    final menus = ref.watch(menusProvider);
    final admin = ref.watch(sessaoProvider).value?.podePratosMenus ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Servir refeição'),
        actions: [
          IconButton(
            tooltip: 'Refeições registadas',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(Rotas.refeicoes),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch ((armazens, predefinidos, menus)) {
        (AsyncError(:final error), _, _) || (_, AsyncError(:final error), _) || (_, _, AsyncError(:final error)) =>
          EstadoErro(
            erro: error,
            aoTentarOutraVez: () {
              ref.invalidate(armazensProvider);
              ref.invalidate(armazensPredefinidosProvider);
              ref.invalidate(menusProvider);
            },
          ),
        (AsyncData(value: final lista), AsyncData(value: final p), AsyncData(value: final m)) =>
          m.any((x) => x.ativo)
              ? FormularioRefeicao(
                  armazens: lista,
                  armazemPredefinidoId: p.destinoTransferenciasId,
                  menus: m.where((x) => x.ativo).toList(),
                )
              : EstadoVazio(
                  icone: Icons.menu_book_outlined,
                  titulo: 'Ainda não há menus',
                  texto: admin
                      ? 'Para servir uma refeição, crie primeiro os pratos e os menus (no ecrã inicial).'
                      : 'Para servir uma refeição, é preciso criar primeiro os pratos e os menus (peça a quem trata deles).',
                ),
        _ => const EstadoCarregamento(),
      },
    );
  }
}

class _Linha {
  _Linha(this.menu);

  final Key chave = UniqueKey();
  final Menu menu;
  final pessoas = TextEditingController();

  void dispose() => pessoas.dispose();
}

class FormularioRefeicao extends ConsumerStatefulWidget {
  const FormularioRefeicao({
    super.key,
    required this.armazens,
    this.armazemPredefinidoId,
    required this.menus,
    this.agora,
  });

  final List<Armazem> armazens;
  final String? armazemPredefinidoId;

  /// Menus ativos.
  final List<Menu> menus;

  /// Para os testes (a refeição proposta depende da hora).
  final DateTime? agora;

  @override
  ConsumerState<FormularioRefeicao> createState() => _FormularioRefeicaoState();
}

class _FormularioRefeicaoState extends ConsumerState<FormularioRefeicao> {
  final _form = GlobalKey<FormState>();
  final _linhas = <_Linha>[];
  late final DateTime _agora = widget.agora ?? DateTime.now();
  late DateTime _data = DateTime(_agora.year, _agora.month, _agora.day);
  late TipoRefeicao _refeicao = TipoRefeicao.sugerida(_agora);
  late String? _armazemId = widget.armazens.any((a) => a.ativo && a.id == widget.armazemPredefinidoId)
      ? widget.armazemPredefinidoId
      : widget.armazens.where((a) => a.ativo).firstOrNull?.id;
  var _ocupado = false;
  var _semLinhas = false;

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  String get _nomeArmazem => widget.armazens.where((a) => a.id == _armazemId).firstOrNull?.nome ?? '';

  int get _totalPessoas => _linhas.fold(0, (s, l) => s + (int.tryParse(l.pessoas.text.trim()) ?? 0));

  Future<void> _acrescentar() async {
    final escolhidos = {for (final l in _linhas) l.menu.id};
    final menu = await escolherMenu(
      context,
      menus: widget.menus.where((m) => !escolhidos.contains(m.id)).toList(),
      pratos: ref.read(pratosProvider).value ?? const [],
    );
    if (menu == null || !mounted) return;
    setState(() {
      _linhas.add(_Linha(menu));
      _semLinhas = false;
    });
  }

  void _remover(_Linha l) {
    setState(() => _linhas.remove(l));
    l.dispose();
  }

  Future<void> _servir() async {
    final valido = _form.currentState!.validate();
    setState(() => _semLinhas = _linhas.isEmpty);
    if (!valido || _linhas.isEmpty) return;

    final linhas = [for (final l in _linhas) LinhaRefeicao(menuId: l.menu.id!, pessoas: int.parse(l.pessoas.text.trim()))];
    final repo = ref.read(repositorioRefeicoesProvider);
    setState(() => _ocupado = true);
    List<SaidaRefeicao> saidas;
    List<RefeicaoRegistada> anteriores;
    try {
      saidas = await repo.previsualizar(armazemId: _armazemId!, linhas: linhas, data: _data);
      anteriores = await ref.read(refeicoesProvider.future).catchError((_) => <RefeicaoRegistada>[]);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
      return;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    if (!mounted) return;

    final repetida = anteriores
        .where((r) => !r.anulada && r.refeicao == _refeicao && r.armazemId == _armazemId && dataIso(r.data) == dataIso(_data))
        .firstOrNull;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ConfirmarRefeicao(
        refeicao: _refeicao,
        data: _data,
        armazem: _nomeArmazem,
        linhas: [for (final l in _linhas) (menu: l.menu.nome, pessoas: int.parse(l.pessoas.text.trim()))],
        saidas: saidas,
        repetida: repetida,
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _ocupado = true);
    try {
      await repo.servir(armazemId: _armazemId!, refeicao: _refeicao, linhas: linhas, data: _data);
      ref.invalidate(stockProvider);
      ref.invalidate(refeicoesProvider);
      if (!mounted) return;
      final faltas = saidas.where((s) => s.emFalta).length;
      mostrarMensagem(
        context,
        'Refeição registada (${_refeicao.rotulo}).'
        '${faltas == 0 ? '' : ' Ficou falta de stock de $faltas ${faltas == 1 ? 'produto' : 'produtos'}.'}',
      );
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
    final hoje = DateTime(_agora.year, _agora.month, _agora.day);
    final total = _totalPessoas;

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Conteudo(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in TipoRefeicao.values)
                      ChoiceChip(
                        label: Text(r.rotulo),
                        selected: _refeicao == r,
                        onSelected: (_) => setState(() => _refeicao = r),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                CampoData(
                  rotulo: 'Data',
                  valor: _data,
                  primeira: hoje.subtract(const Duration(days: 60)),
                  ultima: hoje,
                  aoMudar: (d) => setState(() => _data = d ?? _data),
                ),
                const SizedBox(height: 16),
                CampoArmazem(
                  rotulo: 'Sai de',
                  armazens: widget.armazens,
                  valor: _armazemId,
                  aoMudar: (v) => setState(() => _armazemId = v),
                ),
                TituloSecao(total == 0 ? 'Menus servidos' : 'Menus servidos · $total ${total == 1 ? 'pessoa' : 'pessoas'}'),
                for (final l in _linhas)
                  Padding(
                    key: l.chave,
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CartaoMenu(linha: l, aoMudar: () => setState(() {}), aoRemover: () => _remover(l)),
                  ),
                if (_semLinhas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('Acrescente pelo menos um menu.', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
                  ),
                if (_linhas.length < widget.menus.length)
                  OutlinedButton.icon(
                    onPressed: _ocupado ? null : _acrescentar,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Acrescentar menu'),
                  ),
                const SizedBox(height: 24),
                BotaoOcupado(
                  texto: 'Servir ${_refeicao.rotulo.toLowerCase()}',
                  icone: Icons.restaurant_rounded,
                  ocupado: _ocupado,
                  aoCarregar: _servir,
                ),
                const SizedBox(height: 8),
                Text(
                  'Antes de gravar, mostra os ingredientes que vão sair.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartaoMenu extends StatelessWidget {
  const _CartaoMenu({required this.linha, required this.aoMudar, required this.aoRemover});

  final _Linha linha;
  final VoidCallback aoMudar;
  final VoidCallback aoRemover;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = linha.menu;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(m.nome, style: t.titleMedium)),
                IconButton(tooltip: 'Tirar ${m.nome}', icon: const Icon(Icons.delete_outline_rounded), onPressed: aoRemover),
              ],
            ),
            if (m.alergenios.isNotEmpty) ...[
              EtiquetasAlergenios(m.alergenios),
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextFormField(
                controller: linha.pessoas,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Pessoas', prefixIcon: Icon(Icons.people_outline_rounded)),
                validator: (v) => validarInteiro(v, minimo: 1, maximo: 10000),
                onChanged: (_) => aoMudar(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirmação antes de servir: o que sai, o que falta e os alergénios.
class ConfirmarRefeicao extends StatelessWidget {
  const ConfirmarRefeicao({
    super.key,
    required this.refeicao,
    required this.data,
    required this.armazem,
    required this.linhas,
    required this.saidas,
    this.repetida,
  });

  final TipoRefeicao refeicao;
  final DateTime data;
  final String armazem;
  final List<({String menu, int pessoas})> linhas;
  final List<SaidaRefeicao> saidas;

  /// Uma refeição igual (mesmo dia, refeição e armazém) já registada.
  final RefeicaoRegistada? repetida;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final suave = t.bodyMedium?.copyWith(color: Cores.tintaSuave);
    final faltas = saidas.where((s) => s.emFalta).toList();
    final foraValidade = saidas.where((s) => s.usaForaValidade).toList();
    final nome = refeicao.rotulo.toLowerCase();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            children: [
              Text('Servir $nome?', style: t.titleLarge),
              const SizedBox(height: 4),
              Text('${formatarData(data)} · sai de $armazem', style: t.bodyLarge?.copyWith(color: Cores.tintaSuave)),
              Text(linhas.map((l) => '${l.menu} × ${l.pessoas}').join(' · '), style: t.bodyLarge),
              if (repetida != null) ...[
                const SizedBox(height: 12),
                Aviso(
                  'Já foi registada uma refeição "${refeicao.rotulo}" neste dia em $armazem '
                  '(${repetida!.pessoas} pessoas). '
                  'Confirme que não está a registar o mesmo duas vezes.',
                  tipo: TipoAviso.atencao,
                ),
              ],
              if (faltas.isNotEmpty) ...[
                const SizedBox(height: 12),
                Aviso(
                  'Falta stock de ${faltas.length} ${faltas.length == 1 ? 'produto' : 'produtos'} em $armazem. '
                  'Pode servir na mesma: a falta fica registada e aparece nos alertas até acertar numa contagem.',
                  tipo: TipoAviso.perigo,
                ),
              ],
              if (foraValidade.isNotEmpty) ...[
                const SizedBox(height: 12),
                Aviso(
                  'Pelo FEFO, sai stock de lotes fora de validade: '
                  '${foraValidade.map((s) => s.produtoNome).join(', ')}. Confirme ou abata esses lotes.',
                  tipo: TipoAviso.atencao,
                ),
              ],
              const TituloSecao('Alergénios presentes'),
              EtiquetasAlergenios(alergeniosDaRefeicao(saidas)),
              TituloSecao('Ingredientes a sair (${saidas.length})'),
              for (final s in saidas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 10),
                        child: Icon(
                          s.emFalta ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                          size: 20,
                          color: s.emFalta ? Cores.tomate : Cores.erva,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.produtoNome, style: t.titleSmall),
                            if (s.emFalta)
                              Text(
                                'Há ${formatarDecimal(s.disponivel)} ${s.unidade} · faltam ${formatarDecimal(s.falta)} ${s.unidade}',
                                style: t.bodyMedium?.copyWith(color: Cores.tomate),
                              )
                            else
                              Text('Há ${formatarDecimal(s.disponivel)} ${s.unidade}', style: suave),
                            if (s.usaForaValidade)
                              Text('${formatarDecimal(s.foraValidade)} ${s.unidade} de lote fora de validade',
                                  style: t.bodyMedium?.copyWith(color: Cores.tinta, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${formatarDecimal(s.quantidade)} ${s.unidade}', style: t.titleSmall),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: LayoutBuilder(
              builder: (context, limites) {
                final corrigir = OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Corrigir'),
                );
                final servir = FilledButton(
                  style: faltas.isEmpty ? null : FilledButton.styleFrom(backgroundColor: Cores.tomate),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(faltas.isEmpty ? 'Servir' : 'Servir mesmo assim'),
                );
                // Em telemóveis estreitos os botões ficam um por cima do outro,
                // para nenhum texto se partir em duas linhas.
                if (limites.maxWidth < 400) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [servir, const SizedBox(height: 8), corrigir],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: corrigir),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: servir),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Folha para escolher um menu ativo.
Future<Menu?> escolherMenu(BuildContext context, {required List<Menu> menus, List<Prato> pratos = const []}) {
  return showModalBottomSheet<Menu>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _EscolherMenu(menus: menus, pratos: pratos)),
  );
}

class _EscolherMenu extends StatefulWidget {
  const _EscolherMenu({required this.menus, required this.pratos});

  final List<Menu> menus;
  final List<Prato> pratos;

  @override
  State<_EscolherMenu> createState() => _EscolherMenuState();
}

class _EscolherMenuState extends State<_EscolherMenu> {
  final _pesquisa = TextEditingController();

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final porId = {for (final p in widget.pratos) p.id: p.nome};
    String nomesPratos(Menu m) => m.pratoIds.map((id) => porId[id]).nonNulls.join(' · ');
    final visiveis = widget.menus.where((m) => contemTermo('${m.nome} ${nomesPratos(m)}', _pesquisa.text)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Escolher menu', style: t.titleLarge),
                const SizedBox(height: 12),
                TextField(
                  controller: _pesquisa,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: 'Procurar menu ou prato', prefixIcon: Icon(Icons.search_rounded)),
                ),
              ],
            ),
          ),
          Expanded(
            child: visiveis.isEmpty
                ? const EstadoVazio(
                    icone: Icons.search_off_rounded,
                    titulo: 'Nenhum menu encontrado',
                    texto: 'Experimente escrever só parte do nome.',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      for (final m in visiveis)
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            onTap: () => Navigator.of(context).pop(m),
                            title: Text(m.nome),
                            trailing: const Icon(Icons.add_rounded),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (nomesPratos(m).isNotEmpty) Text(nomesPratos(m), style: t.bodyMedium),
                                if (m.alergenios.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  EtiquetasAlergenios(m.alergenios),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
