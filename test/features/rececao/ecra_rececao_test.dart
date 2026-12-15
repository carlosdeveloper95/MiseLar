import 'dart:typed_data';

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
import 'package:stocklar/features/produtos/presentation/ecra_produto.dart';
import 'package:stocklar/features/produtos/presentation/produtos_providers.dart';
import 'package:stocklar/features/rececao/data/leitor_faturas.dart';
import 'package:stocklar/features/rececao/data/repositorio_rececao.dart';
import 'package:stocklar/features/rececao/domain/fatura.dart';
import 'package:stocklar/features/rececao/domain/rececao.dart';
import 'package:stocklar/features/rececao/presentation/ecra_rececao.dart';
import 'package:stocklar/features/rececao/presentation/escolher_fatura.dart';

class _RepoFalso extends Mock implements RepositorioRececao {}

class _LeitorFalso extends Mock implements LeitorFaturas {}

Map<String, dynamic> _linhaFatura(String descricao, {Object? produto, Object? embalagem, Object? base, required num total,
        num quantidade = 1, String unidade = 'CX', String confianca = 'alta'}) =>
    {
      'codigo_artigo': null,
      'descricao': descricao,
      'quantidade_fatura': quantidade,
      'unidade_fatura': unidade,
      'total_sem_iva': null,
      'taxa_iva': null,
      'total_com_iva': total,
      'produto_id': produto,
      'embalagem_id': embalagem,
      'quantidade_base': base,
      'confianca': confianca,
    };

FaturaLida _faturaExemplo({num total = 18.4}) => FaturaLida.deJson({
      'fornecedor': {'nome': 'Makro', 'nif': '503630330'},
      'numero': 'FT 2026/123',
      'data': '2026-12-10',
      'total_sem_iva': null,
      'total_com_iva': total,
      'linhas': [
        _linhaFatura('ARROZ CAROL 1KG CX10', total: 12, confianca: 'baixa'),
        _linhaFatura('BATATA NOVA', produto: 'p2', base: 5, total: 3.9, quantidade: 5, unidade: 'KG'),
        _linhaFatura('LEITE UHT MG 1L', total: 2.5, quantidade: 6, unidade: 'UN', confianca: 'baixa'),
      ],
    });

Decimal d(String s) => Decimal.parse(s);

final _dez = Decimal.fromInt(10);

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
  late _LeitorFalso leitor;
  late List<({String nome, Unidade? unidade})> pedidos;
  Produto? criado;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(const FaturaLida());
    registerFallbackValue(OrigemRececao.compra);
    registerFallbackValue(DateTime(2000));
    registerFallbackValue(<LinhaRececao>[]);
  });
  setUp(() {
    repo = _RepoFalso();
    leitor = _LeitorFalso();
    pedidos = [];
    criado = null;
  });

  void faturaLida(FaturaLida f) {
    when(() => leitor.ler(any(), any())).thenAnswer((_) async => f);
    when(() => leitor.associacoes(any())).thenAnswer((_) async => [
          AssociacaoArtigo(produtoId: 'p1', embalagemId: 'e1', basePorUnidade: _dez),
          null,
          null,
        ]);
  }

  Future<void> registarChamada() async => when(() => repo.registar(
        armazemId: any(named: 'armazemId'),
        data: any(named: 'data'),
        origem: any(named: 'origem'),
        fornecedor: any(named: 'fornecedor'),
        linhas: any(named: 'linhas'),
        fatura: any(named: 'fatura'),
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
          leitorFaturasProvider.overrideWithValue(leitor),
          escolherFaturaProvider.overrideWithValue((_) async => (bytes: Uint8List.fromList([1, 2, 3]), tipo: 'image/jpeg')),
          criarProdutoProvider.overrideWithValue((_, {required nome, unidade}) async {
            pedidos.add((nome: nome, unidade: unidade));
            return criado;
          }),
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
    expect(find.text('Preço por kg com IVA (opcional)'), findsOneWidget);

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
    await tester.enterText(campo('Preço por embalagem com IVA (opcional)'), '1,10');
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

  Future<void> lerFatura(WidgetTester tester) async {
    await tester.tap(find.text('Ler fatura'));
    await tester.pumpAndSettle();
  }

  testWidgets('lê a fatura: fornecedor, cartão da fatura e linhas preenchidas', (tester) async {
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await tester.tap(find.text('Donativo'));
    await tester.pumpAndSettle();
    await lerFatura(tester);

    expect(find.text('Fornecedor (opcional)'), findsOneWidget, reason: 'volta a Compra');
    expect(tester.widget<TextFormField>(campo('Fornecedor (opcional)')).controller!.text, 'Makro');
    expect(find.text('Fatura FT 2026/123 · 10/12/2026 · Total ${formatarEuros(d('18.4'))}'), findsOneWidget);
    expect(find.text('Produtos (3)'), findsOneWidget);

    // Aprendida: 1 CX × 10 kg = 10 pacotes a 1,20 €.
    expect(find.text('Arroz'), findsOneWidget);
    expect(find.text('Na fatura: ARROZ CAROL 1KG CX10 · 1 CX'), findsOneWidget);
    expect(find.text('Como da última vez'), findsOneWidget);
    expect(tester.widget<TextFormField>(campo('Quantidade (embalagens)')).controller!.text, '10');
    expect(tester.widget<TextFormField>(campo('Preço por embalagem com IVA (opcional)')).controller!.text, '1,20');

    // Sugerida pela IA: 5 kg de batata a granel a 0,78 €/kg.
    expect(find.text('Sugestão: confirme o produto'), findsOneWidget);
    expect(tester.widget<TextFormField>(campo('Quantidade (kg)')).controller!.text, '5');
    expect(tester.widget<TextFormField>(campo('Preço por kg com IVA (opcional)')).controller!.text, '0,78');

    // Por associar.
    expect(find.text('LEITE UHT MG 1L'), findsOneWidget);
    expect(find.text('Por associar'), findsOneWidget);
    expect(find.text('Na fatura: 6 UN · Total ${formatarEuros(d('2.5'))}'), findsOneWidget);
    expect(find.text('Associar a produto'), findsOneWidget);
    expect(find.text('Criar produto'), findsOneWidget);
    expect(find.text('Tirar'), findsOneWidget);
  });

  testWidgets('com linhas a amarelo não regista', (tester) async {
    await registarChamada();
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    expect(find.text('Associe ou tire as linhas a amarelo.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    verifyZeroInteractions(repo);
  });

  testWidgets('depois de tirar a linha amarela regista com a fatura e os artigos', (tester) async {
    await registarChamada();
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Tirar'));
    await tester.pumpAndSettle();
    expect(find.text('Produtos (2)'), findsOneWidget);

    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    await tester.tap(noDialogo('Registar receção'));
    await tester.pumpAndSettle();

    final chamada = verify(() => repo.registar(
          armazemId: 'a1',
          data: DateTime(2026, 12, 14),
          origem: OrigemRececao.compra,
          fornecedor: 'Makro',
          linhas: captureAny(named: 'linhas'),
          fatura: captureAny(named: 'fatura'),
        ));
    chamada.called(1);
    final linhas = chamada.captured[0] as List<LinhaRececao>;
    final fatura = chamada.captured[1] as FaturaLida;
    expect(fatura.fornecedorNif, '503630330');
    expect(linhas, hasLength(2));
    expect(linhas[0].produto.id, 'p1');
    expect(linhas[0].quantidade, d('10'));
    expect(linhas[0].precoEmbalagem, d('1.2'));
    expect(linhas[0].artigoDescricao, 'ARROZ CAROL 1KG CX10');
    expect(linhas[0].artigoUnidade, 'CX');
    expect(linhas[0].quantidadeFatura, d('1'));
    expect(linhas[1].produto.id, 'p2');
    expect(linhas[1].embalagem, isNull);
    expect(linhas[1].quantidade, d('5'));
  });

  testWidgets('escolher o produto numa linha amarela', (tester) async {
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Associar a produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batata').last);
    await tester.pumpAndSettle();
    expect(find.text('Por associar'), findsNothing);
    expect(find.text('Na fatura: LEITE UHT MG 1L · 6 UN · Total ${formatarEuros(d('2.5'))}'), findsOneWidget);
    expect(campo('Quantidade (kg)'), findsNWidgets(2));
  });

  testWidgets('criar produto numa linha amarela', (tester) async {
    faturaLida(_faturaExemplo());
    criado = const Produto(id: 'p9', nome: 'Leite uht mg 1l', unidadeBase: Unidade.un);
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Criar produto'));
    await tester.pumpAndSettle();
    expect(pedidos, [(nome: 'Leite uht mg 1l', unidade: Unidade.un)]);
    expect(find.text('Por associar'), findsNothing);
    expect(find.text('Leite uht mg 1l'), findsOneWidget);
  });

  testWidgets('cancelar a criação deixa a linha amarela', (tester) async {
    faturaLida(_faturaExemplo());
    criado = null;
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Criar produto'));
    await tester.pumpAndSettle();
    expect(find.text('Por associar'), findsOneWidget);
  });

  testWidgets('trocar o produto de uma linha lida mantém o artigo da fatura para aprender', (tester) async {
    await registarChamada();
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await lerFatura(tester);
    await tester.tap(find.text('Tirar'));
    await tester.pumpAndSettle();

    // A linha do arroz ("Como da última vez") estava errada: passa a batata.
    await tester.tap(find.text('Trocar produto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batata').last);
    await tester.pumpAndSettle();
    expect(find.text('Como da última vez'), findsNothing);
    expect(find.text('Arroz'), findsNothing);
    expect(find.text('Na fatura: ARROZ CAROL 1KG CX10 · 1 CX · Total ${formatarEuros(d('12'))}'), findsOneWidget);
    await tester.enterText(campo('Quantidade (kg)').first, '10');

    await tester.tap(find.text('Registar receção'));
    await tester.pumpAndSettle();
    await tester.tap(noDialogo('Registar receção'));
    await tester.pumpAndSettle();
    final linhas = verify(() => repo.registar(
          armazemId: any(named: 'armazemId'),
          data: any(named: 'data'),
          origem: any(named: 'origem'),
          fornecedor: any(named: 'fornecedor'),
          linhas: captureAny(named: 'linhas'),
          fatura: any(named: 'fatura'),
        )).captured.single as List<LinhaRececao>;
    expect(linhas[0].produto.id, 'p2');
    expect(linhas[0].quantidade, d('10'));
    expect(linhas[0].artigoDescricao, 'ARROZ CAROL 1KG CX10');
    expect(linhas[0].quantidadeFatura, d('1'));
  });

  testWidgets('linha de desconto (total negativo) fica amarela com o total à vista', (tester) async {
    faturaLida(FaturaLida.deJson({
      'fornecedor': {'nome': 'Makro', 'nif': '503630330'},
      'linhas': [_linhaFatura('DESCONTO CAMPANHA', total: -2, quantidade: 1, unidade: 'UN')],
    }));
    when(() => leitor.associacoes(any())).thenAnswer((_) async => [null]);
    await abrir(tester);
    await lerFatura(tester);
    expect(find.text('Por associar'), findsOneWidget);
    expect(find.text('Na fatura: 1 UN · Total ${formatarEuros(d('-2'))}'), findsOneWidget);
  });

  testWidgets('não substitui o fornecedor já escrito', (tester) async {
    faturaLida(_faturaExemplo());
    await abrir(tester);
    await tester.enterText(campo('Fornecedor (opcional)'), 'Mercado');
    await lerFatura(tester);
    expect(tester.widget<TextFormField>(campo('Fornecedor (opcional)')).controller!.text, 'Mercado');
  });

  testWidgets('erro na leitura mostra a mensagem e não muda o formulário', (tester) async {
    when(() => leitor.ler(any(), any())).thenThrow(const ErroLeituraFatura('A leitura de faturas ainda não está configurada.'));
    await abrir(tester);
    await lerFatura(tester);
    expect(find.text('A leitura de faturas ainda não está configurada.'), findsOneWidget);
    expect(find.text('Produtos (0)'), findsOneWidget);
    expect(tester.widget<TextFormField>(campo('Fornecedor (opcional)')).controller!.text, '');
  });

  testWidgets('avisa quando a soma das linhas não bate com o total da fatura', (tester) async {
    faturaLida(_faturaExemplo(total: 20));
    await abrir(tester);
    await lerFatura(tester);
    expect(
      find.text('A soma das linhas (${formatarEuros(d('18.4'))}) não bate com o total da fatura '
          '(${formatarEuros(d('20'))}). Confirme os preços.'),
      findsOneWidget,
    );
  });
}
