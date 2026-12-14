import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// "Versão 0.1.0 (12)": nome e número de compilação, para quem testa dizer
/// em que versão encontrou um problema.
String textoVersao(String versao, String compilacao) =>
    compilacao.isEmpty || compilacao == versao ? 'Versão $versao' : 'Versão $versao ($compilacao)';

final versaoAppProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return textoVersao(info.version, info.buildNumber);
});
