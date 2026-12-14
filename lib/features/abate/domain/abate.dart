enum MotivoAbate {
  foraValidade('fora_validade', 'Fora de validade'),
  estragado('estragado', 'Estragado'),
  outro('outro', 'Outro');

  const MotivoAbate(this.codigo, this.rotulo);

  final String codigo;
  final String rotulo;
}
