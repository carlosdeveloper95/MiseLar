import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../data/repositorio_instituicoes.dart';
import '../domain/membro.dart';
import '../domain/perfil.dart';
import 'sessao_provider.dart';

/// Pessoas da instituição e convites pendentes. Só para a administração.
class EcraEquipa extends ConsumerWidget {
  const EcraEquipa({super.key});

  void _atualizar(WidgetRef ref) {
    ref.invalidate(membrosProvider);
    ref.invalidate(convitesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membros = ref.watch(membrosProvider);
    final convites = ref.watch(convitesProvider);
    final eu = ref.watch(sessaoProvider).value?.utilizadorId;

    return Scaffold(
      appBar: AppBar(title: const Text('Equipa')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _convidar(context, ref),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Convidar pessoa'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            _atualizar(ref);
            await ref.read(membrosProvider.future);
          },
          child: membros.when(
            loading: () => const EstadoCarregamento(),
            error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => _atualizar(ref)),
            data: (lista) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                Conteudo(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TituloSecao('Pessoas (${lista.length})'),
                      Card(
                        child: Column(
                          children: [
                            for (final (i, m) in lista.indexed) ...[
                              if (i > 0) const Divider(),
                              ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: Cores.cobaltoClaro,
                                  foregroundColor: Cores.cobalto,
                                  child: Text(m.nomeVisivel.characters.first.toUpperCase()),
                                ),
                                title: Text(m.utilizadorId == eu ? '${m.nomeVisivel} (eu)' : m.nomeVisivel),
                                subtitle: Text(m.email),
                                trailing: EtiquetaPerfil(m.perfil),
                                onTap: () => _opcoesMembro(context, ref, m, souEu: m.utilizadorId == eu),
                              ),
                            ],
                          ],
                        ),
                      ),
                      ...convites.when(
                        loading: () => const [],
                        error: (e, _) => [const SizedBox(height: 16), FaixaErro('Não foi possível ver os convites.')],
                        data: (lista) => lista.isEmpty
                            ? const []
                            : [
                                const TituloSecao('Convites por aceitar'),
                                Card(
                                  child: Column(
                                    children: [
                                      for (final (i, c) in lista.indexed) ...[
                                        if (i > 0) const Divider(),
                                        ListTile(
                                          leading: const Icon(Icons.schedule_send_outlined),
                                          title: Text(c.email),
                                          subtitle: Text('${c.perfil.rotulo}, enviado a ${formatarData(c.criadoEm)}'),
                                          trailing: IconButton(
                                            tooltip: 'Cancelar convite',
                                            icon: const Icon(Icons.close_rounded),
                                            onPressed: () => _cancelarConvite(context, ref, c),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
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
      ),
    );
  }

  Future<void> _convidar(BuildContext context, WidgetRef ref) async {
    final convidou = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FolhaConvite(),
    );
    if (convidou == true && context.mounted) {
      ref.invalidate(convitesProvider);
      mostrarMensagem(context, 'Convite criado.');
    }
  }

  Future<void> _cancelarConvite(BuildContext context, WidgetRef ref, Convite c) async {
    final sim = await confirmar(
      context,
      titulo: 'Cancelar o convite?',
      mensagem: '${c.email} deixa de poder entrar na instituição com este convite.',
      confirmar: 'Cancelar convite',
      cancelar: 'Manter',
      destrutivo: true,
    );
    if (!sim) return;
    try {
      await ref.read(repositorioInstituicoesProvider).cancelarConvite(c.id);
      ref.invalidate(convitesProvider);
      if (context.mounted) mostrarMensagem(context, 'Convite cancelado.');
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }

  Future<void> _opcoesMembro(BuildContext context, WidgetRef ref, Membro m, {required bool souEu}) async {
    final repo = ref.read(repositorioInstituicoesProvider);
    final escolha = await showModalBottomSheet<_AcaoMembro>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(m.nomeVisivel, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final p in Perfil.values)
              ListTile(
                leading: Icon(p == m.perfil ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(p.rotulo),
                subtitle: Text(p.descricao),
                onTap: () => Navigator.pop(context, _AcaoMembro.perfil(p)),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: Cores.tomate),
              title: Text(
                souEu ? 'Sair desta instituição' : 'Remover da instituição',
                style: const TextStyle(color: Cores.tomate),
              ),
              onTap: () => Navigator.pop(context, const _AcaoMembro.remover()),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;

    try {
      if (escolha.remover) {
        final sim = await confirmar(
          context,
          titulo: souEu ? 'Sair desta instituição?' : 'Remover ${m.nomeVisivel}?',
          mensagem: souEu
              ? 'Deixa de ver os dados desta instituição.'
              : 'Esta pessoa deixa de ter acesso aos dados da instituição. Os registos que fez mantêm-se.',
          confirmar: souEu ? 'Sair' : 'Remover',
          destrutivo: true,
        );
        if (!sim) return;
        await repo.removerMembro(m.utilizadorId);
        if (souEu) {
          await ref.read(sessaoProvider.notifier).recarregar();
          return;
        }
        if (context.mounted) mostrarMensagem(context, '${m.nomeVisivel} foi removido.');
      } else {
        final p = escolha.perfil!;
        if (p == m.perfil) return;
        await repo.alterarPerfil(m.utilizadorId, p);
        if (souEu) await ref.read(sessaoProvider.notifier).recarregar();
        if (context.mounted) mostrarMensagem(context, 'Perfil alterado para ${p.rotulo}.');
      }
      ref.invalidate(membrosProvider);
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }
}

class _AcaoMembro {
  const _AcaoMembro.perfil(Perfil this.perfil) : remover = false;
  const _AcaoMembro.remover()
      : perfil = null,
        remover = true;

  final Perfil? perfil;
  final bool remover;
}

class _FolhaConvite extends ConsumerStatefulWidget {
  const _FolhaConvite();

  @override
  ConsumerState<_FolhaConvite> createState() => _FolhaConviteState();
}

class _FolhaConviteState extends ConsumerState<_FolhaConvite> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  Perfil _perfil = Perfil.cozinha;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _convidar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await ref.read(repositorioInstituicoesProvider).convidar(email: _email.text, perfil: _perfil);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = mensagemDeErro(e);
          _ocupado = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Convidar pessoa', style: t.titleLarge),
            const SizedBox(height: 8),
            Text(
              'A pessoa cria conta na aplicação com este email e entra logo na instituição.',
              style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: validarEmail,
            ),
            const SizedBox(height: 20),
            Text('Perfil', style: t.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<Perfil>(
              segments: [for (final p in Perfil.values) ButtonSegment(value: p, label: Text(p.rotulo))],
              selected: {_perfil},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _perfil = s.first),
            ),
            const SizedBox(height: 8),
            Text(_perfil.descricao, style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
            if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _ocupado ? null : _convidar,
              child: _ocupado
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Criar convite'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta com o perfil de uma pessoa.
class EtiquetaPerfil extends StatelessWidget {
  const EtiquetaPerfil(this.perfil, {super.key});

  final Perfil perfil;

  @override
  Widget build(BuildContext context) {
    final admin = perfil == Perfil.administracao;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: admin ? Cores.cobaltoClaro : Cores.papel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: admin ? Cores.cobaltoClaro : Cores.linha),
      ),
      child: Text(
        perfil.rotulo,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: admin ? Cores.cobalto : Cores.tintaSuave),
      ),
    );
  }
}
