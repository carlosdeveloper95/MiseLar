import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/prato.dart';
import '../domain/tipo_prato.dart';

class RepositorioPratos {
  RepositorioPratos(this._cliente);

  final SupabaseClient _cliente;

  /// Todos os pratos (ativos e desativados), com ingredientes e alergénios.
  Future<List<Prato>> listar() async {
    final linhas = await _cliente.from('vista_pratos').select(Prato.colunas).order('nome', ascending: true);
    return linhas.map(Prato.deMapa).toList();
  }

  Future<String> guardar({
    String? id,
    required String nome,
    required TipoPrato tipo,
    required List<IngredienteEscrito> ingredientes,
  }) async {
    final r = await _cliente.rpc<dynamic>('guardar_prato',
        params: parametrosPrato(id: id, nome: nome, tipo: tipo, ingredientes: ingredientes));
    return r as String;
  }

  Future<void> definirAtivo(String id, bool ativo) =>
      _cliente.rpc<dynamic>('definir_prato_ativo', params: {'p_id': id, 'p_ativo': ativo});
}

final repositorioPratosProvider = Provider<RepositorioPratos>(
  (ref) => RepositorioPratos(ref.watch(clienteSupabaseProvider)),
);
