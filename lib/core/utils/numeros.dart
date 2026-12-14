import 'package:decimal/decimal.dart';

/// Espaço não separável usado em pt-PT para os milhares e antes do €.
const espacoFino = ' ';

final _padraoNumero = RegExp(r'^-?\d+(\.\d+)?$');

/// Lê um número escrito por uma pessoa em Portugal.
///
/// * `0,080` e `0.080` dão 0,08 (sem vírgula, o ponto é decimal).
/// * `1.234,5` dá 1234,5 (com vírgula, os pontos são milhares).
/// * Espaços são ignorados. Devolve `null` se o texto não for um número.
Decimal? lerDecimal(String texto) {
  var t = texto.replaceAll(RegExp(r'[\s  ]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    if (','.allMatches(t).length > 1) return null;
    t = t.replaceAll('.', '').replaceAll(',', '.');
  }
  if (!_padraoNumero.hasMatch(t)) return null;
  return Decimal.parse(t);
}

/// Formata um [Decimal] em pt-PT: vírgula decimal, milhares separados a
/// partir de 5 algarismos e sem zeros à direita (a não ser com [fixas]).
String formatarDecimal(Decimal valor, {int casas = 3, bool fixas = false}) {
  final arredondado = valor.round(scale: casas);
  final negativo = arredondado < Decimal.zero;
  var texto = arredondado.abs().toStringAsFixed(casas);

  var inteira = texto;
  var decimal = '';
  final ponto = texto.indexOf('.');
  if (ponto >= 0) {
    inteira = texto.substring(0, ponto);
    decimal = texto.substring(ponto + 1);
  }
  if (!fixas) decimal = decimal.replaceFirst(RegExp(r'0+$'), '');

  if (inteira.length >= 5) {
    final grupos = <String>[];
    for (var fim = inteira.length; fim > 0; fim -= 3) {
      grupos.insert(0, inteira.substring(fim - 3 < 0 ? 0 : fim - 3, fim));
    }
    inteira = grupos.join(espacoFino);
  }

  texto = decimal.isEmpty ? inteira : '$inteira,$decimal';
  return negativo ? '-$texto' : texto;
}

/// Valor em euros com duas casas: `12,50 €`.
String formatarEuros(Decimal valor) => '${formatarDecimal(valor, casas: 2, fixas: true)}$espacoFino€';

/// Lê um `numeric` vindo da API. Pedimos sempre os `numeric` como texto
/// (`coluna::text`) para não passarem por `double`.
Decimal? decimalDeJson(Object? valor) => switch (valor) {
      null => null,
      final String s => Decimal.parse(s),
      final int i => Decimal.fromInt(i),
      final num n => Decimal.parse(n.toString()),
      _ => throw FormatException('Número inválido: $valor'),
    };
