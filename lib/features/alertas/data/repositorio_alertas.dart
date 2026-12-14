import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/alerta.dart';

class RepositorioAlertas {
  RepositorioAlertas(this._cliente);

  final SupabaseClient _cliente;

  Future<List<Alerta>> listar() async {
    final r = await _cliente.rpc<List<Map<String, dynamic>>>('alertas').select(Alerta.colunas);
    return r.map(Alerta.deMapa).toList();
  }
}

final repositorioAlertasProvider = Provider<RepositorioAlertas>(
  (ref) => RepositorioAlertas(ref.watch(clienteSupabaseProvider)),
);
