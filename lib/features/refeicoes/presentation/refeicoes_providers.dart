import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_refeicoes.dart';
import '../domain/refeicao.dart';

final refeicoesProvider = FutureProvider<List<RefeicaoRegistada>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioRefeicoesProvider).listarRecentes();
});
