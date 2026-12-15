# Importar o catálogo a partir de Excel — desenho

Data: 2026-12-15. Aprovado pelo utilizador ("concordo, importa tudo, avança com isso").

## Intenção

Pôr uma instituição a funcionar depressa: em vez de escrever o catálogo na app produto a
produto, a Administração preenche uma folha de Excel (armazéns, produtos, pratos e menus) e
importa-a de uma vez. O utilizador quer também uma **estrutura tipo** (modelo) e um ficheiro
com **dados de teste** (produtos, menus, armazéns) para experimentar.

## Objetivos

- Um modelo `.xlsx` com instruções e as folhas **Armazéns**, **Produtos**, **Pratos**,
  **Menus**; colunas com valores fixos têm lista para escolher.
- Na app, *Definições → Importar de Excel* (só Administração): **Descarregar modelo** e
  **Escolher ficheiro**.
- Antes de gravar, um **resumo**: quantos se criam e quantos se atualizam por folha, e a
  lista de erros com folha e linha ("Produtos, linha 7: a unidade «kgs» não existe").
- **Importar** grava tudo numa só transação: entra tudo ou nada. Com erros, o botão
  Importar fica desligado.
- Nomes que já existem são **atualizados**, nunca duplicados; a importação **nunca apaga
  nem desativa** nada.
- Funciona na app instalada (Android/iOS) e na versão web.
- Um ficheiro de **dados de teste** preenchido com um lar típico: 3 armazéns, cerca de 40
  produtos com embalagens e alergénios, 12 pratos com ficha técnica e 4 menus (Normal,
  Dieta mole, Sem lactose, Diabético). Enviado ao utilizador e guardado no repositório.

## Não-objetivos

- Stock inicial, lotes, preços ou receções (o stock entra pelas receções e contagens).
- Exportar o catálogo para Excel.
- Importar pessoas/convites ou definições da instituição.
- Ficheiros `.xls` antigos ou CSV (só `.xlsx`).

## Anti-objetivos (falha mesmo que "funcione")

- Importar metade de um ficheiro com erros e deixar o catálogo a meio.
- Criar duplicados ("Arroz" e "arroz") ou apagar/desativar o que não está no ficheiro.
- Alguém da Cozinha conseguir importar (por exemplo pela API).
- Mudar a unidade base de um produto que já tem movimentos (regra D2.14).
- Mensagens de erro técnicas ou em inglês.

## Abordagens consideradas

- **A. Só produtos**: mais simples; menus e armazéns continuariam na app. Recusada pelo
  utilizador — quer importar tudo.
- **B. Tudo num ficheiro com 4 folhas** (armazéns, produtos, pratos, menus). **Escolhida.**
  As folhas que não se querem usar podem ficar vazias.

## Como funciona

### O ficheiro (folhas e colunas)

Primeira linha de cada folha = cabeçalhos (procurados pelo nome, sem acentos nem
maiúsculas; a ordem das colunas pode mudar). Linhas totalmente vazias ignoram-se.

- **Instruções** — texto; não é lida.
- **Armazéns**: `Nome`.
- **Produtos**: `Nome`, `Categoria`, `Unidade` (kg, L, un), `Stock mínimo`,
  `Alergénios` (nomes separados por vírgula, ex.: "Glúten, Leite"), `Embalagem`,
  `Unidades por embalagem`. Para um produto com mais de uma embalagem, repete-se o nome
  numa linha nova só com `Embalagem` e `Unidades por embalagem` (as outras colunas dessa
  linha ficam vazias ou iguais).
- **Pratos**: uma linha por ingrediente: `Prato`, `Tipo` (Sopa, Prato, Sobremesa, Outro),
  `Produto`, `Quantidade por pessoa`, `Unidade` (g, kg, ml, L, un). O tipo basta na
  primeira linha do prato.
- **Menus**: `Menu`, `Prato`, uma linha por prato, pela ordem em que aparecem no menu.

Os produtos usados em Pratos e os pratos usados em Menus podem vir no mesmo ficheiro ou já
existir na instituição (procurados pelo nome, sem distinguir maiúsculas).

### Regras de atualização

- **Armazém** que já existe: nada muda.
- **Produto** que já existe: categoria, stock mínimo e alergénios passam a ser os do
  ficheiro; embalagens do ficheiro acrescentam-se ou atualizam o fator (pela designação);
  as que não estão no ficheiro ficam como estão. Unidade diferente da atual: erro se o
  produto já tiver movimentos, senão muda.
- **Prato** que já existe: o tipo e a ficha técnica passam a ser os do ficheiro.
- **Menu** que já existe: a lista de pratos passa a ser a do ficheiro.
- Um produto/prato/menu desativado que aparece no ficheiro é atualizado mas continua
  desativado (decisão do construtor; ativar é na app).

### Arquitetura (decidida pelo construtor)

- A app lê o `.xlsx` com o pacote Dart `excel` (funciona na web e no telemóvel), valida
  o formato de cada linha (números, unidades, tipos, alergénios conhecidos, obrigatórios) e
  monta um JSON com as quatro listas, cada linha com o seu número de linha.
- O servidor tem uma função `importar_catalogo(p_dados jsonb, p_gravar boolean)`,
  `security definer`, só Administração (`exigir_administracao()`), que valida as
  referências (produto ou prato inexistente, unidade incompatível, nomes repetidos no
  ficheiro, unidade de produto com movimentos) e devolve o resumo
  `{armazens: {criar, atualizar}, produtos: …, pratos: …, menus: …, erros: [{folha, linha,
  mensagem}]}`. Com `p_gravar = false` (pré-visualização) não grava nada; com `true` grava
  tudo numa transação e recusa (sem gravar) se houver erros. A mesma validação serve aos
  dois modos.
- O modelo vazio é um ficheiro `.xlsx` gerado por um script (Python `openpyxl`, que suporta
  listas de validação) e incluído na app como recurso; "Descarregar modelo" partilha-o
  (telemóvel) ou descarrega-o (web). O mesmo script gera o ficheiro de dados de teste.
- Limites: ficheiro até 5 MB e 3000 linhas no total; acima disso, mensagem clara.

## Restrições

- Regras do projeto: português `snake_case` na base, UI em pt-PT, RLS, `security definer`
  com `search_path = ''`, nada executável por `anon`, revokes/grants explícitos, migração
  nova, pgTAP primeiro, decisões de pormenor no `DECISOES.md` (secção nova "Importar de
  Excel", DE.n).
- Versões instaladas da app continuam a funcionar.
- Enviar prints ao utilizador à medida que a UI fica pronta.

## Deixado ao construtor

- Nomes exatos de ficheiros, classes e mensagens de erro.
- Se a função do servidor reutiliza `guardar_produto`/`guardar_prato`/`guardar_menu` ou
  escreve diretamente nas tabelas.
- Aspeto do ecrã de resumo (mais erros do que cabem: mostrar os primeiros e o total).
- Conteúdo concreto dos dados de teste (produtos e quantidades realistas para um lar).
