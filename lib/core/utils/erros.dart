import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

const _semLigacao = 'Sem ligação à internet. Verifique a rede e tente outra vez.';
const _inesperado = 'Ocorreu um erro inesperado. Tente outra vez.';

/// Erro de regra de negócio levantado pela própria app (já em português).
class ErroApp implements Exception {
  const ErroApp(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Converte qualquer erro numa frase curta em português, para mostrar ao
/// utilizador. Nunca mostra mensagens técnicas.
String mensagemDeErro(Object erro) {
  if (erro is ErroApp) return erro.mensagem;
  if (erro is AuthException) return _erroAutenticacao(erro);
  if (erro is PostgrestException) return _erroBaseDados(erro);
  if (erro is SocketException || erro is TimeoutException || erro is HttpException) return _semLigacao;
  final texto = erro.toString();
  if (texto.contains('SocketException') ||
      texto.contains('ClientException') ||
      texto.contains('Failed host lookup') ||
      texto.contains('Connection refused')) {
    return _semLigacao;
  }
  return _inesperado;
}

String _erroAutenticacao(AuthException e) {
  final codigo = e.code ?? '';
  final msg = e.message.toLowerCase();
  if (codigo == 'invalid_credentials' || msg.contains('invalid login credentials')) {
    return 'Email ou palavra-passe errados.';
  }
  if (codigo == 'user_already_exists' || codigo == 'email_exists' || msg.contains('already registered')) {
    return 'Já existe uma conta com este email. Use "Entrar".';
  }
  if (codigo == 'email_not_confirmed' || msg.contains('email not confirmed')) {
    return 'Ainda não confirmou o email. Abra a mensagem que lhe enviámos e depois entre.';
  }
  if (codigo == 'weak_password' || msg.contains('password should be')) {
    return 'A palavra-passe é demasiado fraca. Use pelo menos 8 caracteres.';
  }
  if (codigo == 'over_request_rate_limit' || codigo == 'over_email_send_rate_limit' || e.statusCode == '429') {
    return 'Demasiadas tentativas. Espere um minuto e tente outra vez.';
  }
  if (codigo == 'otp_expired' || msg.contains('token has expired')) {
    return 'O código está errado ou já expirou. Peça outro.';
  }
  if (codigo == 'same_password' || msg.contains('should be different')) {
    return 'A nova palavra-passe tem de ser diferente da anterior.';
  }
  if (e is AuthRetryableFetchException) return _semLigacao;
  if (codigo == 'session_expired' || codigo == 'refresh_token_not_found') {
    return 'A sessão terminou. Volte a entrar.';
  }
  return 'Não foi possível entrar. Tente outra vez.';
}

/// Códigos usados pelas funções SQL com mensagens já escritas para o
/// utilizador (ver supabase/migrations). As restantes mensagens do Postgres
/// são técnicas e trocadas por uma frase genérica.
const _codigosComMensagemPropria = {'P0001', 'P0002', '22023', '23505', '23514', '28000', '42501'};

String _erroBaseDados(PostgrestException e) {
  final codigo = e.code ?? '';
  if (_codigosComMensagemPropria.contains(codigo) && _pareceMensagemNossa(e.message)) {
    return e.message;
  }
  switch (codigo) {
    case '42501':
      return 'Não tem permissão para fazer esta operação.';
    case '23505':
      return 'Esse registo já existe.';
    case '23503':
      return 'Este registo está a ser usado e não pode ser apagado.';
    case '23514':
    case '22023':
    case '23502':
      return 'Há dados em falta ou inválidos. Reveja o formulário.';
    case 'PGRST301':
    case 'PGRST303':
      return 'A sessão terminou. Volte a entrar.';
  }
  return _inesperado;
}

/// As nossas mensagens são frases em português terminadas em ponto; as do
/// Postgres são minúsculas e em inglês.
bool _pareceMensagemNossa(String mensagem) {
  if (mensagem.isEmpty) return false;
  final primeira = mensagem[0];
  return primeira == primeira.toUpperCase() && primeira != primeira.toLowerCase() && mensagem.endsWith('.');
}
