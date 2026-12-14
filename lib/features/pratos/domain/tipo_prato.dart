enum TipoPrato {
  sopa('sopa', 'Sopa'),
  prato('prato', 'Prato'),
  sobremesa('sobremesa', 'Sobremesa'),
  outro('outro', 'Outro');

  const TipoPrato(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static TipoPrato daBaseDeDados(String c) => TipoPrato.values.firstWhere((t) => t.codigo == c);
}
