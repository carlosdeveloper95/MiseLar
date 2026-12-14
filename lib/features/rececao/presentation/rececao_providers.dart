import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_rececao.dart';
import '../domain/rececao.dart';

final rececoesProvider = FutureProvider<List<RececaoRegistada>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioRececaoProvider).listarRecentes();
});
