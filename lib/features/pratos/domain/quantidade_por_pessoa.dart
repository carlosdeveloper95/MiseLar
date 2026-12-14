import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import '../../produtos/domain/unidade.dart';

/// Unidades em que se pode escrever a quantidade de um ingrediente.
/// A primeira é a que aparece por omissão (g e ml: é assim que se pensa por pessoa).
List<String> unidadesPossiveis(Unidade base) => switch (base) {
      Unidade.kg => const ['g', 'kg'],
      Unidade.l => const ['ml', 'L'],
      Unidade.un => const ['un'],
    };

/// Converte para a unidade base (igual à função `converter_para_base`).
Decimal paraBase(Decimal quantidade, String unidade) => switch (unidade) {
      'g' || 'ml' => (quantidade / Decimal.fromInt(1000)).toDecimal(scaleOnInfinitePrecision: 6),
      _ => quantidade,
    };

/// Converte da unidade base para a unidade indicada.
Decimal deBase(Decimal base, String unidade) => switch (unidade) {
      'g' || 'ml' => base * Decimal.fromInt(1000),
      _ => base,
    };

/// "80 g", "0,15 L", "1 un".
String formatarPorPessoa(Decimal base, String unidade) => '${formatarDecimal(deBase(base, unidade))} $unidade';
