import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/core/utils/numeros.dart';
import 'package:stocklar/features/armazens/domain/armazem.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/produtos/presentation/produtos_providers.dart';
import 'package:stocklar/features/rececao/data/repositorio_rececao.dart';
import 'package:stocklar/features/rececao/domain/rececao.dart';
import 'package:stocklar/features/rececao/presentation/ecra_rececao.dart';

class _RepoFalso extends Mock implements RepositorioRececao {}

Decimal d(String s) => Decimal.parse(s);

final _arroz = Produto(
  id: 'p1',
  nome: 'Arroz',
  unidadeBase: Unidade.kg,
  embalagens: [Embalagem(id: 'e1', designacao: 'Pacote 1 kg', fator: d('1'))],
);
const _batata = Produto(id: 'p2', nome: 'Batata', unidadeBase: Unidade.kg);
const _armazens = [
  Armazem(id: 'a1', nome: 'Armazém Geral', ativo: true),
  Armazem(id: 'a2', nome: 'Cozinha', ativo: true),
];

void main() {
  late _RepoFalso repo;

  setUpAll(() {
    registerFallbackValue(OrigemRececao.compra);
    registerFallbackValue(DateTime(2000));
    registerFallbackValue(<LinhaRececao>[]);
  });
  setUp(() => repo = _RepoFalso());

  Future<void> registarChamada() async => when(() => repo.registar(
        armazemId: any(named: 'armazemId'),
        data: any(named: 'data'),
        origem: any(named: 'origem'),
        fornecedor: any(named: 'fornecedor'),
        linhas: any(named: 'linhas'),
      )).thenAnswer((_) async => 'doc1');

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioRececaoProvider.overrideWithValue(repo),
          produtosProvider.overrideWith((ref) async => [_arroz, _batata]),
        ],
        child: MaterialApp(
          theme: TemaApp.claro(),
          locale: const Locale('pt', 'PT'),
          supportedLocales: const [Locale('pt', 'PT')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: FormularioRececao(armazens: _armazens, armazemPredefinidoId: 'a1', hoje: DateTime(2026, 12, 14)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> acrescentar(WidgetTester tester, String produto) async {
    await tester.tap(find.text('Acrescentar produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(produto));
    await tester.pumpAndSettle();
  }

  Finder campo(String rotulo) => find.widgetWithText(TextFormField, rotulo);
  Finder noDialogo(String texto) => find.descendant(of: find.byType(AlertDialog), matching: find.text(texto));

  testWidgets('começa com o armazém de receção predefinido, a data de hoje e Compra', (tester) async {
    await abrir(tester);
    expect(find.text('Armazém Geral'), findsOneWidget);
    expect(find.text('14/12/2026'), findsOneWidget);
    expect(find.text('Fornecedor (opcional)'), findsOneWidget);

    await tester.tap(find.text('Donativo'));
    await tester.pumpAndSettle();
    expect(find.text('Doador (opcional)'), findsOneWidget);
  });

  testWidgets('não regista sem produtos nem com quantidade em falta', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    expect(find.text('Acrescente pelo menos um produto.'), findsOneWidget);

    await acrescentar(tester, 'Arroz');
    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    expect(find.text('Indique a quantidade.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    verifyZeroInteractions(repo);
  });

  testWidgets('mostra a conversão para a unidade base e muda para a granel', (tester) async {
    await abrir(tester);
    await acrescentar(tester, 'Arroz');
    expect(find.text('Pacote 1 kg (1 kg)'), findsOneWidget);

    await tester.enterText(campo('Quantidade (embalagens)'), '6');
    await tester.pumpAndSettle();
    expect(find.text('= 6 kg'), findsOneWidget);

    await tester.tap(find.text('Pacote 1 kg (1 kg)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kg a granel').last);
    await tester.pumpAndSettle();
    expect(campo('Quantidade (kg)'), findsOneWidget);
    expect(find.text('Preço por kg (opcional)'), findsOneWidget);

    // Sem embalagens, o produto entra logo a granel.
    await acrescentar(tester, 'Batata');
    expect(find.text('kg a granel'), findsNWidgets(2));
  });

  testWidgets('confirma antes de registar; cancelar não regista nada', (tester) async {
    await abrir(tester);
    await acrescentar(tester, 'Arroz');
    await tester.enterText(campo('Quantidade (embalagens)'), '6');
    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();

    expect(find.text('Registar receção?'), findsOneWidget);
    expect(noDialogo('6 × Pacote 1 kg = 6 kg'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    verifyZeroInteractions(repo);
  });

  testWidgets('6 × Pacote 1 kg com validade 10/01 e preço: envia decimais exatos', (tester) async {
    await registarChamada();
    await abrir(tester);
    await tester.enterText(campo('Fornecedor (opcional)'), 'Mercearia Central');
    await acrescentar(tester, 'Arroz');
    await tester.enterText(campo('Quantidade (embalagens)'), '6');
    await tester.enterText(campo('Preço por embalagem (opcional)'), '1,10');
    await tester.enterText(campo('Lote (opcional)'), 'A-77');

    // Validade: 10 de janeiro (mês seguinte no calendário).
    await tester.tap(find.text('Sem validade'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.tap(find.text('Escolher'));
    await tester.pumpAndSettle();
    expect(find.text('10/01/2027'), findsOneWidget);

    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    expect(noDialogo('Valor: ${formatarEuros(d('6.60'))}'), findsOneWidget);
    expect(noDialogo('Validade 10/01/2027'), findsOneWidget);
    await tester.tap(noDialogo('Registar receção'));
    await tester.pumpAndSettle();

    final chamada = verify(() => repo.registar(
          armazemId: 'a1',
          data: DateTime(2026, 12, 14),
          origem: OrigemRececao.compra,
          fornecedor: 'Mercearia Central',
          linhas: captureAny(named: 'linhas'),
        ));
    chamada.called(1);
    final linhas = chamada.captured.single as List<LinhaRececao>;
    expect(linhas, hasLength(1));
    final l = linhas.single;
    expect(l.produto.id, 'p1');
    expect(l.embalagem!.id, 'e1');
    expect(l.quantidade, d('6'));
    expect(l.quantidadeBase, d('6'));
    expect(l.precoEmbalagem, d('1.1'));
    expect(l.validade, DateTime(2027, 1, 10));
    expect(l.paraJson()['lote_codigo'], 'A-77');
    expect(find.text('Receção registada.'), findsOneWidget);
  });

  testWidgets('mostra o erro do servidor em português', (tester) async {
    when(() => repo.registar(
          armazemId: any(named: 'armazemId'),
          data: any(named: 'data'),
          origem: any(named: 'origem'),
          fornecedor: any(named: 'fornecedor'),
          linhas: any(named: 'linhas'),
        )).thenThrow(Exception('rede'));
    await abrir(tester);
    await acrescentar(tester, 'Batata');
    await tester.enterText(campo('Quantidade (kg)'), '2,5');
    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    expect(noDialogo('2,5 kg a granel'), findsOneWidget);
    await tester.tap(noDialogo('Registar receção'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Receção registada.'), findsNothing);
  });
}
