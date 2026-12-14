import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/abate.dart';

class RepositorioAbate {
  RepositorioAbate(this._cliente);

  final SupabaseClient _cliente;

  Future<String> abater({
    required String armazemId,
    required String loteId,
    required Decimal quantidade,
    required MotivoAbate motivo,
    String? observacao,
  }) async {
    final id = await _cliente.rpc<dynamic>('abater', params: {
      'p_armazem_id': armazemId,
      'p_lote_id': loteId,
      'p_quantidade': quantidade.toString(),
      'p_motivo': motivo.codigo,
      'p_observacao': (observacao == null || observacao.trim().isEmpty) ? null : observacao.trim(),
    });
    return id as String;
  }
}

final repositorioAbateProvider = Provider<RepositorioAbate>(
  (ref) => RepositorioAbate(ref.watch(clienteSupabaseProvider)),
);
