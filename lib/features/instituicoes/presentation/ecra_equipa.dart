import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/partilhar.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../data/repositorio_instituicoes.dart';
import '../domain/membro.dart';
import '../domain/perfil.dart';
import '../domain/texto_convite.dart';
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
                                subtitle: _Detalhes(
                                  linhas: [
                                    m.email,
                                    'Último acesso: ${descreverUltimoAcesso(m.ultimoAcessoEm, DateTime.now())}',
                                  ],
                                  extras: rotulosExtras(
                                    perfil: m.perfil,
                                    receber: m.podeReceber,
                                    pratosMenus: m.podePratosMenus,
                                  ),
                                ),
                                isThreeLine: true,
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
                                          subtitle: Text(
                                            '${_papel(c.perfil, c.podeReceber, c.podePratosMenus)}, '
                                            'criado a ${formatarData(c.criadoEm)}',
                                          ),
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'Partilhar convite',
                                                icon: const Icon(Icons.share_outlined),
                                                onPressed: () => _partilhar(
                                                  ref,
                                                  email: c.email,
                                                  perfil: c.perfil,
                                                  receber: c.podeReceber,
                                                  pratosMenus: c.podePratosMenus,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Cancelar convite',
                                                icon: const Icon(Icons.close_rounded),
                                                onPressed: () => _cancelarConvite(context, ref, c),
                                              ),
                                            ],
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

  static String _papel(Perfil perfil, bool receber, bool pratosMenus) {
    final extras = rotulosExtras(perfil: perfil, receber: receber, pratosMenus: pratosMenus);
    return extras.isEmpty ? perfil.rotulo : '${perfil.rotulo}, com ${extras.join(' e ')}';
  }

  Future<void> _partilhar(
    WidgetRef ref, {
    required String email,
    required Perfil perfil,
    required bool receber,
    required bool pratosMenus,
  }) {
    final instituicao = ref.read(instituicaoAtualProvider)?.nome ?? '';
    return ref.read(partilharProvider)(
      textoConvite(instituicao: instituicao, email: email, perfil: perfil, receber: receber, pratosMenus: pratosMenus),
    );
  }

  Future<void> _convidar(BuildContext context, WidgetRef ref) async {
    final convite = await showModalBottomSheet<_NovoConvite>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FolhaConvite(),
    );
    if (convite == null || !context.mounted) return;
    ref.invalidate(convitesProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Convite criado. Envie-o à pessoa.'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Partilhar',
            onPressed: () => _partilhar(
              ref,
              email: convite.email,
              perfil: convite.perfil,
              receber: convite.receber,
              pratosMenus: convite.pratosMenus,
            ),
          ),
        ),
      );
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
      isScrollControlled: true,
      builder: (_) => _FolhaMembro(membro: m, souEu: souEu),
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
        if (p == m.perfil && escolha.receber == m.podeReceber && escolha.pratosMenus == m.podePratosMenus) return;
        await repo.alterarMembro(m.utilizadorId, p, receber: escolha.receber, pratosMenus: escolha.pratosMenus);
        if (souEu) await ref.read(sessaoProvider.notifier).recarregar();
        if (context.mounted) mostrarMensagem(context, 'Alterações guardadas.');
      }
      ref.invalidate(membrosProvider);
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }
}

/// Linhas de texto e etiquetas dos extras, por baixo do nome.
class _Detalhes extends StatelessWidget {
  const _Detalhes({required this.linhas, required this.extras});

  final List<String> linhas;
  final List<String> extras;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final l in linhas) Text(l),
        if (extras.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final e in extras) _EtiquetaExtra(e)]),
        ],
      ],
    );
  }
}

class _EtiquetaExtra extends StatelessWidget {
  const _EtiquetaExtra(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Cores.papel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Cores.linha),
      ),
      child: Text(texto, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Cores.tintaSuave)),
    );
  }
}

class _AcaoMembro {
  const _AcaoMembro.guardar(Perfil this.perfil, {required this.receber, required this.pratosMenus}) : remover = false;
  const _AcaoMembro.remover() : perfil = null, receber = false, pratosMenus = false, remover = true;

  final Perfil? perfil;
  final bool receber;
  final bool pratosMenus;
  final bool remover;
}

/// Interruptores dos extras (só para o perfil Cozinha).
class _Extras extends StatelessWidget {
  const _Extras({
    required this.receber,
    required this.pratosMenus,
    required this.aoMudarReceber,
    required this.aoMudarPratosMenus,
  });

  final bool receber;
  final bool pratosMenus;
  final ValueChanged<bool> aoMudarReceber;
  final ValueChanged<bool> aoMudarPratosMenus;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Receber mercadoria'),
          subtitle: const Text('Registar receções, ler faturas e criar produtos novos.'),
          value: receber,
          onChanged: aoMudarReceber,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pratos e menus'),
          subtitle: const Text('Criar e alterar pratos e menus.'),
          value: pratosMenus,
          onChanged: aoMudarPratosMenus,
        ),
      ],
    );
  }
}

class _FolhaMembro extends StatefulWidget {
  const _FolhaMembro({required this.membro, required this.souEu});

  final Membro membro;
  final bool souEu;

  @override
  State<_FolhaMembro> createState() => _FolhaMembroState();
}

class _FolhaMembroState extends State<_FolhaMembro> {
  late Perfil _perfil = widget.membro.perfil;
  late bool _receber = widget.membro.podeReceber;
  late bool _pratosMenus = widget.membro.podePratosMenus;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.membro.nomeVisivel, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final p in Perfil.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p == _perfil ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(p.rotulo),
                subtitle: Text(p.descricao),
                onTap: () => setState(() => _perfil = p),
              ),
            if (_perfil == Perfil.cozinha) ...[
              const Divider(),
              _Extras(
                receber: _receber,
                pratosMenus: _pratosMenus,
                aoMudarReceber: (v) => setState(() => _receber = v),
                aoMudarPratosMenus: (v) => setState(() => _pratosMenus = v),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, _AcaoMembro.guardar(_perfil, receber: _receber, pratosMenus: _pratosMenus)),
              child: const Text('Guardar'),
            ),
            const SizedBox(height: 8),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_remove_outlined, color: Cores.tomate),
              title: Text(
                widget.souEu ? 'Sair desta instituição' : 'Remover da instituição',
                style: const TextStyle(color: Cores.tomate),
              ),
              onTap: () => Navigator.pop(context, const _AcaoMembro.remover()),
            ),
          ],
        ),
      ),
    );
  }
}

/// O que se acabou de convidar (para oferecer logo a partilha).
class _NovoConvite {
  const _NovoConvite({required this.email, required this.perfil, required this.receber, required this.pratosMenus});

  final String email;
  final Perfil perfil;
  final bool receber;
  final bool pratosMenus;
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
  bool _receber = false;
  bool _pratosMenus = false;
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
      final cozinha = _perfil == Perfil.cozinha;
      await ref
          .read(repositorioInstituicoesProvider)
          .convidar(
            email: _email.text,
            perfil: _perfil,
            receber: cozinha && _receber,
            pratosMenus: cozinha && _pratosMenus,
          );
      if (mounted) {
        Navigator.pop(
          context,
          _NovoConvite(
            email: normalizarEmail(_email.text),
            perfil: _perfil,
            receber: cozinha && _receber,
            pratosMenus: cozinha && _pratosMenus,
          ),
        );
      }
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
              'A pessoa cria conta na aplicação com este email e entra logo na instituição. '
              'Depois de criar o convite, partilhe-o com ela (WhatsApp, email, SMS).',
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
            if (_perfil == Perfil.cozinha) ...[
              const SizedBox(height: 8),
              _Extras(
                receber: _receber,
                pratosMenus: _pratosMenus,
                aoMudarReceber: (v) => setState(() => _receber = v),
                aoMudarPratosMenus: (v) => setState(() => _pratosMenus = v),
              ),
            ],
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
