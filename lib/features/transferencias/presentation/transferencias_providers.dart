import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_transferencias.dart';
import '../domain/transferencia.dart';

final transferenciasProvider = FutureProvider<List<TransferenciaRegistada>>((ref) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioTransferenciasProvider).listarRecentes();
});
