import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_menus.dart';
import '../domain/menu.dart';

/// Todos os menus da instituição atual (ativos e desativados).
final menusProvider = FutureProvider<List<Menu>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioMenusProvider).listar();
});
