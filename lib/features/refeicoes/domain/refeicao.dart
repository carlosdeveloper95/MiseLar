import 'package:decimal/decimal.dart';

import '../../../core/utils/numeros.dart';
import '../../../core/utils/texto.dart';
import '../../produtos/domain/alergenio.dart';

enum TipoRefeicao {
  pequenoAlmoco('pequeno_almoco', 'Pequeno-almoço'),
  almoco('almoco', 'Almoço'),
  lanche('lanche', 'Lanche'),
  jantar('jantar', 'Jantar'),
  ceia('ceia', 'Ceia');

  const TipoRefeicao(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoRefeicao daBaseDeDados(String c) => TipoRefeicao.values.firstWhere((t) => t.codigo == c);

  /// A refeição que se está a registar a esta hora (regista-se depois de servir).
  static TipoRefeicao sugerida(DateTime agora) {
    final minutos = agora.hour * 60 + agora.minute;
    if (minutos < 5 * 60) return ceia;
    if (minutos < 11 * 60) return pequenoAlmoco;
    if (minutos < 15 * 60 + 30) return almoco;
    if (minutos < 18 * 60 + 30) return lanche;
    if (minutos < 21 * 60 + 30) return jantar;
    return ceia;
  }
}

/// Uma linha da refeição: menu × número de pessoas.
class LinhaRefeicao {
  const LinhaRefeicao({required this.menuId, required this.pessoas});

  final String menuId;
  final int pessoas;

  Map<String, dynamic> paraJson() => {'menu_id': menuId, 'pessoas': pessoas};
}

/// Um produto que vai sair na refeição (resultado de `previsualizar_refeicao`).
class SaidaRefeicao {
  const SaidaRefeicao({
    required this.produtoId,
    required this.produtoNome,
    required this.unidade,
    this.alergenios = const [],
    required this.quantidade,
    required this.disponivel,
    required this.falta,
    required this.foraValidade,
  });

  static const colunas = 'produto_id, produto_nome, unidade, alergenios, quantidade::text, '
      'disponivel::text, falta::text, fora_validade::text';

  factory SaidaRefeicao.deMapa(Map<String, dynamic> m) => SaidaRefeicao(
        produtoId: m['produto_id'] as String,
        produtoNome: m['produto_nome'] as String,
        unidade: m['unidade'] as String,
        alergenios: Alergenio.ordenar(
            [for (final a in (m['alergenios'] as List? ?? const [])) Alergenio.daBaseDeDados(a as String)]),
        quantidade: decimalDeJson(m['quantidade'])!,
        disponivel: decimalDeJson(m['disponivel'])!,
        falta: decimalDeJson(m['falta'])!,
        foraValidade: decimalDeJson(m['fora_validade'])!,
      );

  final String produtoId;
  final String produtoNome;
  final String unidade;
  final List<Alergenio> alergenios;

  /// Tudo em unidade base.
  final Decimal quantidade;
  final Decimal disponivel;
  final Decimal falta;

  /// Quanto sairia de lotes já fora de validade.
  final Decimal foraValidade;

  bool get emFalta => falta > Decimal.zero;
  bool get usaForaValidade => foraValidade > Decimal.zero;
}

/// Alergénios presentes na refeição (união dos ingredientes).
List<Alergenio> alergeniosDaRefeicao(List<SaidaRefeicao> saidas) =>
    Alergenio.ordenar({for (final s in saidas) ...s.alergenios});

/// Refeição já registada (histórico).
class RefeicaoRegistada {
  const RefeicaoRegistada({
    required this.documentoId,
    required this.data,
    required this.refeicao,
    required this.armazemId,
    required this.armazem,
    required this.registadaPor,
    required this.anulada,
    required this.linhas,
    required this.consumos,
  });

  /// A partir de `documentos` (tipo = refeicao).
  static const colunas = 'id, data, anulado_por_id, utilizadores(nome, email), '
      'refeicoes!inner(refeicao, armazem_id, armazens(nome), refeicao_linhas(pessoas, ordem, menus(nome))), '
      'movimentos(produto_id, quantidade::text, produtos(nome, unidade_base), lotes(codigo, validade))';

  factory RefeicaoRegistada.deMapa(Map<String, dynamic> doc) {
    final r0 = doc['refeicoes'];
    final r = (r0 is List ? r0.first : r0) as Map<String, dynamic>;
    final u = doc['utilizadores'] as Map<String, dynamic>?;
    final nome = (u?['nome'] as String?)?.trim();
    final linhas = ((r['refeicao_linhas'] as List?) ?? const []).cast<Map<String, dynamic>>().toList()
      ..sort((a, b) => (a['ordem'] as int).compareTo(b['ordem'] as int));

    final consumos = <String, ConsumoRefeicao>{};
    for (final m in (doc['movimentos'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final p = m['produtos'] as Map<String, dynamic>;
      final c = consumos.putIfAbsent(
        m['produto_id'] as String,
        () => ConsumoRefeicao(produto: p['nome'] as String, unidade: p['unidade_base'] as String),
      );
      final q = -decimalDeJson(m['quantidade'])!;
      final l = m['lotes'] as Map<String, dynamic>?;
      if (l == null) {
        c.falta += q;
      } else {
        c.lotes.add(LoteConsumido(
          codigo: l['codigo'] as String,
          validade: l['validade'] == null ? null : DateTime.parse(l['validade'] as String),
          quantidade: q,
        ));
      }
    }
    final ordenados = consumos.values.toList()
      ..sort((a, b) => semAcentos(a.produto.toLowerCase()).compareTo(semAcentos(b.produto.toLowerCase())));

    return RefeicaoRegistada(
      documentoId: doc['id'] as String,
      data: DateTime.parse(doc['data'] as String),
      refeicao: TipoRefeicao.daBaseDeDados(r['refeicao'] as String),
      armazemId: r['armazem_id'] as String,
      armazem: (r['armazens'] as Map<String, dynamic>?)?['nome'] as String? ?? '',
      registadaPor: (nome == null || nome.isEmpty) ? (u?['email'] as String? ?? '') : nome,
      anulada: doc['anulado_por_id'] != null,
      linhas: [
        for (final l in linhas)
          (menu: (l['menus'] as Map<String, dynamic>?)?['nome'] as String? ?? '', pessoas: l['pessoas'] as int),
      ],
      consumos: ordenados,
    );
  }

  final String documentoId;
  final DateTime data;
  final TipoRefeicao refeicao;
  final String armazemId;
  final String armazem;
  final String registadaPor;
  final bool anulada;
  final List<({String menu, int pessoas})> linhas;

  /// O que saiu, por produto (ordenado pelo nome).
  final List<ConsumoRefeicao> consumos;

  int get pessoas => linhas.fold(0, (s, l) => s + l.pessoas);
  bool get teveFaltas => consumos.any((c) => c.falta > Decimal.zero);
}

class ConsumoRefeicao {
  ConsumoRefeicao({required this.produto, required this.unidade});

  final String produto;
  final String unidade;
  final lotes = <LoteConsumido>[];

  /// Saiu sem lote (não havia stock).
  Decimal falta = Decimal.zero;

  Decimal get total => lotes.fold(falta, (s, l) => s + l.quantidade);
}

class LoteConsumido {
  const LoteConsumido({required this.codigo, this.validade, required this.quantidade});

  final String codigo;
  final DateTime? validade;
  final Decimal quantidade;
}
