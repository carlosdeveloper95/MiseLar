import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/versao/versao_app.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../autenticacao/data/repositorio_autenticacao.dart';
import '../../autenticacao/presentation/campo_palavra_passe.dart';
import '../data/repositorio_instituicoes.dart';
import '../domain/membro.dart';
import '../domain/sessao.dart';
import 'sessao_provider.dart';

class EcraDefinicoes extends ConsumerWidget {
  const EcraDefinicoes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessao = ref.watch(sessaoProvider).value;
    if (sessao == null || !sessao.temInstituicao) return const Scaffold();

    return Scaffold(
      appBar: AppBar(title: const Text('Definições')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            Conteudo(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TituloSecao('Instituição'),
                  sessao.eAdministracao
                      ? _FormularioInstituicao(sessao: sessao)
                      : _ResumoInstituicao(sessao: sessao),
                  const TituloSecao('Armazéns'),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.warehouse_outlined),
                      title: const Text('Armazéns'),
                      subtitle: Text(
                        sessao.eAdministracao
                            ? 'Criar, mudar o nome, desativar e escolher os predefinidos.'
                            : 'Ver os armazéns e os predefinidos.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(Rotas.armazens),
                    ),
                  ),
                  if (sessao.eAdministracao) ...[
                    const TituloSecao('Equipa'),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.group_outlined),
                        title: const Text('Pessoas e convites'),
                        subtitle: const Text('Convidar, mudar perfis e remover pessoas.'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(Rotas.equipa),
                      ),
                    ),
                  ],
                  if (sessao.instituicoes.length > 1) ...[
                    const TituloSecao('Mudar de instituição'),
                    _EscolherInstituicao(sessao: sessao),
                  ],
                  const TituloSecao('A minha conta'),
                  _MinhaConta(sessao: sessao),
                  const SizedBox(height: 24),
                  Text(
                    'StockLar · ${ref.watch(versaoAppProvider).value ?? ''}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Cores.tintaSuave),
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

class _ResumoInstituicao extends StatelessWidget {
  const _ResumoInstituicao({required this.sessao});

  final Sessao sessao;

  @override
  Widget build(BuildContext context) {
    final i = sessao.instituicao!;
    return Card(
      child: Column(
        children: [
          ListTile(title: Text(i.nome), subtitle: const Text('Nome')),
          const Divider(),
          ListTile(
            title: Text('${i.diasAlertaValidade} dias'),
            subtitle: const Text('Avisar quando a validade estiver a menos de'),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            subtitle: Text('Só a administração pode alterar estas definições.'),
          ),
        ],
      ),
    );
  }
}

class _FormularioInstituicao extends ConsumerStatefulWidget {
  const _FormularioInstituicao({required this.sessao});

  final Sessao sessao;

  @override
  ConsumerState<_FormularioInstituicao> createState() => _FormularioInstituicaoState();
}

class _FormularioInstituicaoState extends ConsumerState<_FormularioInstituicao> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.sessao.instituicao!.nome);
  late final _dias = TextEditingController(text: '${widget.sessao.instituicao!.diasAlertaValidade}');
  bool _ocupado = false;

  @override
  void dispose() {
    _nome.dispose();
    _dias.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(sessaoProvider.notifier).guardarDefinicoes(
            nome: _nome.text,
            diasAlertaValidade: int.parse(_dias.text.trim()),
          );
      if (mounted) mostrarMensagem(context, 'Definições guardadas.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nome,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome da instituição'),
                validator: (v) => validarObrigatorio(v, 'Indique o nome da instituição.'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _dias,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Avisar da validade com quantos dias',
                  helperText: 'Os lotes que caducam dentro destes dias aparecem nos alertas.',
                  suffixText: 'dias',
                ),
                validator: (v) => validarInteiro(v, minimo: 0, maximo: 365),
              ),
              const SizedBox(height: 20),
              BotaoOcupado(texto: 'Guardar definições', ocupado: _ocupado, aoCarregar: _guardar),
            ],
          ),
        ),
      ),
    );
  }
}

class _EscolherInstituicao extends ConsumerWidget {
  const _EscolherInstituicao({required this.sessao});

  final Sessao sessao;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atual = sessao.instituicao!.id;
    return Card(
      child: RadioGroup<String>(
        groupValue: atual,
        onChanged: (id) async {
          if (id == null || id == atual) return;
          try {
            await ref.read(sessaoProvider.notifier).mudarInstituicao(id);
            if (context.mounted) context.go(Rotas.inicio);
          } catch (e) {
            if (context.mounted) mostrarErro(context, e);
          }
        },
        child: Column(
          children: [
            for (final i in sessao.instituicoes)
              RadioListTile<String>(value: i.id, title: Text(i.nome)),
          ],
        ),
      ),
    );
  }
}

class _MinhaConta extends ConsumerWidget {
  const _MinhaConta({required this.sessao});

  final Sessao sessao;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: Text((sessao.nome?.isNotEmpty ?? false) ? sessao.nome! : 'Sem nome'),
            subtitle: Text(sessao.email),
            trailing: IconButton(
              tooltip: 'Alterar o meu nome',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _alterarNome(context, ref),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: Text('Perfil: ${sessao.perfil!.rotulo}'),
            subtitle: Text(_descricaoPerfil()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Mudar palavra-passe'),
            onTap: () => _mudarPalavraPasse(context, ref),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: Cores.tomate),
            title: Text('Sair', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () async {
              final sim = await confirmar(
                context,
                titulo: 'Sair da aplicação?',
                mensagem: 'Para voltar a entrar precisa do email e da palavra-passe.',
                confirmar: 'Sair',
              );
              if (sim) await ref.read(repositorioAutenticacaoProvider).sair();
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.no_accounts_outlined, color: Cores.tomate),
            title: Text('Apagar a minha conta', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () => _apagarConta(context, ref),
          ),
        ],
      ),
    );
  }

  String _descricaoPerfil() {
    final extras = rotulosExtras(
      perfil: sessao.perfil!,
      receber: sessao.extraReceber,
      pratosMenus: sessao.extraPratosMenus,
    );
    if (extras.isEmpty) return sessao.perfil!.descricao;
    return '${sessao.perfil!.descricao} Também: ${extras.join(' e ')}.';
  }

  Future<void> _mudarPalavraPasse(BuildContext context, WidgetRef ref) async {
    final mudou = await showDialog<bool>(context: context, builder: (_) => const _DialogoPalavraPasse());
    if (mudou == true && context.mounted) mostrarMensagem(context, 'Palavra-passe mudada.');
  }

  Future<void> _apagarConta(BuildContext context, WidgetRef ref) async {
    final apagou = await showDialog<bool>(context: context, builder: (_) => const _DialogoApagarConta());
    if (apagou == true) await ref.read(repositorioAutenticacaoProvider).sair();
  }

  Future<void> _alterarNome(BuildContext context, WidgetRef ref) async {
    final controlador = TextEditingController(text: sessao.nome ?? '');
    final form = GlobalKey<FormState>();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('O meu nome'),
        content: Form(
          key: form,
          child: TextFormField(
            controller: controlador,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome'),
            validator: (v) => validarObrigatorio(v, 'Indique o seu nome.'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    final nome = controlador.text;
    controlador.dispose();
    if (guardar != true) return;
    try {
      await ref.read(sessaoProvider.notifier).guardarMeuNome(nome);
      if (context.mounted) mostrarMensagem(context, 'Nome guardado.');
    } catch (e) {
      if (context.mounted) mostrarErro(context, e);
    }
  }
}

class _DialogoPalavraPasse extends ConsumerStatefulWidget {
  const _DialogoPalavraPasse();

  @override
  ConsumerState<_DialogoPalavraPasse> createState() => _DialogoPalavraPasseState();
}

class _DialogoPalavraPasseState extends ConsumerState<_DialogoPalavraPasse> {
  final _form = GlobalKey<FormState>();
  final _nova = TextEditingController();
  final _repetir = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _nova.dispose();
    _repetir.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await ref.read(repositorioAutenticacaoProvider).mudarPalavraPasse(_nova.text);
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
    return AlertDialog(
      title: const Text('Mudar palavra-passe'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CampoPalavraPasse(
              controller: _nova,
              nova: true,
              rotulo: 'Nova palavra-passe',
              validator: validarPalavraPasse,
            ),
            const SizedBox(height: 12),
            CampoPalavraPasse(
              controller: _repetir,
              nova: true,
              rotulo: 'Repetir a nova palavra-passe',
              validator: (v) => v == _nova.text ? null : 'As palavras-passe não são iguais.',
              aoSubmeter: _guardar,
            ),
            if (_erro != null) ...[const SizedBox(height: 12), FaixaErro(_erro!)],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _ocupado ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _ocupado ? null : _guardar, child: const Text('Guardar')),
      ],
    );
  }
}

/// Confirmação forte: só apaga depois de escrever APAGAR.
class _DialogoApagarConta extends ConsumerStatefulWidget {
  const _DialogoApagarConta();

  @override
  ConsumerState<_DialogoApagarConta> createState() => _DialogoApagarContaState();
}

class _DialogoApagarContaState extends ConsumerState<_DialogoApagarConta> {
  static const _palavra = 'APAGAR';
  final _confirmacao = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _confirmacao.dispose();
    super.dispose();
  }

  Future<void> _apagar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await ref.read(repositorioInstituicoesProvider).apagarMinhaConta();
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
    final pode = !_ocupado && _confirmacao.text.trim() == _palavra;
    return AlertDialog(
      title: const Text('Apagar a minha conta?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'A sua conta, o email e o nome são apagados e deixa de poder entrar. '
              'Sai de todas as instituições.',
              style: t.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'O que registou (receções, refeições, movimentos) fica na instituição, '
              'com "Conta apagada" em vez do seu nome. Isto não se pode desfazer.',
              style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmacao,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Escreva $_palavra para confirmar'),
              onChanged: (_) => setState(() {}),
            ),
            if (_erro != null) ...[const SizedBox(height: 12), FaixaErro(_erro!)],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _ocupado ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: pode ? _apagar : null,
          child: const Text('Apagar conta'),
        ),
      ],
    );
  }
}
