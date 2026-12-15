import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';

import '../../../core/utils/texto.dart';
import '../../produtos/domain/alergenio.dart';
import 'catalogo_lido.dart';

const tamanhoMaximoBytes = 5 * 1024 * 1024;
const linhasMaximas = 3000;

const _unidadesProduto = {'kg': 'kg', 'l': 'L', 'un': 'un'};
const _unidadesIngrediente = {'g': 'g', 'kg': 'kg', 'ml': 'ml', 'l': 'L', 'un': 'un'};
const _tipos = {'sopa', 'prato', 'sobremesa', 'outro'};
const _errosExcel = {
  '#NULL!',
  '#DIV/0!',
  '#VALUE!',
  '#REF!',
  '#NAME?',
  '#NUM!',
  '#N/A',
  '#GETTING_DATA',
  '#SPILL!',
  '#CALC!',
};

String _normalizar(String s) => semAcentos(s.trim().toLowerCase()).replaceAll(RegExp(r'\s+'), ' ');

/// O pacote excel só encontra as folhas quando os destinos em
/// `xl/_rels/workbook.xml.rels` são relativos («worksheets/sheet1.xml»). Algumas
/// ferramentas escrevem-nos absolutos («/xl/worksheets/sheet1.xml»), o que também é
/// válido: nesse caso reescreve-se o ficheiro de relações. Um zip ilegível segue
/// tal como veio e o erro aparece adiante.
Uint8List _destinosRelativos(Uint8List bytes) {
  const rels = 'xl/_rels/workbook.xml.rels';
  try {
    final zip = ZipDecoder().decodeBytes(bytes);
    final ficheiro = zip.findFile(rels);
    if (ficheiro == null) return bytes;
    final texto = utf8.decode(ficheiro.content as List<int>);
    if (!texto.contains('Target="/xl/')) return bytes;
    final novo = utf8.encode(texto.replaceAll('Target="/xl/', 'Target="'));
    final saida = Archive();
    for (final f in zip.files) {
      if (f.name == rels) {
        saida.addFile(ArchiveFile(rels, novo.length, novo));
      } else {
        saida.addFile(f);
      }
    }
    return Uint8List.fromList(ZipEncoder().encode(saida)!);
  } catch (_) {
    return bytes;
  }
}

/// Lê o .xlsx do catálogo. Nunca lança: problemas no ficheiro vêm em [CatalogoLido.erros].
CatalogoLido lerCatalogo(Uint8List bytes) {
  CatalogoLido soErro(String mensagem) =>
      CatalogoLido(dados: const {}, erros: [ErroImportacao('Ficheiro', 0, mensagem)], linhas: 0);

  if (bytes.length > tamanhoMaximoBytes) return soErro('O ficheiro tem mais de 5 MB.');
  final Excel excel;
  try {
    excel = Excel.decodeBytes(_destinosRelativos(bytes));
  } catch (_) {
    return soErro('O ficheiro não é um Excel (.xlsx) válido.');
  }

  final folhas = <String, _Folha>{};
  for (final MapEntry(key: nome, value: folha) in excel.tables.entries) {
    final chave = _normalizar(nome);
    if (const {'armazens', 'produtos', 'pratos', 'menus', 'stock'}.contains(chave)) {
      folhas[chave] = _Folha.de(nome, folha);
    }
  }
  final linhas = folhas.values.fold<int>(0, (s, f) => s + f.linhas.length);
  if (linhas > linhasMaximas) return soErro('O ficheiro tem demasiadas linhas (máximo 3000).');

  final leitor = _Leitor();
  for (final f in folhas.values) {
    f.tirarCelulasInvalidas(leitor.erros);
  }
  final dados = <String, dynamic>{
    'armazens': leitor.armazens(folhas['armazens']),
    'produtos': leitor.produtos(folhas['produtos']),
    'pratos': leitor.pratos(folhas['pratos']),
    'menus': leitor.menus(folhas['menus']),
    'stock': leitor.stock(folhas['stock']),
  };
  return CatalogoLido(dados: dados, erros: leitor.erros, linhas: linhas);
}

/// Uma folha: o nome a mostrar, as colunas pelo cabeçalho e as linhas com dados.
class _Folha {
  _Folha(this.nome, this.colunas, this.rotulos, this.linhas);

  factory _Folha.de(String nome, Sheet folha) {
    final rows = folha.rows;
    final colunas = <String, int>{};
    final rotulos = <int, String>{};
    if (rows.isNotEmpty) {
      for (var c = 0; c < rows.first.length; c++) {
        final t = _texto(rows.first[c]?.value);
        if (t != null) {
          colunas.putIfAbsent(_normalizar(t), () => c);
          rotulos[c] = t;
        }
      }
    }
    final linhas = <_Linha>[];
    for (var r = 1; r < rows.length; r++) {
      final valores = [for (final d in rows[r]) d?.value];
      if (valores.every((v) => _texto(v) == null)) continue;
      linhas.add(_Linha(r + 1, valores));
    }
    return _Folha(nome, colunas, rotulos, linhas);
  }

  final String nome;
  final Map<String, int> colunas;

  /// O cabeçalho de cada coluna, tal como está escrito (para as mensagens).
  final Map<int, String> rotulos;
  final List<_Linha> linhas;

  /// O pacote excel não lê o resultado das fórmulas numéricas, e os erros do Excel
  /// (#REF!, #N/A…) chegam como texto. Uma linha com uma destas células dá erro e
  /// não é lida, para não aparecerem também mensagens enganadoras sobre ela.
  void tirarCelulasInvalidas(List<ErroImportacao> erros) {
    linhas.removeWhere((l) {
      for (var c = 0; c < l.valores.length; c++) {
        final rotulo = rotulos[c];
        if (rotulo == null) continue;
        final v = l.valores[c];
        if (v is FormulaCellValue) {
          erros.add(
            ErroImportacao(
              nome,
              l.numero,
              'A coluna «$rotulo» tem uma fórmula. Escreva só o valor (copiar e colar valores).',
            ),
          );
          return true;
        }
        final t = _texto(v);
        if (t != null && _errosExcel.contains(t.toUpperCase())) {
          erros.add(ErroImportacao(nome, l.numero, 'A coluna «$rotulo» tem um erro do Excel ($t).'));
          return true;
        }
      }
      return false;
    });
  }

  CellValue? valor(_Linha l, String coluna) {
    final c = colunas[coluna];
    return c == null || c >= l.valores.length ? null : l.valores[c];
  }

  String? texto(_Linha l, String coluna) => _texto(valor(l, coluna));
}

class _Linha {
  _Linha(this.numero, this.valores);
  final int numero;
  final List<CellValue?> valores;
}

String? _texto(CellValue? v) {
  final t = switch (v) {
    null => null,
    TextCellValue() => v.value.toString(),
    IntCellValue() => '${v.value}',
    DoubleCellValue() => '${v.value}',
    DateCellValue() => _isoData(v.year, v.month, v.day),
    DateTimeCellValue() => _isoData(v.year, v.month, v.day),
    _ => v.toString(),
  };
  final limpo = t?.trim();
  return limpo == null || limpo.isEmpty ? null : limpo;
}

String _isoData(int ano, int mes, int dia) =>
    '${ano.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}-${dia.toString().padLeft(2, '0')}';

/// Data de uma célula em `aaaa-mm-dd`: data do Excel, `dd/mm/aaaa` ou `aaaa-mm-dd`.
/// `null` se estiver vazia. Lança [FormatException] se não for uma data que exista.
String? _data(CellValue? v) {
  switch (v) {
    case DateCellValue():
      return _isoData(v.year, v.month, v.day);
    case DateTimeCellValue():
      return _isoData(v.year, v.month, v.day);
    default:
      final t = _texto(v);
      if (t == null) return null;
      final int ano, mes, dia;
      if (RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$').firstMatch(t) case final m?) {
        (dia, mes, ano) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      } else if (RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t) case final m?) {
        (ano, mes, dia) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      } else {
        throw const FormatException();
      }
      final d = DateTime.utc(ano, mes, dia);
      if (d.year != ano || d.month != mes || d.day != dia) throw const FormatException();
      return _isoData(ano, mes, dia);
  }
}

/// Número de uma célula: do Excel, ou texto com vírgula ou ponto. `null` se estiver vazia.
/// Lança [FormatException] se não for um número.
num? _numero(CellValue? v) {
  switch (v) {
    case IntCellValue():
      return v.value;
    case DoubleCellValue():
      return v.value;
    default:
      final t = _texto(v);
      if (t == null) return null;
      final s = t.replaceAll(' ', '').replaceAll(',', '.');
      if (RegExp(r'^-?\d+$').hasMatch(s)) return int.parse(s);
      final d = double.tryParse(s);
      if (d == null || !d.isFinite) throw const FormatException();
      return d;
  }
}

class _Leitor {
  final erros = <ErroImportacao>[];

  void _erro(_Folha f, int linha, String mensagem) => erros.add(ErroImportacao(f.nome, linha, mensagem));

  bool _temColunas(_Folha? f, List<(String, String)> obrigatorias) {
    if (f == null || f.linhas.isEmpty) return false;
    var ok = true;
    for (final (chave, rotulo) in obrigatorias) {
      if (!f.colunas.containsKey(chave)) {
        _erro(f, 1, 'Falta a coluna «$rotulo».');
        ok = false;
      }
    }
    return ok;
  }

  List<Map<String, dynamic>> armazens(_Folha? f) {
    final lista = <Map<String, dynamic>>[];
    if (!_temColunas(f, [('nome', 'Nome')])) return lista;
    final vistos = <String>{};
    for (final l in f!.linhas) {
      final nome = f.texto(l, 'nome');
      if (nome == null) {
        _erro(f, l.numero, 'Falta o nome.');
      } else if (!vistos.add(_normalizar(nome))) {
        _erro(f, l.numero, 'O armazém «$nome» está repetido.');
      } else {
        lista.add({'linha': l.numero, 'nome': nome});
      }
    }
    return lista;
  }

  List<Map<String, dynamic>> produtos(_Folha? f) {
    final porNome = <String, Map<String, dynamic>>{};
    if (!_temColunas(f, [('nome', 'Nome'), ('unidade', 'Unidade')])) return [];
    for (final l in f!.linhas) {
      final nome = f.texto(l, 'nome');
      if (nome == null) {
        _erro(f, l.numero, 'Falta o nome.');
        continue;
      }
      final textoUnidade = f.texto(l, 'unidade');
      final unidade = textoUnidade == null ? null : _unidadesProduto[_normalizar(textoUnidade)];
      if (textoUnidade != null && unidade == null) {
        _erro(f, l.numero, 'A unidade «$textoUnidade» não existe. Use kg, L ou un.');
        continue;
      }

      var produto = porNome[_normalizar(nome)];
      if (produto == null) {
        if (unidade == null) {
          _erro(f, l.numero, 'Falta a unidade.');
          continue;
        }
        final num? minimo;
        try {
          minimo = _numero(f.valor(l, 'stock minimo'));
        } on FormatException {
          _erro(f, l.numero, 'Stock mínimo inválido.');
          continue;
        }
        if (minimo != null && minimo < 0) {
          _erro(f, l.numero, 'O stock mínimo não pode ser negativo.');
          continue;
        }
        // Célula vazia (ou coluna ausente): o produto que já existe mantém os alergénios.
        final textoAlergenios = f.texto(l, 'alergenios');
        List<String>? alergenios;
        if (textoAlergenios != null) {
          alergenios = _alergenios(f, l, textoAlergenios);
          if (alergenios == null) continue;
        }
        // Uma coluna opcional que não está na folha não vai no JSON: num produto que
        // já existe, o servidor mantém o valor atual (não o apaga).
        produto = {
          'linha': l.numero,
          'nome': nome,
          if (f.colunas.containsKey('categoria')) 'categoria': f.texto(l, 'categoria'),
          'unidade': unidade,
          if (f.colunas.containsKey('stock minimo')) 'stock_minimo': minimo,
          'alergenios': ?alergenios,
          'embalagens': <Map<String, dynamic>>[],
        };
        porNome[_normalizar(nome)] = produto;
      } else if (unidade != null && unidade != produto['unidade']) {
        _erro(f, l.numero, 'O produto «$nome» aparece com unidades diferentes.');
        continue;
      }

      final embalagem = f.texto(l, 'embalagem');
      final num? fator;
      try {
        fator = _numero(f.valor(l, 'unidades por embalagem'));
      } on FormatException {
        _erro(f, l.numero, 'Unidades por embalagem inválidas.');
        continue;
      }
      if (embalagem == null && fator != null) {
        _erro(f, l.numero, 'Falta o nome da embalagem.');
      } else if (embalagem != null && (fator == null || fator <= 0)) {
        _erro(f, l.numero, 'Indique quantas unidades tem a embalagem «$embalagem».');
      } else if (embalagem != null) {
        (produto['embalagens'] as List).add({'linha': l.numero, 'designacao': embalagem, 'fator': fator});
      }
    }
    return porNome.values.toList();
  }

  /// Os códigos dos alergénios escritos na célula; «Nenhum» dá a lista vazia.
  /// `null` se houver um erro (já registado).
  List<String>? _alergenios(_Folha f, _Linha l, String texto) {
    final partes = [for (final p in texto.split(RegExp('[,;]'))) if (p.trim().isNotEmpty) p.trim()];
    if (partes.any((p) => _normalizar(p) == 'nenhum')) {
      if (partes.length == 1) return const [];
      _erro(f, l.numero, 'Escreva «Nenhum» sozinho ou só os alergénios.');
      return null;
    }
    final codigos = <String>[];
    for (final parte in partes) {
      final p = parte.trim();
      if (p.isEmpty) continue;
      final chave = _normalizar(p);
      final a = Alergenio.values.where((a) => _normalizar(a.rotulo) == chave || a.codigo == chave).firstOrNull;
      if (a == null) {
        _erro(f, l.numero, 'O alergénio «$p» não existe.');
        return null;
      }
      if (!codigos.contains(a.codigo)) codigos.add(a.codigo);
    }
    return codigos;
  }

  List<Map<String, dynamic>> pratos(_Folha? f) {
    final porNome = <String, Map<String, dynamic>>{};
    if (!_temColunas(f, [
      ('prato', 'Prato'),
      ('produto', 'Produto'),
      ('quantidade por pessoa', 'Quantidade por pessoa'),
    ])) {
      return [];
    }
    for (final l in f!.linhas) {
      final nome = f.texto(l, 'prato');
      if (nome == null) {
        _erro(f, l.numero, 'Falta o nome do prato.');
        continue;
      }
      final textoTipo = f.texto(l, 'tipo');
      final tipo = textoTipo == null ? null : _normalizar(textoTipo);
      if (tipo != null && !_tipos.contains(tipo)) {
        _erro(f, l.numero, 'O tipo «$textoTipo» não existe. Use Sopa, Prato, Sobremesa ou Outro.');
        continue;
      }
      final prato = porNome.putIfAbsent(
        _normalizar(nome),
        () => {'linha': l.numero, 'nome': nome, 'tipo': null, 'ingredientes': <Map<String, dynamic>>[]},
      );
      if (tipo != null) prato['tipo'] ??= tipo;

      final produto = f.texto(l, 'produto');
      if (produto == null) {
        _erro(f, l.numero, 'Falta o produto.');
        continue;
      }
      final num? quantidade;
      try {
        quantidade = _numero(f.valor(l, 'quantidade por pessoa'));
      } on FormatException {
        _erro(f, l.numero, 'Quantidade inválida.');
        continue;
      }
      if (quantidade == null || quantidade <= 0) {
        _erro(f, l.numero, 'A quantidade por pessoa tem de ser maior do que zero.');
        continue;
      }
      final textoUnidade = f.texto(l, 'unidade');
      final unidade = textoUnidade == null ? null : _unidadesIngrediente[_normalizar(textoUnidade)];
      if (textoUnidade != null && unidade == null) {
        _erro(f, l.numero, 'A unidade «$textoUnidade» não existe. Use g, kg, ml, L ou un.');
        continue;
      }
      (prato['ingredientes'] as List).add({
        'linha': l.numero,
        'produto': produto,
        'quantidade': quantidade,
        'unidade': unidade,
      });
    }
    for (final p in porNome.values) {
      if (p['tipo'] == null) _erro(f, p['linha'] as int, 'Falta o tipo do prato «${p['nome']}».');
    }
    return porNome.values.toList();
  }

  List<Map<String, dynamic>> menus(_Folha? f) {
    final porNome = <String, Map<String, dynamic>>{};
    if (!_temColunas(f, [('menu', 'Menu'), ('prato', 'Prato')])) return [];
    for (final l in f!.linhas) {
      final nome = f.texto(l, 'menu');
      final prato = f.texto(l, 'prato');
      if (nome == null) {
        _erro(f, l.numero, 'Falta o nome do menu.');
        continue;
      }
      if (prato == null) {
        _erro(f, l.numero, 'Falta o prato.');
        continue;
      }
      final menu = porNome.putIfAbsent(
        _normalizar(nome),
        () => {'linha': l.numero, 'nome': nome, 'pratos': <Map<String, dynamic>>[]},
      );
      (menu['pratos'] as List).add({'linha': l.numero, 'prato': prato});
    }
    return porNome.values.toList();
  }

  /// Uma linha por lote. Armazém e produto são procurados pelo nome no servidor.
  List<Map<String, dynamic>> stock(_Folha? f) {
    final lista = <Map<String, dynamic>>[];
    if (!_temColunas(f, [('armazem', 'Armazém'), ('produto', 'Produto'), ('quantidade', 'Quantidade')])) {
      return lista;
    }
    for (final l in f!.linhas) {
      final armazem = f.texto(l, 'armazem');
      if (armazem == null) {
        _erro(f, l.numero, 'Falta o armazém.');
        continue;
      }
      final produto = f.texto(l, 'produto');
      if (produto == null) {
        _erro(f, l.numero, 'Falta o produto.');
        continue;
      }
      final num? quantidade;
      try {
        quantidade = _numero(f.valor(l, 'quantidade'));
      } on FormatException {
        _erro(f, l.numero, 'Quantidade inválida.');
        continue;
      }
      if (quantidade == null || quantidade <= 0) {
        _erro(f, l.numero, 'A quantidade tem de ser maior do que zero.');
        continue;
      }
      final num? preco;
      try {
        preco = _numero(f.valor(l, 'preco'));
      } on FormatException {
        _erro(f, l.numero, 'Preço inválido.');
        continue;
      }
      if (preco != null && preco < 0) {
        _erro(f, l.numero, 'O preço não pode ser negativo.');
        continue;
      }
      final String? validade;
      try {
        validade = _data(f.valor(l, 'validade'));
      } on FormatException {
        _erro(f, l.numero, 'Validade inválida. Use dd/mm/aaaa.');
        continue;
      }
      lista.add({
        'linha': l.numero,
        'armazem': armazem,
        'produto': produto,
        'quantidade': quantidade,
        'embalagem': ?f.texto(l, 'embalagem'),
        'validade': ?validade,
        'lote': ?f.texto(l, 'lote'),
        'preco': ?preco,
      });
    }
    return lista;
  }
}
