import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/armazens/domain/armazem.dart';
import 'package:stocklar/features/menus/domain/menu.dart';
import 'package:stocklar/features/pratos/presentation/pratos_providers.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/refeicoes/data/repositorio_refeicoes.dart';
import 'package:stocklar/features/refeicoes/domain/refeicao.dart';
import 'package:stocklar/features/refeicoes/presentation/ecra_servir_refeicao.dart';
import 'package:stocklar/features/refeicoes/presentation/refeicoes_providers.dart';

class _RepoFalso extends Mock implements RepositorioRefeicoes {}

Decimal d(String s) => Decimal.parse(s);

const _armazens = [
  Armazem(id: 'geral', nome: 'Armazém Geral', ativo: true),
  Armazem(id: 'cozinha', nome: 'Cozinha', ativo: true),
];
const _normal = Menu(id: 'mn', nome: 'Menu normal', alergenios: [Alergenio.leite], pratoIds: ['p1']);
const _dieta = Menu(id: 'md', nome: 'Dieta diabética', pratoIds: ['p2']);

SaidaRefeicao _saida(String nome, String u, String q, String disp, String falta,
        {List<Alergenio> alergenios = const [], String fora = '0'}) =>
    SaidaRefeicao(
      produtoId: nome,
      produtoNome: nome,
      unidade: u,
      alergenios: alergenios,
      quantidade: d(q),
      disponivel: d(disp),
      falta: d(falta),
      foraValidade: d(fora),
    );

void main() {
  late _RepoFalso repo;
  final hoje = DateTime(2026, 12, 14);

  setUpAll(() async {
    await initializeDateFormatting('pt_PT');
    // A letra de teste do Flutter é um quadrado por carácter; para medir larguras
    // reais (teste dos 360 dp) carrega-se a letra da app.
    final letra = FontLoader('AtkinsonHyperlegibleNext');
    for (final peso in ['400', '600', '700']) {
      letra.addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-$peso.ttf'));
    }
    await letra.load();
    registerFallbackValue(<LinhaRefeicao>[]);
    registerFallbackValue(TipoRefeicao.almoco);
    registerFallbackValue(DateTime(2026));
  });
  setUp(() => repo = _RepoFalso());

  void previsualizacao(List<SaidaRefeicao> saidas) => when(() => repo.previsualizar(
        armazemId: any(named: 'armazemId'),
        linhas: any(named: 'linhas'),
        data: any(named: 'data'),
      )).thenAnswer((_) async => saidas);

  void servirDevolve() => when(() => repo.servir(
        armazemId: any(named: 'armazemId'),
        refeicao: any(named: 'refeicao'),
        linhas: any(named: 'linhas'),
        data: any(named: 'data'),
      )).thenAnswer((_) async => 'doc');

  Future<void> abrir(
    WidgetTester tester, {
    List<RefeicaoRegistada> anteriores = const [],
    Size tamanho = const Size(800, 2400),
  }) async {
    tester.view.physicalSize = tamanho;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioRefeicoesProvider.overrideWithValue(repo),
          refeicoesProvider.overrideWith((ref) async => anteriores),
          pratosProvider.overrideWith((ref) async => []),
        ],
        child: MaterialApp(
          theme: TemaApp.claro(),
          home: Scaffold(
            body: FormularioRefeicao(
              armazens: _armazens,
              armazemPredefinidoId: 'cozinha',
              menus: const [_normal, _dieta],
              agora: DateTime(2026, 12, 14, 13, 10),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> acrescentar(WidgetTester tester, String menu, String pessoas) async {
    await tester.tap(find.text('Acrescentar menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(menu).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Pessoas').last, pessoas);
    await tester.pump();
  }

  bool selecionado(WidgetTester tester, String rotulo) =>
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, rotulo)).selected;

  testWidgets('vem preenchido: almoço (pela hora), hoje e a Cozinha', (tester) async {
    await abrir(tester);
    expect(selecionado(tester, 'Almoço'), isTrue);
    expect(selecionado(tester, 'Jantar'), isFalse);
    expect(find.text('14/12/2026'), findsOneWidget);
    expect(find.text('Cozinha'), findsOneWidget);
    expect(find.text('Servir almoço'), findsOneWidget);
  });

  testWidgets('não avança sem menus nem com pessoas inválidas', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Servir almoço'));
    await tester.pumpAndSettle();
    expect(find.text('Acrescente pelo menos um menu.'), findsOneWidget);

    await acrescentar(tester, 'Menu normal', '0');
    await tester.tap(find.text('Servir almoço'));
    await tester.pumpAndSettle();
    expect(find.text('Indique um número entre 1 e 10000.'), findsOneWidget);
    verifyNever(() => repo.previsualizar(
          armazemId: any(named: 'armazemId'),
          linhas: any(named: 'linhas'),
          data: any(named: 'data'),
        ));
  });

  testWidgets('soma as pessoas, mostra o que sai e o que falta, e serve mesmo com falta', (tester) async {
    previsualizacao([
      _saida('Arroz', 'kg', '3.96', '8', '0'),
      _saida('Frango', 'kg', '5.4', '4', '1.4'),
      _saida('Leite', 'L', '3', '10', '0', alergenios: [Alergenio.leite]),
    ]);
    servirDevolve();
    await abrir(tester);

    await acrescentar(tester, 'Menu normal', '30');
    await acrescentar(tester, 'Dieta diabética', '12');
    expect(find.text('Menus servidos · 42 pessoas'), findsOneWidget);
    expect(find.text('Acrescentar menu'), findsNothing); // já estão todos

    await tester.tap(find.text('Servir almoço'));
    await tester.pumpAndSettle();

    final linhas = verify(() => repo.previsualizar(
          armazemId: 'cozinha',
          linhas: captureAny(named: 'linhas'),
          data: hoje,
        )).captured.single as List<LinhaRefeicao>;
    expect([for (final l in linhas) l.paraJson()], [
      {'menu_id': 'mn', 'pessoas': 30},
      {'menu_id': 'md', 'pessoas': 12},
    ]);

    expect(find.text('Servir almoço?'), findsOneWidget);
    expect(find.text('Menu normal × 30 · Dieta diabética × 12'), findsOneWidget);
    expect(find.textContaining('Falta stock de 1 produto em Cozinha'), findsOneWidget);
    expect(find.text('Há 4 kg · faltam 1,4 kg'), findsOneWidget);
    expect(find.text('5,4 kg'), findsOneWidget);
    expect(find.text('3,96 kg'), findsOneWidget);
    expect(find.text('Leite'), findsWidgets); // alergénio e ingrediente
    verifyNever(() => repo.servir(
          armazemId: any(named: 'armazemId'),
          refeicao: any(named: 'refeicao'),
          linhas: any(named: 'linhas'),
          data: any(named: 'data'),
        ));

    await tester.tap(find.text('Servir mesmo assim'));
    await tester.pumpAndSettle();
    verify(() => repo.servir(
          armazemId: 'cozinha',
          refeicao: TipoRefeicao.almoco,
          linhas: any(named: 'linhas'),
          data: hoje,
        )).called(1);
  });

  testWidgets('"Corrigir" volta ao formulário sem gravar; muda a refeição', (tester) async {
    previsualizacao([_saida('Arroz', 'kg', '2.4', '8', '0')]);
    await abrir(tester);
    await tester.tap(find.text('Jantar'));
    await tester.pump();
    await acrescentar(tester, 'Menu normal', '30');
    await tester.tap(find.text('Servir jantar'));
    await tester.pumpAndSettle();
    expect(find.text('Servir'), findsOneWidget); // sem faltas
    expect(find.textContaining('Falta stock'), findsNothing);

    await tester.tap(find.text('Corrigir'));
    await tester.pumpAndSettle();
    expect(find.text('Servir jantar'), findsOneWidget);
    verifyNever(() => repo.servir(
          armazemId: any(named: 'armazemId'),
          refeicao: any(named: 'refeicao'),
          linhas: any(named: 'linhas'),
          data: any(named: 'data'),
        ));
  });

  testWidgets('avisa se a mesma refeição já foi registada e se sai stock fora de validade', (tester) async {
    previsualizacao([_saida('Cenoura', 'kg', '0.5', '3', '0', fora: '0.5')]);
    final anterior = RefeicaoRegistada(
      documentoId: 'r0',
      data: hoje,
      refeicao: TipoRefeicao.almoco,
      armazemId: 'cozinha',
      armazem: 'Cozinha',
      registadaPor: 'Rui',
      anulada: false,
      linhas: const [(menu: 'Menu normal', pessoas: 28)],
      consumos: const [],
    );
    await abrir(tester, anteriores: [anterior]);
    await acrescentar(tester, 'Menu normal', '30');
    await tester.tap(find.text('Servir almoço'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Já foi registada uma refeição "Almoço" neste dia em Cozinha (28 pessoas)'), findsOneWidget);
    expect(find.textContaining('sai stock de lotes fora de validade: Cenoura'), findsOneWidget);
    expect(find.text('0,5 kg de lote fora de validade'), findsOneWidget);
  });

  testWidgets('num telemóvel de 360 dp os botões da confirmação cabem numa linha', (tester) async {
    previsualizacao([_saida('Frango', 'kg', '5.4', '4', '1.4')]);
    await abrir(tester, tamanho: const Size(360, 800));
    await acrescentar(tester, 'Menu normal', '30');
    await tester.tap(find.text('Servir almoço'));
    await tester.pumpAndSettle();
    for (final texto in ['Corrigir', 'Servir mesmo assim']) {
      final p = tester.renderObject<RenderParagraph>(find.text(texto));
      final tamanhoLetra = p.text.style!.fontSize!;
      expect(p.size.height, lessThan(tamanhoLetra * 2), reason: '"$texto" partiu-se em duas linhas');
    }
    await tester.tap(find.text('Corrigir'));
    await tester.pumpAndSettle();
    expect(find.text('Servir almoço?'), findsNothing);
  });
}
