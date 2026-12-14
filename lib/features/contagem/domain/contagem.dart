import 'package:decimal/decimal.dart';

/// O que se contou de um lote (ou, com `loteId` nulo, o que se encontrou sem lote).
class LinhaContagem {
  const LinhaContagem({required this.produtoId, this.loteId, required this.contado});

  final String produtoId;
  final String? loteId;
  final Decimal contado;

  Map<String, dynamic> paraJson() => {'produto_id': produtoId, 'lote_id': loteId, 'contado': contado.toString()};
}
