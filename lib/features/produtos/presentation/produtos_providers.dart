import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_produtos.dart';
import '../domain/produto.dart';

/// Todos os produtos da instituição atual (ativos e desativados).
final produtosProvider = FutureProvider<List<Produto>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioProdutosProvider).listar();
});

final produtoProvider = FutureProvider.family<Produto, String>((ref, id) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioProdutosProvider).obter(id);
});

final categoriasProvider = FutureProvider<List<String>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioProdutosProvider).categorias();
});
