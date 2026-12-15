import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../pratos/domain/prato.dart';
import '../../pratos/presentation/ecra_pratos.dart';
import '../../pratos/presentation/pratos_providers.dart';
import '../../produtos/domain/alergenio.dart';
import '../../produtos/presentation/etiquetas_alergenios.dart';
import '../data/repositorio_menus.dart';
import '../domain/menu.dart';
import 'menus_providers.dart';

/// Ordena os pratos de um menu: Sopa, Prato, Sobremesa, Outro (e, dentro de cada tipo, pela ordem em que foram escolhidos).
List<Prato> ordenarPratosDoMenu(List<Prato> pratos) {
  final indice = {for (final (i, p) in pratos.indexed) p: i};
  return [...pratos]..sort((a, b) {
      final c = a.tipo.index.compareTo(b.tipo.index);
      return c != 0 ? c : indice[a]!.compareTo(indice[b]!);
    });
}

/// Criar ou ver/editar um menu. Para a cozinha é só de leitura.
class EcraMenu extends ConsumerWidget {
  const EcraMenu({super.key, this.menuId});

  /// null = menu novo.
  final String? menuId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(sessaoProvider).value?.podePratosMenus ?? false;
    final menus = ref.watch(menusProvider);
    final pratos = ref.watch(pratosProvider);

    void recarregar() {
      ref.invalidate(menusProvider);
      ref.invalidate(pratosProvider);
    }

    return switch ((menus, pratos)) {
      (AsyncError(:final error), _) || (_, AsyncError(:final error)) => Scaffold(
          appBar: AppBar(),
          body: EstadoErro(erro: error, aoTentarOutraVez: recarregar),
        ),
      (AsyncData(value: final listaMenus), AsyncData(value: final listaPratos)) => () {
          if (menuId == null) return FormularioMenu(pratosDisponiveis: listaPratos, soLeitura: !admin);
          final m = listaMenus.where((m) => m.id == menuId).firstOrNull;
          if (m == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const EstadoVazio(
                icone: Icons.search_off_rounded,
                titulo: 'Menu não encontrado',
                texto: 'Pode ter sido apagado por outra pessoa.',
              ),
            );
          }
          return FormularioMenu(key: ValueKey(m.id), menu: m, pratosDisponiveis: listaPratos, soLeitura: !admin);
        }(),
      _ => Scaffold(appBar: AppBar(), body: const EstadoCarregamento()),
    };
  }
}

class FormularioMenu extends ConsumerStatefulWidget {
  const FormularioMenu({super.key, this.menu, required this.pratosDisponiveis, this.soLeitura = false});

  final Menu? menu;

  /// Todos os pratos da instituição (para mostrar os do menu e escolher novos).
  final List<Prato> pratosDisponiveis;
  final bool soLeitura;

  @override
  ConsumerState<FormularioMenu> createState() => _FormularioMenuState();
}

class _FormularioMenuState extends ConsumerState<FormularioMenu> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.menu?.nome ?? '');
  late List<Prato> _pratos = ordenarPratosDoMenu([
    for (final id in widget.menu?.pratoIds ?? const <String>[]) ?widget.pratosDisponiveis.where((p) => p.id == id).firstOrNull,
  ]);
  bool _ocupado = false;
  bool _semPratos = false;

  bool get _novo => widget.menu == null;
  bool get _leitura => widget.soLeitura;

  List<Alergenio> get _alergenios => Alergenio.ordenar({for (final p in _pratos) ...p.alergenios});

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _acrescentar() async {
    final escolhidos = {for (final p in _pratos) p.id!};
    final p = await escolherPrato(
      context,
      pratos: widget.pratosDisponiveis.where((p) => p.ativo && !escolhidos.contains(p.id)).toList(),
    );
    if (p == null || !mounted) return;
    setState(() {
      _semPratos = false;
      _pratos = ordenarPratosDoMenu([..._pratos, p]);
    });
  }

  Future<void> _guardar() async {
    final valido = _form.currentState!.validate();
    setState(() => _semPratos = _pratos.isEmpty);
    if (!valido || _pratos.isEmpty) return;

    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioMenusProvider).guardar(
            id: widget.menu?.id,
            nome: _nome.text,
            pratoIds: [for (final p in _pratos) p.id!],
          );
      ref.invalidate(menusProvider);
      if (!mounted) return;
      mostrarMensagem(context, 'Menu "${_nome.text.trim()}" guardado.');
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _alternarAtivo() async {
    final m = widget.menu!;
    if (m.ativo) {
      final sim = await confirmar(
        context,
        titulo: 'Desativar "${m.nome}"?',
        mensagem: 'O menu deixa de aparecer para servir refeições. Pode reativá-lo depois.',
        confirmar: 'Desativar',
        destrutivo: true,
      );
      if (!sim) return;
    }
    try {
      await ref.read(repositorioMenusProvider).definirAtivo(m.id!, !m.ativo);
      ref.invalidate(menusProvider);
      if (mounted) mostrarMensagem(context, m.ativo ? 'Menu desativado.' : 'Menu reativado.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_novo ? 'Novo menu' : (_leitura ? widget.menu!.nome : 'Editar menu')),
        actions: [
          if (!_novo && !_leitura)
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (_) => _alternarAtivo(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'ativo', child: Text(widget.menu!.ativo ? 'Desativar menu' : 'Reativar menu')),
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
                  texto: _novo ? 'Criar menu' : 'Guardar alterações',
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
                      const Aviso('Não tem permissão para alterar menus.'),
                    ],
                    if (!_novo && !widget.menu!.ativo) ...[
                      const SizedBox(height: 8),
                      const Aviso('Este menu está desativado.'),
                    ],
                    const TituloSecao('Menu'),
                    TextFormField(
                      controller: _nome,
                      enabled: !_leitura,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Menu normal, Dieta mole'),
                      validator: (v) => validarObrigatorio(v, 'Indique o nome do menu.'),
                    ),
                    const TituloSecao('Alergénios do menu'),
                    EtiquetasAlergenios(
                      _alergenios,
                      vazio: _pratos.isEmpty ? 'Acrescente pratos para ver os alergénios.' : 'Sem alergénios declarados',
                    ),
                    const TituloSecao('Pratos'),
                    if (_pratos.isNotEmpty)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final (i, p) in _pratos.indexed) ...[
                              if (i > 0) const Divider(),
                              LinhaPrato(
                                prato: p,
                                trailing: _leitura
                                    ? Text(p.tipo.rotulo, style: t.labelMedium)
                                    : IconButton(
                                        tooltip: 'Tirar do menu',
                                        icon: const Icon(Icons.close_rounded),
                                        onPressed: () => setState(() => _pratos = [..._pratos]..remove(p)),
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_semPratos)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Text('Acrescente pelo menos um prato.', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
                      ),
                    if (!_leitura) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _acrescentar,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Acrescentar prato'),
                      ),
                    ],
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

/// Folha para escolher um prato (só os que recebe: ativos e ainda não escolhidos).
Future<Prato?> escolherPrato(BuildContext context, {required List<Prato> pratos}) {
  return showModalBottomSheet<Prato>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _EscolherPrato(pratos: pratos)),
  );
}

class _EscolherPrato extends StatefulWidget {
  const _EscolherPrato({required this.pratos});

  final List<Prato> pratos;

  @override
  State<_EscolherPrato> createState() => _EscolherPratoState();
}

class _EscolherPratoState extends State<_EscolherPrato> {
  final _pesquisa = TextEditingController();

  @override
  void dispose() {
    _pesquisa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final grupos = agruparPratos(widget.pratos, pesquisa: _pesquisa.text);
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
                Text('Escolher prato', style: t.titleLarge),
                const SizedBox(height: 12),
                TextField(
                  controller: _pesquisa,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Procurar prato ou ingrediente',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: grupos.isEmpty
                ? EstadoVazio(
                    icone: Icons.restaurant_menu_rounded,
                    titulo: widget.pratos.isEmpty ? 'Não há mais pratos para escolher' : 'Nenhum prato encontrado',
                    texto: widget.pratos.isEmpty
                        ? 'Crie pratos em Pratos, no ecrã inicial.'
                        : 'Experimente escrever só parte do nome.',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      for (final MapEntry(key: tipo, value: lista) in grupos.entries) ...[
                        TituloSecao(tipo.rotulo),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (final (i, p) in lista.indexed) ...[
                                if (i > 0) const Divider(),
                                LinhaPrato(
                                  prato: p,
                                  trailing: const Icon(Icons.add_rounded),
                                  aoTocar: () => Navigator.of(context).pop(p),
                                ),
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
  }
}
