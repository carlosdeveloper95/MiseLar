import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';
import '../utils/erros.dart';

/// Indicador de carregamento com uma frase a dizer o que está a acontecer.
class EstadoCarregamento extends StatelessWidget {
  const EstadoCarregamento({super.key, this.mensagem = 'A carregar…'});

  final String mensagem;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: 20),
            Text(mensagem, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Lista vazia: diz o que falta e oferece a ação que resolve.
class EstadoVazio extends StatelessWidget {
  const EstadoVazio({
    super.key,
    required this.icone,
    required this.titulo,
    this.texto,
    this.acao,
  });

  final IconData icone;
  final String titulo;
  final String? texto;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 48, color: Cores.tintaSuave),
              const SizedBox(height: 16),
              Text(titulo, style: t.titleLarge, textAlign: TextAlign.center),
              if (texto != null) ...[
                const SizedBox(height: 8),
                Text(texto!, style: t.bodyLarge?.copyWith(color: Cores.tintaSuave), textAlign: TextAlign.center),
              ],
              if (acao != null) ...[const SizedBox(height: 24), acao!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Erro ao carregar dados, com botão para tentar outra vez.
class EstadoErro extends StatelessWidget {
  const EstadoErro({super.key, required this.erro, this.aoTentarOutraVez});

  final Object erro;
  final VoidCallback? aoTentarOutraVez;

  @override
  Widget build(BuildContext context) {
    return EstadoVazio(
      icone: Icons.cloud_off_rounded,
      titulo: 'Não foi possível carregar',
      texto: mensagemDeErro(erro),
      acao: aoTentarOutraVez == null
          ? null
          : OutlinedButton.icon(
              onPressed: aoTentarOutraVez,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar outra vez'),
            ),
    );
  }
}

/// Faixa de erro dentro de um formulário.
class FaixaErro extends StatelessWidget {
  const FaixaErro(this.mensagem, {super.key});

  final String mensagem;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Cores.tomateClaro,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline_rounded, color: Cores.tomate),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mensagem,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Cores.tomate),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
