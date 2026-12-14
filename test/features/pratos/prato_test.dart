import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/menus/domain/menu.dart';
import 'package:stocklar/features/menus/presentation/ecra_menu.dart';
import 'package:stocklar/features/pratos/domain/prato.dart';
import 'package:stocklar/features/pratos/domain/quantidade_por_pessoa.dart';
import 'package:stocklar/features/pratos/domain/tipo_prato.dart';
import 'package:stocklar/features/pratos/presentation/ecra_pratos.dart';
import 'package:stocklar/features/produtos/domain/alergenio.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  group('conversões por pessoa', () {
    test('unidades possíveis conforme a unidade base (a primeira é a de omissão)', () {
      expect(unidadesPossiveis(Unidade.kg), ['g', 'kg']);
      expect(unidadesPossiveis(Unidade.l), ['ml', 'L']);
      expect(unidadesPossiveis(Unidade.un), ['un']);
    });

    test('80 g = 0,08 kg; 150 ml = 0,15 L; kg, L e un ficam iguais', () {
      expect(paraBase(d('80'), 'g'), d('0.08'));
      expect(paraBase(d('150'), 'ml'), d('0.15'));
      expect(paraBase(d('0.5'), 'g'), d('0.0005'));
      expect(paraBase(d('0.12'), 'kg'), d('0.12'));
      expect(paraBase(d('0.2'), 'L'), d('0.2'));
      expect(paraBase(d('1'), 'un'), d('1'));
    });

    test('volta à unidade indicada e escreve-se como as pessoas o dizem', () {
      expect(deBase(d('0.08'), 'g'), d('80'));
      expect(deBase(d('0.15'), 'L'), d('0.15'));
      expect(formatarPorPessoa(d('0.080000'), 'g'), '80 g');
      expect(formatarPorPessoa(d('0.150000'), 'ml'), '150 ml');
      expect(formatarPorPessoa(d('1'), 'un'), '1 un');
    });
  });

  test('Prato.deMapa lê ingredientes pela ordem e os alergénios calculados', () {
    final p = Prato.deMapa({
      'id': 'p1',
      'nome': 'Arroz doce',
      'tipo': 'sobremesa',
      'ativo': true,
      'alergenios': ['leite', 'ovos'],
      'prato_ingredientes': [
        {
          'produto_id': 'leite',
          'quantidade': '0.100000',
          'unidade_indicada': 'ml',
          'ordem': 2,
          'produtos': {'nome': 'Leite', 'unidade_base': 'L', 'alergenios': ['leite'], 'ativo': true},
        },
        {
          'produto_id': 'arroz',
          'quantidade': '0.040000',
          'unidade_indicada': 'g',
          'ordem': 1,
          'produtos': {'nome': 'Arroz', 'unidade_base': 'kg', 'alergenios': <String>[], 'ativo': false},
        },
      ],
    });
    expect(p.tipo, TipoPrato.sobremesa);
    expect(p.alergenios, [Alergenio.ovos, Alergenio.leite]);
    expect(p.ingredientes.map((i) => i.produtoNome), ['Arroz', 'Leite']);
    expect(p.ingredientes.first.porPessoa, '40 g');
    expect(p.ingredientes.first.produtoAtivo, isFalse);
    expect(p.ingredientes.last.porPessoa, '100 ml');
    expect(p.ingredientes.last.unidadeBase, Unidade.l);
  });

  test('parâmetros de guardar_prato', () {
    final m = parametrosPrato(
      nome: '  Sopa  ',
      tipo: TipoPrato.sopa,
      ingredientes: [IngredienteEscrito(produtoId: 'a', quantidade: d('80'), unidade: 'g')],
    );
    expect(m, {
      'p_id': null,
      'p_nome': 'Sopa',
      'p_tipo': 'sopa',
      'p_ingredientes': [
        {'produto_id': 'a', 'quantidade': '80', 'unidade': 'g'},
      ],
    });
  });

  test('Menu.deMapa lê os pratos pela ordem', () {
    final m = Menu.deMapa({
      'id': 'm1',
      'nome': 'Menu normal',
      'ativo': true,
      'alergenios': ['aipo', 'leite'],
      'menu_pratos': [
        {'prato_id': 'b', 'ordem': 2},
        {'prato_id': 'a', 'ordem': 1},
      ],
    });
    expect(m.pratoIds, ['a', 'b']);
    expect(m.alergenios, [Alergenio.leite, Alergenio.aipo]);
  });

  group('listas', () {
    const sopa = Prato(id: '1', nome: 'Sopa de legumes', tipo: TipoPrato.sopa);
    const arroz = Prato(id: '2', nome: 'Arroz de frango', tipo: TipoPrato.prato);
    const bacalhau = Prato(id: '3', nome: 'Bacalhau à Brás', tipo: TipoPrato.prato, ativo: false);
    const fruta = Prato(id: '4', nome: 'Fruta', tipo: TipoPrato.sobremesa);

    test('agrupa por tipo, sem desativados por omissão, e procura sem acentos', () {
      final g = agruparPratos([fruta, bacalhau, arroz, sopa]);
      expect(g.keys, [TipoPrato.sopa, TipoPrato.prato, TipoPrato.sobremesa]);
      expect(g[TipoPrato.prato], [arroz]);
      expect(agruparPratos([fruta, bacalhau, arroz], desativados: true)[TipoPrato.prato], [arroz, bacalhau]);
      expect(agruparPratos([bacalhau], pesquisa: 'bras', desativados: true).values.single, [bacalhau]);
    });

    test('o menu ordena os pratos por tipo, mantendo a ordem de escolha dentro de cada tipo', () {
      expect(ordenarPratosDoMenu([fruta, bacalhau, sopa, arroz]), [sopa, bacalhau, arroz, fruta]);
    });
  });
}
