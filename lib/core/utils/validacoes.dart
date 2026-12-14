import 'package:decimal/decimal.dart';

import 'numeros.dart';

final _padraoEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String normalizarEmail(String email) => email.trim().toLowerCase();

String? validarObrigatorio(String? valor, String mensagem) =>
    (valor == null || valor.trim().isEmpty) ? mensagem : null;

String? validarEmail(String? valor) {
  if (valor == null || valor.trim().isEmpty) return 'Indique o email.';
  if (!_padraoEmail.hasMatch(normalizarEmail(valor))) return 'Este email não parece válido.';
  return null;
}

/// Mínimo igual ao configurado na Supabase (`minimum_password_length`).
const comprimentoMinimoPalavraPasse = 8;

String? validarPalavraPasse(String? valor) {
  if (valor == null || valor.isEmpty) return 'Indique a palavra-passe.';
  if (valor.length < comprimentoMinimoPalavraPasse) {
    return 'Use pelo menos $comprimentoMinimoPalavraPasse caracteres.';
  }
  return null;
}

String? validarInteiro(String? valor, {required int minimo, required int maximo}) {
  final t = valor?.trim() ?? '';
  if (t.isEmpty) return 'Indique um número.';
  final n = int.tryParse(t);
  if (n == null) return 'Indique um número inteiro.';
  if (n < minimo || n > maximo) return 'Indique um número entre $minimo e $maximo.';
  return null;
}

/// Quantidade escrita pelo utilizador: obrigatória e maior do que zero.
String? validarQuantidade(String? valor) {
  final t = valor?.trim() ?? '';
  if (t.isEmpty) return 'Indique a quantidade.';
  final q = lerDecimal(t);
  if (q == null) return 'Escreva só números, por exemplo 2,5.';
  if (q <= Decimal.zero) return 'A quantidade tem de ser maior do que zero.';
  return null;
}
