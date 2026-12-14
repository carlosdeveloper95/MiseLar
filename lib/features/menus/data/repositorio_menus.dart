import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/menu.dart';

class RepositorioMenus {
  RepositorioMenus(this._cliente);

  final SupabaseClient _cliente;

  /// Todos os menus (ativos e desativados), com os pratos e os alergénios.
  Future<List<Menu>> listar() async {
    final linhas = await _cliente.from('vista_menus').select(Menu.colunas).order('nome', ascending: true);
    return linhas.map(Menu.deMapa).toList();
  }

  Future<String> guardar({String? id, required String nome, required List<String> pratoIds}) async {
    final r = await _cliente.rpc<dynamic>('guardar_menu',
        params: {'p_id': id, 'p_nome': nome.trim(), 'p_pratos': pratoIds});
    return r as String;
  }

  Future<void> definirAtivo(String id, bool ativo) =>
      _cliente.rpc<dynamic>('definir_menu_ativo', params: {'p_id': id, 'p_ativo': ativo});
}

final repositorioMenusProvider = Provider<RepositorioMenus>(
  (ref) => RepositorioMenus(ref.watch(clienteSupabaseProvider)),
);
