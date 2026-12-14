import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/armazens/domain/armazem.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/produtos/presentation/produtos_providers.dart';
import 'package:stocklar/features/stock/domain/stock.dart';
import 'package:stocklar/features/stock/presentation/stock_providers.dart';
import 'package:stocklar/features/transferencias/data/repositorio_transferencias.dart';
import 'package:stocklar/features/transferencias/domain/transferencia.dart';
import 'package:stocklar/features/transferencias/presentation/ecra_transferencia.dart';

class _RepoFalso extends Mock implements RepositorioTransferencias {}

Decimal d(String s) => Decimal.parse(s);

final _arroz = Produto(
  id: 'p1',
  nome: 'Arroz',
  unidadeBase: Unidade.kg,
  embalagens: [Embalagem(id: 'e1', designacao: 'Saco 0,5 kg', fator: d('0.5'))],
);
const _leite = Produto(id: 'p2', nome: 'Leite', unidadeBase: Unidade.l);
const _armazens = [
  Armazem(id: 'a1', nome: 'Armazém Geral', ativo: true),
  Armazem(id: 'a2', nome: 'Cozinha', ativo: true),
];

StockLote _lote(String codigo, String validade, String q) => StockLote(
      armazemId: 'a1',
      produtoId: 'p1',
      loteId: 'l$codigo',
      loteCodigo: codigo,
      validade: DateTime.parse(validade),
      quantidade: d(q),
    );

void main() {
  late _RepoFalso repo;

  setUpAll(() => registerFallbackValue(<LinhaTransferencia>[]));
  setUp(() => repo = _RepoFalso());

  void previsualizacao(List<SaidaLote> saidas) => when(() => repo.previsualizar(
        armazemOrigemId: any(named: 'armazemOrigemId'),
        linhas: any(named: 'linhas'),
      )).thenAnswer((_) async => saidas);

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioTransferenciasProvider.overrideWithValue(repo),
          produtosProvider.overrideWith((ref) async => [_arroz, _leite]),
          stockProvider('a1').overrideWith((ref) async => [_lote('B', '2027-01-10', '6'), _lote('A', '2027-01-05', '3')]),
          stockProvider('a2').overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          theme: TemaApp.claro(),
          locale: const Locale('pt', 'PT'),
          supportedLocales: const [Locale('pt', 'PT')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: FormularioTransferencia(armazens: _armazens, origemPredefinidaId: 'a1', destinoPredefinidoId: 'a2'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> acrescentarArroz(WidgetTester tester) async {
    await tester.tap(find.text('Acrescentar produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arroz'));
    await tester.pumpAndSettle();
  }

  Finder quantidade() => find.widgetWithText(TextFormField, 'Quantidade');
  Finder noDialogo(String texto) => find.descendant(of: find.byType(AlertDialog), matching: find.text(texto));

  testWidgets('começa do armazém de receção para o destino predefinido', (tester) async {
    await abrir(tester);
    expect(find.text('Armazém Geral'), findsOneWidget);
    expect(find.text('Cozinha'), findsOneWidget);

    await tester.tap(find.byTooltip('Trocar origem e destino'));
    await tester.pumpAndSettle();
    final de = tester.getTopLeft(find.text('Cozinha')).dy;
    final para = tester.getTopLeft(find.text('Armazém Geral')).dy;
    expect(de < para, isTrue, reason: 'depois de trocar, a Cozinha fica em "De"');
  });

  testWidgets('só deixa escolher produtos com stock na origem', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Acrescentar produto'));
    await tester.pumpAndSettle();
    expect(find.text('Produtos em Armazém Geral'), findsOneWidget);
    expect(find.text('Arroz'), findsOneWidget);
    expect(find.text('9 kg'), findsOneWidget);
    expect(find.text('Leite'), findsNothing);
  });

  testWidgets('mostra o disponível e não deixa pedir mais do que há', (tester) async {
    await abrir(tester);
    await acrescentarArroz(tester);
    expect(find.text('Há 9 kg em Armazém Geral'), findsOneWidget);

    await tester.enterText(quantidade(), '9,5');
    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();
    expect(find.text('Só há 9 kg em Armazém Geral.'), findsOneWidget);
    verifyZeroInteractions(repo);
  });

  testWidgets('converte embalagens para a unidade base', (tester) async {
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.tap(find.text('kg').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saco 0,5 kg').last);
    await tester.pumpAndSettle();
    await tester.enterText(quantidade(), '3');
    await tester.pumpAndSettle();
    expect(find.text('= 1,5 kg · Há 9 kg em Armazém Geral'), findsOneWidget);
  });

  testWidgets('não deixa origem e destino iguais', (tester) async {
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.enterText(quantidade(), '1');
    await tester.tap(find.text('Cozinha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Armazém Geral').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha um destino diferente da origem.'), findsOneWidget);
    verifyZeroInteractions(repo);
  });

  testWidgets('4 kg: confirma com os lotes por FEFO e regista', (tester) async {
    previsualizacao([
      SaidaLote(produtoId: 'p1', loteId: 'lA', loteCodigo: 'A', validade: DateTime(2027, 1, 5), quantidade: d('3')),
      SaidaLote(produtoId: 'p1', loteId: 'lB', loteCodigo: 'B', validade: DateTime(2027, 1, 10), quantidade: d('1')),
    ]);
    when(() => repo.registar(
          armazemOrigemId: any(named: 'armazemOrigemId'),
          armazemDestinoId: any(named: 'armazemDestinoId'),
          linhas: any(named: 'linhas'),
        )).thenAnswer((_) async => 'doc1');
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.enterText(quantidade(), '4');
    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();

    expect(find.text('Transferir?'), findsOneWidget);
    expect(noDialogo('De Armazém Geral para Cozinha.'), findsOneWidget);
    expect(noDialogo('Lote A (val. 05/01/2027): 3 kg'), findsOneWidget);
    expect(noDialogo('Lote B (val. 10/01/2027): 1 kg'), findsOneWidget);
    final yA = tester.getTopLeft(noDialogo('Lote A (val. 05/01/2027): 3 kg')).dy;
    final yB = tester.getTopLeft(noDialogo('Lote B (val. 10/01/2027): 1 kg')).dy;
    expect(yA < yB, isTrue);

    await tester.tap(noDialogo('Transferir'));
    await tester.pumpAndSettle();
    final chamada = verify(() => repo.registar(
          armazemOrigemId: 'a1',
          armazemDestinoId: 'a2',
          linhas: captureAny(named: 'linhas'),
        ));
    chamada.called(1);
    final linha = (chamada.captured.single as List<LinhaTransferencia>).single;
    expect(linha.produto.id, 'p1');
    expect(linha.embalagem, isNull);
    expect(linha.quantidadeBase, d('4'));
    expect(find.text('Transferência registada.'), findsOneWidget);
  });

  testWidgets('se o stock mudou entretanto, explica o que falta e não regista', (tester) async {
    previsualizacao([
      SaidaLote(produtoId: 'p1', loteId: 'lA', loteCodigo: 'A', validade: DateTime(2027, 1, 5), quantidade: d('3')),
      SaidaLote(produtoId: 'p1', quantidade: d('1')),
    ]);
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.enterText(quantidade(), '4');
    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();

    expect(find.text('Não há stock suficiente'), findsOneWidget);
    expect(noDialogo('• Arroz: 1 kg'), findsOneWidget);
    await tester.tap(find.text('Corrigir'));
    await tester.pumpAndSettle();
    verifyNever(() => repo.registar(
          armazemOrigemId: any(named: 'armazemOrigemId'),
          armazemDestinoId: any(named: 'armazemDestinoId'),
          linhas: any(named: 'linhas'),
        ));
  });

  testWidgets('sugere os lotes por FEFO e deixa alterar o lote', (tester) async {
    previsualizacao([
      SaidaLote(produtoId: 'p1', loteId: 'lB', loteCodigo: 'B', validade: DateTime(2027, 1, 10), quantidade: d('4')),
    ]);
    when(() => repo.registar(
          armazemOrigemId: any(named: 'armazemOrigemId'),
          armazemDestinoId: any(named: 'armazemDestinoId'),
          linhas: any(named: 'linhas'),
        )).thenAnswer((_) async => 'doc1');
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.enterText(quantidade(), '4');
    await tester.pumpAndSettle();
    expect(find.text('Lotes (sugestão por validade)'), findsOneWidget);
    expect(find.text('Lote A (val. 05/01/2027): 3 kg'), findsOneWidget);
    expect(find.text('Lote B (val. 10/01/2027): 1 kg'), findsOneWidget);

    await tester.tap(find.text('Alterar lotes'));
    await tester.pumpAndSettle();
    expect(find.text('Total: 4 de 4 kg'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Lote A'), '0');
    await tester.pumpAndSettle();
    expect(find.text('Total: 1 de 4 kg'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Lote B'), '7');
    await tester.pumpAndSettle();
    expect(find.text('Este lote só tem 6 kg.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Lote B'), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar estes lotes'));
    await tester.pumpAndSettle();

    expect(find.text('Lotes escolhidos'), findsOneWidget);
    expect(find.text('Lote B (val. 10/01/2027): 4 kg'), findsOneWidget);
    expect(find.text('Repor sugestão'), findsOneWidget);

    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();
    await tester.tap(noDialogo('Transferir'));
    await tester.pumpAndSettle();
    final linha = (verify(() => repo.registar(
              armazemOrigemId: 'a1',
              armazemDestinoId: 'a2',
              linhas: captureAny(named: 'linhas'),
            )).captured.single as List<LinhaTransferencia>)
        .single;
    expect(linha.paraJson()['lotes'], [
      {'lote_id': 'lB', 'quantidade': '4'},
    ]);
  });

  testWidgets('mudar a quantidade volta à sugestão FEFO', (tester) async {
    await abrir(tester);
    await acrescentarArroz(tester);
    await tester.enterText(quantidade(), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alterar lotes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Lote A'), '0');
    await tester.enterText(find.widgetWithText(TextField, 'Lote B'), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar estes lotes'));
    await tester.pumpAndSettle();
    expect(find.text('Lotes escolhidos'), findsOneWidget);

    await tester.enterText(quantidade(), '2');
    await tester.pumpAndSettle();
    expect(find.text('Lotes (sugestão por validade)'), findsOneWidget);
    expect(find.text('Lote A (val. 05/01/2027): 2 kg'), findsOneWidget);
  });
}
