import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/produtos/presentation/ecra_produtos.dart';

Produto p(String nome, {String? categoria, bool ativo = true}) =>
    Produto(id: nome, nome: nome, categoria: categoria, unidadeBase: Unidade.kg, ativo: ativo);

void main() {
  final produtos = [
    p('Sal'),
    p('Arroz', categoria: 'Mercearia'),
    p('Açúcar', categoria: 'Mercearia'),
    p('Leite', categoria: 'Laticínios'),
    p('Feijão velho', categoria: 'Mercearia', ativo: false),
  ];

  test('agrupa por categoria, ordena e põe "Sem categoria" no fim', () {
    final g = agruparProdutos(produtos);
    expect(g.keys, ['Laticínios', 'Mercearia', semCategoria]);
    expect(g['Mercearia']!.map((x) => x.nome), ['Açúcar', 'Arroz']);
  });

  test('esconde desativados, a não ser que se peça', () {
    expect(agruparProdutos(produtos)['Mercearia']!.length, 2);
    expect(agruparProdutos(produtos, desativados: true)['Mercearia']!.length, 3);
  });

  test('pesquisa sem distinguir acentos nem maiúsculas, também na categoria', () {
    expect(agruparProdutos(produtos, pesquisa: 'acucar').values.expand((x) => x).map((x) => x.nome), ['Açúcar']);
    expect(agruparProdutos(produtos, pesquisa: 'LATIC').keys, ['Laticínios']);
  });
}
