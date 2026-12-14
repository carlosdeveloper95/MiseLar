import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/contagem.dart';

class RepositorioContagem {
  RepositorioContagem(this._cliente);

  final SupabaseClient _cliente;

  /// Regista a contagem: ajusta cada lote pela diferença e acerta as faltas.
  Future<String> registar({required String armazemId, required List<LinhaContagem> linhas}) async {
    final id = await _cliente.rpc<dynamic>('registar_contagem', params: {
      'p_armazem_id': armazemId,
      'p_linhas': linhas.map((l) => l.paraJson()).toList(),
    });
    return id as String;
  }
}

final repositorioContagemProvider = Provider<RepositorioContagem>(
  (ref) => RepositorioContagem(ref.watch(clienteSupabaseProvider)),
);
