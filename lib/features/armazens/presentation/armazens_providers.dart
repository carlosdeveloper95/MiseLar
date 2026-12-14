import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_armazens.dart';
import '../domain/armazem.dart';

final armazensProvider = FutureProvider<List<Armazem>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioArmazensProvider).listar();
});

/// Predefinidos resolvidos pelo servidor (usados nos ecrãs de movimentos).
final armazensPredefinidosProvider = FutureProvider<ArmazensPredefinidos>((ref) {
  ref.watch(instituicaoAtualProvider);
  return ref.read(repositorioArmazensProvider).predefinidos();
});
