import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../autenticacao/data/repositorio_autenticacao.dart';
import 'dialogo_apagar_conta.dart';
import 'sessao_provider.dart';

/// Primeira entrada de quem ainda não pertence a nenhuma instituição:
/// ou cria a sua, ou espera pelo convite.
class EcraBemVindo extends ConsumerStatefulWidget {
  const EcraBemVindo({super.key});

  @override
  ConsumerState<EcraBemVindo> createState() => _EcraBemVindoState();
}

class _EcraBemVindoState extends ConsumerState<EcraBemVindo> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  bool _aCriar = false;
  bool _aVerificar = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _criar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _aCriar = true;
      _erro = null;
    });
    try {
      await ref.read(sessaoProvider.notifier).criarInstituicao(_nome.text);
    } catch (e) {
      if (mounted) setState(() => _erro = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _aCriar = false);
    }
  }

  Future<void> _verificarConvites() async {
    setState(() => _aVerificar = true);
    try {
      await ref.read(sessaoProvider.notifier).recarregar();
      final s = ref.read(sessaoProvider).value;
      if (mounted && (s == null || !s.temInstituicao)) {
        mostrarMensagem(context, 'Ainda não há convites para ${s?.email ?? 'este email'}.');
      }
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _aVerificar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sessao = ref.watch(sessaoProvider).value;
    final nome = sessao?.primeiroNome ?? '';

    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: () => ref.read(repositorioAutenticacaoProvider).sair(),
            child: const Text('Sair'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Conteudo(
            larguraMaxima: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(nome.isEmpty ? 'Olá' : 'Olá, $nome', style: t.headlineMedium),
                const SizedBox(height: 8),
                Text(
                  'Ainda não pertence a nenhuma instituição.',
                  style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
                ),
                const TituloSecao('Vai receber um convite da sua instituição?'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Peça à administração que envie o convite para '
                          '${sessao?.email ?? 'o seu email'}. Depois toque em "Verificar convites".',
                          style: t.bodyLarge,
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _aVerificar ? null : _verificarConvites,
                          icon: _aVerificar
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.refresh_rounded),
                          label: const Text('Verificar convites'),
                        ),
                      ],
                    ),
                  ),
                ),
                const TituloSecao('Vai gerir o stock da sua instituição?'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Crie a instituição. Fica com o perfil de administração e pode convidar a equipa.',
                            style: t.bodyLarge,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _nome,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _criar(),
                            decoration: const InputDecoration(
                              labelText: 'Nome da instituição',
                              hintText: 'Ex.: Lar de São José',
                            ),
                            validator: (v) => validarObrigatorio(v, 'Indique o nome da instituição.'),
                          ),
                          if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
                          const SizedBox(height: 16),
                          BotaoOcupado(texto: 'Criar instituição', ocupado: _aCriar, aoCarregar: _criar),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                TextButton.icon(
                  onPressed: () => apagarConta(context, ref),
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  icon: const Icon(Icons.no_accounts_outlined),
                  label: const Text('Apagar a minha conta'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
