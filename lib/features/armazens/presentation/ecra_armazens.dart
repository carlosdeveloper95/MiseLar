import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/domain/sessao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_armazens.dart';
import '../domain/armazem.dart';
import 'armazens_providers.dart';

/// Armazéns da instituição e os dois predefinidos.
/// A cozinha vê; só a administração altera.
class EcraArmazens extends ConsumerWidget {
  const EcraArmazens({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessao = ref.watch(sessaoProvider).value;
    final armazens = ref.watch(armazensProvider);
    if (sessao == null || !sessao.temInstituicao) return const Scaffold();
    final admin = sessao.eAdministracao;

    return Scaffold(
      appBar: AppBar(title: const Text('Armazéns')),
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              onPressed: () => _novo(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo armazém'),
            )
          : null,
      body: SafeArea(
        child: armazens.when(
          loading: () => const EstadoCarregamento(),
          error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(armazensProvider)),
          data: (lista) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(armazensProvider);
              await ref.read(armazensProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                Conteudo(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TituloSecao('Predefinidos'),
                      _Predefinidos(sessao: sessao, armazens: lista),
                      TituloSecao('Todos os armazéns (${lista.length})'),
                      if (lista.isEmpty)
                        const Card(
                          child: EstadoVazio(
                            icone: Icons.warehouse_outlined,
                            titulo: 'Sem armazéns',
                            texto: 'Crie pelo menos um armazém para registar o stock.',
                          ),
                        )
                      else
                        Card(
                          child: Column(
                            children: [
                              for (final (i, a) in lista.indexed) ...[
                                if (i > 0) const Divider(),
                                _LinhaArmazem(armazem: a, sessao: sessao),
                              ],
                            ],
                          ),
                        ),
                      if (!admin) ...[
                        const SizedBox(height: 16),
                        const _NotaSoAdministracao(),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _novo(BuildContext context, WidgetRef ref) async {
    final nome = await _pedirNome(context, titulo: 'Novo armazém', confirmar: 'Criar armazém');
    if (nome == null) return;
    try {
      await ref.read(repositorioArmazensProvider).criar(nome);
      ref.invalidate(armazensProvider);
      if (context.mounted) mostrarMensagem(context, 'Armazém "$nome" criado.');
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }
}

class _NotaSoAdministracao extends StatelessWidget {
  const _NotaSoAdministracao();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.lock_outline_rounded, color: Cores.tintaSuave),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Só a administração pode criar e alterar armazéns.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.tintaSuave),
          ),
        ),
      ],
    );
  }
}

class _Predefinidos extends ConsumerStatefulWidget {
  const _Predefinidos({required this.sessao, required this.armazens});

  final Sessao sessao;
  final List<Armazem> armazens;

  @override
  ConsumerState<_Predefinidos> createState() => _PredefinidosState();
}

class _PredefinidosState extends ConsumerState<_Predefinidos> {
  bool _ocupado = false;

  Future<void> _guardar({String? rececao, String? destino}) async {
    final i = widget.sessao.instituicao!;
    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioArmazensProvider).definirPredefinidos(
            instituicaoId: i.id,
            rececaoId: rececao ?? i.armazemRececaoId,
            destinoTransferenciasId: destino ?? i.armazemDestinoTransferenciasId,
          );
      await ref.read(sessaoProvider.notifier).recarregar();
      ref.invalidate(armazensPredefinidosProvider);
      if (mounted) mostrarMensagem(context, 'Predefinido guardado.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.sessao.instituicao!;
    final ativos = widget.armazens.where((a) => a.ativo).toList();
    final predefinidos = ref.watch(armazensPredefinidosProvider).value;

    Widget campo({
      required String rotulo,
      required String ajuda,
      required String? escolhido,
      required String? resolvido,
      required void Function(String) aoEscolher,
    }) {
      if (!widget.sessao.eAdministracao) {
        final nome = ativos.where((a) => a.id == resolvido).map((a) => a.nome).firstOrNull ?? 'Nenhum';
        return ListTile(title: Text(nome), subtitle: Text(rotulo));
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey('$rotulo-$escolhido'),
          initialValue: ativos.any((a) => a.id == escolhido) ? escolhido : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: rotulo,
            helperText: escolhido == null && resolvido != null
                ? 'Não escolhido: usa "${ativos.where((a) => a.id == resolvido).map((a) => a.nome).firstOrNull ?? ''}".'
                : ajuda,
          ),
          items: [for (final a in ativos) DropdownMenuItem(value: a.id, child: Text(a.nome))],
          onChanged: _ocupado ? null : (v) => v == null || v == escolhido ? null : aoEscolher(v),
        ),
      );
    }

    return Card(
      child: Column(
        children: [
          campo(
            rotulo: 'Receção de mercadoria',
            ajuda: 'Armazém que aparece escolhido ao registar uma receção.',
            escolhido: i.armazemRececaoId,
            resolvido: predefinidos?.rececaoId,
            aoEscolher: (v) => _guardar(rececao: v),
          ),
          const Divider(),
          campo(
            rotulo: 'Destino das transferências',
            ajuda: 'Para onde vão as transferências e de onde saem as refeições.',
            escolhido: i.armazemDestinoTransferenciasId,
            resolvido: predefinidos?.destinoTransferenciasId,
            aoEscolher: (v) => _guardar(destino: v),
          ),
        ],
      ),
    );
  }
}

class _LinhaArmazem extends ConsumerWidget {
  const _LinhaArmazem({required this.armazem, required this.sessao});

  final Armazem armazem;
  final Sessao sessao;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = sessao.instituicao!;
    final papeis = [
      if (armazem.id == i.armazemRececaoId) 'Receção',
      if (armazem.id == i.armazemDestinoTransferenciasId) 'Destino das transferências',
    ];
    return ListTile(
      leading: Icon(
        armazem.ativo ? Icons.warehouse_outlined : Icons.do_not_disturb_on_outlined,
        color: armazem.ativo ? Cores.cobalto : Cores.tintaSuave,
      ),
      title: Text(
        armazem.nome,
        style: armazem.ativo ? null : const TextStyle(color: Cores.tintaSuave),
      ),
      subtitle: !armazem.ativo
          ? const Text('Desativado')
          : papeis.isEmpty
              ? null
              : Text('Predefinido: ${papeis.join(' e ')}'),
      trailing: sessao.eAdministracao ? const Icon(Icons.more_vert_rounded) : null,
      onTap: sessao.eAdministracao ? () => _opcoes(context, ref) : null,
    );
  }

  Future<void> _opcoes(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repositorioArmazensProvider);
    final acao = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(armazem.nome, style: Theme.of(context).textTheme.titleLarge),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Mudar o nome'),
              onTap: () => Navigator.pop(context, 'nome'),
            ),
            ListTile(
              leading: Icon(armazem.ativo ? Icons.do_not_disturb_on_outlined : Icons.check_circle_outline_rounded),
              title: Text(armazem.ativo ? 'Desativar' : 'Reativar'),
              subtitle: armazem.ativo ? const Text('Deixa de aparecer nas listas para escolher.') : null,
              onTap: () => Navigator.pop(context, 'ativo'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (acao == null || !context.mounted) return;

    try {
      if (acao == 'nome') {
        final nome = await _pedirNome(context, titulo: 'Mudar o nome', confirmar: 'Guardar', inicial: armazem.nome);
        if (nome == null || nome == armazem.nome) return;
        await repo.renomear(armazem.id, nome);
        if (context.mounted) mostrarMensagem(context, 'Nome alterado.');
      } else {
        if (armazem.ativo) {
          final sim = await confirmar(
            context,
            titulo: 'Desativar "${armazem.nome}"?',
            mensagem: 'O armazém deixa de aparecer para escolher. Pode reativá-lo depois. '
                'Se for um armazém predefinido, passa a usar-se o primeiro armazém ativo.',
            confirmar: 'Desativar',
            destrutivo: true,
          );
          if (!sim) return;
        }
        await repo.definirAtivo(armazem.id, !armazem.ativo);
        await ref.read(sessaoProvider.notifier).recarregar();
        if (context.mounted) mostrarMensagem(context, armazem.ativo ? 'Armazém desativado.' : 'Armazém reativado.');
      }
      ref.invalidate(armazensProvider);
      ref.invalidate(armazensPredefinidosProvider);
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }
}

/// Pede o nome de um armazém. Devolve null se a pessoa cancelar.
Future<String?> _pedirNome(
  BuildContext context, {
  required String titulo,
  required String confirmar,
  String inicial = '',
}) async {
  final controlador = TextEditingController(text: inicial);
  final form = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titulo),
      content: Form(
        key: form,
        child: TextFormField(
          controller: controlador,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nome do armazém', hintText: 'Ex.: Despensa, Arca congeladora'),
          validator: (v) => validarObrigatorio(v, 'Indique o nome do armazém.'),
          onFieldSubmitted: (_) {
            if (form.currentState!.validate()) Navigator.pop(context, true);
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(context, true);
          },
          child: Text(confirmar),
        ),
      ],
    ),
  );
  final nome = controlador.text.trim();
  controlador.dispose();
  return ok == true ? nome : null;
}
