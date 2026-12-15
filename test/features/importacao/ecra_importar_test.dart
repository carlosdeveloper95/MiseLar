import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/core/utils/partilhar.dart';
import 'package:stocklar/features/alertas/presentation/alertas_providers.dart';
import 'package:stocklar/features/importacao/data/repositorio_importacao.dart';
import 'package:stocklar/features/importacao/domain/catalogo_lido.dart';
import 'package:stocklar/features/importacao/domain/resumo_importacao.dart';
import 'package:stocklar/features/importacao/presentation/ecra_importar.dart';
import 'package:stocklar/features/stock/presentation/stock_providers.dart';

class _RepoFalso extends Mock implements RepositorioImportacao {}

final _exemplo = File('docs/exemplos/dados_teste_importacao.xlsx').readAsBytesSync();

ResumoImportacao _resumo({
  ({int criar, int atualizar}) produtos = (criar: 0, atualizar: 0),
  ({int criar, int atualizar}) pratos = (criar: 0, atualizar: 0),
  List<ErroImportacao> erros = const [],
  bool gravado = false,
  ({int lotes, int armazens}) stock = (lotes: 0, armazens: 0),
  List<String> armazensComStock = const [],
}) =>
    ResumoImportacao(
      contagens: {
        'armazens': (criar: 0, atualizar: 0),
        'produtos': produtos,
        'pratos': pratos,
        'menus': (criar: 0, atualizar: 0),
      },
      erros: erros,
      gravado: gravado,
      stock: stock,
      armazensComStock: armazensComStock,
    );

void main() {
  late _RepoFalso repo;
  late List<(Uint8List, String)> partilhados;
  ({String nome, Uint8List bytes})? escolhido;
  late int leiturasStock;
  late int leiturasAlertas;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    repo = _RepoFalso();
    partilhados = [];
    escolhido = null;
    leiturasStock = 0;
    leiturasAlertas = 0;
  });

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioImportacaoProvider.overrideWithValue(repo),
          escolherExcelProvider.overrideWithValue(() async => escolhido),
          partilharFicheiroProvider.overrideWithValue((bytes, nome) async => partilhados.add((bytes, nome))),
          stockProvider.overrideWith((ref, armazemId) async {
            leiturasStock++;
            return [];
          }),
          alertasProvider.overrideWith((ref) async {
            leiturasAlertas++;
            return [];
          }),
        ],
        child: MaterialApp(theme: TemaApp.claro(), home: const EcraImportar()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> escolher(WidgetTester tester, String nome, List<int> bytes) async {
    escolhido = (nome: nome, bytes: Uint8List.fromList(bytes));
    await tester.tap(find.text('Escolher ficheiro'));
    await tester.pumpAndSettle();
  }

  testWidgets('descarregar modelo partilha o ficheiro do modelo', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Descarregar modelo'));
    await tester.pumpAndSettle();
    expect(partilhados, hasLength(1));
    expect(partilhados.single.$2, 'modelo_importacao_stocklar.xlsx');
    expect(partilhados.single.$1, File('assets/modelos/modelo_importacao.xlsx').readAsBytesSync());
  });

  testWidgets('mostra o resumo e importa', (tester) async {
    when(() => repo.simular(any())).thenAnswer(
      (_) async => _resumo(produtos: (criar: 2, atualizar: 1), pratos: (criar: 1, atualizar: 0)),
    );
    when(() => repo.importar(any())).thenAnswer(
      (_) async => _resumo(produtos: (criar: 2, atualizar: 1), pratos: (criar: 1, atualizar: 0), gravado: true),
    );
    await abrir(tester);
    await escolher(tester, 'lar.xlsx', _exemplo);

    final dados = verify(() => repo.simular(captureAny())).captured.single as Map<String, dynamic>;
    expect((dados['produtos'] as List).length, 49);
    expect(find.text('lar.xlsx'), findsOneWidget);
    expect(find.text('Produtos: 2 novos, 1 atualizado'), findsOneWidget);
    expect(find.text('Pratos: 1 novo'), findsOneWidget);
    expect(find.textContaining('Armazéns:'), findsNothing);
    expect(find.textContaining('Menus:'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Importar'));
    await tester.pumpAndSettle();
    verify(() => repo.importar(any())).called(1);
    expect(find.text('Importação concluída.'), findsOneWidget);
  });

  testWidgets('com erros não deixa importar', (tester) async {
    when(() => repo.simular(any())).thenAnswer(
      (_) async => _resumo(
        produtos: (criar: 2, atualizar: 0),
        erros: [
          const ErroImportacao('Pratos', 5, 'O produto «Batata doce» não existe (nem no ficheiro nem na instituição).'),
          for (var i = 0; i < 24; i++) ErroImportacao('Produtos', 10 + i, 'O alergénio «x» não existe.'),
        ],
      ),
    );
    await abrir(tester);
    await escolher(tester, 'lar.xlsx', _exemplo);

    expect(
      find.text('Pratos, linha 5: O produto «Batata doce» não existe (nem no ficheiro nem na instituição).'),
      findsOneWidget,
    );
    expect(find.textContaining('Produtos, linha '), findsNWidgets(19));
    expect(find.text('E mais 5 erros.'), findsOneWidget);
    final botao = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Importar'));
    expect(botao.onPressed, isNull);
  });

  testWidgets('erros de leitura não vão ao servidor', (tester) async {
    await abrir(tester);
    await escolher(tester, 'fatura.pdf', '%PDF-1.4 isto não é um Excel'.codeUnits);

    expect(find.text('O ficheiro não é um Excel (.xlsx) válido.'), findsOneWidget);
    verifyNever(() => repo.simular(any()));
    expect(find.widgetWithText(FilledButton, 'Importar'), findsNothing);
  });

  testWidgets('um modelo vazio não vai ao servidor', (tester) async {
    await abrir(tester);
    await escolher(tester, 'modelo.xlsx', File('assets/modelos/modelo_importacao.xlsx').readAsBytesSync());

    expect(find.text('O ficheiro não tem dados para importar.'), findsOneWidget);
    verifyNever(() => repo.simular(any()));
  });

  test('o resumo lê a resposta do servidor', () {
    final r = ResumoImportacao.fromJson({
      'armazens': {'criar': 1, 'atualizar': 2},
      'produtos': {'criar': 49, 'atualizar': 0},
      'pratos': {'criar': 12, 'atualizar': 0},
      'menus': {'criar': 4, 'atualizar': 0},
      'erros': [
        {'folha': 'Menus', 'linha': 3, 'mensagem': 'O prato «X» não existe (nem no ficheiro nem na instituição).'},
      ],
      'gravado': false,
    });
    expect(r.contagens['armazens'], (criar: 1, atualizar: 2));
    expect(r.contagens['menus'], (criar: 4, atualizar: 0));
    expect(r.erros.single.toString(), 'Menus, linha 3: O prato «X» não existe (nem no ficheiro nem na instituição).');
    expect(r.gravado, isFalse);
  });

  testWidgets('stock: mostra lotes e armazéns, avisa que soma e atualiza o stock e os alertas', (tester) async {
    when(() => repo.simular(any())).thenAnswer(
      (_) async => _resumo(stock: (lotes: 87, armazens: 3), armazensComStock: ['Armazém Geral']),
    );
    when(() => repo.importar(any())).thenAnswer(
      (_) async => _resumo(stock: (lotes: 87, armazens: 3), gravado: true),
    );
    await abrir(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(EcraImportar)));
    await container.read(stockProvider(null).future);
    await container.read(alertasProvider.future);
    await escolher(tester, 'lar.xlsx', _exemplo);

    expect(find.text('Stock: 87 lotes em 3 armazéns'), findsOneWidget);
    expect(find.text('O «Armazém Geral» já tem stock: a importação soma ao que existe.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Importar'));
    await tester.pumpAndSettle();
    expect(find.text('Importação concluída.'), findsOneWidget);

    await container.read(stockProvider(null).future);
    await container.read(alertasProvider.future);
    expect(leiturasStock, 2);
    expect(leiturasAlertas, 2);
  });

  testWidgets('stock: um lote em um armazém; sem lotes não aparece', (tester) async {
    var resposta = _resumo(stock: (lotes: 1, armazens: 1));
    when(() => repo.simular(any())).thenAnswer((_) async => resposta);
    await abrir(tester);
    await escolher(tester, 'lar.xlsx', _exemplo);
    expect(find.text('Stock: 1 lote em 1 armazém'), findsOneWidget);
    expect(find.textContaining('já tem stock'), findsNothing);

    resposta = _resumo(produtos: (criar: 1, atualizar: 0));
    await escolher(tester, 'lar.xlsx', _exemplo);
    expect(find.textContaining('Stock:'), findsNothing);
  });

  test('o resumo lê o stock da resposta do servidor', () {
    final r = ResumoImportacao.fromJson({
      'stock': {'lotes': 87, 'armazens': 3, 'com_stock': ['Armazém Geral', 'Cozinha']},
      'erros': [],
      'gravado': false,
    });
    expect(r.stock, (lotes: 87, armazens: 3));
    expect(r.armazensComStock, ['Armazém Geral', 'Cozinha']);
    expect(ResumoImportacao.fromJson({'erros': []}).stock, (lotes: 0, armazens: 0));
  });
}
