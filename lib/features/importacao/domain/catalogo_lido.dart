/// Um problema numa linha do ficheiro (ou no ficheiro todo, com [linha] 0).
class ErroImportacao {
  const ErroImportacao(this.folha, this.linha, this.mensagem);

  factory ErroImportacao.fromJson(Map<String, dynamic> j) =>
      ErroImportacao(j['folha'] as String? ?? '', (j['linha'] as num?)?.toInt() ?? 0, j['mensagem'] as String? ?? '');

  final String folha;
  final int linha;
  final String mensagem;

  @override
  String toString() => linha == 0 ? mensagem : '$folha, linha $linha: $mensagem';
}

/// O que se leu do ficheiro: [dados] no formato de `importar_catalogo` e os erros de formato.
class CatalogoLido {
  const CatalogoLido({required this.dados, required this.erros, required this.linhas});

  final Map<String, dynamic> dados;
  final List<ErroImportacao> erros;

  /// Linhas com dados nas quatro folhas (sem cabeçalhos nem linhas vazias).
  final int linhas;

  bool get vazio => linhas == 0;
}
