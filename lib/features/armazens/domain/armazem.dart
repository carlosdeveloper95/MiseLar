class Armazem {
  const Armazem({required this.id, required this.nome, required this.ativo});

  factory Armazem.deMapa(Map<String, dynamic> m) =>
      Armazem(id: m['id'] as String, nome: m['nome'] as String, ativo: m['ativo'] as bool);

  final String id;
  final String nome;
  final bool ativo;
}

/// Armazéns predefinidos já resolvidos (com a regra do primeiro armazém ativo).
class ArmazensPredefinidos {
  const ArmazensPredefinidos({this.rececaoId, this.destinoTransferenciasId});

  final String? rececaoId;
  final String? destinoTransferenciasId;
}
