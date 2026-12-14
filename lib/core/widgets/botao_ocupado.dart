import 'package:material_ui/material_ui.dart';

/// Botão principal que mostra um indicador enquanto a ação decorre e fica
/// desativado para evitar toques repetidos.
class BotaoOcupado extends StatelessWidget {
  const BotaoOcupado({
    super.key,
    required this.texto,
    required this.aoCarregar,
    this.ocupado = false,
    this.icone,
  });

  final String texto;
  final VoidCallback? aoCarregar;
  final bool ocupado;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    final conteudo = ocupado
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
          )
        : Text(texto);
    return FilledButton.icon(
      onPressed: ocupado ? null : aoCarregar,
      icon: ocupado || icone == null ? null : Icon(icone),
      label: conteudo,
    );
  }
}
