import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/validacoes.dart';

/// Resultado de criar conta: entrou logo, ou tem de confirmar o email.
enum ResultadoCriarConta { entrou, confirmarEmail }

class RepositorioAutenticacao {
  RepositorioAutenticacao(this._cliente);

  final SupabaseClient _cliente;

  Future<void> entrar({required String email, required String palavraPasse}) async {
    await _cliente.auth.signInWithPassword(email: normalizarEmail(email), password: palavraPasse);
  }

  Future<ResultadoCriarConta> criarConta({
    required String nome,
    required String email,
    required String palavraPasse,
  }) async {
    final resposta = await _cliente.auth.signUp(
      email: normalizarEmail(email),
      password: palavraPasse,
      data: {'nome': nome.trim()},
    );
    return resposta.session != null ? ResultadoCriarConta.entrou : ResultadoCriarConta.confirmarEmail;
  }

  Future<void> sair() => _cliente.auth.signOut();

  /// Envia por email o código para mudar a palavra-passe (modelo "Reset password"
  /// com {{ .Token }}, ver PUBLICACAO.md).
  Future<void> pedirCodigo(String email) => _cliente.auth.resetPasswordForEmail(normalizarEmail(email));

  /// Confirma o código (fica com sessão iniciada) e grava a nova palavra-passe.
  Future<void> mudarComCodigo({required String email, required String codigo, required String palavraPasse}) async {
    await _cliente.auth.verifyOTP(email: normalizarEmail(email), token: codigo.trim(), type: OtpType.recovery);
    await _cliente.auth.updateUser(UserAttributes(password: palavraPasse));
  }

  /// Muda a palavra-passe de quem tem a sessão iniciada.
  Future<void> mudarPalavraPasse(String nova) => _cliente.auth.updateUser(UserAttributes(password: nova));
}

final repositorioAutenticacaoProvider = Provider<RepositorioAutenticacao>(
  (ref) => RepositorioAutenticacao(ref.watch(clienteSupabaseProvider)),
);
