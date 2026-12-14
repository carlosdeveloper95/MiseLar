# Gerir utilizadores — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Perfis base com dois extras verificados no servidor, convite partilhável, recuperar
a palavra-passe por código, A minha conta (mudar palavra-passe, apagar conta), último acesso
na Equipa, e o nome de quem saiu no histórico.

**Architecture:** Duas migrações novas (extras; contas) com pgTAP primeiro. As funções
`security definer` que hoje chamam `exigir_administracao()` passam a chamar
`exigir_receber()` / `exigir_pratos_menus()`. A app lê os extras para a `Sessao`, e as rotas,
os botões e os ecrãs passam a usar `podeReceber` / `podePratosMenus`. O histórico lê os
nomes através de uma view `autores` sem email.

**Tech Stack:** Flutter 3.50 (Riverpod 3, go_router, supabase_flutter, mocktail),
Supabase/Postgres com pgTAP, edge function Deno (`ler-fatura`), `share_plus` (novo).

**Spec:** `docs/superpowers/specs/2026-12-14-gerir-utilizadores-design.md`

## Global Constraints

- Tabelas, colunas e funções em português `snake_case`; UI em pt-PT.
- RLS em todas as tabelas; funções `security definer` com `set search_path = ''` e nomes
  qualificados; nada executável por `anon`; cada migração termina com revokes/grants explícitos
  (o `001_estrutura.test.sql` verifica-o — atualizar o `plan` e as listas dele se for preciso).
- Migrações **novas**; nunca editar as que já estão em produção (todas as atuais estão).
- Versões da app já instaladas continuam a funcionar: não remover nem mudar a assinatura de
  `alterar_perfil_membro`, `perfil_atual`, `e_administracao`, nem a tabela/política `utilizadores`.
- A chave secreta da Supabase nunca vai para a app. Nunca mostrar chaves nos logs.
- Erros de permissão: `errcode '42501'`. Mensagens:
  `Não tem permissão para receber mercadoria.` e `Não tem permissão para alterar pratos e menus.`
- Extras: rótulos na UI **"Receber mercadoria"** e **"Pratos e menus"**; colunas
  `pode_receber` e `pode_pratos_menus` (`boolean not null default false`).
- Quem apagou a conta aparece como **"Conta apagada"**; nunca se mostra o email de quem saiu.
- Palavra-passe: mínimo 8 (reutilizar `CampoPalavraPasse` e as validações de criar conta).
- Comandos de verificação (com `export PATH=/opt/flutter/bin:$PATH`):
  `supabase test db`, `flutter analyze`, `flutter test`, e `deno test` dentro de
  `supabase/functions/ler-fatura`.
- Decisões de pormenor vão para o `DECISOES.md`, numa secção nova "Gerir utilizadores" (DU.n).

## Review Focus

1. Uma pessoa Cozinha **sem** extras chama `registar_rececao`, `guardar_produto` (novo) ou
   `guardar_prato` pela API → recusa com 42501 (testado na Task 1).
2. Cozinha com "Receber mercadoria" tenta **alterar** um produto existente ou anular uma
   receção → recusa (Task 1).
3. Mudar a única Administração para Cozinha com `alterar_membro` → recusa como hoje (Task 1).
4. Apagar a conta de quem é a única Administração com outros membros → recusa, nada muda;
   o histórico de quem apagou fica, com "Conta apagada" (Task 2).
5. Um colega lê `autores` e nunca obtém o email; alguém de outra instituição não vê nomes
   (Task 2).

---

### Task 1: Extras no servidor

**Files:**
- Create: `supabase/migrations/20261214220000_extras_membros.sql`
- Create: `supabase/tests/database/016_extras.test.sql`
- Modify: `supabase/tests/database/001_estrutura.test.sql` (só se a lista de funções/grants o exigir)
- Modify: `supabase/functions/ler-fatura/index.ts` (mensagem 403)

**Interfaces:**
- Produces (SQL):
  - colunas `membros.pode_receber`, `membros.pode_pratos_menus`, `convites.pode_receber`,
    `convites.pode_pratos_menus`; `grant insert (email, perfil, pode_receber, pode_pratos_menus) on convites`.
  - `public.pode_receber() returns boolean`, `public.pode_pratos_menus() returns boolean`
    (stable, verdadeiras para Administração ou Cozinha com o extra; executáveis por authenticated).
  - `public.exigir_receber() returns uuid`, `public.exigir_pratos_menus() returns uuid`
    (como `exigir_administracao`; só usadas por dentro).
  - `public.alterar_membro(p_utilizador_id uuid, p_perfil public.perfil, p_receber boolean, p_pratos_menus boolean) returns void`
    (exige Administração; mesma regra de `garantir_administrador_restante`; com perfil
    `administracao` grava os extras a `false`).

- [ ] **Step 1: Escrever `016_extras.test.sql`** no estilo de `004_perfis_convites.test.sql`
  (incluir `_auxiliares.psql`, criar instituição com admin + três Cozinha: sem extras,
  com receber, com pratos e menus). Testes (nomes em pt-PT):
  - `throws_ok` Cozinha sem extras: `registar_rececao(...)` → `42501`, `'Não tem permissão para receber mercadoria.'`
  - `throws_ok` Cozinha sem extras: `guardar_produto(null, ...)` → 42501
  - `lives_ok` Cozinha+receber: `registar_rececao(...)`; `guardar_produto(null, ...)`; `catalogo_para_fatura()`; `associacoes_fatura('{"linhas":[]}')`
  - `throws_ok` Cozinha+receber: `guardar_produto(<id existente>, ...)` → `'Só a administração pode fazer esta operação.'`
  - `throws_ok` Cozinha+receber: `anular_documento(...)` da receção → 42501
  - `throws_ok` Cozinha+receber: `guardar_prato(null, ...)` → `'Não tem permissão para alterar pratos e menus.'`
  - `lives_ok` Cozinha+pratos: `guardar_prato`, `guardar_menu`, `definir_prato_ativo`, `definir_menu_ativo`
  - `is` `pode_receber()` / `pode_pratos_menus()` para cada pessoa (admin → true, true)
  - convite com `pode_receber = true` aceite por `aceitar_convites()` → `membros.pode_receber` = true
  - `alterar_membro` por admin liga e desliga extras; por Cozinha → 42501; passar a única admin a Cozinha → `'A instituição tem de ter pelo menos uma pessoa com perfil de administração.'`; passar alguém a `administracao` deixa os extras a false
  - `alterar_perfil_membro` continua a existir e a funcionar (compatibilidade)

- [ ] **Step 2: Correr e ver falhar**
  Run: `supabase test db`
  Expected: falha em `016_extras` (colunas/funções não existem); os outros ficheiros passam.

- [ ] **Step 3: Escrever a migração.** Colunas, funções acima, `aceitar_convites` passa os
  extras para o membro (`create or replace`, mesmo corpo + as duas colunas), e
  `create or replace` das funções abaixo copiando a **definição mais recente** de cada uma
  e mudando só a guarda:
  - `exigir_receber()`: `registar_rececao(uuid, date, origem_rececao, text, jsonb, jsonb)`
    (de `20261214210000_faturas.sql`), `catalogo_para_fatura()`, `associacoes_fatura(jsonb)`.
  - `guardar_produto(...)`: `case when p_id is null then exigir_receber() else exigir_administracao() end`.
  - `exigir_pratos_menus()`: `guardar_prato`, `guardar_menu`, `definir_prato_ativo`, `definir_menu_ativo`.
  - Ficam com `exigir_administracao()`: `anular_documento`, `definir_produto_ativo`, `alterar_perfil_membro`, `remover_membro`, políticas de armazéns/convites/instituições.
  - Confirmar com `grep -n "exigir_administracao\|e_administracao" supabase/migrations/*.sql` que não ficou nenhuma outra guarda de receção/pratos/menus (incluindo políticas RLS de escrita em `embalagens`/`produtos`, se existirem).
  - No fim: revokes/grants explícitos para as funções novas e as recriadas.

- [ ] **Step 4: Mensagem da edge function** — `index.ts` linha do 42501 passa a
  `"Não tem permissão para receber mercadoria."`.
  Run: `cd supabase/functions/ler-fatura && deno test && deno check index.ts`
  Expected: 20 passed; check OK.

- [ ] **Step 5: Correr tudo**
  Run: `supabase test db`
  Expected: `All tests successful`, 16 ficheiros.

- [ ] **Step 6: Commit** — `git add supabase/ && git commit -m "Extras Receber mercadoria e Pratos e menus no servidor"`

### Task 2: Contas no servidor (último acesso, nomes no histórico, apagar conta)

**Files:**
- Create: `supabase/migrations/20261214230000_contas.sql`
- Create: `supabase/tests/database/017_contas.test.sql`

**Interfaces:**
- Produces (SQL):
  - `utilizadores.ultimo_acesso_em timestamptz`, `utilizadores.apagada_em timestamptz`.
  - `public.registar_acesso() returns void` — atualiza `ultimo_acesso_em = now()` do próprio
    só se for null ou mais antigo que 1 hora.
  - view `public.autores (id uuid, nome text, apagada boolean)` com `security_invoker = false`,
    linhas = utilizadores que são membros da instituição atual **ou** têm `documentos` ou
    `movimentos` nela; `grant select` a authenticated, nada a anon. Tem de ser embutível pelo
    PostgREST a partir de `documentos.utilizador_id` e `movimentos.utilizador_id`
    (`autores(nome, apagada)`).
  - `public.apagar_minha_conta() returns void`.

- [ ] **Step 1: Escrever `017_contas.test.sql`**:
  - `registar_acesso()` preenche `ultimo_acesso_em`; segunda chamada dentro da hora não o muda.
  - `autores`: colega vê o nome de um ex-membro que registou uma receção; a view não tem coluna `email` (`hasnt_column('public','autores','email')`); o mesmo colega, em `select email from public.utilizadores where id = <ex-membro>`, recebe 0 linhas; utilizador de outra instituição não vê essa linha; `anon` não tem `select`.
  - `apagar_minha_conta()`:
    - única admin com outros membros → `throws_ok` com mensagem que contém o nome da instituição e "passe outra pessoa a Administração"; nada muda.
    - Cozinha com uma receção registada: `lives_ok`; depois `auth.users` não tem o id; `membros` não tem linhas dele; a receção e os movimentos continuam com `utilizador_id`; `autores` devolve `apagada = true` e `nome` null; `utilizadores.email` = `''`.
    - único membro de uma instituição: `lives_ok`; a instituição continua a existir sem membros (decisão DU.1).
    - convites que enviou ficam com `convidado_por` null; convites **para** o seu email são apagados.
  - Apagar diretamente em `auth.users` (como faria o painel) dá o mesmo resultado anonimizado, sem erro de FK.

- [ ] **Step 2: Correr e ver falhar** — `supabase test db` → falha só em `017_contas`.

- [ ] **Step 3: Escrever a migração.** Retirar a FK `utilizadores.id → auth.users`
  (`alter table public.utilizadores drop constraint utilizadores_id_fkey` — confirmar o nome
  com `\d public.utilizadores`) e criar um trigger `after delete on auth.users` (função
  `security definer`) que anonimiza: `email = ''`, `nome = null`, `apagada_em = now()`,
  apaga `membros` e os `convites` para esse email. `apagar_minha_conta()` faz as verificações
  (por cada instituição onde é Administração: se houver outros membros e nenhuma outra
  Administração, `raise exception 'Não pode apagar a conta: é a única pessoa da Administração em «%». Passe outra pessoa a Administração primeiro.' using errcode = '23514'`)
  e depois `delete from auth.users where id = auth.uid()`. Se o `postgres` não puder apagar em
  `auth.users`, fazer a remoção numa edge function `apagar-conta` com a chave secreta só no
  servidor e registar a escolha como ruling.

- [ ] **Step 4: Correr tudo** — `supabase test db` → `All tests successful`, 17 ficheiros.

- [ ] **Step 5: Commit** — `git commit -m "Contas: último acesso, autores no histórico e apagar conta"`

### Task 3: Permissões na app

**Files:**
- Modify: `lib/features/instituicoes/domain/sessao.dart`, `lib/features/instituicoes/data/repositorio_instituicoes.dart`
- Modify: `lib/core/router/rotas.dart`, `lib/core/router/router.dart`
- Modify: ecrãs que usam `eAdministracao` para receção/produto novo/pratos/menus:
  `ecra_produtos.dart`, `ecra_pratos.dart`, `ecra_prato.dart`, `ecra_menus.dart`, `ecra_menu.dart`,
  `ecra_inicio.dart` (atalhos e `CartaoAlertas(podeReceber:)`), `ecra_rececoes.dart` (anular continua `eAdministracao`)
- Test: `test/core/router_test.dart`, `test/features/instituicoes/sessao_test.dart` (novo)

**Interfaces:**
- Consumes: colunas da Task 1.
- Produces (Dart):
  - `Sessao({..., bool extraReceber = false, bool extraPratosMenus = false})`;
    `bool get podeReceber => eAdministracao || (perfil == Perfil.cozinha && extraReceber)`;
    `bool get podePratosMenus` idem.
  - `Rotas.soAdministracao = {equipa}`, `Rotas.soQuemRecebe = {rececao, rececoes, produtoNovo}`,
    `Rotas.soPratosMenus = {pratoNovo, menuNovo}`.
  - `RepositorioInstituicoes.carregarSessao()` lê `pode_receber, pode_pratos_menus` da linha
    de `membros` da instituição atual e chama `registar_acesso` (erro aqui não impede entrar).
  - `registar_acesso` também quando a app volta ao primeiro plano (`AppLifecycleListener`
    no widget raiz, `onResume`), sem bloquear nada se falhar.

- [ ] **Step 1: Testes** — `sessao_test.dart`: admin → ambos true; Cozinha sem extras → false/false;
  Cozinha com `extraReceber` → `podeReceber` true, `podePratosMenus` false.
  `router_test.dart`: Cozinha+receber vai a `Rotas.rececao` → fica; Cozinha sem extras → `Rotas.inicio`;
  Cozinha+pratos vai a `Rotas.pratoNovo` → fica; Cozinha+receber vai a `Rotas.equipa` → `Rotas.inicio`.
- [ ] **Step 2: Ver falhar** — `flutter test test/core/router_test.dart test/features/instituicoes` → FAIL (getters/conjuntos não existem).
- [ ] **Step 3: Implementar** os getters, os conjuntos, o `redirecionar` e trocar cada uso de
  `eAdministracao` pela permissão certa nos ecrãs listados (textos de lista vazia passam a não
  dizer "A administração", por exemplo "Ainda não há pratos.").
- [ ] **Step 4: Ver passar** — `flutter analyze && flutter test` → sem problemas; tudo verde.
- [ ] **Step 5: Commit** — `git commit -m "App: permissões Receber mercadoria e Pratos e menus"`

### Task 4: Equipa — extras, último acesso e partilhar convite

**Files:**
- Modify: `pubspec.yaml` (`share_plus`), `lib/features/instituicoes/domain/membro.dart`,
  `repositorio_instituicoes.dart`, `lib/features/instituicoes/presentation/ecra_equipa.dart`
- Create: `lib/features/instituicoes/domain/texto_convite.dart`
- Test: `test/features/instituicoes/texto_convite_test.dart`, `test/features/instituicoes/ecra_equipa_test.dart`

**Interfaces:**
- Consumes: `alterar_membro` (Task 1), `ultimo_acesso_em` (Task 2).
- Produces:
  - `Membro` ganha `bool podeReceber`, `bool podePratosMenus`, `DateTime? ultimoAcessoEm`;
    `Convite` ganha `podeReceber`, `podePratosMenus`.
  - `RepositorioInstituicoes.convidar({required String email, required Perfil perfil, bool receber = false, bool pratosMenus = false})`
  - `RepositorioInstituicoes.alterarMembro(String utilizadorId, Perfil perfil, {required bool receber, required bool pratosMenus})`
  - `String textoConvite({required String instituicao, required String email, required Perfil perfil, required bool receber, required bool pratosMenus, String? link})`
  - `String descreverUltimoAcesso(DateTime? quando, DateTime agora)` → `'nunca'`, `'hoje'`, `'ontem'`, `'há N dias'` (dias de calendário, hora local).
  - `const linkApp = String.fromEnvironment('LINK_APP')` (vazio = sem link).

- [ ] **Step 1: Testes puros** — `textoConvite` contém o nome da instituição, o email entre
  aspas com "tem de ser este email", o perfil e os extras ligados ("Cozinha, com Receber
  mercadoria"), e os passos (instalar, Criar conta, confirmar o email, Entrar); sem `link` não
  contém `http`. `descreverUltimoAcesso`: null → `nunca`; mesmo dia → `hoje`; dia anterior
  às 23h59 → `ontem`; 5 dias → `há 5 dias`.
- [ ] **Step 2: Testes de widget** (`ecra_equipa_test.dart`, repositório falso com mocktail):
  membro Cozinha com receber mostra etiqueta "Receber mercadoria" e "Último acesso: hoje";
  na folha do membro, os interruptores só aparecem com Cozinha escolhida e "Guardar" chama
  `alterarMembro(id, Perfil.cozinha, receber: true, pratosMenus: false)`; a folha de convite
  passa os extras a `convidar`; o convite pendente tem a ação "Partilhar convite".
- [ ] **Step 3: Ver falhar** — `flutter test test/features/instituicoes` → FAIL.
- [ ] **Step 4: Implementar.** A ação de membro passa a ser uma folha com perfil (rádio) +
  dois `SwitchListTile` + Guardar, e "Remover/Sair" como hoje. Partilhar usa
  `SharePlus.instance.share(ShareParams(text: ...))` atrás de um provider
  (`partilharProvider`) para se poder substituir nos testes; depois de criar um convite, a
  mensagem de sucesso tem a ação "Partilhar".
- [ ] **Step 5: Ver passar** — `flutter analyze && flutter test` → verde.
- [ ] **Step 6: Commit** — `git commit -m "Equipa: extras, último acesso e partilhar convite"`

### Task 5: Esqueci-me da palavra-passe

**Files:**
- Modify: `lib/features/autenticacao/data/repositorio_autenticacao.dart`, `ecra_entrar.dart`, `lib/core/router/rotas.dart` + `router.dart`
- Create: `lib/features/autenticacao/presentation/ecra_recuperar.dart`, `supabase/templates/recuperar.html`
- Modify: `supabase/config.jsonc` (`auth.email.template.recovery`: assunto "Código para mudar a palavra-passe do StockLar", `content_path` acima)
- Test: `test/features/autenticacao/ecra_recuperar_test.dart`

**Interfaces:**
- Produces:
  - `RepositorioAutenticacao.pedirCodigo(String email)` → `auth.resetPasswordForEmail`.
  - `RepositorioAutenticacao.mudarComCodigo({required String email, required String codigo, required String palavraPasse})` → `verifyOTP(type: OtpType.recovery)` e depois `updateUser(UserAttributes(password:))`.
  - `RepositorioAutenticacao.mudarPalavraPasse(String nova)` → `updateUser` (usado na Task 6).
  - `Rotas.recuperar = '/recuperar'`, pública.

- [ ] **Step 1: Testes de widget** — "Esqueci-me da palavra-passe" no ecrã Entrar abre o ecrã;
  email inválido não chama o repositório; depois de pedir mostra sempre
  "Se houver uma conta com este email, enviámos um código de 6 algarismos." (mesmo quando
  `pedirCodigo` lança `AuthException` de utilizador inexistente); código com menos de 6
  algarismos é recusado no formulário; código errado (`AuthException` code `otp_expired`)
  mostra "O código está errado ou já expirou. Peça outro."; sucesso chama `mudarComCodigo` e
  volta ao início.
- [ ] **Step 2: Ver falhar**, **Step 3: Implementar**, **Step 4: Ver passar** — `flutter analyze && flutter test`.
- [ ] **Step 5: Verificar o modelo local**: `supabase stop && supabase start`, pedir um código
  pela API local e confirmar no Mailpit (`http://127.0.0.1:54324`) que o email tem 6 algarismos.
- [ ] **Step 6: Commit** — `git commit -m "Recuperar a palavra-passe com código"`

### Task 6: A minha conta e nomes no histórico

**Files:**
- Modify: `lib/features/instituicoes/presentation/ecra_definicoes.dart` (secção da conta),
  `repositorio_instituicoes.dart` (`apagarMinhaConta()` → rpc `apagar_minha_conta`)
- Modify: `lib/features/{rececao,movimentos,transferencias,refeicoes}/domain/*.dart` (colunas e `deMapa`)
- Create: `lib/core/utils/autor.dart` — `String nomeDoAutor(Map<String, dynamic>? autor)`
- Test: `test/core/autor_test.dart`, `test/features/instituicoes/ecra_definicoes_test.dart`, e ajustar os `deMapa` existentes em `rececao_test.dart`/`refeicao_test.dart`

**Interfaces:**
- Consumes: `autores` e `apagar_minha_conta` (Task 2), `mudarPalavraPasse` (Task 5).
- Produces: `nomeDoAutor`: `{'apagada': true}` → `'Conta apagada'`; nome vazio/null → `'Antigo membro'`; senão o nome aparado.

- [ ] **Step 1: Testes** — `autor_test.dart` com os três casos acima. Nos testes de domínio,
  os mapas passam a usar `autores` em vez de `utilizadores` e "registada por" vem de
  `nomeDoAutor`. `ecra_definicoes_test.dart`: "Mudar palavra-passe" valida mínimo 8 e
  confirmação igual e chama `mudarPalavraPasse`; "Apagar a minha conta" só fica ativo depois
  de escrever `APAGAR`, chama `apagarMinhaConta()` e depois `sair()`; erro do servidor
  (única Administração) aparece em texto, sem sair.
- [ ] **Step 2: Ver falhar**, **Step 3: Implementar** (as colunas passam de
  `utilizadores(nome, email)` para `autores(nome, apagada)`), **Step 4: Ver passar** —
  `flutter analyze && flutter test`.
- [ ] **Step 5: Teste de ponta a ponta local** (pilha local, `supabase start`): Cozinha+receber
  regista uma receção e depois apaga a conta; como admin, a receção aparece com "Conta apagada".
  Tirar prints da Equipa (etiquetas e último acesso), da folha de convite com extras, da
  partilha, do ecrã Recuperar e de A minha conta, e enviá-los ao utilizador.
- [ ] **Step 6: Commit** — `git commit -m "A minha conta e nomes de quem saiu no histórico"`

### Task 7: Documentação e publicação

**Files:**
- Modify: `DECISOES.md`, `PUBLICACAO.md`, `TESTES_INTERNOS.md`, `README.md`,
  `.github/workflows/publicar.yml` e `.github/workflows/web.yml` (`--dart-define=LINK_APP=...`)

- [ ] **Step 1:** `DECISOES.md`: secção "Gerir utilizadores" com DU.1 (instituição de quem
  apaga a conta e era o único membro fica sem membros), DU.2 (ler receções aberto a todos;
  só escrever é restrito), DU.3 (colegas veem o último acesso uns dos outros, como já veem o
  email), DU.4 (o link no convite é a versão web), e os rulings da execução. P8.2 marcada
  como respondida, a apontar para esta secção.
- [ ] **Step 2:** `PUBLICACAO.md`: modelo *Reset password* com `{{ .Token }}` (passo no painel,
  com o texto de `supabase/templates/recuperar.html`); aviso de que, com *Confirm email*
  desligado, qualquer pessoa que crie conta com um email convidado entra — ligar antes de
  convidar pessoas fora do grupo de teste; endereço da versão web para o "link para apagar a
  conta" da Google Play.
- [ ] **Step 3:** workflows: `LINK_APP` = `https://<owner>.github.io/<repo>/` construído com
  `github.repository_owner` e `github.event.repository.name`.
- [ ] **Step 4:** `TESTES_INTERNOS.md`: casos para extras, convite partilhado, recuperar
  palavra-passe, apagar conta.
- [ ] **Step 5: Verificação final** — `supabase test db`, `flutter analyze`, `flutter test`,
  `deno test` → tudo verde. Commit e push.
