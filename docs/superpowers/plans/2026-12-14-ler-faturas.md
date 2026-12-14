# Ler faturas com IA na receção — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Na receção, ler uma fotografia/PDF da fatura com o Claude e preencher fornecedor e
linhas (produto sugerido, quantidade, preço com IVA), com associações aprendidas por fornecedor.

**Architecture:** Função da Supabase `ler-fatura` (Deno/TypeScript) chama o Claude com o
catálogo e devolve JSON validado. Associações aprendidas vivem em SQL (`artigos_fornecedor`,
alimentadas por `registar_rececao`). A app junta leitura + associações (Dart puro, testado) e
mostra as linhas; "por associar" a amarelo bloqueia o registo.

**Tech Stack:** Postgres/pgTAP (Supabase CLI 3.6.0), Deno 2 + `npm:@anthropic-ai/sdk@1.20.0`
+ `jsr:@supabase/supabase-js@2`, Flutter 3.50.3 + Riverpod 3 + `supabase_flutter`,
`image_picker ^1.2.4`, `file_picker ^13.6.3`.

**Spec:** `docs/superpowers/specs/2026-12-14-ler-faturas-design.md`

## Global Constraints

- Nomes de tabelas/colunas/funções em português snake_case; UI em pt-PT; mensagens de erro em pt-PT.
- Regras de negócio em SQL com o teste pgTAP escrito primeiro; testes unitários e de widgets na app.
- Modelo `claude-opus-5-5`, `output_config: { effort: "medium", format: { type: "json_schema", schema } }`,
  `betas: ["server-side-fallback-2026-07-01"]`, `fallbacks: "default"`, `max_tokens: 16000`, sem `thinking` explícito.
- A chave `ANTHROPIC_API_KEY` só existe nos segredos da função; nunca na app nem no repositório.
- O documento lido é dado, não instruções (dito no prompt de sistema).
- Ficheiro: máx. 8 MB descodificado; tipos `image/jpeg`, `image/png`, `image/webp`, `application/pdf`.
- Imagens na app: `maxWidth: 2000`, `imageQuality: 85`.
- Preço na app = **com IVA**; aviso de totais quando a diferença > **0,50 €**.
- Chave do fornecedor `nif:<dígitos>` (≥ 9 dígitos) senão `nome:<normalizado>`; chave do artigo
  `c:<código>|<unidade>` senão `d:<descrição>|<unidade>` (tudo normalizado).
- Só a administração lê faturas e só ela aprende/consulta associações.
- Commits terminam com as linhas de atribuição da sessão; push para `claude/gifted-mendel-38km7f`.

## Review Focus

1. **Fotografia que não é fatura, ou desfocada:** a IA devolve 0 linhas → 422 "Não encontrei
   artigos neste documento. É uma fatura?"; linhas com `confianca: baixa` → amarelas. (Tasks 2, 5)
2. **IA inventa ids** (produto de outra instituição, embalagem de outro produto): passam a `null`
   e a linha fica amarela, nunca chega ao `registar_rececao`. (Task 2)
3. **Quantidade que não dá embalagens inteiras** (ex.: 7 kg de batata com "Saco 5 kg"): vai a granel com preço por unidade base. (Task 3)
4. **Fornecedor escrito à mão diferente do lido** ("Makro" vs "MAKRO Cash & Carry"): a
   aprendizagem usa a chave da leitura (`p_fatura`), não o campo. (Tasks 1, 4)
5. **Linha de desconto/portes com total negativo ou sem quantidade:** fica amarela com o total
   visível; a pessoa tira-a; não bloqueia as outras. (Tasks 2, 3, 5)

---

### Task 1: Base de dados — associações aprendidas e catálogo para a IA

**Files:**
- Create: `supabase/migrations/20261214210000_faturas.sql`
- Test: `supabase/tests/database/015_faturas.test.sql` (usa `_auxiliares.psql` como os outros)

**Interfaces:**
- Produces:
  - `public.normalizar_chave(p text) returns text` (immutable): minúsculas, acentos tirados com
    `translate` (sem extensão), tudo o que não é `[a-z0-9]` vira espaço, espaços colapsados,
    `btrim`; vazio → `null`.
  - `public.chave_fornecedor_fatura(p_nif text, p_nome text) returns text`
  - `public.chave_artigo_fatura(p_codigo text, p_descricao text, p_unidade text) returns text`
  - tabela `public.artigos_fornecedor(instituicao_id uuid, fornecedor_chave text, artigo_chave text,
    produto_id uuid, embalagem_id uuid null, base_por_unidade numeric(18,6) check (> 0),
    atualizado_em timestamptz default now(), primary key (instituicao_id, fornecedor_chave, artigo_chave))`;
    RLS: `select` para `instituicao_id = instituicao_atual()`; sem políticas de escrita.
  - `public.catalogo_para_fatura() returns jsonb` → `[{id, nome, unidade_base, embalagens:[{id, designacao, fator}]}]`
    (só ativos), chama `exigir_administracao()`.
  - `public.associacoes_fatura(p_fatura jsonb) returns jsonb`: entrada
    `{fornecedor_nif, fornecedor_nome, linhas:[{codigo, descricao, unidade}]}`; saída array do
    mesmo tamanho com `null` ou `{produto_id, embalagem_id, base_por_unidade}`; produto ou
    embalagem desativados → `null`. Chama `exigir_administracao()`.
  - `public.registar_rececao(p_armazem_id uuid, p_data date, p_origem origem_rececao,
    p_fornecedor text, p_linhas jsonb, p_fatura jsonb default null) returns uuid`
    (a versão de 5 argumentos é removida; `grant execute` refeito). Linhas aceitam ainda
    `artigo_codigo`, `artigo_descricao`, `artigo_unidade`, `quantidade_fatura`. Se
    `chave_fornecedor_fatura(p_fatura->>'fornecedor_nif', p_fatura->>'fornecedor_nome')` e a
    chave do artigo não forem nulas e `quantidade_fatura > 0`: *upsert* com
    `base_por_unidade = round(v_base / quantidade_fatura, 6)` e `atualizado_em = now()`.
    O resto do corpo é o da migração `20261214140000` sem alterações.

- [ ] **Step 1: Escrever `015_faturas.test.sql`** com estes testes (nomes como descrição do `ok`):
  - `normalizar_chave('  Arroz  CAROL. 1Kg ')` = `'arroz carol 1kg'`; `normalizar_chave('Açúcar Pão')` = `'acucar pao'`; `normalizar_chave('  ')` é `null`.
  - `chave_fornecedor_fatura('PT 503 630 330', 'Makro')` = `'nif:503630330'`; `chave_fornecedor_fatura(null, 'MAKRO, S.A.')` = `'nome:makro s a'`; `(null, null)` é `null`.
  - `chave_artigo_fatura('A-12', 'Arroz', 'CX')` = `'c:a 12|cx'`; `chave_artigo_fatura(null, 'Arroz Carolino', 'kg')` = `'d:arroz carolino|kg'`.
  - cozinha (carla) → `catalogo_para_fatura()` lança `42501`; ana vê só produtos ativos da sua instituição, com embalagens ativas.
  - ana regista receção com `p_fatura = {"fornecedor_nif":"503630330","fornecedor_nome":"Makro"}` e linha arroz `embalagem Pacote 1 kg, quantidade 10, artigo_codigo 'A-12', artigo_unidade 'CX', quantidade_fatura 1` → existe `artigos_fornecedor` com `base_por_unidade = 10`, `embalagem_id` = Pacote.
  - nova receção da mesma chave com `quantidade 6, quantidade_fatura 1` → `base_por_unidade = 6` (substitui; continua 1 linha).
  - receção sem `p_fatura` → não cria associação.
  - `associacoes_fatura('{"fornecedor_nif":"503630330","linhas":[{"codigo":"A-12","unidade":"CX"},{"descricao":"Nada"}]}')` → `[{produto_id, embalagem_id, base_por_unidade: 6}, null]`.
  - depois de desativar o produto → primeira posição `null`.
  - bruno (outra instituição) → `associacoes_fatura` devolve `[null, …]` e `select` em `artigos_fornecedor` devolve 0 linhas.
  - `registar_rececao` antiga de 5 argumentos já não existe (`hasnt_function` com 5 tipos).
- [ ] **Step 2:** `supabase db reset && supabase test db` → 015 falha (funções não existem); os outros 14 passam.
- [ ] **Step 3:** Escrever a migração com as interfaces acima.
- [ ] **Step 4:** `supabase db reset && supabase test db` → `Result: PASS` (todos os ficheiros).
- [ ] **Step 5:** Commit "Associações aprendidas de faturas na base de dados".

---

### Task 2: Função `ler-fatura` (Deno)

**Files:**
- Create: `supabase/functions/ler-fatura/index.ts` (só `Deno.serve`, CORS, autenticação, ligação ao núcleo)
- Create: `supabase/functions/ler-fatura/nucleo.ts` (lógica pura, testável)
- Create: `supabase/functions/ler-fatura/esquema.ts` (`ESQUEMA_FATURA`, `PROMPT_SISTEMA`)
- Create: `supabase/functions/ler-fatura/deno.json` (imports `@anthropic-ai/sdk` → `npm:@anthropic-ai/sdk@1.20.0`, `@supabase/supabase-js` → `jsr:@supabase/supabase-js@2`)
- Test: `supabase/functions/ler-fatura/nucleo_test.ts`
- Modify: `supabase/config.jsonc` (`"functions": { "ler-fatura": { "verify_jwt": true } }`)
- Modify: `.github/workflows/testes.yml` (job `funcoes`: `denoland/setup-deno@v2` com `deno-version: v2.x`, `deno check index.ts`, `deno test` na pasta da função)

**Interfaces:**
- Consumes: `catalogo_para_fatura()` (Task 1).
- Produces (HTTP): `POST /functions/v1/ler-fatura` corpo `{tipo, dados}` (base64) →
  `200` `FaturaLida` JSON:
  `{fornecedor:{nome,nif}, numero, data, total_sem_iva, total_com_iva, linhas:[{codigo_artigo, descricao, quantidade_fatura, unidade_fatura, total_sem_iva, taxa_iva, total_com_iva, produto_id, embalagem_id, quantidade_base, confianca}]}`
  (desconhecidos `null`, `confianca` `"alta"|"baixa"`, `data` `YYYY-MM-DD`).
  Erros: `{codigo, mensagem}` com `401 sem_sessao`, `403 sem_permissao`, `413 grande`,
  `415 tipo`, `422 sem_linhas`, `502 falha_ia`, `503 nao_configurado`. Responde a `OPTIONS` e
  envia `Access-Control-Allow-Origin: *` e `Access-Control-Allow-Headers: authorization, x-client-info, apikey, content-type`.
- Produces (TS, `nucleo.ts`):
  - `class ErroFatura extends Error { status: number; codigo: string }`
  - `validarPedido(corpo: unknown): { tipo: TipoFicheiro; dados: string }` (lança `ErroFatura`)
  - `montarPedido(p: {tipo, dados}, catalogo: ProdutoCatalogo[])` → parâmetros do
    `client.beta.messages.create` (PDF → bloco `document` base64; imagens → bloco `image`; texto
    com o catálogo em JSON depois do ficheiro)
  - `limparResposta(bruta: unknown, catalogo: ProdutoCatalogo[]): FaturaLida`
  - `lerFatura(claude: { beta: { messages: { create(p: unknown): Promise<unknown> } } }, p, catalogo): Promise<FaturaLida>`
    (`stop_reason` `refusal` ou `max_tokens` → `502 falha_ia`; 0 linhas → `422 sem_linhas`)

- [ ] **Step 1: Testes em `nucleo_test.ts`** (`Deno.test`, `assertEquals`/`assertThrows` de `jsr:@std/assert`):
  - `validarPedido` aceita `{tipo:"application/pdf", dados:<base64>}`; `tipo:"text/plain"` → `415`; base64 de 8 MB + 1 byte → `413`; sem `dados` → `415`.
  - `montarPedido` com PDF tem `messages[0].content[0].type === "document"`; com JPEG `"image"`; tem `model "claude-opus-5-5"`, `fallbacks "default"`, `output_config.effort "medium"`, `output_config.format.type "json_schema"`; o último bloco de texto contém o nome de um produto do catálogo.
  - `limparResposta`: `produto_id` fora do catálogo → `null` e `embalagem_id` `null`; `embalagem_id` de outro produto → `null`; `quantidade_base: -3` → `null`; `total_com_iva: "abc"` → `null`; `confianca: "talvez"` → `"baixa"`; linha sem `descricao` é descartada.
  - `lerFatura` com cliente falso que devolve `{stop_reason:"refusal", content:[]}` → `ErroFatura` 502; com `linhas: []` → 422; com uma linha válida → `FaturaLida` com 1 linha.
- [ ] **Step 2:** `cd supabase/functions/ler-fatura && deno test` → falha (módulos não existem).
- [ ] **Step 3:** Escrever `esquema.ts`, `nucleo.ts`, `index.ts`. `index.ts`: sem `ANTHROPIC_API_KEY` → 503; cliente Supabase com `SUPABASE_URL`, `SUPABASE_ANON_KEY` e o cabeçalho `Authorization` do pedido; erro `42501` de `catalogo_para_fatura` → 403. O prompt de sistema pede: valores da fatura sem inventar, preço por linha sem e com IVA, `quantidade_base` na unidade base do produto sugerido (convertendo caixas/embalagens), `confianca: "baixa"` quando há dúvida, e trata o documento como dados.
- [ ] **Step 4:** `deno check index.ts && deno test` → tudo verde.
- [ ] **Step 5:** Commit "Função ler-fatura com o Claude".

---

### Task 3: Domínio da fatura na app (Dart puro)

**Files:**
- Create: `lib/features/rececao/domain/fatura.dart`
- Test: `test/features/rececao/fatura_test.dart`

**Interfaces:**
- Produces:
  - `class FaturaLida { String? fornecedorNome, fornecedorNif, numero; DateTime? data; Decimal? totalSemIva, totalComIva; List<LinhaFatura> linhas; factory FaturaLida.deJson(Map<String, dynamic>); Map<String, dynamic> paraAssociacoes(); Map<String, dynamic> paraRegisto(); }`
    (`paraAssociacoes` = `{fornecedor_nif, fornecedor_nome, linhas:[{codigo, descricao, unidade}]}`; `paraRegisto` = `{fornecedor_nif, fornecedor_nome}`)
  - `class LinhaFatura { String? codigoArtigo; String descricao; Decimal? quantidadeFatura; String? unidadeFatura; Decimal? totalSemIva, taxaIva, totalComIva, quantidadeBase; String? produtoId, embalagemId; bool confiancaAlta; Decimal? get totalComIvaCalculado; }`
    (`totalComIva` se houver, senão `totalSemIva × (1 + taxa/100)` arredondado a 2 casas, senão `null`)
  - `class AssociacaoArtigo { String produtoId; String? embalagemId; Decimal basePorUnidade; factory deJson(Map) }`
  - `enum EstadoLinhaFatura { aprendido, sugerido, porAssociar }`
  - `class PropostaLinha { LinhaFatura origem; EstadoLinhaFatura estado; Produto? produto; Embalagem? embalagem; Decimal? quantidade; Decimal? preco; }`
  - `({Embalagem? embalagem, Decimal quantidade, Decimal? preco}) converterQuantidade(Produto produto, Embalagem? sugerida, Decimal base, Decimal? totalComIva)`
  - `List<PropostaLinha> juntarFatura(FaturaLida f, List<AssociacaoArtigo?> associacoes, List<Produto> produtos)`
  - `Decimal? diferencaTotais(FaturaLida f)` (|soma de `totalComIvaCalculado` − `totalComIva`| se > 0,50; senão `null`)

- [ ] **Step 1: Testes** (valores exatos):
  - `deJson` lê números como número ou texto ("3,90" não; "3.90" sim) e `data` "2026-12-10".
  - `totalComIvaCalculado`: `totalSemIva 10, taxa 6` → `10.60`; só `totalComIva 12.30` → `12.30`; nada → `null`.
  - `converterQuantidade(arroz [Pacote 1 kg], Pacote, 10, 12.00)` → `Pacote, 10, 1.2`.
  - `converterQuantidade(batata [Saco 5 kg], Saco, 7, 7.00)` → `embalagem null, 7, 1` (granel).
  - `converterQuantidade(arroz, null, 2.5, null)` → `null, 2.5, null`.
  - `juntarFatura`: associação `(p1, e1, 10)` + `quantidadeFatura 2` → `aprendido`, quantidade 20 pacotes; sem associação, `confiancaAlta`, `produtoId p1`, `quantidadeBase 6` → `sugerido`; `confiancaAlta false` → `porAssociar` com produto `null`; `produtoId` que não está em `produtos` → `porAssociar`; associação aprendida ganha mesmo com sugestão da IA diferente; associação para produto que não está na lista (desativado) → cai para a regra da IA.
  - `diferencaTotais`: linhas 10,60 + 5,30 e total 15,90 → `null`; total 17,00 → `1.10`.
- [ ] **Step 2:** `flutter test test/features/rececao/fatura_test.dart` → falha a compilar.
- [ ] **Step 3:** Implementar `fatura.dart`.
- [ ] **Step 4:** O mesmo comando → verde; `flutter analyze` sem problemas.
- [ ] **Step 5:** Commit "Domínio da fatura lida e junção com associações".

---

### Task 4: Dados — leitor de faturas e registo com a fatura

**Files:**
- Create: `lib/features/rececao/data/leitor_faturas.dart`
- Modify: `lib/features/rececao/domain/rececao.dart` (`LinhaRececao`)
- Modify: `lib/features/rececao/data/repositorio_rececao.dart`
- Test: `test/features/rececao/rececao_test.dart`, `test/features/rececao/leitor_faturas_test.dart`

**Interfaces:**
- Consumes: Task 3 (`FaturaLida`, `AssociacaoArtigo`), função e RPCs das Tasks 1–2.
- Produces:
  - `LinhaRececao` ganha `artigoCodigo`, `artigoDescricao`, `artigoUnidade` (`String?`) e `quantidadeFatura` (`Decimal?`); `paraJson` inclui `artigo_codigo`, `artigo_descricao`, `artigo_unidade`, `quantidade_fatura` só quando não nulos.
  - `RepositorioRececao.registar({..., FaturaLida? fatura})` → `p_fatura: fatura?.paraRegisto()`.
  - `class ErroLeituraFatura implements Exception { final String mensagem; }`
  - `class LeitorFaturas { LeitorFaturas(SupabaseClient); Future<FaturaLida> ler(Uint8List bytes, String tipo); Future<List<AssociacaoArtigo?>> associacoes(FaturaLida f); }`
    `ler` chama `functions.invoke('ler-fatura', body: {'tipo', 'dados': base64Encode(bytes)})`;
    `FunctionException` → `ErroLeituraFatura(mensagem)` com a `mensagem` do servidor quando
    vier; senão por estado: 401 "A sessão expirou. Entre outra vez.", 403 "Só a administração
    pode ler faturas.", 413 "O ficheiro é demasiado grande (máximo 8 MB).", 415 "Use uma
    fotografia ou um PDF.", 422 "Não encontrei artigos neste documento. É uma fatura?",
    503 "A leitura de faturas ainda não está configurada.", outro/sem rede "Não foi possível ler
    a fatura. Tente outra vez ou preencha à mão."
  - `final leitorFaturasProvider = Provider<LeitorFaturas>(...)`
- [ ] **Step 1: Testes:** `paraJson` com campos de artigo (e sem eles, sem chaves novas); `ErroLeituraFatura` mapeado por estado através de uma função pública `mensagemErroFatura(int estado, Object? detalhes)` (testada sem rede).
- [ ] **Step 2:** `flutter test test/features/rececao/` → falha.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** `flutter test` (tudo) verde; `flutter analyze` limpo.
- [ ] **Step 5:** Commit "Leitor de faturas e registo da receção com a fatura".

---

### Task 5: Ecrã — "Ler fatura" na receção

**Files:**
- Create: `lib/features/rececao/presentation/escolher_fatura.dart`
- Modify: `lib/features/rececao/presentation/ecra_rececao.dart`
- Modify: `pubspec.yaml` (`image_picker: ^1.2.4`, `file_picker: ^13.6.3`), `ios/Runner/Info.plist`
  (`NSCameraUsageDescription` "Para fotografar faturas na receção.",
  `NSPhotoLibraryUsageDescription` "Para escolher fotografias de faturas.")
- Test: `test/features/rececao/ecra_rececao_test.dart`

**Interfaces:**
- Consumes: Tasks 3–4.
- Produces:
  - `typedef FicheiroFatura = ({Uint8List bytes, String tipo});`
  - `final escolherFaturaProvider = Provider<Future<FicheiroFatura?> Function(BuildContext)>(...)`
    (folha com "Tirar fotografia", "Escolher fotografia", "Escolher PDF"; nos testes é substituída)
  - `_Linha` passa a ter `Produto? produto`, `PropostaLinha? proposta` (descrição/código/unidade/quantidade da fatura); `paraLinha()` copia os campos de artigo.

- [ ] **Step 1: Testes de widgets** (com `LeitorFaturas` falso via mocktail e `escolherFaturaProvider` a devolver bytes):
  - Botão "Ler fatura" visível; ao tocar mostra "A ler a fatura…" e depois: origem Compra, fornecedor "Makro" no campo, cartão "Fatura FT 2026/123 · 10/12/2026 · Total 15,90 €".
  - Linha `aprendido`/`sugerido` aparece com o nome do produto, a descrição da fatura por baixo, quantidade e preço preenchidos (ex.: "10" e "1,20").
  - Linha `porAssociar` aparece com texto "Por associar", botões "Escolher produto" e "Tirar", e o total da linha "Total na fatura: 2,50 €".
  - Tocar "Registar receção" com linha amarela mostra "Associe ou tire as linhas a amarelo." e não chama `registar`.
  - Depois de "Tirar" a linha amarela, registar chama `repo.registar(..., fatura: <FaturaLida>)` com a linha a ter `artigoDescricao` e `quantidadeFatura`.
  - Campo de fornecedor já preenchido ("Mercado") não é substituído.
  - `ErroLeituraFatura("A leitura de faturas ainda não está configurada.")` → aparece essa mensagem num SnackBar e o formulário fica como estava.
  - Aviso de totais: "A soma das linhas (15,90 €) não bate com o total da fatura (17,00 €). Confirme os preços."
  - Rótulo do preço manual: "Preço por embalagem com IVA (opcional)" / "Preço por kg com IVA (opcional)".
- [ ] **Step 2:** `flutter test test/features/rececao/ecra_rececao_test.dart` → falha.
- [ ] **Step 3:** Implementar (as linhas lidas são **acrescentadas**; a data da receção não muda; `_registar` envia `fatura` quando houve leitura).
- [ ] **Step 4:** `flutter analyze && flutter test` → tudo verde (incluindo os testes antigos da receção).
- [ ] **Step 5:** Commit "Ler fatura no ecrã da receção".

---

### Task 6: Publicação, documentação e prints

**Files:**
- Modify: `.github/workflows/servidor.yml` (depois de aplicar migrações: `supabase functions deploy ler-fatura --remote="$SUPABASE_PROJECT_REF" --use-api`; se `ANTHROPIC_API_KEY` existir, escrevê-la num ficheiro temporário e `supabase secrets set --remote="$SUPABASE_PROJECT_REF" --env-file <ficheiro>`; sem ela, `::warning::` a dizer que a leitura de faturas fica desligada)
- Modify: `PUBLICACAO.md` (chave na consola da Anthropic, segredo `ANTHROPIC_API_KEY`, permissões do token para funções e segredos, custo aproximado, nota para a política de privacidade), `DECISOES.md` (secção "Ler faturas" com as decisões do desenho), `README.md`, `TESTES_INTERNOS.md` (caso de teste com uma fatura real), `docs/guia_rececao/README.md` (passo "Ler fatura")
- Prints: e2e com resposta simulada da função (servidor local que devolve uma `FaturaLida` fixa no caminho `/functions/v1/ler-fatura` e encaminha o resto para a Supabase local); imagens em `docs/guia_rececao/`.

- [ ] **Step 1:** Validar o YAML (`python3 -c "import yaml; yaml.safe_load(open(...))"`) e `supabase functions deploy --help` confirma as opções usadas.
- [ ] **Step 2:** Atualizar documentação.
- [ ] **Step 3:** Prints: ecrã com "Ler fatura", linhas lidas (uma amarela), confirmação.
- [ ] **Step 4:** Verificação final: `flutter analyze`, `flutter test`, `supabase test db`, `deno test`; push; ver o workflow "Testes" verde no GitHub.
- [ ] **Step 5:** Commit e push "Publicar a leitura de faturas e documentar".
