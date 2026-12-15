import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/widgets/estados.dart';
import '../../autenticacao/data/repositorio_autenticacao.dart';
import '../data/repositorio_instituicoes.dart';

/// Pede a confirmação, apaga a conta no servidor e sai. Usado em A minha conta e no
/// ecrã de boas-vindas (quem ainda não tem instituição também tem de poder apagar).
Future<void> apagarConta(BuildContext context, WidgetRef ref) async {
  final apagou = await showDialog<bool>(context: context, builder: (_) => const DialogoApagarConta());
  if (apagou == true) await ref.read(repositorioAutenticacaoProvider).sair();
}

/// Confirmação forte: só apaga depois de escrever APAGAR.
class DialogoApagarConta extends ConsumerStatefulWidget {
  const DialogoApagarConta({super.key});

  @override
  ConsumerState<DialogoApagarConta> createState() => _DialogoApagarContaState();
}

class _DialogoApagarContaState extends ConsumerState<DialogoApagarConta> {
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
