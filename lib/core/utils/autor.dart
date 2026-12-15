/// Nome a mostrar no histórico para quem registou algo.
String nomeDoAutor(Map<String, dynamic>? autor) {
  if (autor?['apagada'] == true) return 'Conta apagada';
  final nome = (autor?['nome'] as String?)?.trim() ?? '';
  return nome.isEmpty ? 'Antigo membro' : nome;
}
