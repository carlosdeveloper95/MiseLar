import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Abre a folha de partilha do sistema (WhatsApp, email, SMS…) com um texto.
/// É um provider para se poder trocar nos testes.
final partilharProvider = Provider<Future<void> Function(String texto)>(
  (ref) => (texto) async {
    await SharePlus.instance.share(ShareParams(text: texto));
  },
);
