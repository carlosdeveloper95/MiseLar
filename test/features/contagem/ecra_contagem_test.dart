import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/armazens/domain/armazem.dart';
import 'package:stocklar/features/contagem/data/repositorio_contagem.dart';
import 'package:stocklar/features/contagem/domain/contagem.dart';
import 'package:stocklar/features/contagem/presentation/ecra_contagem.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/stock/domain/stock.dart';
import 'package:stocklar/features/stock/presentation/stock_providers.dart';

class _RepoFalso extends Mock implements RepositorioContagem {}

Decimal d(String s) => Decimal.parse(s);

const _armazens = [
  Armazem(id: 'geral', nome: 'Armazém Geral', ativo: true),
  Armazem(id: 'cozinha', nome: 'Cozinha', ativo: true),
];
const _arroz = Produto(id: 'arroz', nome: 'Arroz', unidadeBase: Unidade.kg);
const _frango = Produto(id: 'frango', nome: 'Frango', unidadeBase: Unidade.kg);

StockLote _lote(String produto, String? lote, String q, [DateTime? validade]) => StockLote(
      armazemId: 'cozinha',
      produtoId: produto,
      loteId: lote,
      loteCodigo: lote,
      validade: validade,
      quantidade: d(q),
    );

final _stock = [
  _lote('arroz', 'ARZ-B', '2', DateTime(2027, 1, 10)),
  _lote('arroz', 'ARZ-A', '3.5', DateTime(2027, 1, 5)),
  _lote('frango', null, '-1.4'),
];

void main() {
  late _RepoFalso repo;

  setUpAll(() async {
    await initializeDateFormatting('pt_PT');
    registerFallbackValue(<LinhaContagem>[]);
  });
  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioContagemProvider.overrideWithValue(repo),
          stockProvider.overrideWith((ref, armazemId) async => armazemId == 'cozinha' ? _stock : const []),
        ],
        child: MaterialApp(
          theme: TemaApp.claro(),
          home: const Scaffold(
            body: FormularioContagem(armazens: _armazens, produtos: [_arroz, _frango], armazemInicialId: 'cozinha'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder campoContado(int i) => find.widgetWithText(TextFormField, 'Contado').at(i);

  testWidgets('mostra os lotes por FEFO com o teórico e a falta por acertar', (tester) async {
    await abrir(tester);
    expect(find.text('Cozinha'), findsOneWidget);
    expect(find.text('Produtos (0 de 2 contados)'), findsOneWidget);
    final a = tester.getTopLeft(find.text('Lote ARZ-A'));
    final b = tester.getTopLeft(find.text('Lote ARZ-B'));
    expect(a.dy, lessThan(b.dy));
    expect(find.text('Val. 05/01/2027 · Teórico 3,5 kg'), findsOneWidget);
    expect(find.text('Encontrado sem lote'), findsOneWidget);
    expect(find.text('Em falta por acertar: 1,4 kg'), findsOneWidget);
  });

  testWidgets('sem nada contado não regista', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Registar contagem'));
    await tester.pumpAndSettle();
    expect(find.text('Indique pelo menos uma quantidade contada.'), findsOneWidget);
    verifyNever(() => repo.registar(armazemId: any(named: 'armazemId'), linhas: any(named: 'linhas')));
  });

  testWidgets('recusa quantidades negativas', (tester) async {
    await abrir(tester);
    await tester.enterText(campoContado(0), '-1');
    await tester.tap(find.text('Registar contagem'));
    await tester.pumpAndSettle();
    expect(find.text('A quantidade contada não pode ser negativa.'), findsOneWidget);
  });

  testWidgets('"Confere" copia o teórico de todos os lotes do produto', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Confere'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '3,5'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '2'), findsOneWidget);
    expect(find.text('Produtos (1 de 2 contados)'), findsOneWidget);
  });

  testWidgets('confirma as diferenças e regista só o que foi contado', (tester) async {
    when(() => repo.registar(armazemId: any(named: 'armazemId'), linhas: any(named: 'linhas')))
        .thenAnswer((_) async => 'doc');
    await abrir(tester);
    await tester.enterText(campoContado(0), '3'); // ARZ-A: 3,5 → 3
    await tester.enterText(campoContado(2), '0,6'); // Frango encontrado sem lote
    await tester.pump();
    expect(find.text('Diferença: −0,5 kg'), findsOneWidget);

    await tester.tap(find.text('Registar contagem'));
    await tester.pumpAndSettle();
    expect(find.text('Registar a contagem?'), findsOneWidget);
    expect(find.text('• Arroz (lote ARZ-A): 3,5 → 3 kg (−0,5)'), findsOneWidget);
    expect(find.text('• Frango: acerta a falta de 1,4 kg e entra 0,6 kg num lote novo'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Registar'));
    await tester.pumpAndSettle();
    final linhas = verify(() => repo.registar(armazemId: 'cozinha', linhas: captureAny(named: 'linhas')))
        .captured
        .single as List<LinhaContagem>;
    expect([for (final l in linhas) (l.produtoId, l.loteId, l.contado)], [
      ('arroz', 'ARZ-A', d('3')),
      ('frango', null, d('0.6')),
    ]);
    expect(find.text('Contagem registada.'), findsOneWidget);
  });
}
