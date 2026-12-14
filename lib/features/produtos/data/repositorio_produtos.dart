import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/produto.dart';

class RepositorioProdutos {
  RepositorioProdutos(this._cliente);

  final SupabaseClient _cliente;

  Future<List<Produto>> listar() async {
    final linhas = await _cliente.from('produtos').select(Produto.colunas).order('nome', ascending: true);
    return linhas.map(Produto.deMapa).toList();
  }

  Future<Produto> obter(String id) async {
    final linha = await _cliente.from('produtos').select(Produto.colunas).eq('id', id).maybeSingle();
    if (linha == null) throw StateError('Produto não encontrado');
    return Produto.deMapa(linha);
  }

  Future<List<String>> categorias() async {
    final linhas = await _cliente.rpc<List<dynamic>>('categorias_produtos');
    return linhas.map((l) => (l as Map<String, dynamic>)['categoria'] as String).toList();
  }

  /// Cria ou altera o produto e as embalagens. Devolve o id.
  Future<String> guardar(Produto produto) async {
    final id = await _cliente.rpc<dynamic>('guardar_produto', params: produto.paraParametros());
    return id as String;
  }

  Future<void> definirAtivo(String id, bool ativo) =>
      _cliente.rpc<dynamic>('definir_produto_ativo', params: {'p_id': id, 'p_ativo': ativo});
}

final repositorioProdutosProvider = Provider<RepositorioProdutos>(
  (ref) => RepositorioProdutos(ref.watch(clienteSupabaseProvider)),
);
