class Instituicao {
  const Instituicao({required this.id, required this.nome, required this.diasAlertaValidade});

  factory Instituicao.deMapa(Map<String, dynamic> m) => Instituicao(
        id: m['id'] as String,
        nome: m['nome'] as String,
        diasAlertaValidade: m['dias_alerta_validade'] as int,
      );

  final String id;
  final String nome;

  /// Lotes que caducam dentro destes dias aparecem nos alertas.
  final int diasAlertaValidade;

  @override
  bool operator ==(Object other) =>
      other is Instituicao && other.id == id && other.nome == nome && other.diasAlertaValidade == diasAlertaValidade;

  @override
  int get hashCode => Object.hash(id, nome, diasAlertaValidade);
}
