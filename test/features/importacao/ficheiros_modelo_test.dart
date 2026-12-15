import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/importacao/domain/ler_catalogo.dart';

/// Um ficheiro de dentro do .xlsx (é um zip), como texto.
String parte(String caminho, String nome) {
  final zip = ZipDecoder().decodeBytes(File(caminho).readAsBytesSync());
  return utf8.decode(zip.findFile(nome)!.content as List<int>);
}

void main() {
  test('o modelo tem a folha Stock (vazia)', () {
    expect(parte('assets/modelos/modelo_importacao.xlsx', 'xl/workbook.xml'), contains('name="Stock"'));
  });

  test('os dados de teste têm stock coerente com as outras folhas', () {
    const caminho = 'docs/exemplos/dados_teste_importacao.xlsx';
    final c = lerCatalogo(File(caminho).readAsBytesSync());
    expect(c.erros.map((e) => e.toString()), isEmpty);

    // As validades contam a partir do dia em que o ficheiro foi gerado (escrito nas Instruções,
    // a primeira folha).
    final m = RegExp(r'gerados em (\d{2})/(\d{2})/(\d{4})').firstMatch(parte(caminho, 'xl/worksheets/sheet1.xml'))!;
    final gerado = DateTime.utc(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));

    final armazens = {for (final a in c.dados['armazens'] as List) (a['nome'] as String).toLowerCase()};
    final produtos = {for (final p in c.dados['produtos'] as List) (p['nome'] as String).toLowerCase(): p};
    final stock = c.dados['stock'] as List;
    expect(stock.length, greaterThanOrEqualTo(40));
    expect({for (final s in stock) (s['armazem'] as String).toLowerCase()}, armazens, reason: 'stock em todos os armazéns');

    final total = <String, num>{};
    var aCaducar = 0;
    for (final s in stock) {
      final nome = (s['produto'] as String).toLowerCase();
      expect(armazens, contains((s['armazem'] as String).toLowerCase()));
      expect(produtos.keys, contains(nome));
      final produto = produtos[nome] as Map;
      num fator = 1;
      if (s['embalagem'] case final String emb) {
        final e = (produto['embalagens'] as List).where((e) => (e['designacao'] as String).toLowerCase() == emb.toLowerCase());
        expect(e, isNotEmpty, reason: '${produto['nome']}: $emb');
        fator = e.first['fator'] as num;
      }
      total[nome] = (total[nome] ?? 0) + (s['quantidade'] as num) * fator;
      if (s['validade'] case final String v) {
        final dias = DateTime.parse(v).difference(gerado).inDays;
        if (dias >= 0 && dias <= 5) aCaducar++;
      }
    }
    expect(aCaducar, greaterThanOrEqualTo(3), reason: 'lotes a caducar nos próximos 5 dias');
    final abaixo = [
      for (final MapEntry(key: nome, value: p) in produtos.entries)
        if (p['stock_minimo'] case final num minimo when (total[nome] ?? 0) < minimo) nome,
    ];
    expect(abaixo.length, greaterThanOrEqualTo(3), reason: 'produtos abaixo do stock mínimo');
  });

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
