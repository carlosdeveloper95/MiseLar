import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/produtos/domain/produto.dart';
import 'package:stocklar/features/produtos/domain/unidade.dart';
import 'package:stocklar/features/rececao/domain/fatura.dart';

Decimal d(String s) => Decimal.parse(s);

final _pacote = Embalagem(id: 'e1', designacao: 'Pacote 1 kg', fator: d('1'));
final _arroz = Produto(id: 'p1', nome: 'Arroz', unidadeBase: Unidade.kg, embalagens: [_pacote]);
final _saco = Embalagem(id: 'e2', designacao: 'Saco 5 kg', fator: d('5'));
final _batata = Produto(id: 'p2', nome: 'Batata', unidadeBase: Unidade.kg, embalagens: [_saco]);

Map<String, dynamic> _linha({
  String descricao = 'ARROZ CAROL 1KG CX10',
  Object? quantidadeFatura = 1,
  Object? totalSemIva = 10,
  Object? taxaIva = 6,
  Object? totalComIva = 10.6,
  String? produtoId = 'p1',
  String? embalagemId = 'e1',
  Object? quantidadeBase = 10,
  String confianca = 'alta',
}) =>
    {
      'codigo_artigo': 'A-12',
      'descricao': descricao,
      'quantidade_fatura': quantidadeFatura,
      'unidade_fatura': 'CX',
      'total_sem_iva': totalSemIva,
      'taxa_iva': taxaIva,
      'total_com_iva': totalComIva,
      'produto_id': produtoId,
      'embalagem_id': embalagemId,
      'quantidade_base': quantidadeBase,
      'confianca': confianca,
    };

FaturaLida _fatura(List<Map<String, dynamic>> linhas, {Object? total = 10.6}) => FaturaLida.deJson({
      'fornecedor': {'nome': 'Makro', 'nif': '503630330'},
      'numero': 'FT 2026/123',
      'data': '2026-12-10',
      'total_sem_iva': 10,
      'total_com_iva': total,
      'linhas': linhas,
    });

void main() {
  group('FaturaLida.deJson', () {
    test('lê o cabeçalho e as linhas', () {
      final f = _fatura([_linha()]);
      expect(f.fornecedorNome, 'Makro');
      expect(f.fornecedorNif, '503630330');
      expect(f.numero, 'FT 2026/123');
      expect(f.data, DateTime(2026, 12, 10));
      expect(f.totalComIva, d('10.6'));
      expect(f.linhas.single.codigoArtigo, 'A-12');
      expect(f.linhas.single.quantidadeBase, d('10'));
      expect(f.linhas.single.confiancaAlta, isTrue);
    });

    test('aceita números como texto com ponto, mas não com vírgula', () {
      final f = _fatura([_linha(totalComIva: '3.90', totalSemIva: '3,90')]);
      expect(f.linhas.single.totalComIva, d('3.9'));
      expect(f.linhas.single.totalSemIva, isNull);
    });

    test('mantém os totais negativos de um desconto; quantidades negativas ficam null', () {
      final f = _fatura([_linha(descricao: 'DESCONTO', totalSemIva: -1.89, totalComIva: -2, quantidadeFatura: -1)]);
      expect(f.linhas.single.totalSemIva, d('-1.89'));
      expect(f.linhas.single.totalComIva, d('-2'));
      expect(f.linhas.single.totalComIvaCalculado, d('-2'));
      expect(f.linhas.single.quantidadeFatura, isNull);
    });

    test('paraAssociacoes e paraRegisto', () {
      final f = _fatura([_linha()]);
      expect(f.paraAssociacoes(), {
        'fornecedor_nif': '503630330',
        'fornecedor_nome': 'Makro',
        'linhas': [
          {'codigo': 'A-12', 'descricao': 'ARROZ CAROL 1KG CX10', 'unidade': 'CX'},
        ],
      });
      expect(f.paraRegisto(), {'fornecedor_nif': '503630330', 'fornecedor_nome': 'Makro'});
    });
  });

  group('totalComIvaCalculado', () {
    test('calcula a partir do total sem IVA e da taxa', () {
      final l = _fatura([_linha(totalComIva: null, totalSemIva: 10, taxaIva: 6)]).linhas.single;
      expect(l.totalComIvaCalculado, d('10.60'));
    });
    test('usa o total com IVA quando existe', () {
      final l = _fatura([_linha(totalComIva: 12.3)]).linhas.single;
      expect(l.totalComIvaCalculado, d('12.30'));
    });
    test('sem totais dá null', () {
      final l = _fatura([_linha(totalComIva: null, totalSemIva: null)]).linhas.single;
      expect(l.totalComIvaCalculado, isNull);
    });
  });

  group('converterQuantidade', () {
    test('embalagens inteiras: quantidade em embalagens e preço por embalagem', () {
      final r = converterQuantidade(_arroz, _pacote, d('10'), d('12.00'));
      expect(r.embalagem, _pacote);
      expect(r.quantidade, d('10'));
      expect(r.preco, d('1.2'));
    });
    test('quantidade que não dá embalagens inteiras vai a granel', () {
      final r = converterQuantidade(_batata, _saco, d('7'), d('7.00'));
      expect(r.embalagem, isNull);
      expect(r.quantidade, d('7'));
      expect(r.preco, d('1'));
    });
    test('sem embalagem nem total', () {
      final r = converterQuantidade(_arroz, null, d('2.5'), null);
      expect(r.embalagem, isNull);
      expect(r.quantidade, d('2.5'));
      expect(r.preco, isNull);
    });
  });

  group('juntarFatura', () {
    test('linha com total negativo fica sempre por associar, mesmo aprendida ou sugerida', () {
      final f = _fatura([_linha(descricao: 'DESCONTO', totalComIva: -2), _linha(descricao: 'DESCONTO 2', totalComIva: -1)]);
      final ps = juntarFatura(
        f,
        [AssociacaoArtigo(produtoId: 'p1', embalagemId: 'e1', basePorUnidade: d('10')), null],
        [_arroz, _batata],
      );
      expect(ps.map((p) => p.estado), [EstadoLinhaFatura.porAssociar, EstadoLinhaFatura.porAssociar]);
      expect(ps.map((p) => p.preco), [null, null]);
    });

    test('associação aprendida: quantidade da fatura × base por unidade', () {
      final f = _fatura([_linha(quantidadeFatura: 2, totalComIva: 24, produtoId: null, confianca: 'baixa')]);
      final p = juntarFatura(f, [AssociacaoArtigo(produtoId: 'p1', embalagemId: 'e1', basePorUnidade: d('10'))], [_arroz, _batata]).single;
      expect(p.estado, EstadoLinhaFatura.aprendido);
      expect(p.produto, _arroz);
      expect(p.embalagem, _pacote);
      expect(p.quantidade, d('20'));
      expect(p.preco, d('1.2'));
    });

    test('sugestão da IA com confiança alta', () {
      final f = _fatura([_linha(quantidadeBase: 6, totalComIva: 7.2)]);
      final p = juntarFatura(f, [null], [_arroz]).single;
      expect(p.estado, EstadoLinhaFatura.sugerido);
      expect(p.produto, _arroz);
      expect(p.quantidade, d('6'));
      expect(p.preco, d('1.2'));
    });

    test('confiança baixa fica por associar', () {
      final p = juntarFatura(_fatura([_linha(confianca: 'baixa')]), [null], [_arroz]).single;
      expect(p.estado, EstadoLinhaFatura.porAssociar);
      expect(p.produto, isNull);
      expect(p.quantidade, isNull);
    });

    test('produto sugerido que não está na lista fica por associar', () {
      final p = juntarFatura(_fatura([_linha(produtoId: 'p9')]), [null], [_arroz]).single;
      expect(p.estado, EstadoLinhaFatura.porAssociar);
    });

    test('a associação aprendida ganha à sugestão da IA', () {
      final f = _fatura([_linha(produtoId: 'p1', quantidadeFatura: 1)]);
      final p = juntarFatura(f, [AssociacaoArtigo(produtoId: 'p2', embalagemId: 'e2', basePorUnidade: d('5'))], [_arroz, _batata]).single;
      expect(p.estado, EstadoLinhaFatura.aprendido);
      expect(p.produto, _batata);
      expect(p.embalagem, _saco);
      expect(p.quantidade, d('1'));
    });

    test('associação de produto fora da lista cai para a regra da IA', () {
      final f = _fatura([_linha()]);
      final p = juntarFatura(f, [AssociacaoArtigo(produtoId: 'p9', basePorUnidade: d('1'))], [_arroz]).single;
      expect(p.estado, EstadoLinhaFatura.sugerido);
      expect(p.produto, _arroz);
    });

    test('produto desativado não é usado', () {
      final inativo = Produto(id: 'p1', nome: 'Arroz', unidadeBase: Unidade.kg, ativo: false, embalagens: [_pacote]);
      final p = juntarFatura(_fatura([_linha()]), [null], [inativo]).single;
      expect(p.estado, EstadoLinhaFatura.porAssociar);
    });
  });

  group('diferencaTotais', () {
    final linhas = [_linha(totalComIva: 10.6), _linha(totalComIva: 5.3)];
    test('totais que batem não dão aviso', () {
      expect(diferencaTotais(_fatura(linhas, total: 15.9)), isNull);
    });
    test('diferença acima de 0,50 € dá aviso', () {
      expect(diferencaTotais(_fatura(linhas, total: 17)), d('1.1'));
    });
    test('os descontos (negativos) entram na soma', () {
      expect(diferencaTotais(_fatura([...linhas, _linha(descricao: 'DESCONTO', totalComIva: -2)], total: 13.9)), isNull);
    });
    test('sem total da fatura não há aviso', () {
      expect(diferencaTotais(_fatura(linhas, total: null)), isNull);
    });
  });
}
