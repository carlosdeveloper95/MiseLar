import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/instituicoes/domain/perfil.dart';
import 'package:stocklar/features/instituicoes/domain/texto_convite.dart';

void main() {
  group('textoConvite', () {
    test('diz a instituição, o email que tem de usar, o perfil, os extras e os passos', () {
      final t = textoConvite(
        instituicao: 'Lar da Luz',
        email: 'rui@lar.pt',
        perfil: Perfil.cozinha,
        receber: true,
        pratosMenus: false,
        link: 'https://exemplo.github.io/MiseLar/',
      );
      expect(t, contains('Lar da Luz'));
      expect(t, contains('"rui@lar.pt"'));
      expect(t, contains('tem de ser este email'));
      expect(t, contains('Cozinha, com Receber mercadoria'));
      expect(t, isNot(contains('Pratos e menus')));
      expect(t, contains('https://exemplo.github.io/MiseLar/'));
      expect(t, contains('Criar conta'));
      expect(t, contains('Confirme o email'));
      expect(t, contains('Entre'));
    });

    test('com os dois extras junta-os', () {
      final t = textoConvite(
        instituicao: 'Lar',
        email: 'a@b.pt',
        perfil: Perfil.cozinha,
        receber: true,
        pratosMenus: true,
      );
      expect(t, contains('Cozinha, com Receber mercadoria e Pratos e menus'));
    });

    test('na administração não fala de extras', () {
      final t = textoConvite(
        instituicao: 'Lar',
        email: 'a@b.pt',
        perfil: Perfil.administracao,
        receber: true,
        pratosMenus: true,
      );
      expect(t, contains('Administração'));
      expect(t, isNot(contains('Receber mercadoria')));
    });

    test('sem link configurado não tem link', () {
      final t = textoConvite(
        instituicao: 'Lar',
        email: 'a@b.pt',
        perfil: Perfil.cozinha,
        receber: false,
        pratosMenus: false,
        link: '',
      );
      expect(t, isNot(contains('http')));
    });
  });

  group('descreverUltimoAcesso', () {
    final agora = DateTime(2026, 12, 15, 10, 30);
    test('nunca entrou', () => expect(descreverUltimoAcesso(null, agora), 'nunca'));
    test('hoje', () => expect(descreverUltimoAcesso(DateTime(2026, 12, 15, 0, 5), agora), 'hoje'));
    test('ontem à noite', () => expect(descreverUltimoAcesso(DateTime(2026, 12, 14, 23, 59), agora), 'ontem'));
    test('há 5 dias', () => expect(descreverUltimoAcesso(DateTime(2026, 12, 10, 18), agora), 'há 5 dias'));
  });
}
