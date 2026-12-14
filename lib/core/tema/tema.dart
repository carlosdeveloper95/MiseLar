import 'package:material_ui/material_ui.dart';

import 'cores.dart';

/// Tema Material 3 da aplicação.
///
/// Princípios: letra Atkinson Hyperlegible Next (feita para leitura fácil),
/// áreas de toque de pelo menos 56 px e um só tom forte (o cobalto).
abstract final class TemaApp {
  static const familia = 'AtkinsonHyperlegibleNext';
  static const alturaBotao = 56.0;
  static const raioCampo = 12.0;
  static const raioCartao = 16.0;

  static ThemeData claro() {
    final esquema = ColorScheme.fromSeed(
      seedColor: Cores.cobalto,
      brightness: Brightness.light,
    ).copyWith(
      primary: Cores.cobalto,
      onPrimary: Colors.white,
      primaryContainer: Cores.cobaltoClaro,
      onPrimaryContainer: Cores.cobalto,
      surface: Colors.white,
      onSurface: Cores.tinta,
      onSurfaceVariant: Cores.tintaSuave,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Cores.papel,
      surfaceContainer: Cores.papel,
      outline: Cores.linha,
      outlineVariant: Cores.linha,
      error: Cores.tomate,
      errorContainer: Cores.tomateClaro,
      onErrorContainer: Cores.tomate,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: esquema, fontFamily: familia);
    final texto = _texto(base.textTheme);

    final formaBotao = RoundedRectangleBorder(borderRadius: BorderRadius.circular(raioCampo));
    const tamanhoBotao = Size(64, alturaBotao);
    final textoBotao = texto.titleMedium?.copyWith(fontWeight: FontWeight.w700);

    return base.copyWith(
      scaffoldBackgroundColor: Cores.papel,
      textTheme: texto,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: Cores.papel,
        foregroundColor: Cores.tinta,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: texto.titleLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: tamanhoBotao, shape: formaBotao, textStyle: textoBotao),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: tamanhoBotao,
          shape: formaBotao,
          textStyle: textoBotao,
          side: const BorderSide(color: Cores.linha, width: 1.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: textoBotao),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(raioCampo),
          borderSide: const BorderSide(color: Cores.linha),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(raioCampo),
          borderSide: const BorderSide(color: Cores.linha),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(raioCampo),
          borderSide: const BorderSide(color: Cores.cobalto, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(raioCampo),
          borderSide: const BorderSide(color: Cores.tomate),
        ),
        labelStyle: texto.bodyLarge?.copyWith(color: Cores.tintaSuave),
        errorStyle: texto.bodyMedium?.copyWith(color: Cores.tomate),
        errorMaxLines: 3,
        helperMaxLines: 3,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(raioCartao),
          side: const BorderSide(color: Cores.linha),
        ),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 12,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: texto.titleMedium,
        subtitleTextStyle: texto.bodyMedium?.copyWith(color: Cores.tintaSuave),
      ),
      dividerTheme: const DividerThemeData(color: Cores.linha, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Cores.tinta,
        contentTextStyle: texto.bodyLarge?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(raioCampo)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(raioCartao)),
        titleTextStyle: texto.titleLarge,
        contentTextStyle: texto.bodyLarge,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(48, 52),
          textStyle: texto.titleSmall,
          selectedBackgroundColor: Cores.cobaltoClaro,
          selectedForegroundColor: Cores.cobalto,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(raioCartao))),
      ),
    );
  }

  /// Escala tipográfica um pouco maior do que a predefinida (leitura de pé,
  /// à distância de um balcão) e números com algarismos tabulares.
  static TextTheme _texto(TextTheme base) {
    const tabulares = [FontFeature.tabularFigures()];
    TextStyle? e(TextStyle? s, double tamanho, FontWeight peso, {double altura = 1.3}) =>
        s?.copyWith(
          fontFamily: familia,
          fontSize: tamanho,
          fontWeight: peso,
          height: altura,
          color: Cores.tinta,
          fontFeatures: tabulares,
          letterSpacing: 0,
        );
    return base.copyWith(
      displaySmall: e(base.displaySmall, 34, FontWeight.w700, altura: 1.15),
      headlineMedium: e(base.headlineMedium, 28, FontWeight.w700, altura: 1.2),
      headlineSmall: e(base.headlineSmall, 24, FontWeight.w700, altura: 1.25),
      titleLarge: e(base.titleLarge, 21, FontWeight.w700),
      titleMedium: e(base.titleMedium, 18, FontWeight.w600),
      titleSmall: e(base.titleSmall, 16, FontWeight.w600),
      bodyLarge: e(base.bodyLarge, 17, FontWeight.w400, altura: 1.45),
      bodyMedium: e(base.bodyMedium, 15, FontWeight.w400, altura: 1.45),
      bodySmall: e(base.bodySmall, 13, FontWeight.w400, altura: 1.4),
      labelLarge: e(base.labelLarge, 16, FontWeight.w700),
      labelMedium: e(base.labelMedium, 14, FontWeight.w600),
      labelSmall: e(base.labelSmall, 12, FontWeight.w600),
    );
  }
}
