import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/stock.dart';

class RepositorioStock {
  RepositorioStock(this._cliente);

  final SupabaseClient _cliente;

  /// Stock por lote; opcionalmente só de um armazém ou de um produto.
  Future<List<StockLote>> listar({String? armazemId, String? produtoId}) async {
    var consulta = _cliente.from('stock_lotes').select(StockLote.colunas);
    if (armazemId != null) consulta = consulta.eq('armazem_id', armazemId);
    if (produtoId != null) consulta = consulta.eq('produto_id', produtoId);
    final linhas = await consulta;
    return linhas.map(StockLote.deMapa).toList();
  }

  /// Anula qualquer documento (receção, transferência, refeição…).
  Future<void> anularDocumento(String documentoId, {String? motivo}) => _cliente.rpc<dynamic>(
        'anular_documento',
        params: {'p_documento_id': documentoId, 'p_motivo': motivo},
      );
}

final repositorioStockProvider = Provider<RepositorioStock>(
  (ref) => RepositorioStock(ref.watch(clienteSupabaseProvider)),
);
