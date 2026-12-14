import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';

/// Nome da aplicação (provisório) usado nos ecrãs de entrada.
const nomeApp = 'StockLar';

/// Marca: o ícone da app e o nome.
class Marca extends StatelessWidget {
  const Marca({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            'assets/icone/icone.png',
            width: 56,
            height: 56,
            semanticLabel: 'Ícone do $nomeApp',
            errorBuilder: (_, _, _) => const SizedBox(width: 56, height: 56, child: ColoredBox(color: Cores.cobalto)),
          ),
        ),
        const SizedBox(height: 20),
        Text(nomeApp, style: t.displaySmall),
        const SizedBox(height: 6),
        Text(
          'O stock da cozinha e da despensa, sem complicações.',
          style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
        ),
      ],
    );
  }
}
