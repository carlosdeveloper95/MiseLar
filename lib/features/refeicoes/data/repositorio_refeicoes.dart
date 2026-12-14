import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/datas.dart';
import '../domain/refeicao.dart';

class RepositorioRefeicoes {
  RepositorioRefeicoes(this._cliente);

  final SupabaseClient _cliente;

  /// O que vai sair, por produto, com o disponível e a falta. Não grava nada.
  Future<List<SaidaRefeicao>> previsualizar({
    required String armazemId,
    required List<LinhaRefeicao> linhas,
    required DateTime data,
  }) async {
    final r = await _cliente.rpc<List<Map<String, dynamic>>>('previsualizar_refeicao', params: {
      'p_armazem_id': armazemId,
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
      'p_data': dataIso(data),
    }).select(SaidaRefeicao.colunas);
    return r.map(SaidaRefeicao.deMapa).toList();
  }

  /// Regista a refeição (uma só transação no servidor). Devolve o id do documento.
  Future<String> servir({
    required String armazemId,
    required TipoRefeicao refeicao,
    required List<LinhaRefeicao> linhas,
    required DateTime data,
  }) async {
    final id = await _cliente.rpc<dynamic>('servir_refeicao', params: {
      'p_armazem_id': armazemId,
      'p_refeicao': refeicao.codigo,
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
      'p_data': dataIso(data),
    });
    return id as String;
  }

  /// Refeições mais recentes primeiro.
  Future<List<RefeicaoRegistada>> listarRecentes({int limite = 60}) async {
    final linhas = await _cliente
        .from('documentos')
        .select(RefeicaoRegistada.colunas)
        .eq('tipo', 'refeicao')
        .order('data', ascending: false)
        .order('criado_em', ascending: false)
        .limit(limite);
    return linhas.map(RefeicaoRegistada.deMapa).toList();
  }
}

final repositorioRefeicoesProvider = Provider<RepositorioRefeicoes>(
  (ref) => RepositorioRefeicoes(ref.watch(clienteSupabaseProvider)),
);
