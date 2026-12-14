import 'package:material_ui/material_ui.dart';

import '../domain/armazem.dart';

/// Escolha de um armazém ativo.
class CampoArmazem extends StatelessWidget {
  const CampoArmazem({
    super.key,
    required this.rotulo,
    required this.armazens,
    required this.valor,
    required this.aoMudar,
    this.validator,
  });

  final String rotulo;
  final List<Armazem> armazens;
  final String? valor;
  final ValueChanged<String?> aoMudar;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final ativos = armazens.where((a) => a.ativo).toList();
    return DropdownButtonFormField<String>(
      key: ValueKey('$rotulo-$valor'),
      initialValue: ativos.any((a) => a.id == valor) ? valor : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: rotulo, prefixIcon: const Icon(Icons.warehouse_outlined)),
      items: [for (final a in ativos) DropdownMenuItem(value: a.id, child: Text(a.nome))],
      onChanged: aoMudar,
      validator: validator ?? (v) => v == null ? 'Escolha o armazém.' : null,
    );
  }
}
