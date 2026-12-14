import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_alertas.dart';
import '../domain/alerta.dart';

/// Alertas da instituição. Recalculam-se sempre que o stock ou os produtos mudam
/// (qualquer movimento invalida o stockProvider).
final alertasProvider = FutureProvider<List<Alerta>>((ref) async {
  ref.watch(instituicaoAtualProvider.select((i) => (i?.id, i?.diasAlertaValidade)));
  ref.watch(stockProvider(null));
  ref.watch(produtosProvider);
  return ref.read(repositorioAlertasProvider).listar();
});
