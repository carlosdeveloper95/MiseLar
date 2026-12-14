import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/stock/domain/stock.dart';
import 'package:stocklar/features/stock/presentation/ecra_stock.dart';

StockLote lote(String? codigo, String? validade, String qtd, {String armazem = 'a1'}) => StockLote(
      armazemId: armazem,
      produtoId: 'p1',
      loteId: codigo == null ? null : 'id-$codigo',
      loteCodigo: codigo,
      validade: validade == null ? null : DateTime.parse(validade),
      quantidade: Decimal.parse(qtd),
    );

void main() {
  testWidgets('mostra total, lotes por FEFO, validades e faltas', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: TemaApp.claro(),
      locale: const Locale('pt', 'PT'),
      supportedLocales: const [Locale('pt', 'PT')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: CartaoStockProduto(
          produto: const Produto(id: 'p1', nome: 'Frango', unidadeBase: Unidade.kg),
          stock: StockProduto(produtoId: 'p1', lotes: [
            lote('B', '2027-01-10', '6'),
            lote('A', '2026-12-16', '2', armazem: 'a2'),
            lote('C', '2026-12-10', '1'),
            lote(null, null, '-1.4', armazem: 'a2'),
          ]),
          nomesArmazens: const {'a1': 'Armazém Geral', 'a2': 'Cozinha'},
          diasAlerta: 7,
          hoje: DateTime(2026, 12, 14),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Frango'), findsOneWidget);
    expect(find.text('7,6 kg'), findsOneWidget);
    expect(find.text('Fora de validade: 10/12/2026'), findsOneWidget);
    expect(find.text('A caducar: 16/12/2026'), findsOneWidget);
    expect(find.text('Validade 10/01/2027'), findsOneWidget);
    expect(find.text('Em falta (por acertar) · Cozinha'), findsOneWidget);
    expect(find.text('-1,4 kg'), findsOneWidget);

    // FEFO: C (10/12) antes de A (16/12) antes de B (10/01).
    final yC = tester.getTopLeft(find.text('Lote C · Armazém Geral')).dy;
    final yA = tester.getTopLeft(find.text('Lote A · Cozinha')).dy;
    final yB = tester.getTopLeft(find.text('Lote B · Armazém Geral')).dy;
    expect(yC < yA && yA < yB, isTrue);
  });
}
