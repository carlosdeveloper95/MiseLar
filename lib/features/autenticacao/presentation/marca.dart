import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';

/// Nome da aplicação (provisório) usado nos ecrãs de entrada.
const nomeApp = 'StockLar';

/// Marca: quadrado de azulejo com a inicial e o nome.
class Marca extends StatelessWidget {
  const Marca({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: Cores.cobalto, borderRadius: BorderRadius.circular(14)),
          alignment: Alignment.center,
          child: Text('S', style: t.headlineMedium?.copyWith(color: Colors.white, height: 1)),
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
