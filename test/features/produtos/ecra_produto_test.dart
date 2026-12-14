import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/produtos/data/repositorio_produtos.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/produtos/presentation/ecra_produto.dart';
import 'package:stocklar/features/produtos/presentation/produtos_providers.dart';

class _RepoFalso extends Mock implements RepositorioProdutos {}

void main() {
  late _RepoFalso repo;

  setUpAll(() => registerFallbackValue(const Produto(nome: '', unidadeBase: Unidade.kg)));
  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester, {Produto? produto, bool soLeitura = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioProdutosProvider.overrideWithValue(repo),
          categoriasProvider.overrideWith((ref) async => ['Mercearia']),
        ],
        child: MaterialApp(
          theme: TemaApp.claro(),
          home: FormularioProduto(produto: produto, soLeitura: soLeitura),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder campo(String rotulo) => find.widgetWithText(TextFormField, rotulo);

  testWidgets('não guarda sem nome nem unidade base', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Criar produto'));
    await tester.pumpAndSettle();

    expect(find.text('Indique o nome do produto.'), findsOneWidget);
    expect(find.text('Escolha a unidade base.'), findsOneWidget);
    verifyNever(() => repo.guardar(any()));
  });

  testWidgets('valida o fator das embalagens', (tester) async {
    await abrir(tester);
    await tester.enterText(campo('Nome'), 'Arroz');
    await tester.tap(find.text('Quilos (kg)'));
    await tester.tap(find.text('Acrescentar embalagem'));
    await tester.pumpAndSettle();
    await tester.enterText(campo('Embalagem'), 'Pacote');
    await tester.enterText(campo('Equivale a'), '0');
    await tester.tap(find.text('Criar produto'));
    await tester.pumpAndSettle();

    expect(find.text('A quantidade tem de ser maior do que zero.'), findsOneWidget);
    verifyNever(() => repo.guardar(any()));
  });

  testWidgets('guarda o produto com quantidades decimais, embalagens e alergénios', (tester) async {
    when(() => repo.guardar(any())).thenAnswer((_) async => 'p1');
    await abrir(tester);

    await tester.enterText(campo('Nome'), 'Bolachas Maria');
    await tester.tap(find.text('Unidades (un)'));
    await tester.enterText(campo('Stock mínimo (opcional)'), '2,5');
    await tester.tap(find.text('Acrescentar embalagem'));
    await tester.pumpAndSettle();
    await tester.enterText(campo('Embalagem'), 'Caixa 12 un');
    await tester.enterText(campo('Equivale a'), '12');
    await tester.tap(find.text('Leite'));
    await tester.tap(find.text('Glúten'));
    await tester.pump();
    await tester.tap(find.text('Criar produto'));
    await tester.pumpAndSettle();

    final guardado = verify(() => repo.guardar(captureAny())).captured.single as Produto;
    expect(guardado.nome, 'Bolachas Maria');
    expect(guardado.unidadeBase, Unidade.un);
    expect(guardado.stockMinimo, Decimal.parse('2.5'));
    expect(guardado.alergenios, [Alergenio.gluten, Alergenio.leite]);
    expect(guardado.embalagens.single.designacao, 'Caixa 12 un');
    expect(guardado.embalagens.single.fator, Decimal.fromInt(12));
  });

  testWidgets('para a cozinha o produto é só de leitura', (tester) async {
    await abrir(
      tester,
      soLeitura: true,
      produto: Produto(
        id: 'p1',
        nome: 'Leite',
        unidadeBase: Unidade.l,
        alergenios: const [Alergenio.leite],
        embalagens: [Embalagem(id: 'e1', designacao: 'Pacote 1 L', fator: Decimal.one)],
      ),
    );
    expect(find.text('Só a administração pode alterar produtos.'), findsOneWidget);
    expect(find.text('Guardar alterações'), findsNothing);
    expect(tester.widget<TextField>(find.descendant(of: campo('Nome'), matching: find.byType(TextField))).enabled,
        isFalse);
  });
}
