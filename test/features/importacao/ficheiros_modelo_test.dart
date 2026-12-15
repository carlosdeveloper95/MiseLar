import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/importacao/domain/ler_catalogo.dart';

void main() {
  test('o modelo vazio lê-se sem erros e não tem dados', () {
    final c = lerCatalogo(File('assets/modelos/modelo_importacao.xlsx').readAsBytesSync());
    expect(c.erros, isEmpty);
    expect(c.vazio, isTrue);
  });

  test('os dados de teste leem-se sem erros', () {
    final c = lerCatalogo(File('docs/exemplos/dados_teste_importacao.xlsx').readAsBytesSync());
    expect(c.erros.map((e) => e.toString()), isEmpty);

    expect((c.dados['armazens'] as List).map((a) => a['nome']), ['Armazém Geral', 'Cozinha', 'Câmara frigorífica']);
    final produtos = c.dados['produtos'] as List;
    expect(produtos.length, greaterThanOrEqualTo(40));
    expect(c.dados['pratos'] as List, hasLength(12));
    expect((c.dados['menus'] as List).map((m) => m['nome']), ['Normal', 'Dieta mole', 'Sem lactose', 'Diabético']);

    final nomesProdutos = {for (final p in produtos) (p['nome'] as String).toLowerCase()};
    for (final prato in c.dados['pratos'] as List) {
      for (final i in prato['ingredientes'] as List) {
        expect(nomesProdutos, contains((i['produto'] as String).toLowerCase()), reason: '${prato['nome']}: ${i['produto']}');
      }
    }
    final nomesPratos = {for (final p in c.dados['pratos'] as List) (p['nome'] as String).toLowerCase()};
    for (final menu in c.dados['menus'] as List) {
      for (final p in menu['pratos'] as List) {
        expect(nomesPratos, contains((p['prato'] as String).toLowerCase()), reason: '${menu['nome']}: ${p['prato']}');
      }
    }
  });
}
