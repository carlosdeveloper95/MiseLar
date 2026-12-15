import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Abre a folha de partilha do sistema (WhatsApp, email, SMS…) com um texto.
/// É um provider para se poder trocar nos testes.
final partilharProvider = Provider<Future<void> Function(String texto)>(
  (ref) => (texto) async {
    await SharePlus.instance.share(ShareParams(text: texto));
  },
);

const _tipoXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Partilha (ou, na web, descarrega) um ficheiro Excel. Trocável nos testes.
final partilharFicheiroProvider = Provider<Future<void> Function(Uint8List bytes, String nome)>(
  (ref) => (bytes, nome) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: _tipoXlsx, name: nome)],
      fileNameOverrides: [nome],
      downloadFallbackEnabled: true,
    ));
  },
);
