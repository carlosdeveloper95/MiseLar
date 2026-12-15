import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/instituicoes/domain/instituicao.dart';
import 'package:stocklar/features/instituicoes/domain/perfil.dart';
import 'package:stocklar/features/instituicoes/domain/sessao.dart';

const _lar = Instituicao(id: 'i1', nome: 'Lar', diasAlertaValidade: 7);

Sessao _sessao(Perfil perfil, {bool receber = false, bool pratosMenus = false}) => Sessao(
      utilizadorId: 'u1',
      email: 'ana@lar.pt',
      instituicao: _lar,
      perfil: perfil,
      extraReceber: receber,
      extraPratosMenus: pratosMenus,
    );

void main() {
  test('a administração tem tudo', () {
    final s = _sessao(Perfil.administracao);
    expect(s.podeReceber, isTrue);
    expect(s.podePratosMenus, isTrue);
  });

  test('a cozinha sem extras não recebe nem altera pratos e menus', () {
    final s = _sessao(Perfil.cozinha);
    expect(s.podeReceber, isFalse);
    expect(s.podePratosMenus, isFalse);
  });

  test('cada extra abre só o que diz', () {
    expect(_sessao(Perfil.cozinha, receber: true).podeReceber, isTrue);
    expect(_sessao(Perfil.cozinha, receber: true).podePratosMenus, isFalse);
    expect(_sessao(Perfil.cozinha, pratosMenus: true).podePratosMenus, isTrue);
    expect(_sessao(Perfil.cozinha, pratosMenus: true).podeReceber, isFalse);
  });
}
