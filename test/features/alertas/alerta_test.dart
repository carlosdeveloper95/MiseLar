import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stocklar/features/alertas/domain/alerta.dart';

Decimal d(String s) => Decimal.parse(s);

Alerta _alerta(TipoAlerta tipo, {String q = '2', String? lote, DateTime? validade, String? minimo}) => Alerta(
      tipo: tipo,
      produtoId: 'p',
      produtoNome: 'Frango',
      unidade: 'kg',
      armazemId: 'c',
      armazemNome: 'Cozinha',
      loteId: lote == null ? null : 'l',
      loteCodigo: lote,
      validade: validade,
      quantidade: d(q),
      minimo: minimo == null ? null : d(minimo),
    );

void main() {
  final hoje = DateTime(2026, 12, 14);
  setUpAll(() => initializeDateFormatting('pt_PT'));

  test('lê uma linha de alertas()', () {
    final a = Alerta.deMapa({
      'tipo': 'fora_validade',
      'produto_id': 'p',
      'produto_nome': 'Cenoura',
      'unidade': 'kg',
      'armazem_id': 'c',
      'armazem_nome': 'Cozinha',
      'lote_id': 'l',
      'lote_codigo': 'CE-01',
      'validade': '2026-12-13',
      'quantidade': '2.5000',
      'minimo': null,
    });
    expect(a.tipo, TipoAlerta.foraValidade);
    expect(a.quantidade, d('2.5'));
    expect(a.validade, DateTime(2026, 12, 13));
    expect(a.titulo, 'Cenoura · lote CE-01');
  });

  test('abaixo do mínimo não tem armazém nem lote', () {
    final a = Alerta.deMapa({
      'tipo': 'abaixo_minimo',
      'produto_id': 'p',
      'produto_nome': 'Arroz',
      'unidade': 'kg',
      'armazem_id': null,
      'armazem_nome': null,
      'lote_id': null,
      'lote_codigo': null,
      'validade': null,
      'quantidade': '3',
      'minimo': '10',
    });
    expect(a.titulo, 'Arroz');
    expect(a.descricao(hoje), 'Há 3 kg · mínimo 10 kg');
  });

  test('textos de cada tipo', () {
    expect(_alerta(TipoAlerta.stockNegativo, q: '-1.4').descricao(hoje),
        'Faltam 1,4 kg em Cozinha. Acerte com uma contagem.');
    expect(_alerta(TipoAlerta.foraValidade, lote: 'CE-01', validade: DateTime(2026, 12, 13)).descricao(hoje),
        'Caducou a 13/12/2026 · 2 kg em Cozinha');
    expect(_alerta(TipoAlerta.aCaducar, lote: 'IO-1', validade: DateTime(2026, 12, 18)).descricao(hoje),
        'Caduca a 18/12/2026 (daqui a 4 dias) · 2 kg em Cozinha');
  });

  test('quandoCaduca: hoje, amanhã e daqui a N dias', () {
    expect(quandoCaduca(DateTime(2026, 12, 14), hoje), 'Caduca hoje');
    expect(quandoCaduca(DateTime(2026, 12, 15), hoje), 'Caduca amanhã');
    expect(quandoCaduca(DateTime(2026, 12, 21), DateTime(2026, 12, 14, 23, 59)), 'Caduca a 21/12/2026 (daqui a 7 dias)');
    // Mudança da hora (29/03/2026 em Portugal) não engana a conta.
    expect(quandoCaduca(DateTime(2026, 3, 30), DateTime(2026, 3, 28)), 'Caduca a 30/03/2026 (daqui a 2 dias)');
  });
}
