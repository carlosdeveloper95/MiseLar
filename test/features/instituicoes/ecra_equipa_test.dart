import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stocklar/core/tema/tema.dart';
import 'package:stocklar/core/utils/partilhar.dart';
import 'package:stocklar/features/instituicoes/data/repositorio_instituicoes.dart';
import 'package:stocklar/features/instituicoes/domain/instituicao.dart';
import 'package:stocklar/features/instituicoes/domain/membro.dart';
import 'package:stocklar/features/instituicoes/domain/perfil.dart';
import 'package:stocklar/features/instituicoes/domain/sessao.dart';
import 'package:stocklar/features/instituicoes/presentation/ecra_equipa.dart';
import 'package:stocklar/features/instituicoes/presentation/sessao_provider.dart';

class _RepoFalso extends Mock implements RepositorioInstituicoes {}

const _lar = Instituicao(id: 'i1', nome: 'Lar da Luz', diasAlertaValidade: 7);

class _SessaoFalsa extends SessaoNotifier {
  @override
  Future<Sessao?> build() async => const Sessao(
    utilizadorId: 'ana',
    email: 'ana@lar.pt',
    nome: 'Ana',
    instituicao: _lar,
    perfil: Perfil.administracao,
    instituicoes: [_lar],
  );
}

void main() {
  late _RepoFalso repo;
  late List<String> partilhados;

  setUpAll(() async {
    registerFallbackValue(Perfil.cozinha);
    await initializeDateFormatting('pt_PT');
  });

  setUp(() {
    repo = _RepoFalso();
    partilhados = [];
  });

  Future<void> abrir(WidgetTester tester, {List<Convite> convites = const []}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final membros = [
      Membro(
        utilizadorId: 'ana',
        email: 'ana@lar.pt',
        nome: 'Ana',
        perfil: Perfil.administracao,
        ultimoAcessoEm: DateTime.now(),
      ),
      const Membro(utilizadorId: 'rui', email: 'rui@lar.pt', nome: 'Rui', perfil: Perfil.cozinha, podeReceber: true),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositorioInstituicoesProvider.overrideWithValue(repo),
          sessaoProvider.overrideWith(_SessaoFalsa.new),
          membrosProvider.overrideWith((ref) async => membros),
          convitesProvider.overrideWith((ref) async => convites),
          partilharProvider.overrideWithValue((texto) async => partilhados.add(texto)),
        ],
        child: MaterialApp(theme: TemaApp.claro(), home: const EcraEquipa()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra os extras e o último acesso de cada pessoa', (tester) async {
    await abrir(tester);
    expect(find.text('Receber mercadoria'), findsOneWidget);
    expect(find.text('Último acesso: hoje'), findsOneWidget);
    expect(find.text('Último acesso: nunca'), findsOneWidget);
  });

  testWidgets('na folha da pessoa, os extras só aparecem na Cozinha e guarda-se tudo de uma vez', (tester) async {
    when(
      () => repo.alterarMembro(
        any(),
        any(),
        receber: any(named: 'receber'),
        pratosMenus: any(named: 'pratosMenus'),
      ),
    ).thenAnswer((_) async {});
    await abrir(tester);
    await tester.tap(find.text('Rui'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(SwitchListTile, 'Receber mercadoria'), findsOneWidget);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Pratos e menus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    verify(() => repo.alterarMembro('rui', Perfil.cozinha, receber: true, pratosMenus: true)).called(1);
  });

  testWidgets('escolher Administração esconde os extras', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Rui'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administração').last);
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('o convite leva os extras', (tester) async {
    when(
      () => repo.convidar(
        email: any(named: 'email'),
        perfil: any(named: 'perfil'),
        receber: any(named: 'receber'),
        pratosMenus: any(named: 'pratosMenus'),
      ),
    ).thenAnswer((_) async {});
    await abrir(tester);
    await tester.tap(find.text('Convidar pessoa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'nova@lar.pt');
    await tester.tap(find.widgetWithText(SwitchListTile, 'Receber mercadoria'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Criar convite'));
    await tester.pumpAndSettle();

    verify(() => repo.convidar(email: 'nova@lar.pt', perfil: Perfil.cozinha, receber: true, pratosMenus: false))
        .called(1);
    expect(find.text('Partilhar'), findsOneWidget);
  });

  testWidgets('um convite pendente pode ser partilhado', (tester) async {
    await abrir(
      tester,
      convites: [
        Convite(
          id: 'c1',
          email: 'nova@lar.pt',
          perfil: Perfil.cozinha,
          criadoEm: DateTime(2026, 12, 14),
          podeReceber: true,
        ),
      ],
    );
    await tester.tap(find.byTooltip('Partilhar convite'));
    await tester.pumpAndSettle();

    expect(partilhados, hasLength(1));
    expect(partilhados.single, contains('"nova@lar.pt"'));
    expect(partilhados.single, contains('Lar da Luz'));
    expect(partilhados.single, contains('Cozinha, com Receber mercadoria'));
  });
}
