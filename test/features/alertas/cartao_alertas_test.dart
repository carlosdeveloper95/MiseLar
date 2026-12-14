import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/alertas/domain/alerta.dart';
import 'package:stocklar/features/alertas/presentation/alertas_providers.dart';
import 'package:stocklar/features/alertas/presentation/cartao_alertas.dart';

Alerta _a(TipoAlerta tipo, String produto, {String q = '1', DateTime? validade}) => Alerta(
      tipo: tipo,
      produtoId: produto,
      produtoNome: produto,
      unidade: 'kg',
      armazemId: 'c',
      armazemNome: 'Cozinha',
      loteId: validade == null ? null : 'l-$produto',
      loteCodigo: validade == null ? null : 'L-$produto',
      validade: validade,
      quantidade: Decimal.parse(q),
      minimo: tipo == TipoAlerta.abaixoMinimo ? Decimal.fromInt(10) : null,
    );

void main() {
  setUpAll(() => initializeDateFormatting('pt_PT'));

  Future<void> abrir(WidgetTester tester, List<Alerta> alertas, {bool podeReceber = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [alertasProvider.overrideWith((ref) async => alertas)],
      child: MaterialApp(
        theme: TemaApp.claro(),
        home: Scaffold(body: SingleChildScrollView(child: CartaoAlertas(podeReceber: podeReceber, hoje: DateTime(2026, 12, 14)))),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sem alertas', (tester) async {
    await abrir(tester, const []);
    expect(find.text('Sem alertas'), findsOneWidget);
  });

  testWidgets('agrupa por tipo, com a ação de cada um, e esconde o excesso', (tester) async {
    await abrir(tester, [
      _a(TipoAlerta.stockNegativo, 'Frango', q: '-1.4'),
      _a(TipoAlerta.foraValidade, 'Cenoura', validade: DateTime(2026, 12, 13)),
      for (final p in ['A', 'B', 'C', 'D', 'E', 'F'])
        _a(TipoAlerta.aCaducar, 'Iogurte $p', validade: DateTime(2026, 12, 15)),
      _a(TipoAlerta.abaixoMinimo, 'Arroz', q: '3'),
    ]);
    expect(find.text('Em falta por acertar'), findsOneWidget);
    expect(find.text('Faltam 1,4 kg em Cozinha. Acerte com uma contagem.'), findsOneWidget);
    expect(find.text('Contar'), findsOneWidget);
    expect(find.text('Abater'), findsOneWidget);
    expect(find.text('Cenoura · lote L-Cenoura'), findsOneWidget);
    expect(find.text('A caducar'), findsOneWidget);
    expect(find.textContaining('Iogurte'), findsNWidgets(CartaoAlertas.visiveis));
    expect(find.text('Há 3 kg · mínimo 10 kg'), findsOneWidget);

    await tester.tap(find.text('Ver mais 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Iogurte'), findsNWidgets(6));
    expect(find.text('Ver menos'), findsOneWidget);
  });

  testWidgets('abaixo do mínimo: a administração recebe, a cozinha só vê o stock', (tester) async {
    final arroz = [_a(TipoAlerta.abaixoMinimo, 'Arroz', q: '3')];
    await abrir(tester, arroz);
    expect(find.text('Receber'), findsNothing);
    await abrir(tester, arroz, podeReceber: true);
    expect(find.text('Receber'), findsOneWidget);
  });
}
