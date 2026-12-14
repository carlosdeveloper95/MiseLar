import 'package:flutter_test/flutter_test.dart';
import 'package:stocklar/core/versao/versao_app.dart';

void main() {
  test('texto da versão', () {
    expect(textoVersao('0.1.0', '12'), 'Versão 0.1.0 (12)');
    expect(textoVersao('0.1.0', ''), 'Versão 0.1.0');
    expect(textoVersao('0.1.0', '0.1.0'), 'Versão 0.1.0');
  });
}
