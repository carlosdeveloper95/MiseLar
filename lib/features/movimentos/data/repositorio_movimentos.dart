import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/datas.dart';
import '../domain/movimento.dart';

class RepositorioMovimentos {
  RepositorioMovimentos(this._cliente);

  final SupabaseClient _cliente;

  static const porPagina = 100;

  /// Movimentos mais recentes primeiro, aos blocos de [porPagina].
  Future<List<Movimento>> listar(FiltroMovimentos f, {int pagina = 0}) async {
    var q = _cliente
        .from('movimentos')
        .select(Movimento.colunas)
        .gte('data', dataIso(f.inicio))
        .lte('data', dataIso(f.fim));
    if (f.produtoId != null) q = q.eq('produto_id', f.produtoId!);
    if (f.armazemId != null) q = q.eq('armazem_id', f.armazemId!);
    if (f.tipo != null) q = q.eq('tipo', f.tipo!.codigo);
    final linhas = await q
        .order('data', ascending: false)
        .order('registado_em', ascending: false)
        .range(pagina * porPagina, (pagina + 1) * porPagina - 1);
    return linhas.map(Movimento.deMapa).toList();
  }
}

final repositorioMovimentosProvider = Provider<RepositorioMovimentos>(
  (ref) => RepositorioMovimentos(ref.watch(clienteSupabaseProvider)),
);
