import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../data/repositorio_autenticacao.dart';
import 'campo_palavra_passe.dart';

class EcraCriarConta extends ConsumerStatefulWidget {
  const EcraCriarConta({super.key});

  @override
  ConsumerState<EcraCriarConta> createState() => _EcraCriarContaState();
}

class _EcraCriarContaState extends ConsumerState<EcraCriarConta> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _palavraPasse = TextEditingController();
  bool _ocupado = false;
  String? _erro;
  String? _emailPorConfirmar;

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _palavraPasse.dispose();
    super.dispose();
  }

  Future<void> _criar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final resultado = await ref.read(repositorioAutenticacaoProvider).criarConta(
            nome: _nome.text,
            email: _email.text,
            palavraPasse: _palavraPasse.text,
          );
      if (resultado == ResultadoCriarConta.confirmarEmail && mounted) {
        setState(() => _emailPorConfirmar = normalizarEmail(_email.text));
      }
    } catch (e) {
      if (mounted) setState(() => _erro = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go(Rotas.entrar)),
        title: const Text('Criar conta'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Conteudo(
            larguraMaxima: 480,
            child: _emailPorConfirmar != null
                ? _ConfirmarEmail(email: _emailPorConfirmar!)
                : AutofillGroup(
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Se vai receber um convite, use o email para onde a administração o envia. '
                            'Se vai registar a sua instituição, use o seu email de trabalho.',
                            style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
                          ),
                          const SizedBox(height: 24),
                          TextFormField(
                            controller: _nome,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.name],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(labelText: 'Nome'),
                            validator: (v) => validarObrigatorio(v, 'Indique o seu nome.'),
                          ),
                          const SizedBox(height: 16),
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
                            nova: true,
                            validator: validarPalavraPasse,
                            aoSubmeter: _criar,
                          ),
                          if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
                          const SizedBox(height: 24),
                          BotaoOcupado(texto: 'Criar conta', ocupado: _ocupado, aoCarregar: _criar),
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

class _ConfirmarEmail extends StatelessWidget {
  const _ConfirmarEmail({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.mark_email_unread_outlined, size: 48, color: Cores.cobalto),
        const SizedBox(height: 16),
        Text('Confirme o seu email', style: t.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'Enviámos uma mensagem para $email. Abra-a e toque no link de confirmação. '
          'Depois volte aqui e entre com o email e a palavra-passe.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: () => context.go(Rotas.entrar), child: const Text('Ir para Entrar')),
      ],
    );
  }
}
