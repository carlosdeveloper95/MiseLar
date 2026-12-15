import '../../../core/utils/texto.dart';
import '../../produtos/domain/unidade.dart';
import 'fatura.dart';

const _unidades = {
  'kg': Unidade.kg,
  'kgs': Unidade.kg,
  'kilo': Unidade.kg,
  'kilos': Unidade.kg,
  'quilo': Unidade.kg,
  'quilos': Unidade.kg,
  'l': Unidade.l,
  'lt': Unidade.l,
  'lts': Unidade.l,
  'litro': Unidade.l,
  'litros': Unidade.l,
  'un': Unidade.un,
  'und': Unidade.un,
  'uni': Unidade.un,
  'unid': Unidade.un,
  'unidade': Unidade.un,
  'unidades': Unidade.un,
};

/// Nome e unidade para criar um produto a partir de uma linha da fatura.
/// Descrições só em maiúsculas passam a "Primeira maiúscula"; a unidade fica por
/// escolher quando a da fatura não é kg, L ou un (caixas, packs…).
({String nome, Unidade? unidade}) rascunhoDaFatura(LinhaFatura linha) {
  var nome = linha.descricao.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (nome.isNotEmpty && nome == nome.toUpperCase()) {
    nome = nome[0] + nome.substring(1).toLowerCase();
  }
  final chave = semAcentos((linha.unidadeFatura ?? '').trim().toLowerCase())
      .replaceAll('.', '');
  return (nome: nome, unidade: _unidades[chave]);
}
