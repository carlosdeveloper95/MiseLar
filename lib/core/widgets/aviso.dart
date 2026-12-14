import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';

enum TipoAviso { info, atencao, perigo }

/// Caixa de informação (ex.: "Só a administração pode alterar…") ou de aviso.
class Aviso extends StatelessWidget {
  const Aviso(this.texto, {super.key, this.tipo = TipoAviso.info});

  final String texto;
  final TipoAviso tipo;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor, icone) = switch (tipo) {
      TipoAviso.info => (Cores.cobaltoClaro, Cores.cobalto, Icons.info_outline_rounded),
      TipoAviso.atencao => (Cores.gemaClaro, Cores.tinta, Icons.warning_amber_rounded),
      TipoAviso.perigo => (Cores.tomateClaro, Cores.tomate, Icons.error_outline_rounded),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icone, color: cor),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
