# Criar produto na leitura de faturas + Importar stock (Lar de teste) — plano

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Na receção com fatura, criar um produto a partir de uma linha "Por associar"; e importar
stock (folha **Stock**) com o mesmo ecrã de importação, com um ficheiro de Lar de teste completo.

**Architecture:** Parte 1 só na app: o formulário de produto aceita dados iniciais e devolve o
produto criado; a receção usa-o na linha amarela. Parte 2: `lerCatalogo` lê a folha Stock;
`importar_catalogo` (migração nova) valida cada linha e grava uma receção por armazém com
`registar_rececao` (origem `compra`, fornecedor `Stock inicial`); o resumo traz lotes, armazéns e
armazéns que já tinham stock.

**Tech Stack:** Flutter 3.50 (Riverpod 3, go_router, `excel`), Supabase/Postgres + pgTAP, Python
`openpyxl` para os ficheiros.

**Spec:** `docs/superpowers/specs/2026-12-15-fatura-criar-produto-design.md` e
`docs/superpowers/specs/2026-12-15-importar-stock-design.md` (estende
`2026-12-15-importar-excel-design.md`).

## Global Constraints

- UI em pt-PT; mensagens nunca técnicas nem em inglês (erros de linha passam por
  `public.mensagem_importacao`).
- Migração **nova** `security definer`, `search_path = ''`, nada para `anon`, grants explícitos.
- Versões instaladas continuam a funcionar: **não** acrescentar valores a `origem_rececao`.
- Stock importado: data de hoje, origem `compra`, fornecedor exatamente `Stock inicial`; uma
  receção por armazém; o stock **soma**, nunca substitui.
- Tudo ou nada; erros por linha `{folha: 'Stock', linha, mensagem}`; linhas de Stock contam para
  as 3000.
- Criar produto na fatura: quem pode receber (`podeReceber`); botões exatamente
  `Associar a produto`, `Criar produto`, `Tirar`.
- Verificação (`export PATH=/opt/flutter/bin:$PATH`): `supabase test db`, `flutter analyze`,
  `flutter test`. Decisões no `DECISOES.md`. Prints ao utilizador.

## Review Focus

1. Validade como data do Excel, como texto `31/12/2026` e como `2026-12-31` → a mesma data (Task 3).
2. Linha de Stock com um produto/armazém que só existe nas folhas Produtos/Armazéns do mesmo
   ficheiro → encontrado (Task 2).
3. Importar o mesmo ficheiro de stock duas vezes → a segunda pré-visualização avisa que o
   armazém já tem stock; o stock fica a dobrar, sem erro (Task 2).
4. Linha da fatura com descrição em maiúsculas e unidade `KG`/`Lt`/`UN`/`CX`/vazia → nome
   "Primeira maiúscula", unidade kg/L/un ou por escolher (Task 1).
5. Embalagem escrita com outras maiúsculas → encontrada; embalagem inexistente ou desativada →
   erro na linha (Task 2).

---

### Task 1: Criar produto a partir de uma linha da fatura

**Files:**
- Create: `lib/features/rececao/domain/produto_da_fatura.dart`
- Modify: `lib/features/produtos/presentation/ecra_produto.dart`,
  `lib/features/rececao/presentation/ecra_rececao.dart`
- Test: `test/features/rececao/produto_da_fatura_test.dart`,
  `test/features/rececao/ecra_rececao_test.dart`, `test/features/produtos/ecra_produto_test.dart`

**Interfaces:**
- Produces: `({String nome, Unidade? unidade}) rascunhoDaFatura(LinhaFatura linha)`;
  `FormularioProduto({..., String? nomeInicial, Unidade? unidadeInicial})` que, ao criar, faz
  `pop` com o `Produto` guardado (`repositorioProdutos.obter(id)`);
  `criarProdutoProvider: Provider<Future<Produto?> Function(BuildContext, {required String nome, Unidade? unidade})>`
  (por omissão abre `FormularioProduto` numa `MaterialPageRoute`).

- [ ] **Step 1: Testes.**
  - `rascunhoDaFatura`: `'ARROZ CAROLINO 1KG'`/`'KG'` → (`'Arroz carolino 1kg'`, kg);
    `'Leite UHT meio-gordo'`/`'Lt'` → (mantém o texto, L); `'IOGURTE'`/`'UN'` → un;
    `'OVOS'`/`'CX'` → unidade null; unidade null → null; espaços a mais tirados.
  - receção: a linha amarela mostra `Associar a produto`, `Criar produto`, `Tirar`
    (os testes antigos com `Escolher produto` passam a `Associar a produto`);
    `criar produto numa linha amarela` — `criarProdutoProvider` falso devolve um produto novo
    (recebe o nome e a unidade do rascunho) → a linha deixa de estar "Por associar";
    devolver null → continua amarela.
  - formulário: `com dados iniciais preenche o nome e a unidade`; `ao criar devolve o produto`.
- [ ] **Step 2:** `flutter test test/features/rececao/ test/features/produtos/` → FAIL.
- [ ] **Step 3: Implementar.** Unidades: `kg|kgs|kilo|quilo` → kg; `l|lt|lts|litro|litros` → L;
  `un|und|uni|unid|unidade|unidades` → un (comparar sem acentos nem maiúsculas). Maiúsculas: só
  se o texto não tiver minúsculas, passa a primeira letra maiúscula e o resto minúsculo.
- [ ] **Step 4:** `flutter analyze` e `flutter test` → tudo verde.
- [ ] **Step 5: Commit** "Leitura de faturas: criar produto a partir da linha".

### Task 2: Servidor — stock na importação

**Files:**
- Create: `supabase/migrations/20261215130000_importar_stock.sql`,
  `supabase/tests/database/019_importar_stock.test.sql`

**Interfaces:**
- Consumes: `importar_catalogo` de `20261215120000` (recriada com `create or replace`),
  `mensagem_importacao`, `registar_rececao(uuid, date, origem_rececao, text, jsonb, jsonb)`.
- Produces: `p_dados.stock: [{linha, armazem, produto, quantidade, embalagem?, validade?
  (aaaa-mm-dd), lote?, preco?}]`; resposta ganha
  `"stock": {"lotes": int, "armazens": int, "com_stock": [nome do armazém]}`.

- [ ] **Step 1: pgTAP** (`019`): pré-visualização com armazém e produto vindos do próprio
  ficheiro → `lotes`/`armazens` certos e nada gravado; gravar → uma receção por armazém com
  fornecedor `Stock inicial`, origem `compra`, data de hoje; lotes com validade, código e
  preço por unidade base (preço/fator); quantidade em embalagens × fator; embalagem com outras
  maiúsculas encontrada; segunda importação → `com_stock` com o nome do armazém e stock a
  dobrar; erros na linha: armazém/produto inexistente (ou "tem erros na folha …"), embalagem
  inexistente `A embalagem «X» não existe no produto «Y».`, produto desativado, quantidade ≤ 0;
  com erro nada é gravado; Cozinha recusada (42501); linhas de stock contam para as 3000.
- [ ] **Step 2:** `supabase test db` → FAIL.
- [ ] **Step 3:** Migração: secção Stock depois dos Menus. Validar cada linha (bloco próprio,
  erros por `mensagem_importacao`), juntar as válidas por armazém pela ordem do ficheiro, e só
  se não houver erros chamar `registar_rececao` por armazém (erro dele → na primeira linha
  desse armazém). `com_stock` calculado antes de gravar (armazém com movimentos de soma > 0).
- [ ] **Step 4:** `supabase migration up` e `supabase test db` → PASS.
- [ ] **Step 5: Commit** "Importar stock: função do servidor".

### Task 3: App — ler a folha Stock

**Files:** Modify `lib/features/importacao/domain/ler_catalogo.dart`; Test
`test/features/importacao/ler_catalogo_test.dart`

**Interfaces:** Produces `dados['stock']` no formato da Task 2 (validade `aaaa-mm-dd`).

- [ ] **Step 1: Testes:** lê Stock (colunas obrigatórias Armazém, Produto, Quantidade;
  vírgulas nos números); validade como `DateCellValue`, `'31/12/2026'` e `'2026-12-31'` →
  `'2026-12-31'`; `'32/13/2026'` → `Validade inválida. Use dd/mm/aaaa.`; erros `Falta o armazém.`,
  `Falta o produto.`, `Quantidade inválida.`, `A quantidade tem de ser maior do que zero.`,
  `Preço inválido.`, `O preço não pode ser negativo.`; linhas de Stock contam em `linhas`.
- [ ] **Step 2:** FAIL. **Step 3:** implementar. **Step 4:** PASS + analyze.
- [ ] **Step 5: Commit** "Importar stock: ler a folha Stock".

### Task 4: App — resumo e avisos do stock

**Files:** Modify `lib/features/importacao/domain/resumo_importacao.dart`,
`lib/features/importacao/presentation/ecra_importar.dart`; Test
`test/features/importacao/ecra_importar_test.dart`

**Interfaces:** `ResumoImportacao` ganha `({int lotes, int armazens}) stock` e
`List<String> armazensComStock` (de `stock.com_stock`).

- [ ] **Step 1: Testes:** "Stock: 87 lotes em 3 armazéns" / "Stock: 1 lote em 1 armazém"; sem
  lotes não aparece; aviso `O «Armazém Geral» já tem stock: a importação soma ao que existe.`
  com Importar ativo; depois de importar invalida também os providers de stock e alertas.
- [ ] **Step 2–4:** FAIL → implementar → PASS.
- [ ] **Step 5: Commit** "Importar stock: resumo e avisos".

### Task 5: Ficheiros, ponta a ponta e documentação

**Files:** Modify `scripts/modelo_importacao.py` (folha Stock no modelo e nos dados de teste;
instruções), `assets/modelos/modelo_importacao.xlsx`, `docs/exemplos/dados_teste_importacao.xlsx`,
`test/features/importacao/ficheiros_modelo_test.dart`, `DECISOES.md`, `TESTES_INTERNOS.md`, `README.md`.

- [ ] **Step 1: Teste dos ficheiros:** o modelo tem a folha Stock vazia; os dados de teste têm
  stock em todos os armazéns, todo o produto e armazém do Stock existe nas outras folhas, e há
  lotes com validade até 5 dias depois da geração e produtos com stock abaixo do mínimo.
- [ ] **Step 2–3:** FAIL → gerar (`python3 scripts/modelo_importacao.py`) → PASS.
- [ ] **Step 4:** servidor local: instituição nova importa o ficheiro sem erros; segunda
  importação avisa `com_stock`.
- [ ] **Step 5:** ponta a ponta no browser com prints (resumo com stock, Stock, Alertas,
  histórico "Stock inicial", receção com fatura → Criar produto) enviados ao utilizador.
- [ ] **Step 6:** documentação (DECISOES: DE.12+ e secção da fatura; TESTES_INTERNOS; README);
  `supabase test db`, `flutter analyze`, `flutter test` verdes; commit e push.
