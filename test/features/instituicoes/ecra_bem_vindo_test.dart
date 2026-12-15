import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/features/autenticacao/data/repositorio_autenticacao.dart';
import 'package:stocklar/features/instituicoes/data/repositorio_instituicoes.dart';
import 'package:stocklar/features/instituicoes/domain/sessao.dart';
import 'package:stocklar/features/instituicoes/presentation/ecra_bem_vindo.dart';
import 'package:stocklar/features/instituicoes/presentation/sessao_provider.dart';

class _RepoInstituicoesFalso extends Mock implements RepositorioInstituicoes {}

class _RepoAutenticacaoFalso extends Mock implements RepositorioAutenticacao {}

class _SessaoSemInstituicao extends SessaoNotifier {
  @override
  Future<Sessao?> build() async => const Sessao(utilizadorId: 'u', email: 'eva@lar.pt', nome: 'Eva', instituicoes: []);
}

void main() {
  testWidgets('quem ainda não tem instituição também pode apagar a conta', (tester) async {
    final instituicoes = _RepoInstituicoesFalso();
    final autenticacao = _RepoAutenticacaoFalso();
    when(() => instituicoes.apagarMinhaConta()).thenAnswer((_) async {});
    when(() => autenticacao.sair()).thenAnswer((_) async {});
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioInstituicoesProvider.overrideWithValue(instituicoes),
          repositorioAutenticacaoProvider.overrideWithValue(autenticacao),
          sessaoProvider.overrideWith(_SessaoSemInstituicao.new),
        ],
        child: MaterialApp(theme: TemaApp.claro(), home: const EcraBemVindo()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apagar a minha conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'APAGAR');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Apagar conta'));
    await tester.pumpAndSettle();

    verifyInOrder([() => instituicoes.apagarMinhaConta(), () => autenticacao.sair()]);
  });
}
