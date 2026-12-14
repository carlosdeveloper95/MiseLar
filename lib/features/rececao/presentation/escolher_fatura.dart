import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Ficheiro da fatura escolhido: os bytes e o tipo MIME.
typedef FicheiroFatura = ({Uint8List bytes, String tipo});

enum _Origem { camara, galeria, pdf }

String _tipoImagem(XFile f) {
  final nome = f.name.toLowerCase();
  if (f.mimeType != null && f.mimeType!.startsWith('image/')) return f.mimeType!;
  if (nome.endsWith('.png')) return 'image/png';
  if (nome.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

/// Pergunta de onde vem a fatura (fotografia, galeria ou PDF) e devolve o
/// ficheiro, ou `null` se a pessoa desistir.
Future<FicheiroFatura?> escolherFicheiroFatura(BuildContext context) async {
  final origem = await showModalBottomSheet<_Origem>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tirar fotografia'),
            onTap: () => Navigator.pop(context, _Origem.camara),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Escolher fotografia'),
            onTap: () => Navigator.pop(context, _Origem.galeria),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Escolher PDF'),
            onTap: () => Navigator.pop(context, _Origem.pdf),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  switch (origem) {
    case null:
      return null;
    case _Origem.pdf:
      final ficheiros = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
      if (ficheiros.isEmpty) return null;
      return (bytes: await ficheiros.first.xFile.readAsBytes(), tipo: 'application/pdf');
    case _Origem.camara || _Origem.galeria:
      final foto = await ImagePicker().pickImage(
        source: origem == _Origem.camara ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
      if (foto == null) return null;
      return (bytes: await foto.readAsBytes(), tipo: _tipoImagem(foto));
  }
}

/// Nos testes substitui-se por uma função que devolve um ficheiro fixo.
final escolherFaturaProvider = Provider<Future<FicheiroFatura?> Function(BuildContext)>(
  (ref) => escolherFicheiroFatura,
);
