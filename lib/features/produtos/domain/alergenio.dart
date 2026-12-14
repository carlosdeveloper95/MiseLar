/// Os 14 alergénios de declaração obrigatória (Reg. (UE) 1169/2011, anexo II),
/// pela ordem do regulamento (igual ao enum `alergenio` da base de dados).
enum Alergenio {
  gluten('gluten', 'Glúten'),
  crustaceos('crustaceos', 'Crustáceos'),
  ovos('ovos', 'Ovos'),
  peixes('peixes', 'Peixes'),
  amendoins('amendoins', 'Amendoins'),
  soja('soja', 'Soja'),
  leite('leite', 'Leite'),
  frutosCascaRija('frutos_casca_rija', 'Frutos de casca rija'),
  aipo('aipo', 'Aipo'),
  mostarda('mostarda', 'Mostarda'),
  sementesSesamo('sementes_sesamo', 'Sementes de sésamo'),
  sulfitos('sulfitos', 'Sulfitos'),
  tremoco('tremoco', 'Tremoço'),
  moluscos('moluscos', 'Moluscos');

  const Alergenio(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;

  static Alergenio daBaseDeDados(String codigo) =>
      Alergenio.values.firstWhere((a) => a.codigo == codigo, orElse: () => throw ArgumentError('Alergénio: $codigo'));

  /// Lista ordenada pela ordem do regulamento e sem repetições.
  static List<Alergenio> ordenar(Iterable<Alergenio> alergenios) {
    final conjunto = alergenios.toSet();
    return Alergenio.values.where(conjunto.contains).toList();
  }

  /// "Leite, Glúten" → texto curto para listas.
  static String descrever(Iterable<Alergenio> alergenios) =>
      ordenar(alergenios).map((a) => a.rotulo).join(', ');
}
