/// Tira os acentos (minúsculas) para pesquisas: "Café" e "cafe" encontram-se.
String semAcentos(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString();
}

/// Pesquisa simples: sem maiúsculas nem acentos.
bool contemTermo(String texto, String pesquisa) {
  final termo = semAcentos(pesquisa.trim().toLowerCase());
  return termo.isEmpty || semAcentos(texto.toLowerCase()).contains(termo);
}
