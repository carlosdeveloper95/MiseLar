import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/transferencia.dart';

class RepositorioTransferencias {
  RepositorioTransferencias(this._cliente);

  final SupabaseClient _cliente;

  /// Lotes que vão sair da origem, por FEFO (e o que falta), sem gravar nada.
  Future<List<SaidaLote>> previsualizar({
    required String armazemOrigemId,
    required List<LinhaTransferencia> linhas,
  }) async {
    final resultado = await _cliente.rpc<List<Map<String, dynamic>>>('previsualizar_transferencia', params: {
      'p_armazem_origem_id': armazemOrigemId,
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
    }).select(SaidaLote.colunas);
    return resultado.map(SaidaLote.deMapa).toList();
  }

  /// Regista a transferência (uma só transação no servidor). Devolve o id do documento.
  Future<String> registar({
    required String armazemOrigemId,
    required String armazemDestinoId,
    required List<LinhaTransferencia> linhas,
  }) async {
    final id = await _cliente.rpc<dynamic>('registar_transferencia', params: {
      'p_armazem_origem_id': armazemOrigemId,
      'p_armazem_destino_id': armazemDestinoId,
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
    });
    return id as String;
  }

  /// Transferências mais recentes primeiro.
  Future<List<TransferenciaRegistada>> listarRecentes({int limite = 50}) async {
    final linhas = await _cliente
        .from('documentos')
        .select(TransferenciaRegistada.colunas)
        .eq('tipo', 'transferencia')
        .order('data', ascending: false)
        .order('criado_em', ascending: false)
        .limit(limite);
    return linhas.map(TransferenciaRegistada.deMapa).toList();
  }
}

final repositorioTransferenciasProvider = Provider<RepositorioTransferencias>(
  (ref) => RepositorioTransferencias(ref.watch(clienteSupabaseProvider)),
);
