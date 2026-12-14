import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/datas.dart';
import '../domain/fatura.dart';
import '../domain/rececao.dart';

class RepositorioRececao {
  RepositorioRececao(this._cliente);

  final SupabaseClient _cliente;

  /// Regista a receção (uma só transação no servidor). Devolve o id do documento.
  Future<String> registar({
    required String armazemId,
    required DateTime data,
    required OrigemRececao origem,
    String? fornecedor,
    required List<LinhaRececao> linhas,
    FaturaLida? fatura,
  }) async {
    final id = await _cliente.rpc<dynamic>('registar_rececao', params: {
      'p_armazem_id': armazemId,
      'p_data': dataIso(data),
      'p_origem': origem.codigo,
      'p_fornecedor': (fornecedor == null || fornecedor.trim().isEmpty) ? null : fornecedor.trim(),
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
      'p_fatura': fatura?.paraRegisto(),
    });
    return id as String;
  }

  /// Receções mais recentes primeiro.
  Future<List<RececaoRegistada>> listarRecentes({int limite = 50}) async {
    final linhas = await _cliente
        .from('documentos')
        .select(RececaoRegistada.colunas)
        .eq('tipo', 'rececao')
        .order('data', ascending: false)
        .order('criado_em', ascending: false)
        .limit(limite);
    final lista = linhas.map(RececaoRegistada.deMapa).toList();
    return lista;
  }
}

final repositorioRececaoProvider = Provider<RepositorioRececao>(
  (ref) => RepositorioRececao(ref.watch(clienteSupabaseProvider)),
);
