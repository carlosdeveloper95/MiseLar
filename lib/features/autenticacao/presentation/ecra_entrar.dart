import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../data/repositorio_autenticacao.dart';
import 'campo_palavra_passe.dart';
import 'marca.dart';

class EcraEntrar extends ConsumerStatefulWidget {
  const EcraEntrar({super.key});

  @override
  ConsumerState<EcraEntrar> createState() => _EcraEntrarState();
}

class _EcraEntrarState extends ConsumerState<EcraEntrar> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _palavraPasse = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    _palavraPasse.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await ref.read(repositorioAutenticacaoProvider).entrar(email: _email.text, palavraPasse: _palavraPasse.text);
      // O router segue sozinho para o ecrã seguinte.
    } catch (e) {
      if (mounted) setState(() => _erro = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Conteudo(
            larguraMaxima: 480,
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Marca(),
                    const SizedBox(height: 40),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: validarEmail,
                    ),
                    const SizedBox(height: 16),
                    CampoPalavraPasse(
                      controller: _palavraPasse,
                      validator: (v) => (v == null || v.isEmpty) ? 'Indique a palavra-passe.' : null,
                      aoSubmeter: _entrar,
                    ),
                    if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
                    const SizedBox(height: 24),
                    BotaoOcupado(texto: 'Entrar', ocupado: _ocupado, aoCarregar: _entrar),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _ocupado ? null : () => context.push(Rotas.recuperar),
                      child: const Text('Esqueci-me da palavra-passe'),
                    ),
                    const SizedBox(height: 32),
                    Text('Primeira vez?', style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _ocupado ? null : () => context.go(Rotas.criarConta),
                      child: const Text('Criar conta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
