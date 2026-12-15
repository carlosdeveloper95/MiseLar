# Importar stock e um Lar de teste completo — desenho curto

**Pedido (utilizador):** "faz o ficheiro para importar stocks" e "quero que me cries um ficheiro
Excel para criar um Lar de teste com todos os dados necessários para testar tudo." Proposta
aprovada: "concordo, avança com os dois". Estende o desenho
`2026-12-15-importar-excel-design.md` (mesmo ecrã, mesmas regras de tudo ou nada).

## O que muda
- O ficheiro de importação ganha a folha **Stock**: `Armazém`, `Produto`, `Quantidade`,
  `Embalagem`, `Validade`, `Lote`, `Preço`. Uma linha = um lote.
  - `Quantidade`: em embalagens se `Embalagem` estiver preenchida, senão na unidade do
    produto (kg, L ou un).
  - `Preço`: por embalagem (ou por unidade do produto, sem embalagem); opcional.
  - `Validade` (opcional): data do Excel ou texto `dd/mm/aaaa`. `Lote` opcional (a app gera
    um código, como numa receção).
  - Armazém, produto e embalagem procurados pelo nome (no ficheiro ou já na instituição).
- Ao gravar, cria-se **uma receção por armazém**, com a data de hoje, origem **Compra** e
  fornecedor **"Stock inicial"** (no histórico: "Compra · Stock inicial"). Não se cria uma
  origem nova: as versões instaladas da app não a conheceriam.
- O resumo antes de gravar mostra "Stock: N lotes em M armazéns". Se algum armazém **já tiver
  stock**, aparece um aviso: "O «Armazém Geral» já tem stock: a importação soma ao que
  existe." O aviso não impede importar (stock **soma** sempre; nunca substitui).
- Erros por linha como nas outras folhas (produto/armazém/embalagem inexistente, quantidade,
  validade ou preço inválidos). Com algum erro, nada é gravado. As linhas de Stock contam
  para o limite de 3000.
- Só a Administração (como o resto da importação).

## Lar de teste
`docs/exemplos/dados_teste_importacao.xlsx` passa a ter também a folha Stock: lotes para os
produtos nos três armazéns, com preços (para os Custos), alguns lotes a acabar a validade
nos dias seguintes à data em que o ficheiro foi gerado e alguns produtos abaixo do stock
mínimo (para os alertas). As pessoas não entram pelo Excel (cada uma precisa de conta e email
reais): os passos ficam no `TESTES_INTERNOS.md`. As validades são fixas no ficheiro: para
alertas "a acabar" atuais, regenera-se com `python3 scripts/modelo_importacao.py`.

## Abordagens
- **Folha Stock no mesmo ficheiro e ecrã, gravada pela função de receção existente**
  (escolhida): um só ficheiro cria o Lar inteiro; lotes, preços e movimentos ficam iguais aos
  de uma receção normal.
- Origem nova "Stock inicial": mais clara no histórico, mas parte as versões instaladas.
  Rejeitada.
- Gravar como contagem (fixar a quantidade): não cria lotes com validade e preço. Rejeitada.

## Deixado ao construtor
Nomes, mensagens, formato exato do resumo e dos avisos, quantidades e datas dos dados de teste.
