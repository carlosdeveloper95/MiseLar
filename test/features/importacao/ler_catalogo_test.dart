import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/importacao/domain/catalogo_lido.dart';
import 'package:stocklar/features/importacao/domain/ler_catalogo.dart';

/// Cria um .xlsx em memória: folha → linhas (a primeira é o cabeçalho).
Uint8List xlsx(Map<String, List<List<Object?>>> folhas) {
  final excel = Excel.createExcel();
  final original = excel.getDefaultSheet();
  for (final MapEntry(key: nome, value: linhas) in folhas.entries) {
    final folha = excel[nome];
    for (final linha in linhas) {
      folha.appendRow([
        for (final v in linha)
          switch (v) {
            null => null,
            int() => IntCellValue(v),
            double() => DoubleCellValue(v),
            CellValue() => v,
            _ => TextCellValue('$v'),
          },
      ]);
    }
  }
  if (original != null && !folhas.containsKey(original)) excel.delete(original);
  return Uint8List.fromList(excel.encode()!);
}

const _cabProdutos = ['Nome', 'Categoria', 'Unidade', 'Stock mínimo', 'Alergénios', 'Embalagem', 'Unidades por embalagem'];
const _cabPratos = ['Prato', 'Tipo', 'Produto', 'Quantidade por pessoa', 'Unidade'];

List<String> mensagens(CatalogoLido c) => [for (final e in c.erros) '${e.folha}|${e.linha}|${e.mensagem}'];

/// O mesmo .xlsx com os destinos das folhas em caminho absoluto («/xl/worksheets/…»),
/// como os escrevem algumas ferramentas (openpyxl, por exemplo). É OOXML válido.
Uint8List comDestinosAbsolutos(Uint8List bytes) {
  final origem = ZipDecoder().decodeBytes(bytes);
  final destino = Archive();
  for (final f in origem.files) {
    var conteudo = f.content as List<int>;
    if (f.name == 'xl/_rels/workbook.xml.rels') {
      final texto = String.fromCharCodes(conteudo).replaceAll('Target="worksheets/', 'Target="/xl/worksheets/');
      expect(texto, contains('Target="/xl/worksheets/'));
      conteudo = texto.codeUnits;
    }
    destino.addFile(ArchiveFile(f.name, conteudo.length, conteudo));
  }
  return Uint8List.fromList(ZipEncoder().encode(destino)!);
}

void main() {
  test('lê ficheiros com os destinos das folhas em caminho absoluto', () {
    final c = lerCatalogo(comDestinosAbsolutos(xlsx({
      'Armazéns': [
        ['Nome'],
        ['Despensa'],
      ],
    })));
    expect(mensagens(c), isEmpty);
    expect(c.dados['armazens'], [
      {'nome': 'Despensa', 'linha': 2},
    ]);
  });

  test('lê as quatro folhas e agrupa linhas repetidas', () {
    final c = lerCatalogo(xlsx({
      'Instruções': [
        ['Isto não se lê'],
      ],
      'Armazéns': [
        ['Nome'],
        ['Câmara frigorífica'],
      ],
      'Produtos': [
        _cabProdutos,
        ['Arroz', 'Mercearia', 'kg', 10, 'Glúten', 'Pacote 1 kg', 1],
        ['Arroz', null, null, null, null, 'Saco 5 kg', 5],
        ['Leite', 'Laticínios', 'L', null, 'Leite', null, null],
      ],
      'Pratos': [
        _cabPratos,
        ['Arroz doce', 'Sobremesa', 'Arroz', 80, 'g'],
        ['Arroz doce', null, 'Leite', 150, 'ml'],
        ['Arroz doce', null, 'Açúcar', 20, 'g'],
      ],
      'Menus': [
        ['Menu', 'Prato'],
        ['Normal', 'Arroz doce'],
      ],
    }));

    expect(c.erros, isEmpty);
    expect(c.dados['armazens'], [
      {'linha': 2, 'nome': 'Câmara frigorífica'},
    ]);
    final produtos = c.dados['produtos'] as List;
    expect(produtos, hasLength(2));
    expect(produtos.first, {
      'linha': 2,
      'nome': 'Arroz',
      'categoria': 'Mercearia',
      'unidade': 'kg',
      'stock_minimo': 10,
      'alergenios': ['gluten'],
      'embalagens': [
        {'linha': 2, 'designacao': 'Pacote 1 kg', 'fator': 1},
        {'linha': 3, 'designacao': 'Saco 5 kg', 'fator': 5},
      ],
    });
    final pratos = c.dados['pratos'] as List;
    expect(pratos, hasLength(1));
    expect(pratos.first['tipo'], 'sobremesa');
    expect((pratos.first['ingredientes'] as List).map((i) => i['produto']), ['Arroz', 'Leite', 'Açúcar']);
    expect(c.dados['menus'], [
      {
        'linha': 2,
        'nome': 'Normal',
        'pratos': [
          {'linha': 2, 'prato': 'Arroz doce'},
        ],
      },
    ]);
    expect(c.linhas, 8);
    expect(c.vazio, isFalse);
  });

  test('números com vírgula, ponto ou do Excel', () {
    final c = lerCatalogo(xlsx({
      'Pratos': [
        _cabPratos,
        ['Sopa', 'Sopa', 'Cenoura', '0,08', 'kg'],
        ['Sopa', null, 'Batata', 0.08, 'kg'],
        ['Sopa', null, 'Água', '80', 'ml'],
      ],
    }));
    expect(c.erros, isEmpty);
    final ingredientes = (c.dados['pratos'] as List).first['ingredientes'] as List;
    expect(ingredientes.map((i) => i['quantidade']), [0.08, 0.08, 80]);
  });

  test('cabeçalhos com maiúsculas, acentos e espaços, por outra ordem', () {
    final c = lerCatalogo(xlsx({
      'PRODUTOS': [
        ['ALERGENIOS ', ' unidade', 'Stock minimo', 'NOME'],
        ['Leite', 'l', '5', 'Leite meio-gordo'],
      ],
    }));
    expect(c.erros, isEmpty);
    final p = (c.dados['produtos'] as List).single;
    expect(p['nome'], 'Leite meio-gordo');
    expect(p['unidade'], 'L');
    expect(p['stock_minimo'], 5);
    expect(p['alergenios'], ['leite']);
  });

  test('alergénios pelo nome', () {
    final c = lerCatalogo(xlsx({
      'Produtos': [
        _cabProdutos,
        ['Bolo', null, 'un', null, 'Glúten; leite, OVOS', null, null],
        ['Noz', null, 'kg', null, 'Nozes', null, null],
      ],
    }));
    expect((c.dados['produtos'] as List).first['alergenios'], ['gluten', 'leite', 'ovos']);
    expect(mensagens(c), ['Produtos|3|O alergénio «Nozes» não existe.']);
  });

  test('erros de formato com folha e linha', () {
    final c = lerCatalogo(xlsx({
      'Armazéns': [
        ['Nome'],
        ['Despensa'],
        ['despensa'],
      ],
      'Produtos': [
        _cabProdutos,
        ['Arroz', null, 'kgs', null, null, null, null],
        [null, 'Mercearia', 'kg', null, null, null, null],
        ['Massa', null, 'kg', null, null, null, null],
        ['Massa', null, 'un', null, null, 'Caixa', 10],
      ],
      'Pratos': [
        _cabPratos,
        ['Entrada fria', 'Entrada', 'Massa', 50, 'g'],
        ['Sopa', 'Sopa', 'Massa', 'muito', 'g'],
      ],
    }));
    expect(mensagens(c), [
      'Armazéns|3|O armazém «despensa» está repetido.',
      'Produtos|2|A unidade «kgs» não existe. Use kg, L ou un.',
      'Produtos|3|Falta o nome.',
      'Produtos|5|O produto «Massa» aparece com unidades diferentes.',
      'Pratos|2|O tipo «Entrada» não existe. Use Sopa, Prato, Sobremesa ou Outro.',
      'Pratos|3|Quantidade inválida.',
    ]);
  });

  test('ficheiro que não é xlsx', () {
    final c = lerCatalogo(Uint8List.fromList('%PDF-1.4 isto não é um Excel'.codeUnits));
    expect(mensagens(c), ['Ficheiro|0|O ficheiro não é um Excel (.xlsx) válido.']);
    expect(c.erros.single.toString(), 'O ficheiro não é um Excel (.xlsx) válido.');
  });

  test('ficheiro com mais de 5 MB', () {
    final c = lerCatalogo(Uint8List(5 * 1024 * 1024 + 1));
    expect(mensagens(c), ['Ficheiro|0|O ficheiro tem mais de 5 MB.']);
  });

  test('mais de 3000 linhas', () {
    final c = lerCatalogo(xlsx({
      'Armazéns': [
        ['Nome'],
        for (var i = 0; i < 3001; i++) ['A$i'],
      ],
    }));
    expect(mensagens(c), ['Ficheiro|0|O ficheiro tem demasiadas linhas (máximo 3000).']);
  });

  test('linhas vazias ignoram-se; sem folhas conhecidas fica vazio', () {
    final c = lerCatalogo(xlsx({
      'Armazéns': [
        ['Nome'],
        [null],
        ['Despensa'],
        ['  '],
      ],
    }));
    expect(c.erros, isEmpty);
    expect(c.dados['armazens'], [
      {'linha': 3, 'nome': 'Despensa'},
    ]);

    final vazio = lerCatalogo(xlsx({
      'Outra': [
        ['x'],
      ],
    }));
    expect(vazio.erros, isEmpty);
    expect(vazio.vazio, isTrue);
  });

  test('colunas opcionais que não estão na folha não vão no JSON (o servidor mantém o valor)', () {
    final c = lerCatalogo(xlsx({
      'Produtos': [
        ['Nome', 'Unidade', 'Embalagem', 'Unidades por embalagem'],
        ['Arroz', 'kg', 'Saco 5 kg', 5],
      ],
    }));
    expect(mensagens(c), isEmpty);
    final produto = (c.dados['produtos'] as List).single as Map<String, dynamic>;
    expect(produto.keys, isNot(contains('categoria')));
    expect(produto.keys, isNot(contains('stock_minimo')));
    expect(produto.keys, isNot(contains('alergenios')));
    expect(produto['embalagens'], [
      {'linha': 2, 'designacao': 'Saco 5 kg', 'fator': 5},
    ]);
  });

  test('células com fórmulas ou erros do Excel dão uma mensagem clara', () {
    final c = lerCatalogo(xlsx({
      'Produtos': [
        _cabProdutos,
        ['Arroz', 'Mercearia', 'kg', FormulaCellValue('5*2'), null, null, null],
        ['#REF!', 'Mercearia', 'kg', null, null, null, null],
        ['Leite', 'Laticínios', 'L', null, null, null, null],
      ],
    }));
    expect(mensagens(c), [
      'Produtos|2|A coluna «Stock mínimo» tem uma fórmula. Escreva só o valor (copiar e colar valores).',
      'Produtos|3|A coluna «Nome» tem um erro do Excel (#REF!).',
    ]);
    expect([for (final p in c.dados['produtos'] as List) p['nome']], ['Leite']);
  });

  test('alergénios: célula vazia mantém os atuais; «Nenhum» tira-os', () {
    final c = lerCatalogo(xlsx({
      'Produtos': [
        _cabProdutos,
        ['Arroz', null, 'kg', null, null, null, null],
        ['Água', null, 'L', null, 'Nenhum', null, null],
        ['Sal', null, 'kg', null, ' nenhum ', null, null],
        ['Bolo', null, 'un', null, 'Nenhum, Leite', null, null],
      ],
    }));
    final produtos = {for (final p in c.dados['produtos'] as List) p['nome']: p};
    expect(produtos['Arroz']!.keys, isNot(contains('alergenios')));
    expect(produtos['Água']!['alergenios'], isEmpty);
    expect(produtos['Sal']!['alergenios'], isEmpty);
    expect(mensagens(c), ['Produtos|5|Escreva «Nenhum» sozinho ou só os alergénios.']);
  });

  test('o erro mostra a folha e a linha', () {
    expect(const ErroImportacao('Pratos', 5, 'Quantidade inválida.').toString(), 'Pratos, linha 5: Quantidade inválida.');
    expect(ErroImportacao.fromJson({'folha': 'Menus', 'linha': 2, 'mensagem': 'x'}).toString(), 'Menus, linha 2: x');
  });
}
