import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/router/rotas.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/autenticacao/data/repositorio_autenticacao.dart';
import 'package:stocklar/features/autenticacao/presentation/ecra_entrar.dart';
import 'package:stocklar/features/autenticacao/presentation/ecra_recuperar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RepoFalso extends Mock implements RepositorioAutenticacao {}

void main() {
  late _RepoFalso repo;

  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester, {String inicio = Rotas.recuperar}) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: inicio,
      routes: [
        GoRoute(path: Rotas.entrar, builder: (_, _) => const EcraEntrar()),
        GoRoute(path: Rotas.recuperar, builder: (_, _) => const EcraRecuperar()),
        GoRoute(path: Rotas.inicio, builder: (_, _) => const Scaffold(body: Text('Início de teste'))),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositorioAutenticacaoProvider.overrideWithValue(repo)],
        child: MaterialApp.router(theme: TemaApp.claro(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pedirCodigo(WidgetTester tester) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@lar.pt');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
  }

  testWidgets('"Esqueci-me da palavra-passe" no ecrã Entrar abre a recuperação', (tester) async {
    await abrir(tester, inicio: Rotas.entrar);
    await tester.tap(find.text('Esqueci-me da palavra-passe'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar código'), findsOneWidget);
  });

  testWidgets('email inválido não pede código', (tester) async {
    await abrir(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    verifyNever(() => repo.pedirCodigo(any()));
  });

  testWidgets('a resposta é sempre a mesma, exista ou não a conta', (tester) async {
    when(() => repo.pedirCodigo(any())).thenThrow(const AuthException('User not found', code: 'user_not_found'));
    await abrir(tester);
    await pedirCodigo(tester);
    expect(find.text('Se houver uma conta com este email, enviámos um código de 6 algarismos.'), findsOneWidget);
  });

  testWidgets('o código tem de ter 6 algarismos', (tester) async {
    when(() => repo.pedirCodigo(any())).thenAnswer((_) async {});
    await abrir(tester);
    await pedirCodigo(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Código'), '123');
    await tester.enterText(find.widgetWithText(TextFormField, 'Nova palavra-passe'), 'segredo-novo');
    await tester.tap(find.text('Mudar palavra-passe'));
    await tester.pumpAndSettle();
    expect(find.text('O código tem 6 algarismos.'), findsOneWidget);
    verifyNever(() => repo.mudarComCodigo(
        email: any(named: 'email'), codigo: any(named: 'codigo'), palavraPasse: any(named: 'palavraPasse')));
  });

  testWidgets('código errado ou expirado mostra o que fazer', (tester) async {
    when(() => repo.pedirCodigo(any())).thenAnswer((_) async {});
    when(() => repo.mudarComCodigo(
            email: any(named: 'email'), codigo: any(named: 'codigo'), palavraPasse: any(named: 'palavraPasse')))
        .thenThrow(const AuthException('Token has expired or is invalid', code: 'otp_expired'));
    await abrir(tester);
    await pedirCodigo(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Código'), '123456');
    await tester.enterText(find.widgetWithText(TextFormField, 'Nova palavra-passe'), 'segredo-novo');
    await tester.tap(find.text('Mudar palavra-passe'));
    await tester.pumpAndSettle();
    expect(find.text('O código está errado ou já expirou. Peça outro.'), findsOneWidget);
  });

  testWidgets('com o código certo muda a palavra-passe e entra', (tester) async {
    when(() => repo.pedirCodigo(any())).thenAnswer((_) async {});
    when(() => repo.mudarComCodigo(
            email: any(named: 'email'), codigo: any(named: 'codigo'), palavraPasse: any(named: 'palavraPasse')))
        .thenAnswer((_) async {});
    await abrir(tester);
    await pedirCodigo(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Código'), ' 123456 ');
    await tester.enterText(find.widgetWithText(TextFormField, 'Nova palavra-passe'), 'segredo-novo');
    await tester.tap(find.text('Mudar palavra-passe'));
    await tester.pumpAndSettle();
    verify(() => repo.mudarComCodigo(email: 'ana@lar.pt', codigo: '123456', palavraPasse: 'segredo-novo')).called(1);
    expect(find.text('Início de teste'), findsOneWidget);
  });
}
