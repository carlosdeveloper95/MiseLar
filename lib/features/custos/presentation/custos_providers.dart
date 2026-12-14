import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_custos.dart';
import '../domain/custos.dart';

/// Custos das refeições servidas entre duas datas (inclusive).
final custosProvider =
    FutureProvider.autoDispose.family<List<CustoRefeicao>, ({DateTime inicio, DateTime fim})>((ref, p) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioCustosProvider).listar(inicio: p.inicio, fim: p.fim);
});
