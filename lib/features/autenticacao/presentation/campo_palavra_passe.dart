import 'package:material_ui/material_ui.dart';

/// Campo de palavra-passe com botão para mostrar/esconder.
class CampoPalavraPasse extends StatefulWidget {
  const CampoPalavraPasse({
    super.key,
    required this.controller,
    this.validator,
    this.nova = false,
    this.aoSubmeter,
    this.rotulo = 'Palavra-passe',
  });

  final TextEditingController controller;
  final FormFieldValidator<String>? validator;

  /// true ao criar conta (o gestor de palavras-passe sugere uma nova).
  final bool nova;
  final VoidCallback? aoSubmeter;
  final String rotulo;

  @override
  State<CampoPalavraPasse> createState() => _CampoPalavraPasseState();
}

class _CampoPalavraPasseState extends State<CampoPalavraPasse> {
  bool _escondida = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _escondida,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [widget.nova ? AutofillHints.newPassword : AutofillHints.password],
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => widget.aoSubmeter?.call(),
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.rotulo,
        helperText: widget.nova ? 'Pelo menos 8 caracteres.' : null,
        suffixIcon: IconButton(
          tooltip: _escondida ? 'Mostrar palavra-passe' : 'Esconder palavra-passe',
          icon: Icon(_escondida ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _escondida = !_escondida),
        ),
      ),
    );
  }
}
