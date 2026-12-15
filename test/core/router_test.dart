import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/router/rotas.dart';
import 'package:stocklar/core/router/router.dart';
import 'package:stocklar/features/instituicoes/domain/instituicao.dart';
import 'package:stocklar/features/instituicoes/domain/perfil.dart';
import 'package:stocklar/features/instituicoes/domain/sessao.dart';

const _lar = Instituicao(id: 'i1', nome: 'Lar', diasAlertaValidade: 7);

Sessao _sessao({Perfil? perfil, bool receber = false, bool pratosMenus = false}) => Sessao(
      utilizadorId: 'u1',
      extraReceber: receber,
      extraPratosMenus: pratosMenus,
      email: 'ana@lar.pt',
      instituicao: perfil == null ? null : _lar,
      perfil: perfil,
      instituicoes: perfil == null ? const [] : const [_lar],
    );

void main() {
  String? ir(String local, {bool autenticado = true, AsyncValue<Sessao?>? sessao}) => redirecionar(
        local: local,
        autenticado: autenticado,
        sessao: sessao ?? AsyncData(_sessao(perfil: Perfil.administracao)),
      );

  test('sem sessão vai para Entrar, exceto nas rotas públicas', () {
    expect(ir(Rotas.inicio, autenticado: false), Rotas.entrar);
    expect(ir(Rotas.equipa, autenticado: false), Rotas.entrar);
    expect(ir(Rotas.entrar, autenticado: false), isNull);
    expect(ir(Rotas.criarConta, autenticado: false), isNull);
  });

  test('enquanto carrega ou se falhar, mostra o ecrã a carregar', () {
    expect(ir(Rotas.inicio, sessao: const AsyncLoading()), Rotas.aCarregar);
    expect(ir(Rotas.inicio, sessao: AsyncError(Exception('x'), StackTrace.empty)), Rotas.aCarregar);
    expect(ir(Rotas.aCarregar, sessao: const AsyncLoading()), isNull);
  });

  test('sem instituição vai para Bem-vindo', () {
    expect(ir(Rotas.inicio, sessao: AsyncData(_sessao())), Rotas.bemVindo);
    expect(ir(Rotas.bemVindo, sessao: AsyncData(_sessao())), isNull);
  });

  test('com instituição, sai dos ecrãs de entrada para o Início', () {
    for (final r in [Rotas.entrar, Rotas.criarConta, Rotas.aCarregar, Rotas.bemVindo]) {
      expect(ir(r), Rotas.inicio, reason: r);
    }
    expect(ir(Rotas.inicio), isNull);
    expect(ir(Rotas.definicoes), isNull);
  });

  test('Recuperar não fecha a meio: o código já iniciou a sessão, falta mudar a palavra-passe', () {
    expect(ir(Rotas.recuperar), isNull);
    expect(ir(Rotas.recuperar, sessao: const AsyncLoading()), isNull);
    expect(ir(Rotas.recuperar, sessao: AsyncData(_sessao())), isNull);
  });

  test('a equipa só abre para a administração', () {
    expect(ir(Rotas.equipa), isNull);
    expect(ir(Rotas.equipa, sessao: AsyncData(_sessao(perfil: Perfil.cozinha))), Rotas.inicio);
  });

  test('importar de Excel só abre para a administração', () {
    expect(ir(Rotas.importar), isNull);
    expect(ir(Rotas.importar, sessao: AsyncData(_sessao(perfil: Perfil.cozinha))), Rotas.inicio);
  });

  test('a receção é só da administração; stock e transferências são para todos', () {
    final cozinha = AsyncData(_sessao(perfil: Perfil.cozinha));
    expect(ir(Rotas.rececao), isNull);
    expect(ir(Rotas.rececao, sessao: cozinha), Rotas.inicio);
    expect(ir(Rotas.rececoes, sessao: cozinha), Rotas.inicio);
    expect(ir(Rotas.stock, sessao: cozinha), isNull);
    expect(ir(Rotas.transferencia, sessao: cozinha), isNull);
    expect(ir(Rotas.transferencias, sessao: cozinha), isNull);
  });

  test('pratos e menus: todos consultam, só a administração cria', () {
    final cozinha = AsyncData(_sessao(perfil: Perfil.cozinha));
    expect(ir(Rotas.pratos, sessao: cozinha), isNull);
    expect(ir(Rotas.prato('x'), sessao: cozinha), isNull);
    expect(ir(Rotas.menus, sessao: cozinha), isNull);
    expect(ir(Rotas.menu('x'), sessao: cozinha), isNull);
    expect(ir(Rotas.pratoNovo, sessao: cozinha), Rotas.inicio);
    expect(ir(Rotas.menuNovo, sessao: cozinha), Rotas.inicio);
    expect(ir(Rotas.pratoNovo), isNull);
    expect(ir(Rotas.menuNovo), isNull);
  });

  test('servir refeição e o histórico abrem para a cozinha', () {
    final cozinha = AsyncData(_sessao(perfil: Perfil.cozinha));
    expect(ir(Rotas.refeicao, sessao: cozinha), isNull);
    expect(ir(Rotas.refeicoes, sessao: cozinha), isNull);
  });

  test('contagem, abate, movimentos e custos abrem para a cozinha', () {
    final cozinha = AsyncData(_sessao(perfil: Perfil.cozinha));
    for (final r in [Rotas.contagem, Rotas.abate, Rotas.movimentos, Rotas.custos]) {
      expect(ir(r, sessao: cozinha), isNull, reason: r);
    }
  });

  test('atalhos dos alertas levam o armazém e o lote', () {
    expect(Rotas.contagemDe('a1'), '/contagem?armazem=a1');
    expect(Rotas.abateDe(armazemId: 'a1', loteId: 'l1'), '/abate?armazem=a1&lote=l1');
  });

  test('os extras abrem só os ecrãs deles', () {
    final recebe = AsyncData(_sessao(perfil: Perfil.cozinha, receber: true));
    final pratos = AsyncData(_sessao(perfil: Perfil.cozinha, pratosMenus: true));
    final semExtras = AsyncData(_sessao(perfil: Perfil.cozinha));
    expect(ir(Rotas.rececao, sessao: recebe), isNull);
    expect(ir(Rotas.rececoes, sessao: recebe), isNull);
    expect(ir(Rotas.produtoNovo, sessao: recebe), isNull);
    expect(ir(Rotas.pratoNovo, sessao: recebe), Rotas.inicio);
    expect(ir(Rotas.equipa, sessao: recebe), Rotas.inicio);
    expect(ir(Rotas.pratoNovo, sessao: pratos), isNull);
    expect(ir(Rotas.menuNovo, sessao: pratos), isNull);
    expect(ir(Rotas.rececao, sessao: pratos), Rotas.inicio);
    expect(ir(Rotas.rececao, sessao: semExtras), Rotas.inicio);
    expect(ir(Rotas.pratoNovo, sessao: semExtras), Rotas.inicio);
  });
}
