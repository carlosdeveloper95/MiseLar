import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../domain/alergenio.dart';

/// Alergénios em etiquetas bem visíveis (ou "Sem alergénios").
class EtiquetasAlergenios extends StatelessWidget {
  const EtiquetasAlergenios(this.alergenios, {super.key, this.vazio = 'Sem alergénios declarados'});

  final List<Alergenio> alergenios;
  final String vazio;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (alergenios.isEmpty) {
      return Text(vazio, style: t.bodyMedium?.copyWith(color: Cores.tintaSuave));
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final a in Alergenio.ordenar(alergenios))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Cores.gemaClaro, borderRadius: BorderRadius.circular(6)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 14, color: Cores.tinta),
                const SizedBox(width: 4),
                Text(a.rotulo, style: t.labelMedium?.copyWith(color: Cores.tinta)),
              ],
            ),
          ),
      ],
    );
  }
}
