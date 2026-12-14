import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/menus/data/repositorio_menus.dart';
import 'package:stocklar/features/menus/domain/menu.dart';
import 'package:stocklar/features/menus/presentation/ecra_menu.dart';
import 'package:stocklar/features/pratos/domain/prato.dart';
import 'package:stocklar/features/pratos/domain/tipo_prato.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';

class _RepoFalso extends Mock implements RepositorioMenus {}

const _sopa = Prato(id: 's', nome: 'Sopa de legumes', tipo: TipoPrato.sopa, alergenios: [Alergenio.aipo]);
const _arrozDoce = Prato(id: 'a', nome: 'Arroz doce', tipo: TipoPrato.sobremesa, alergenios: [Alergenio.ovos, Alergenio.leite]);
const _frango = Prato(id: 'f', nome: 'Frango assado', tipo: TipoPrato.prato);
const _velho = Prato(id: 'v', nome: 'Prato antigo', tipo: TipoPrato.prato, ativo: false);

void main() {
  late _RepoFalso repo;

  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester, {Menu? menu, bool soLeitura = false}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositorioMenusProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: TemaApp.claro(),
          home: FormularioMenu(menu: menu, pratosDisponiveis: const [_sopa, _arrozDoce, _frango, _velho], soLeitura: soLeitura),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> acrescentar(WidgetTester tester, String nome) async {
    await tester.tap(find.text('Acrescentar prato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(nome).last);
    await tester.pumpAndSettle();
  }

  testWidgets('não guarda sem nome nem pratos', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Criar menu'));
    await tester.pumpAndSettle();
    expect(find.text('Indique o nome do menu.'), findsOneWidget);
    expect(find.text('Acrescente pelo menos um prato.'), findsOneWidget);
  });

  testWidgets('alergénios do menu são a união dos pratos; ordena por tipo; não oferece desativados', (tester) async {
    when(() => repo.guardar(id: any(named: 'id'), nome: any(named: 'nome'), pratoIds: any(named: 'pratoIds')))
        .thenAnswer((_) async => 'm1');
    await abrir(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Menu normal');

    await acrescentar(tester, 'Arroz doce');
    await acrescentar(tester, 'Sopa de legumes');

    await tester.tap(find.text('Acrescentar prato'));
    await tester.pumpAndSettle();
    expect(find.text('Prato antigo'), findsNothing);
    expect(find.text('Arroz doce'), findsOneWidget); // só o do menu, não na folha
    await tester.tap(find.text('Frango assado').last);
    await tester.pumpAndSettle();

    // Resumo do menu: Ovos, Leite e Aipo (uma vez cada no resumo + nas linhas dos pratos).
    expect(find.text('Aipo'), findsNWidgets(2));
    expect(find.text('Leite'), findsNWidgets(2));

    await tester.tap(find.text('Criar menu'));
    await tester.pumpAndSettle();
    verify(() => repo.guardar(id: null, nome: 'Menu normal', pratoIds: ['s', 'f', 'a'])).called(1);
  });

  testWidgets('tirar um prato tira os seus alergénios', (tester) async {
    await abrir(tester, menu: const Menu(id: 'm1', nome: 'Menu normal', pratoIds: ['a', 's']));
    expect(find.text('Leite'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Tirar do menu').last); // Arroz doce fica no fim (sobremesa)
    await tester.pumpAndSettle();
    expect(find.text('Leite'), findsNothing);
    expect(find.text('Aipo'), findsNWidgets(2));
  });

  testWidgets('a cozinha só consulta', (tester) async {
    await abrir(tester, menu: const Menu(id: 'm1', nome: 'Menu normal', pratoIds: ['s']), soLeitura: true);
    expect(find.text('Só a administração pode alterar menus.'), findsOneWidget);
    expect(find.text('Acrescentar prato'), findsNothing);
    expect(find.byTooltip('Tirar do menu'), findsNothing);
    expect(find.text('Guardar alterações'), findsNothing);
  });
}
