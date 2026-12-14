import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/pratos/data/repositorio_pratos.dart';
import 'package:stocklar/features/pratos/domain/prato.dart';
import 'package:stocklar/features/pratos/domain/tipo_prato.dart';
import 'package:stocklar/features/pratos/presentation/ecra_prato.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/produtos/presentation/produtos_providers.dart';

class _RepoFalso extends Mock implements RepositorioPratos {}

const _arroz = Produto(id: 'arroz', nome: 'Arroz carolino', unidadeBase: Unidade.kg);
const _leite = Produto(id: 'leite', nome: 'Leite meio-gordo', unidadeBase: Unidade.l, alergenios: [Alergenio.leite]);
const _ovos = Produto(id: 'ovos', nome: 'Ovos', unidadeBase: Unidade.un, alergenios: [Alergenio.ovos]);

void main() {
  late _RepoFalso repo;

  setUpAll(() => registerFallbackValue(TipoPrato.outro));
  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester, {Prato? prato, bool soLeitura = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioPratosProvider.overrideWithValue(repo),
          produtosProvider.overrideWith((ref) async => [_arroz, _leite, _ovos]),
        ],
        child: MaterialApp(theme: TemaApp.claro(), home: FormularioPrato(prato: prato, soLeitura: soLeitura)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> acrescentar(WidgetTester tester, String nome) async {
    await tester.tap(find.text('Acrescentar ingrediente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(nome).last);
    await tester.pumpAndSettle();
  }

  Finder porPessoa(int i) => find.widgetWithText(TextFormField, 'Por pessoa').at(i);

  testWidgets('não guarda sem nome, tipo nem ingredientes', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Criar prato'));
    await tester.pumpAndSettle();

    expect(find.text('Indique o nome do prato.'), findsOneWidget);
    expect(find.text('Escolha o tipo de prato.'), findsOneWidget);
    expect(find.text('Acrescente pelo menos um ingrediente.'), findsOneWidget);
    verifyNever(() => repo.guardar(
          id: any(named: 'id'),
          nome: any(named: 'nome'),
          tipo: any(named: 'tipo'),
          ingredientes: any(named: 'ingredientes'),
        ));
  });

  testWidgets('alergénios aparecem logo ao acrescentar ingredientes (leite incluído)', (tester) async {
    await abrir(tester);
    expect(find.text('Acrescente ingredientes para ver os alergénios.'), findsOneWidget);

    await acrescentar(tester, 'Arroz carolino');
    expect(find.text('Sem alergénios declarados'), findsOneWidget);

    await acrescentar(tester, 'Leite meio-gordo');
    await acrescentar(tester, 'Ovos');
    // Uma etiqueta no cartão do ingrediente e outra no resumo do prato.
    expect(find.text('Leite'), findsNWidgets(2));
    expect(find.text('Ovos'), findsNWidgets(3)); // nome do ingrediente + 2 etiquetas

    await tester.tap(find.byTooltip('Remover ingrediente').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Leite'), findsNothing);
  });

  testWidgets('guarda na unidade escolhida (g por omissão para kg) e valida a quantidade', (tester) async {
    when(() => repo.guardar(
          id: any(named: 'id'),
          nome: any(named: 'nome'),
          tipo: any(named: 'tipo'),
          ingredientes: any(named: 'ingredientes'),
        )).thenAnswer((_) async => 'p1');
    await abrir(tester);

    await tester.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Arroz doce');
    await tester.tap(find.text('Sobremesa'));
    await acrescentar(tester, 'Arroz carolino');
    await acrescentar(tester, 'Leite meio-gordo');
    await acrescentar(tester, 'Ovos');
    expect(find.text('g'), findsOneWidget);
    expect(find.text('ml'), findsOneWidget);

    await tester.enterText(porPessoa(0), '0');
    await tester.tap(find.text('Criar prato'));
    await tester.pumpAndSettle();
    expect(find.text('A quantidade tem de ser maior do que zero.'), findsOneWidget);

    await tester.enterText(porPessoa(0), '40');
    await tester.enterText(porPessoa(1), '0,1');
    await tester.tap(find.text('ml'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('L').last);
    await tester.pumpAndSettle();
    await tester.enterText(porPessoa(2), '0,5');
    await tester.tap(find.text('Criar prato'));
    await tester.pumpAndSettle();

    final ingredientes = verify(() => repo.guardar(
          id: null,
          nome: 'Arroz doce',
          tipo: TipoPrato.sobremesa,
          ingredientes: captureAny(named: 'ingredientes'),
        )).captured.single as List<IngredienteEscrito>;
    expect([for (final i in ingredientes) i.paraJson()], [
      {'produto_id': 'arroz', 'quantidade': '40', 'unidade': 'g'},
      {'produto_id': 'leite', 'quantidade': '0.1', 'unidade': 'L'},
      {'produto_id': 'ovos', 'quantidade': '0.5', 'unidade': 'un'},
    ]);
  });

  testWidgets('mostra o prato guardado na unidade em que foi escrito', (tester) async {
    final prato = Prato(
      id: 'p1',
      nome: 'Arroz doce',
      tipo: TipoPrato.sobremesa,
      alergenios: const [Alergenio.leite],
      ingredientes: [
        Ingrediente(
          produtoId: 'arroz',
          produtoNome: 'Arroz carolino',
          unidadeBase: Unidade.kg,
          quantidade: Decimal.parse('0.04'),
          unidadeIndicada: 'g',
        ),
        Ingrediente(
          produtoId: 'leite',
          produtoNome: 'Leite meio-gordo',
          unidadeBase: Unidade.l,
          alergenios: const [Alergenio.leite],
          quantidade: Decimal.parse('0.15'),
          unidadeIndicada: 'ml',
        ),
      ],
    );
    await abrir(tester, prato: prato, soLeitura: true);

    expect(find.text('Só a administração pode alterar pratos.'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '40'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '150'), findsOneWidget);
    expect(find.text('Acrescentar ingrediente'), findsNothing);
    expect(find.text('Guardar alterações'), findsNothing);
    expect(find.byTooltip('Remover ingrediente'), findsNothing);
    expect(find.text('Leite'), findsNWidgets(2));
  });
}
