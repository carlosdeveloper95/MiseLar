import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_pratos.dart';
import '../domain/prato.dart';

/// Todos os pratos da instituição atual (ativos e desativados).
final pratosProvider = FutureProvider<List<Prato>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioPratosProvider).listar();
});
