import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/datas.dart';
import '../domain/custos.dart';

class RepositorioCustos {
  RepositorioCustos(this._cliente);

  final SupabaseClient _cliente;

  Future<List<CustoRefeicao>> listar({required DateTime inicio, required DateTime fim}) async {
    final r = await _cliente.rpc<List<Map<String, dynamic>>>('custos_refeicoes', params: {
      'p_inicio': dataIso(inicio),
      'p_fim': dataIso(fim),
    }).select(CustoRefeicao.colunas);
    return r.map(CustoRefeicao.deMapa).toList();
  }
}

final repositorioCustosProvider = Provider<RepositorioCustos>(
  (ref) => RepositorioCustos(ref.watch(clienteSupabaseProvider)),
);
