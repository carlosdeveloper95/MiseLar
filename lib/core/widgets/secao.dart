import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';

/// Título de um grupo de conteúdos dentro de um ecrã.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        texto,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Cores.tintaSuave),
      ),
    );
  }
}

/// Largura máxima confortável para formulários em tablets.
class Conteudo extends StatelessWidget {
  const Conteudo({super.key, required this.child, this.larguraMaxima = 640});

  final Widget child;
  final double larguraMaxima;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: larguraMaxima), child: child),
    );
  }
}
