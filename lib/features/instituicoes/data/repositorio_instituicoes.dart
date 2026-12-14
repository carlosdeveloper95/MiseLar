import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../domain/instituicao.dart';
import '../domain/membro.dart';
import '../domain/perfil.dart';
import '../domain/sessao.dart';

class RepositorioInstituicoes {
  RepositorioInstituicoes(this._cliente);

  final SupabaseClient _cliente;

  /// Aceita convites pendentes e carrega a instituição e o perfil atuais.
  Future<Sessao> carregarSessao() async {
    final utilizador = _cliente.auth.currentUser;
    if (utilizador == null) throw const ErroApp('A sessão terminou. Volte a entrar.');

    await _cliente.rpc<dynamic>('aceitar_convites');

    final dados = await _cliente.from('utilizadores').select('email, nome').eq('id', utilizador.id).single();
    final atualId = await _cliente.rpc<dynamic>('instituicao_atual') as String?;
    final perfil = await _cliente.rpc<dynamic>('perfil_atual') as String?;
    final linhas = await _cliente.from('instituicoes').select(Instituicao.colunas).order('nome', ascending: true);
    final instituicoes = linhas.map(Instituicao.deMapa).toList();

    Instituicao? atual;
    for (final i in instituicoes) {
      if (i.id == atualId) atual = i;
    }

    return Sessao(
      utilizadorId: utilizador.id,
      email: dados['email'] as String,
      nome: dados['nome'] as String?,
      instituicao: atual,
      perfil: perfil == null ? null : Perfil.daBaseDeDados(perfil),
      instituicoes: instituicoes,
    );
  }

  Future<String> criarInstituicao(String nome) async {
    final id = await _cliente.rpc<dynamic>('criar_instituicao', params: {'p_nome': nome.trim()});
    return id as String;
  }

  Future<void> definirInstituicaoAtual(String instituicaoId) =>
      _cliente.rpc<dynamic>('definir_instituicao_atual', params: {'p_instituicao_id': instituicaoId});

  Future<void> guardarDefinicoes({
    required String instituicaoId,
    required String nome,
    required int diasAlertaValidade,
  }) async {
    final alteradas = await _cliente
        .from('instituicoes')
        .update({'nome': nome.trim(), 'dias_alerta_validade': diasAlertaValidade})
        .eq('id', instituicaoId)
        .select('id');
    // O RLS não dá erro quando não deixa alterar: simplesmente não altera nada.
    if (alteradas.isEmpty) throw const ErroApp('Só a administração pode alterar as definições.');
  }

  Future<void> guardarMeuNome(String utilizadorId, String nome) async {
    await _cliente.from('utilizadores').update({'nome': nome.trim()}).eq('id', utilizadorId);
  }

  Future<List<Membro>> listarMembros(String instituicaoId) async {
    final linhas = await _cliente
        .from('membros')
        .select('utilizador_id, perfil, utilizadores(email, nome)')
        .eq('instituicao_id', instituicaoId);
    final membros = linhas.map(Membro.deMapa).toList()
      ..sort((a, b) => a.nomeVisivel.toLowerCase().compareTo(b.nomeVisivel.toLowerCase()));
    return membros;
  }

  Future<List<Convite>> listarConvites() async {
    final linhas = await _cliente.from('convites').select('id, email, perfil, criado_em').order('criado_em', ascending: true);
    return linhas.map(Convite.deMapa).toList();
  }

  Future<void> convidar({required String email, required Perfil perfil}) async {
    try {
      await _cliente.from('convites').insert({'email': normalizarEmail(email), 'perfil': perfil.name});
    } on PostgrestException catch (e) {
      if (e.code == '23505' && e.message.contains('convites_instituicao_id_email_key')) {
        throw const ErroApp('Já existe um convite para este email.');
      }
      rethrow;
    }
  }

  Future<void> cancelarConvite(String conviteId) => _cliente.from('convites').delete().eq('id', conviteId);

  Future<void> alterarPerfil(String utilizadorId, Perfil perfil) => _cliente.rpc<dynamic>(
        'alterar_perfil_membro',
        params: {'p_utilizador_id': utilizadorId, 'p_perfil': perfil.name},
      );

  Future<void> removerMembro(String utilizadorId) =>
      _cliente.rpc<dynamic>('remover_membro', params: {'p_utilizador_id': utilizadorId});
}

final repositorioInstituicoesProvider = Provider<RepositorioInstituicoes>(
  (ref) => RepositorioInstituicoes(ref.watch(clienteSupabaseProvider)),
);
