class Instituicao {
  const Instituicao({
    required this.id,
    required this.nome,
    required this.diasAlertaValidade,
    this.armazemRececaoId,
    this.armazemDestinoTransferenciasId,
  });

  static const colunas = 'id, nome, dias_alerta_validade, armazem_rececao_id, armazem_destino_transferencias_id';

  factory Instituicao.deMapa(Map<String, dynamic> m) => Instituicao(
        id: m['id'] as String,
        nome: m['nome'] as String,
        diasAlertaValidade: m['dias_alerta_validade'] as int,
        armazemRececaoId: m['armazem_rececao_id'] as String?,
        armazemDestinoTransferenciasId: m['armazem_destino_transferencias_id'] as String?,
      );

  final String id;
  final String nome;

  /// Lotes que caducam dentro destes dias aparecem nos alertas.
  final int diasAlertaValidade;

  /// Predefinidos tal como escolhidos (null = usa o primeiro armazém ativo).
  final String? armazemRececaoId;
  final String? armazemDestinoTransferenciasId;

  @override
  bool operator ==(Object other) =>
      other is Instituicao &&
      other.id == id &&
      other.nome == nome &&
      other.diasAlertaValidade == diasAlertaValidade &&
      other.armazemRececaoId == armazemRececaoId &&
      other.armazemDestinoTransferenciasId == armazemDestinoTransferenciasId;

  @override
  int get hashCode => Object.hash(id, nome, diasAlertaValidade, armazemRececaoId, armazemDestinoTransferenciasId);
}
