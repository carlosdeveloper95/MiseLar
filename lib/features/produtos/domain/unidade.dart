/// Unidades base dos produtos (enum `unidade` da base de dados).
enum Unidade {
  kg('kg', 'Quilos'),
  l('L', 'Litros'),
  un('un', 'Unidades');

  const Unidade(this.codigo, this.rotulo);

  /// Valor na base de dados e símbolo mostrado.
  final String codigo;
  final String rotulo;

  static Unidade daBaseDeDados(String codigo) =>
      Unidade.values.firstWhere((u) => u.codigo == codigo, orElse: () => throw ArgumentError('Unidade: $codigo'));
}
