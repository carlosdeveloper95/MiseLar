import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/features/rececao/data/leitor_faturas.dart';

void main() {
  test('usa a mensagem do servidor quando vem', () {
    expect(mensagemErroFatura(503, {'codigo': 'nao_configurado', 'mensagem': 'Mensagem do servidor.'}), 'Mensagem do servidor.');
  });

  test('mensagens por estado quando o servidor não manda mensagem', () {
    expect(mensagemErroFatura(401, null), 'A sessão expirou. Entre outra vez.');
    expect(mensagemErroFatura(403, null), 'Só a administração pode ler faturas.');
    expect(mensagemErroFatura(413, null), 'O ficheiro é demasiado grande (máximo 8 MB).');
    expect(mensagemErroFatura(415, null), 'Use uma fotografia ou um PDF.');
    expect(mensagemErroFatura(422, null), 'Não encontrei artigos neste documento. É uma fatura?');
    expect(mensagemErroFatura(503, 'texto'), 'A leitura de faturas ainda não está configurada.');
  });

  test('sem rede ou erro desconhecido', () {
    expect(mensagemErroFatura(0, null), 'Não foi possível ler a fatura. Tente outra vez ou preencha à mão.');
    expect(mensagemErroFatura(500, {'outra': 1}), 'Não foi possível ler a fatura. Tente outra vez ou preencha à mão.');
  });
}
