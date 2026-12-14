import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/custos/domain/custos.dart';
import 'package:stocklar/features/refeicoes/domain/refeicao.dart';

Decimal d(String s) => Decimal.parse(s);

CustoRefeicao _c(DateTime data, TipoRefeicao r, int pessoas, String custo, {int semPreco = 0}) => CustoRefeicao(
      documentoId: '${data.day}-${r.codigo}',
      data: data,
      refeicao: r,
      armazem: 'Cozinha',
      pessoas: pessoas,
      custo: d(custo),
      consumosSemPreco: semPreco,
    );

void main() {
  final custos = [
    _c(DateTime(2026, 11, 30), TipoRefeicao.jantar, 10, '15'),
    _c(DateTime(2026, 12, 13), TipoRefeicao.lanche, 5, '0.75'),
    _c(DateTime(2026, 12, 14), TipoRefeicao.almoco, 38, '42.18', semPreco: 2),
    _c(DateTime(2026, 12, 14), TipoRefeicao.jantar, 30, '18.30'),
  ];

  test('lê uma linha de custos_refeicoes()', () {
    final c = CustoRefeicao.deMapa({
      'documento_id': 'x',
      'data': '2026-12-14',
      'refeicao': 'almoco',
      'armazem_nome': 'Cozinha',
      'pessoas': 20,
      'custo': '10.0000',
      'consumos_sem_preco': 1,
    });
    expect(c.refeicao, TipoRefeicao.almoco);
    expect(c.custo, d('10'));
    expect(c.custoPorPessoa, d('0.5'));
    expect(c.consumosSemPreco, 1);
  });

  test('custo por pessoa arredonda a cêntimos e não divide por zero', () {
    expect(custoPorPessoaDe(d('10'), 3), d('3.33'));
    expect(custoPorPessoaDe(d('2'), 3), d('0.67'));
    expect(custoPorPessoaDe(d('5'), 0), Decimal.zero);
  });

  test('por dia: soma as refeições de cada dia e divide pelas pessoas servidas', () {
    final dias = custosPorDia(custos);
    expect(dias.map((r) => r.inicio), [DateTime(2026, 11, 30), DateTime(2026, 12, 13), DateTime(2026, 12, 14)]);
    final dia14 = dias.last;
    expect(dia14.refeicoes, 2);
    expect(dia14.pessoas, 68);
    expect(dia14.custo, d('60.48'));
    expect(dia14.custoPorPessoa, d('0.89'));
    expect(dia14.consumosSemPreco, 2);
  });

  test('por mês', () {
    final meses = custosPorMes(custos);
    expect(meses.map((r) => r.inicio), [DateTime(2026, 11), DateTime(2026, 12)]);
    expect(meses.last.refeicoes, 3);
    expect(meses.last.pessoas, 73);
    expect(meses.last.custo, d('61.23'));
    expect(meses.first.custoPorPessoa, d('1.5'));
  });

  test('resumo de tudo', () {
    final r = resumirCustos(DateTime(2026, 11), custos);
    expect(r.refeicoes, 4);
    expect(r.pessoas, 83);
    expect(r.custo, d('76.23'));
    expect(r.consumosSemPreco, 2);
  });
}
