import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/estados.dart';
import '../../autenticacao/data/repositorio_autenticacao.dart';
import 'sessao_provider.dart';

/// Mostrado enquanto se carrega a sessão; se falhar, deixa tentar outra vez ou sair.
class EcraACarregar extends ConsumerWidget {
  const EcraACarregar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessao = ref.watch(sessaoProvider);
    return Scaffold(
      body: SafeArea(
        child: sessao.hasError && !sessao.isLoading
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  EstadoErro(
                    erro: sessao.error!,
                    aoTentarOutraVez: () => ref.read(sessaoProvider.notifier).recarregar(),
                  ),
                  TextButton(
                    onPressed: () => ref.read(repositorioAutenticacaoProvider).sair(),
                    child: const Text('Sair'),
                  ),
                ],
              )
            : const EstadoCarregamento(mensagem: 'A preparar a sua instituição…'),
      ),
    );
  }
}
