import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/utils/erros.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('credenciais erradas', () {
    expect(
      mensagemDeErro(const AuthException('Invalid login credentials', code: 'invalid_credentials')),
      'Email ou palavra-passe errados.',
    );
  });

  test('conta já existente', () {
    expect(
      mensagemDeErro(const AuthException('User already registered', code: 'user_already_exists')),
      'Já existe uma conta com este email. Use "Entrar".',
    );
  });

  test('mensagens das funções da base de dados passam tal como estão', () {
    expect(
      mensagemDeErro(const PostgrestException(message: 'Só a administração pode fazer esta operação.', code: '42501')),
      'Só a administração pode fazer esta operação.',
    );
  });

  test('erros técnicos do Postgres não são mostrados', () {
    expect(
      mensagemDeErro(const PostgrestException(
          message: 'new row violates row-level security policy for table "convites"', code: '42501')),
      'Não tem permissão para fazer esta operação.',
    );
    expect(
      mensagemDeErro(const PostgrestException(message: 'duplicate key value violates unique constraint', code: '23505')),
      'Esse registo já existe.',
    );
  });

  test('sem ligação', () {
    expect(mensagemDeErro(const SocketException('x')), 'Sem ligação à internet. Verifique a rede e tente outra vez.');
  });

  test('erro desconhecido', () {
    expect(mensagemDeErro(StateError('x')), 'Ocorreu um erro inesperado. Tente outra vez.');
  });
}
