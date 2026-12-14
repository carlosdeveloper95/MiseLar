import 'package:material_ui/material_ui.dart';

/// Paleta "azulejo": azul-cobalto sobre branco frio, com cores de estado
/// pensadas para a cozinha (validade, falta, tudo bem).
abstract final class Cores {
  static const cobalto = Color(0xFF1F4E8C);
  static const cobaltoClaro = Color(0xFFDCE6F5);
  static const papel = Color(0xFFF5F7FB);
  static const tinta = Color(0xFF1B2433);
  static const tintaSuave = Color(0xFF55617A);
  static const linha = Color(0xFFD5DCE8);

  /// Avisos: validade próxima.
  static const gema = Color(0xFFE8A317);
  static const gemaClaro = Color(0xFFFCEFD3);

  /// Erros, faltas de stock, fora de validade.
  static const tomate = Color(0xFFC0392B);
  static const tomateClaro = Color(0xFFF8E0DC);

  /// Tudo em ordem.
  static const erva = Color(0xFF3F7D4E);
  static const ervaClaro = Color(0xFFDDEEE1);
}
