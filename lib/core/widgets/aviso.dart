import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';

/// Caixa de informação (ex.: "Só a administração pode alterar…").
class Aviso extends StatelessWidget {
  const Aviso(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Cores.cobaltoClaro, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Cores.cobalto),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
