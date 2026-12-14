import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/refeicoes/domain/refeicao.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  test('propõe a refeição conforme a hora (regista-se depois de servir)', () {
    TipoRefeicao as(int h, [int m = 0]) => TipoRefeicao.sugerida(DateTime(2026, 12, 14, h, m));
    expect(as(8), TipoRefeicao.pequenoAlmoco);
    expect(as(10, 59), TipoRefeicao.pequenoAlmoco);
    expect(as(11), TipoRefeicao.almoco);
    expect(as(15, 29), TipoRefeicao.almoco);
    expect(as(16), TipoRefeicao.lanche);
    expect(as(20), TipoRefeicao.jantar);
    expect(as(22), TipoRefeicao.ceia);
    expect(as(2), TipoRefeicao.ceia);
  });

  test('códigos iguais aos do servidor', () {
    expect(TipoRefeicao.values.map((t) => t.codigo), ['pequeno_almoco', 'almoco', 'lanche', 'jantar', 'ceia']);
    expect(TipoRefeicao.daBaseDeDados('pequeno_almoco').rotulo, 'Pequeno-almoço');
  });

  test('linha da refeição em JSON', () {
    expect(const LinhaRefeicao(menuId: 'm1', pessoas: 30).paraJson(), {'menu_id': 'm1', 'pessoas': 30});
  });

  test('lê a pré-visualização: falta, fora de validade e alergénios da refeição', () {
    final saidas = [
      SaidaRefeicao.deMapa({
        'produto_id': 'f',
        'produto_nome': 'Frango',
        'unidade': 'kg',
        'alergenios': <String>[],
        'quantidade': '5.4000',
        'disponivel': '4.0000',
        'falta': '1.4000',
        'fora_validade': '0.0000',
      }),
      SaidaRefeicao.deMapa({
        'produto_id': 'l',
        'produto_nome': 'Leite',
        'unidade': 'L',
        'alergenios': ['leite'],
        'quantidade': '3.0000',
        'disponivel': '10.0000',
        'falta': '0.0000',
        'fora_validade': '1.0000',
      }),
      SaidaRefeicao.deMapa({
        'produto_id': 'o',
        'produto_nome': 'Ovos',
        'unidade': 'un',
        'alergenios': ['ovos', 'leite'],
        'quantidade': '15',
        'disponivel': '20',
        'falta': '0',
        'fora_validade': '0',
      }),
    ];
    expect(saidas[0].emFalta, isTrue);
    expect(saidas[0].falta, d('1.4'));
    expect(saidas[1].emFalta, isFalse);
    expect(saidas[1].usaForaValidade, isTrue);
    expect(alergeniosDaRefeicao(saidas), [Alergenio.ovos, Alergenio.leite]);
  });

  test('lê uma refeição registada: linhas, lotes consumidos e faltas', () {
    final r = RefeicaoRegistada.deMapa({
      'id': 'doc',
      'data': '2026-12-14',
      'anulado_por_id': null,
      'utilizadores': {'nome': 'Rui', 'email': 'rui@lar.pt'},
      'refeicoes': [
        {
          'refeicao': 'almoco',
          'armazem_id': 'cz',
          'armazens': {'nome': 'Cozinha'},
          'refeicao_linhas': [
            {'pessoas': 12, 'ordem': 2, 'menus': {'nome': 'Dieta diabética'}},
            {'pessoas': 30, 'ordem': 1, 'menus': {'nome': 'Menu normal'}},
          ],
        }
      ],
      'movimentos': [
        {
          'produto_id': 'f',
          'quantidade': '-4.0000',
          'produtos': {'nome': 'Frango', 'unidade_base': 'kg'},
          'lotes': {'codigo': 'F1', 'validade': '2027-01-05'},
        },
        {'produto_id': 'f', 'quantidade': '-1.4000', 'produtos': {'nome': 'Frango', 'unidade_base': 'kg'}, 'lotes': null},
        {'produto_id': 'z', 'quantidade': '-0.5', 'produtos': {'nome': 'Azeite', 'unidade_base': 'L'}, 'lotes': null},
        {'produto_id': 'c', 'quantidade': '-0.7', 'produtos': {'nome': 'Açúcar', 'unidade_base': 'kg'}, 'lotes': null},
        {
          'produto_id': 'a',
          'quantidade': '-3.6000',
          'produtos': {'nome': 'Arroz', 'unidade_base': 'kg'},
          'lotes': {'codigo': 'A', 'validade': null},
        },
      ],
    });
    expect(r.refeicao, TipoRefeicao.almoco);
    expect(r.armazem, 'Cozinha');
    expect(r.armazemId, 'cz');
    expect(r.registadaPor, 'Rui');
    expect(r.linhas.map((l) => l.menu), ['Menu normal', 'Dieta diabética']);
    expect(r.pessoas, 42);
    expect(r.teveFaltas, isTrue);
    expect(r.consumos.map((c) => c.produto), ['Açúcar', 'Arroz', 'Azeite', 'Frango']);
    final frango = r.consumos.last;
    expect(frango.total, d('5.4'));
    expect(frango.falta, d('1.4'));
    expect(frango.lotes.single.codigo, 'F1');
  });
}
