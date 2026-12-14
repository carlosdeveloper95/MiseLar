import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/autenticacao/data/repositorio_autenticacao.dart';
import 'package:stocklar/features/autenticacao/presentation/ecra_entrar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _RepoFalso extends Mock implements RepositorioAutenticacao {}

void main() {
  late _RepoFalso repo;

  setUp(() => repo = _RepoFalso());

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositorioAutenticacaoProvider.overrideWithValue(repo)],
        child: MaterialApp(theme: TemaApp.claro(), home: const EcraEntrar()),
      ),
    );
  }

  testWidgets('valida os campos antes de tentar entrar', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    expect(find.text('Indique o email.'), findsOneWidget);
    expect(find.text('Indique a palavra-passe.'), findsOneWidget);
    verifyNever(() => repo.entrar(email: any(named: 'email'), palavraPasse: any(named: 'palavraPasse')));
  });

  testWidgets('mostra erro em português quando as credenciais estão erradas', (tester) async {
    when(() => repo.entrar(email: any(named: 'email'), palavraPasse: any(named: 'palavraPasse')))
        .thenThrow(const AuthException('Invalid login credentials', code: 'invalid_credentials'));

    await abrir(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@lar.pt');
    await tester.enterText(find.widgetWithText(TextFormField, 'Palavra-passe'), 'errada123');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    verify(() => repo.entrar(email: 'ana@lar.pt', palavraPasse: 'errada123')).called(1);
    expect(find.text('Email ou palavra-passe errados.'), findsOneWidget);
  });
}
