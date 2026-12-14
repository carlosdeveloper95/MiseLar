import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';
import '../utils/erros.dart';

/// Pergunta de confirmação. Devolve `true` só se a pessoa confirmar.
///
/// Usada antes de qualquer movimento de stock e de ações que não se desfazem.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  String? mensagem,
  Widget? conteudo,
  required String confirmar,
  String cancelar = 'Cancelar',
  bool destrutivo = false,
}) async {
  final resposta = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titulo),
      content: conteudo ?? (mensagem == null ? null : Text(mensagem)),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(cancelar)),
        FilledButton(
          style: destrutivo ? FilledButton.styleFrom(backgroundColor: Cores.tomate) : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmar),
        ),
      ],
    ),
  );
  return resposta ?? false;
}

/// Mensagem curta no fundo do ecrã.
void mostrarMensagem(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

/// Mensagem de erro (em português simples) no fundo do ecrã.
void mostrarErro(BuildContext context, Object erro) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: Cores.tomate,
      content: Text(mensagemDeErro(erro)),
    ));
}
