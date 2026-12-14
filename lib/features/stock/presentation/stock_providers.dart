import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../instituicoes/presentation/sessao_provider.dart';
import '../data/repositorio_stock.dart';
import '../domain/stock.dart';

/// Stock por lote, de um armazém (ou de todos, com null).
final stockProvider = FutureProvider.family<List<StockLote>, String?>((ref, armazemId) {
  ref.watch(instituicaoAtualProvider.select((i) => i?.id));
  return ref.read(repositorioStockProvider).listar(armazemId: armazemId);
});

/// Invalida tudo o que depende do stock (depois de um movimento).
void atualizarStock(WidgetRef ref) => ref.invalidate(stockProvider);
