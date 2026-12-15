import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/autenticacao/data/repositorio_autenticacao.dart';
import 'package:stocklar/features/instituicoes/data/repositorio_instituicoes.dart';
import 'package:stocklar/features/instituicoes/domain/instituicao.dart';
import 'package:stocklar/features/instituicoes/domain/perfil.dart';
import 'package:stocklar/features/instituicoes/domain/sessao.dart';
import 'package:stocklar/features/instituicoes/presentation/ecra_definicoes.dart';
import 'package:stocklar/features/instituicoes/presentation/sessao_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RepoInstituicoesFalso extends Mock implements RepositorioInstituicoes {}

class _RepoAutenticacaoFalso extends Mock implements RepositorioAutenticacao {}

const _lar = Instituicao(id: 'i1', nome: 'Lar', diasAlertaValidade: 7);

class _SessaoFalsa extends SessaoNotifier {
  _SessaoFalsa([this.perfil = Perfil.cozinha]);

  final Perfil perfil;

  @override
  Future<Sessao?> build() async => Sessao(
        utilizadorId: 'rui',
        email: 'rui@lar.pt',
        nome: 'Rui',
        instituicao: _lar,
        perfil: perfil,
        instituicoes: const [_lar],
        extraReceber: true,
      );
}

void main() {
  late _RepoInstituicoesFalso instituicoes;
  late _RepoAutenticacaoFalso autenticacao;

  setUp(() {
    instituicoes = _RepoInstituicoesFalso();
    autenticacao = _RepoAutenticacaoFalso();
  });

  Future<void> abrir(WidgetTester tester, {Perfil perfil = Perfil.cozinha}) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioInstituicoesProvider.overrideWithValue(instituicoes),
          repositorioAutenticacaoProvider.overrideWithValue(autenticacao),
          sessaoProvider.overrideWith(() => _SessaoFalsa(perfil)),
        ],
        child: MaterialApp(theme: TemaApp.claro(), home: const EcraDefinicoes()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a cozinha não vê importar de Excel', (tester) async {
    await abrir(tester);
    expect(find.text('Importar de Excel'), findsNothing);
  });

  testWidgets('a administração vê importar de Excel', (tester) async {
    await abrir(tester, perfil: Perfil.administracao);
    expect(find.text('Importar de Excel'), findsOneWidget);
    expect(find.text('Armazéns, produtos, pratos, menus e stock de uma folha de Excel.'), findsOneWidget);
  });

  testWidgets('mostra os extras da pessoa', (tester) async {
    await abrir(tester);
    expect(find.textContaining('Receber mercadoria'), findsOneWidget);
  });

  testWidgets('mudar a palavra-passe valida o mínimo e a repetição', (tester) async {
    when(() => autenticacao.mudarPalavraPasse(any())).thenAnswer((_) async {});
    await abrir(tester);
    await tester.tap(find.text('Mudar palavra-passe'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Nova palavra-passe'), 'curta');
    await tester.enterText(find.widgetWithText(TextFormField, 'Repetir a nova palavra-passe'), 'outra');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Use pelo menos 8 caracteres.'), findsOneWidget);
    expect(find.text('As palavras-passe não são iguais.'), findsOneWidget);
    verifyNever(() => autenticacao.mudarPalavraPasse(any()));

    await tester.enterText(find.widgetWithText(TextFormField, 'Nova palavra-passe'), 'segredo-novo');
    await tester.enterText(find.widgetWithText(TextFormField, 'Repetir a nova palavra-passe'), 'segredo-novo');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    verify(() => autenticacao.mudarPalavraPasse('segredo-novo')).called(1);
    expect(find.text('Palavra-passe mudada.'), findsOneWidget);
  });

  testWidgets('apagar a conta só depois de escrever APAGAR, e depois sai', (tester) async {
    when(() => instituicoes.apagarMinhaConta()).thenAnswer((_) async {});
    when(() => autenticacao.sair()).thenAnswer((_) async {});
    await abrir(tester);
    await tester.tap(find.text('Apagar a minha conta'));
    await tester.pumpAndSettle();

    final botao = find.widgetWithText(FilledButton, 'Apagar conta');
    expect(tester.widget<FilledButton>(botao).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'apagar');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(botao).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'APAGAR');
    await tester.pumpAndSettle();
    await tester.tap(botao);
    await tester.pumpAndSettle();

    verifyInOrder([() => instituicoes.apagarMinhaConta(), () => autenticacao.sair()]);
  });

  testWidgets('se o servidor recusar, mostra o motivo e não sai', (tester) async {
    when(() => instituicoes.apagarMinhaConta()).thenThrow(const PostgrestException(
      message: 'Não pode apagar a conta: é a única pessoa da Administração em «Lar». Passe outra pessoa a Administração primeiro.',
      code: '23514',
    ));
    await abrir(tester);
    await tester.tap(find.text('Apagar a minha conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'APAGAR');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apagar conta'));
    await tester.pumpAndSettle();

    expect(find.textContaining('única pessoa da Administração em «Lar»'), findsOneWidget);
    verifyNever(() => autenticacao.sair());
  });
}
