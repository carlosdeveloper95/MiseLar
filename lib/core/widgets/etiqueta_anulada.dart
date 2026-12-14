import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';

/// Marca de documento anulado.
class EtiquetaAnulada extends StatelessWidget {
  const EtiquetaAnulada({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Cores.tomateClaro, borderRadius: BorderRadius.circular(8)),
      child: Text('Anulada', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Cores.tomate)),
    );
  }
}
