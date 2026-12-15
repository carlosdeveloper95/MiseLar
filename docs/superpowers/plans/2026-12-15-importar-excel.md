# Importar o catálogo de Excel — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Administração importa armazéns, produtos, pratos e menus de um `.xlsx`, vê um
resumo com erros por linha antes de gravar, e grava tudo ou nada; há um modelo vazio na app
e um ficheiro de dados de teste.

**Architecture:** A app lê o `.xlsx` (pacote `excel`), valida o formato e monta um JSON com
o número de linha de cada entrada. Uma função do servidor `importar_catalogo(p_dados,
p_gravar)` valida as referências, reutiliza `guardar_produto`/`guardar_prato`/`guardar_menu`
e devolve o resumo; em pré-visualização (ou com erros) desfaz tudo. O modelo e os dados de
teste são gerados por um script Python (`openpyxl`).

**Tech Stack:** Flutter 3.50 (Riverpod 3, go_router, file_picker, share_plus, `excel` novo),
Supabase/Postgres com pgTAP, Python 3 + openpyxl (só para gerar os ficheiros).

**Spec:** `docs/superpowers/specs/2026-12-15-importar-excel-design.md`

## Global Constraints

- Base em português `snake_case`; UI em pt-PT; mensagens de erro nunca técnicas nem em inglês.
- Migração **nova**; `security definer` com `set search_path = ''` e nomes qualificados;
  nada executável por `anon`; revokes/grants explícitos no fim (o `001_estrutura.test.sql`
  pode precisar do `plan`/listas atualizados).
- Só a Administração importa (`public.exigir_administracao()`, mensagem
  `Só a administração pode fazer esta operação.`).
- Tudo ou nada: com erros, nada é gravado. Nunca apagar nem desativar o que não está no
  ficheiro. Nomes comparados sem distinguir maiúsculas (`lower(nome)`), como os índices únicos.
- Limites: ficheiro até **5 MB** e **3000 linhas** de dados no total.
- Unidades de produto: `kg`, `L`, `un`. Unidades de ingrediente: `g`, `kg`, `ml`, `L`, `un`.
  Tipos de prato: `Sopa`, `Prato`, `Sobremesa`, `Outro` (→ `sopa`, `prato`, `sobremesa`, `outro`).
- Alergénios pelos rótulos de `lib/features/produtos/domain/alergenio.dart` (sem acentos
  nem maiúsculas), separados por vírgula ou ponto e vírgula.
- Verificação (com `export PATH=/opt/flutter/bin:$PATH`): `supabase test db`,
  `flutter analyze`, `flutter test`.
- Decisões de pormenor no `DECISOES.md`, secção nova "Importar de Excel" (DE.n).
- Prints da UI enviados ao utilizador (Playwright, `deviceScaleFactor: 2`).

## Review Focus

1. Números escritos como texto com vírgula ("0,08", "1,5") ou como número do Excel (0.08),
   e inteiros como 80 → lidos igual (teste na Task 2).
2. Cabeçalhos com maiúsculas, acentos ou espaços a mais ("ALERGENIOS ", "Stock minimo") e
   colunas por outra ordem → encontrados (Task 2).
3. Importar o mesmo ficheiro duas vezes → a segunda só atualiza, sem duplicados nem
   embalagens repetidas (Task 1).
4. Um prato que usa um produto escrito com outras maiúsculas ou que só existe na base →
   encontrado; um que não existe em lado nenhum → erro na linha do ingrediente (Task 1).
5. Escolher um ficheiro que não é `.xlsx` (PDF, `.xls`, corrompido) → mensagem clara em
   português, sem rebentar (Tasks 2 e 4).

---

### Task 1: Função do servidor `importar_catalogo`

**Files:**
- Create: `supabase/migrations/20261215100000_importar_catalogo.sql`
- Create: `supabase/tests/database/018_importar.test.sql`
- Modify (se preciso): `supabase/tests/database/001_estrutura.test.sql`

**Interfaces:**
- Produces: `public.importar_catalogo(p_dados jsonb, p_gravar boolean) returns jsonb`,
  executável por `authenticated`.
  - Entrada (todas as chaves opcionais; listas vazias permitidas):
    ```json
    {"armazens": [{"linha": 2, "nome": "Câmara frigorífica"}],
     "produtos": [{"linha": 2, "nome": "Arroz", "categoria": "Mercearia", "unidade": "kg",
                   "stock_minimo": 10, "alergenios": ["gluten"],
                   "embalagens": [{"linha": 2, "designacao": "Pacote 1 kg", "fator": 1}]}],
     "pratos":   [{"linha": 2, "nome": "Sopa de legumes", "tipo": "sopa",
                   "ingredientes": [{"linha": 2, "produto": "Batata", "quantidade": 80, "unidade": "g"}]}],
     "menus":    [{"linha": 2, "nome": "Normal", "pratos": [{"linha": 2, "prato": "Sopa de legumes"}]}]}
    ```
  - Saída: `{"armazens": {"criar": n, "atualizar": n}, "produtos": {…}, "pratos": {…},
    "menus": {…}, "erros": [{"folha": "Pratos", "linha": 5, "mensagem": "…"}], "gravado": bool}`.
    Folhas: `Armazéns`, `Produtos`, `Pratos`, `Menus`. `atualizar` conta os que já existiam
    (para armazéns: "já existe", nada muda).

- [ ] **Step 1: Escrever `018_importar.test.sql`** (pgTAP, com `_auxiliares.psql`; ana
  Administração do "Lar", carla Cozinha). Casos, cada um um assert:
  - carla → `throws_ok(…, '42501', 'Só a administração pode fazer esta operação.')`;
  - `p_gravar = false` com 1 armazém novo + 2 produtos + 1 prato + 1 menu → resumo
    `criar` 1/2/1/1, `erros` vazio, `gravado` false, e **nada** nas tabelas;
  - `p_gravar = true` com os mesmos dados → `gravado` true; produto com alergénios
    `{gluten}`, embalagem "Pacote 1 kg" fator 1; ingrediente 80 g de um produto em kg
    guardado como `0.08` com `unidade_indicada` `g`; menu com os pratos pela ordem do ficheiro;
  - o mesmo ficheiro outra vez → tudo em `atualizar`, `criar` 0, mesma contagem de linhas em
    `produtos`/`embalagens`/`pratos`/`menus`;
  - reimportar com `stock_minimo` 20 e a embalagem com fator 2 → atualizados; uma embalagem
    que existia e não vem no ficheiro continua ativa;
  - nomes com outras maiúsculas ("ARROZ" no ficheiro, "Arroz" na base) → atualiza, não duplica;
  - armazém "armazém geral" (já existe) → conta em `atualizar`, não cria;
  - prato com produto "Inexistente" → erro `{"folha": "Pratos", "linha": <linha do
    ingrediente>, "mensagem": "O produto «Inexistente» não existe (nem no ficheiro nem na instituição)."}`,
    e com `p_gravar = true` nada é gravado (nem o armazém válido do mesmo ficheiro);
  - menu com prato inexistente → erro na folha `Menus`, mensagem
    `O prato «X» não existe (nem no ficheiro nem na instituição).`;
  - prato que usa um produto que já existe só na base → funciona;
  - mudar a unidade de um produto com movimentos → erro na folha `Produtos`, com a mensagem
    `Não é possível mudar a unidade base: o produto já tem movimentos.`;
  - ingrediente em `ml` de um produto em `kg` → erro na linha do ingrediente (mensagem de
    `converter_para_base`);
  - produto desativado no ficheiro → atualizado e continua `ativo = false`;
  - mais de 3000 linhas (soma de armazéns, produtos+embalagens, ingredientes, linhas de
    menus) → `throws_ok(…, '22023', 'O ficheiro tem demasiadas linhas (máximo 3000).')`;
  - `anon` não executa (`has_function_privilege`).

- [ ] **Step 2: Correr e ver falhar.** Run: `supabase test db`. Expected: 018 falha (função
  não existe).

- [ ] **Step 3: Implementar a migração.** Estrutura:
  - `exigir_administracao()` no início; contar linhas e recusar acima de 3000.
  - Todo o trabalho dentro de um bloco `begin … exception when sqlstate 'P0001' …` só para
    desfazer: cada entrada (armazém, produto, prato, menu) corre no seu próprio
    sub-bloco `begin … exception when others then` que acrescenta
    `{folha, linha, mensagem: sqlerrm}` a `erros` e continua (assim aparecem todos os erros).
    Para erros de ingrediente/prato de menu, a linha é a do ingrediente/da linha do menu.
  - Ordem: armazéns (insert se `lower(nome)` não existe), produtos, pratos, menus.
  - Produto: procurar por `lower(nome)`; chamar `public.guardar_produto(id_ou_null, nome,
    categoria, unidade, stock_minimo, alergenios, embalagens)` em que `embalagens` = as
    ativas atuais (com `id`) com o fator do ficheiro quando a designação coincide
    (`lower`), mais as novas do ficheiro — assim nenhuma é desativada. O nome guardado num
    produto existente é o da base (não muda maiúsculas). `ativo` não muda.
  - Prato: resolver cada `produto` por `lower(nome)` (depois de os produtos do ficheiro
    estarem gravados); se faltar, erro com a mensagem acima; chamar `public.guardar_prato`.
  - Menu: resolver pratos por `lower(nome)`; chamar `public.guardar_menu`.
  - No fim: se `not p_gravar` ou houver erros, `raise exception using errcode = 'P0001'`
    para desfazer, apanhar e devolver o resumo com `gravado` false.
  - Privilégios: `revoke … from public, anon; grant execute … to authenticated`.

- [ ] **Step 4: Correr e ver passar.** Run: `supabase test db`. Expected: `Result: PASS`.

- [ ] **Step 5: Commit** "Importar o catálogo: função do servidor".

### Task 2: Ler o `.xlsx` na app

**Files:**
- Modify: `pubspec.yaml` (`flutter pub add excel`)
- Create: `lib/features/importacao/domain/catalogo_lido.dart`
- Create: `lib/features/importacao/domain/ler_catalogo.dart`
- Test: `test/features/importacao/ler_catalogo_test.dart`

**Interfaces:**
- Produces:
  - `class ErroImportacao { final String folha; final int linha; final String mensagem; }`
    (`linha` 0 = o ficheiro todo), com `fromJson`.
  - `class CatalogoLido { final Map<String, dynamic> dados; final List<ErroImportacao> erros;
    int get linhas; bool get vazio; }` — `dados` no formato de entrada da Task 1.
  - `CatalogoLido lerCatalogo(Uint8List bytes)` — nunca lança: um ficheiro ilegível dá um
    só erro `ErroImportacao('Ficheiro', 0, 'O ficheiro não é um Excel (.xlsx) válido.')`;
    acima de 5 MB `'O ficheiro tem mais de 5 MB.'`; acima de 3000 linhas
    `'O ficheiro tem demasiadas linhas (máximo 3000).'`.
  - Nomes das folhas procurados sem acentos/maiúsculas: `armazens`, `produtos`, `pratos`,
    `menus` (a folha `Instruções` e outras ignoram-se; folha em falta = lista vazia).
    Cabeçalhos (normalizados com `semAcentos`, `trim`, minúsculas): `nome`; `nome`,
    `categoria`, `unidade`, `stock minimo`, `alergenios`, `embalagem`,
    `unidades por embalagem`; `prato`, `tipo`, `produto`, `quantidade por pessoa`,
    `unidade`; `menu`, `prato`. `linha` = número da linha no Excel (cabeçalho = 1).

- [ ] **Step 1: Escrever os testes** (criam o `.xlsx` em memória com o pacote `excel`):
  - `lê as quatro folhas e agrupa linhas repetidas` — produto "Arroz" em duas linhas com
    embalagens "Pacote 1 kg"/1 e "Saco 5 kg"/5 → um produto com 2 embalagens; prato em 3
    linhas → 1 prato com 3 ingredientes; o tipo só na primeira linha chega.
  - `números com vírgula, ponto ou do Excel` — "0,08", 0.08 e "80" lidos como 0.08, 0.08, 80.
  - `cabeçalhos com maiúsculas, acentos e espaços, por outra ordem` — "ALERGENIOS ",
    "Stock minimo", colunas trocadas → lidos.
  - `alergénios pelo nome` — "Glúten; leite" → `['gluten', 'leite']`; "Nozes" → erro
    `Produtos`, linha N, `O alergénio «Nozes» não existe.`
  - `erros de formato com folha e linha` — unidade "kgs" (`A unidade «kgs» não existe. Use kg, L ou un.`),
    tipo "Entrada" (`O tipo «Entrada» não existe. Use Sopa, Prato, Sobremesa ou Outro.`),
    quantidade "muito" (`Quantidade inválida.`), nome em falta (`Falta o nome.`),
    armazém repetido (`O armazém «X» está repetido.`), produto repetido com unidade
    diferente (`O produto «X» aparece com unidades diferentes.`).
  - `ficheiro que não é xlsx` — bytes de um PDF → um erro `Ficheiro`, linha 0,
    `O ficheiro não é um Excel (.xlsx) válido.`
  - `linhas vazias ignoram-se`.

- [ ] **Step 2: Correr e ver falhar.** Run: `flutter test test/features/importacao/`.
  Expected: FAIL (ficheiros não existem).

- [ ] **Step 3: Implementar** `catalogo_lido.dart` e `ler_catalogo.dart` (ler células de
  qualquer tipo do `excel` — texto, inteiro, decimal — como texto ou número; reutilizar
  `semAcentos` de `lib/core/utils/texto.dart` e o enum `Alergenio`).

- [ ] **Step 4: Correr e ver passar.** Run: `flutter test test/features/importacao/` e
  `flutter analyze`. Expected: PASS e sem problemas.

- [ ] **Step 5: Commit** "Importar o catálogo: ler o Excel na app".

### Task 3: Modelo vazio e dados de teste

**Files:**
- Create: `scripts/modelo_importacao.py`
- Create: `assets/modelos/modelo_importacao.xlsx` (gerado)
- Create: `docs/exemplos/dados_teste_importacao.xlsx` (gerado)
- Modify: `pubspec.yaml` (`assets/modelos/`)
- Test: `test/features/importacao/ficheiros_modelo_test.dart`

**Interfaces:**
- Consumes: `lerCatalogo` (Task 2).
- Produces: o recurso `assets/modelos/modelo_importacao.xlsx`, usado pela Task 4.

- [ ] **Step 1: Escrever os testes**:
  - `o modelo vazio lê-se sem erros e não tem dados` — `lerCatalogo(File(...).readAsBytesSync())`:
    `erros` vazio, `vazio` true.
  - `os dados de teste leem-se sem erros` — `erros` vazio; 3 armazéns (Armazém Geral,
    Cozinha, Câmara frigorífica); ≥ 40 produtos; 12 pratos; 4 menus com os nomes
    `Normal`, `Dieta mole`, `Sem lactose`, `Diabético`; nenhum ingrediente usa um produto
    que não esteja na folha Produtos.

- [ ] **Step 2: Correr e ver falhar.** Expected: FAIL (ficheiros não existem).

- [ ] **Step 3: Escrever `scripts/modelo_importacao.py`** que gera os dois ficheiros:
  folha **Instruções** (o que é cada folha, regras de atualização do spec, unidades,
  tipos, lista dos 14 alergénios); folhas com cabeçalhos a negrito, larguras legíveis,
  primeira linha fixa e listas de validação em `Unidade` (kg, L, un / g, kg, ml, L, un) e
  `Tipo`. Dados de teste realistas para um lar (mercearia, laticínios, carne, peixe,
  frescos, congelados; só alimentos), quantidades por pessoa plausíveis (ex. batata 80 g,
  cenoura 40 g, arroz 70 g, frango 120 g, leite 200 ml), alergénios coerentes (leite,
  glúten, ovos, peixes), menus com sopa + prato + sobremesa. Correr:
  `python3 scripts/modelo_importacao.py`.

- [ ] **Step 4: Correr e ver passar.** Run: `flutter test test/features/importacao/`.
  Expected: PASS.

- [ ] **Step 5: Verificar no servidor** que os dados de teste importam sem erros: pilha
  local, uma instituição nova, `importar_catalogo` com o JSON de `lerCatalogo` (por
  exemplo via um teste ou script com a chave publicável e um utilizador local) →
  `erros` vazio, `criar` 1/≥40/12/4 e `atualizar` 2 nos armazéns. Expected: sem erros.

- [ ] **Step 6: Commit** "Modelo de importação e dados de teste"; enviar o ficheiro de dados
  de teste ao utilizador.

### Task 4: Ecrã Importar de Excel

**Files:**
- Create: `lib/features/importacao/data/repositorio_importacao.dart`
- Create: `lib/features/importacao/domain/resumo_importacao.dart`
- Create: `lib/features/importacao/presentation/ecra_importar.dart`
- Modify: `lib/core/router/rotas.dart` (`importar = '/definicoes/importar'`, em `soAdministracao`)
- Modify: `lib/core/router/router.dart`
- Modify: `lib/features/instituicoes/presentation/ecra_definicoes.dart` (cartão
  "Importar de Excel", subtítulo `Armazéns, produtos, pratos e menus de uma folha de Excel.`,
  só Administração)
- Modify: `lib/core/utils/partilhar.dart` (partilhar ficheiro)
- Test: `test/features/importacao/ecra_importar_test.dart`, `test/core/router_test.dart`

**Interfaces:**
- Consumes: `lerCatalogo`, `CatalogoLido`, `ErroImportacao` (Task 2); `importar_catalogo` (Task 1); o recurso da Task 3.
- Produces:
  - `class ResumoImportacao { final Map<String, ({int criar, int atualizar})> contagens;
    final List<ErroImportacao> erros; final bool gravado; factory fromJson(...) }`
    (chaves `armazens`, `produtos`, `pratos`, `menus`).
  - `RepositorioImportacao.simular(Map<String, dynamic> dados)` e `.importar(dados)` →
    `Future<ResumoImportacao>` (rpc `importar_catalogo` com `p_gravar` false/true);
    `repositorioImportacaoProvider`.
  - `escolherExcelProvider`: `Provider<Future<({String nome, Uint8List bytes})?> Function()>`
    (FilePicker, `allowedExtensions: ['xlsx']`).
  - `partilharFicheiroProvider`: `Provider<Future<void> Function(Uint8List bytes, String nome)>`
    (share_plus com `XFile.fromData`, mime
    `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`; na web descarrega).

- [ ] **Step 1: Escrever os testes de widget** (repositório e escolha de ficheiro falsos):
  - `descarregar modelo partilha o ficheiro do modelo` — toca "Descarregar modelo" →
    `partilharFicheiro` chamado com o nome `modelo_importacao_stocklar.xlsx`.
  - `mostra o resumo e importa` — ficheiro válido → `simular` chamado; aparecem
    "Produtos: 2 novos, 1 atualizado" (e as outras folhas com dados); toca **Importar** →
    `importar` chamado → mensagem `Importação concluída.`
  - `com erros não deixa importar` — `simular` devolve erros → lista
    "Pratos, linha 5: …" e o botão Importar desligado; mais de 20 erros → mostra 20 e
    `E mais N erros.`
  - `erros de leitura não vão ao servidor` — `lerCatalogo` dá erro (PDF) → mensagem
    `O ficheiro não é um Excel (.xlsx) válido.` e `simular` nunca chamado.
  - router: `Rotas.importar` só abre para a Administração.

- [ ] **Step 2: Correr e ver falhar.** Run: `flutter test test/features/importacao/ test/core/router_test.dart`. Expected: FAIL.

- [ ] **Step 3: Implementar** repositório, resumo, providers, rota, cartão em Definições e o
  ecrã: texto curto do que faz; botões **Descarregar modelo** e **Escolher ficheiro**;
  depois de escolher, nome do ficheiro, contagens por folha (só folhas com dados), erros
  (até 20) e **Importar** (`BotaoOcupado`), desligado com erros. Depois de importar,
  `ref.invalidate` dos providers de produtos, categorias, pratos, menus e armazéns.
  Erros do servidor (`mensagemDeErro`) numa `FaixaErro`.

- [ ] **Step 4: Correr e ver passar.** Run: `flutter analyze` e `flutter test`. Expected:
  sem problemas; todos passam.

- [ ] **Step 5: Commit** "Ecrã Importar de Excel".

### Task 5: Ponta a ponta, documentação e verificação

**Files:**
- Modify: `DECISOES.md` (secção "Importar de Excel", DE.1…), `TESTES_INTERNOS.md`
  (caso de importação), `README.md` (como regenerar o modelo:
  `python3 scripts/modelo_importacao.py`)

- [ ] **Step 1: Ponta a ponta local** (build web local, pilha local): Administração numa
  instituição nova → Definições → Importar de Excel → escolher
  `docs/exemplos/dados_teste_importacao.xlsx` → resumo → Importar → Produtos, Pratos,
  Menus e Armazéns mostram os dados. Prints: cartão em Definições, ecrã com o resumo, um
  ficheiro com erros, e as listas depois de importar. Enviar ao utilizador.
- [ ] **Step 2: Documentação** (DE.n com as decisões de pormenor e os rulings da execução).
- [ ] **Step 3: Verificação final** — `supabase test db`, `flutter analyze`, `flutter test`
  → tudo verde. Commit e push.
