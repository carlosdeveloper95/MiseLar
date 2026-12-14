import 'package:material_ui/material_ui.dart';

import '../utils/datas.dart';

/// Campo de data que abre o calendário. Com [opcional], tem botão para limpar.
class CampoData extends StatelessWidget {
  const CampoData({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.aoMudar,
    this.primeira,
    this.ultima,
    this.opcional = false,
    this.textoVazio = 'Escolher data',
    this.ajuda,
    this.erro,
  });

  final String rotulo;
  final DateTime? valor;
  final ValueChanged<DateTime?> aoMudar;
  final DateTime? primeira;
  final DateTime? ultima;
  final bool opcional;
  final String textoVazio;
  final String? ajuda;
  final String? erro;

  Future<void> _escolher(BuildContext context) async {
    final hoje = DateTime.now();
    final primeira = this.primeira ?? DateTime(hoje.year - 2);
    final ultima = this.ultima ?? DateTime(hoje.year + 10);
    var inicial = valor ?? hoje;
    if (inicial.isBefore(primeira)) inicial = primeira;
    if (inicial.isAfter(ultima)) inicial = ultima;
    final escolhida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primeira,
      lastDate: ultima,
      helpText: rotulo,
      cancelText: 'Cancelar',
      confirmText: 'Escolher',
    );
    if (escolhida != null) aoMudar(escolhida);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _escolher(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: rotulo,
          helperText: ajuda,
          errorText: erro,
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: opcional && valor != null
              ? IconButton(tooltip: 'Limpar data', icon: const Icon(Icons.close_rounded), onPressed: () => aoMudar(null))
              : null,
        ),
        child: Text(
          valor == null ? textoVazio : formatarData(valor!),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}
