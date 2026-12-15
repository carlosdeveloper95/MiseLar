# Publicação: builds e testes internos

Como pôr o StockLar nas mãos de quem testa, em Android (Play Console, **teste interno**)
e em iOS (**TestFlight**). A maior parte faz-se **uma vez**; depois, cada versão nova é
só correr o workflow **Publicar** no GitHub.

| | Uma vez | Em cada versão |
|---|---|---|
| Servidor | Projeto Supabase de produção (secção 1) | Workflow Servidor de produção, se houver migrações novas |
| Android | Chave de upload, app na Play Console, 1.º envio à mão (secção 2) | Workflow Publicar |
| iOS | Conta Apple Developer, app na App Store Connect, chave da API (secção 3) | Workflow Publicar |
| GitHub | Segredos (secção 4) | — |

Identificador da app nas duas lojas: **`pt.stocklar.stocklar`**. Não se pode mudar depois
do primeiro envio (ver pergunta P8.1 em `DECISOES.md`).

---

## 1. Servidor de produção (Supabase)

Tudo pelo browser, sem precisar do projeto no computador:

1. Criar o projeto em https://supabase.com/dashboard numa região da UE (por exemplo
   *Central EU (Frankfurt)*). Guardar a palavra-passe da base de dados que lá se escolhe.
2. Criar um **token de acesso**: avatar (canto superior direito) → *Account preferences →
   Access Tokens → Generate new token*. Copiar o token (só se vê uma vez).
   **Permissões do token:** tem de poder **escrever na base de dados** (e nas migrações) e
   **publicar funções e gravar segredos** (*Edge Functions* e *Secrets*), pelo menos neste
   projeto. Um token só de leitura falha no passo 4 com
   `Missing required permission(s): database_write`. Nesse caso, gerar um token novo com
   essas permissões e substituir o segredo `SUPABASE_ACCESS_TOKEN`. O mesmo para erros de
   permissão nos passos "Publicar a função de leitura de faturas" ou "Chave da IA".
3. No GitHub, criar os segredos `SUPABASE_ACCESS_TOKEN` (o token) e `SUPABASE_PROJECT_REF`
   (*Project Settings → General → Project ID* na Supabase) — ver secção 4.
4. GitHub → *Actions → Servidor de produção → Run workflow*, escrever **APLICAR** e
   carregar em *Run workflow*. Cria as tabelas, funções e regras de segurança e publica a
   função de leitura de faturas (secção 7). Repete-se
   sempre que houver migrações novas (é seguro correr outra vez: só aplica as que faltam).
5. Na Supabase, em *Authentication*:
   - *Sign In / Providers → Email*: comprimento mínimo da palavra-passe **8**;
   - **Confirm email**: o serviço de email que vem com a Supabase só envia para os emails
     da equipa do projeto Supabase e tem um limite muito baixo por hora. Para os
     primeiros testes, **desligue** *Confirm email*; antes de alargar os testes, configure
     um SMTP próprio em *Emails → SMTP Settings* (Brevo, Resend, Mailgun ou o email da
     instituição) e volte a ligá-lo;
   - *URL Configuration → Site URL*: o site da instituição (é para onde vai quem toca no
     link de confirmação; a conta fica confirmada e a pessoa entra na app).
   - **Atenção aos convites:** com *Confirm email* desligado, a Supabase dá qualquer email
     como confirmado. Quem criar conta com um email convidado entra logo na instituição,
     mesmo que o email não seja seu. Use convites só dentro do grupo de teste enquanto
     *Confirm email* estiver desligado; **ligue-o (com SMTP próprio) antes de convidar
     pessoas de fora**;
   - *Emails → Templates → Reset password* (para **recuperar a palavra-passe com código**):
     assunto `Código para mudar a palavra-passe do StockLar` e, no corpo, o texto de
     `supabase/templates/recuperar.html` (o que interessa é `{{ .Token }}`, o código de 6
     algarismos que a pessoa escreve na app). Sem isto, o email traz um link em vez do
     código e a app não o consegue usar. Deixe o comprimento do código em **6** (*Sign In /
     Providers → Email → Email OTP Length*). Tal como a confirmação, este email só chega a
     toda a gente depois de configurar o SMTP próprio;
6. Copiar o **Project URL** e a **publishable key** (*Project Settings → API Keys*) para os
   segredos `SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY` (secção 4).

Com o projeto no computador, os passos 2 a 4 também se fazem com
`supabase link --project-ref <referencia>` e `supabase db push` (ver `README.md`).

## Começar já: APK para Android, sem Play Console

Depois da secção 1 (só precisa dos quatro segredos da Supabase):

1. *Actions → Publicar → Run workflow* → **android**. Demora uns 7 minutos.
2. Na página da execução, em **Artifacts**, descarregar `stocklar-android-N` (zip com o
   `app-release.apk`).
3. Enviar o APK para os telemóveis (email, Drive…), abrir e autorizar "instalar apps
   desta origem".

Sem a chave de upload (secção 2.1), este APK fica assinado com a chave de testes: quando
passarem para a Play Store, é preciso desinstalá-lo primeiro.

## 2. Android — Play Console

### 2.1 Chave de upload (uma vez)

A Play Store guarda a chave final da app (*Play App Signing*); nós só assinamos com uma
**chave de upload**. Criá-la uma vez e guardá-la num sítio seguro (gestor de palavras-passe):
se se perder, pede-se outra à Google, mas demora.

```bash
keytool -genkeypair -v -keystore stocklar-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

Para builds no próprio computador, copiar `android/key.properties.exemplo` para
`android/key.properties` (não vai para o git) e preencher. Sem esse ficheiro, a versão
release é assinada com a chave de debug, o que serve para testar mas não para a loja.

```bash
flutter build appbundle --release --dart-define-from-file=ambiente/producao.json
```

O ficheiro fica em `build/app/outputs/bundle/release/app-release.aab`.

### 2.2 App na Play Console (uma vez)

1. Conta de programador Google Play (https://play.google.com/console), paga uma vez.
   Contas pessoais criadas recentemente têm de fazer um teste fechado com 12 pessoas
   durante 14 dias antes de publicar em produção; o **teste interno** não tem essa regra.
   Uma conta de **organização** (a IPSS, com número de contribuinte/D-U-N-S) não tem.
2. *Criar app*: nome **StockLar**, idioma predefinido **Português (Portugal) – pt-PT**,
   app gratuita.
3. *Testar e lançar → Testes → Teste interno*:
   - *Testadores*: criar uma lista de emails (contas Google de quem testa, até 100).
   - *Criar nova versão*: aceitar a **Assinatura de apps do Google Play** e enviar o
     primeiro `app-release.aab` **à mão** (a Google só aceita envios automáticos depois
     de a app ter um primeiro envio). O AAB do workflow Publicar serve: está nos
     *Artifacts* da execução.
   - Copiar o **link de adesão** e enviá-lo a quem testa: abrem-no no telemóvel, aceitam
     e instalam pela Play Store.
4. Declarações pedidas em *Painel → Configurar a app* antes do primeiro lançamento:
   - **Acesso à app**: há partes que precisam de conta. Dar um email e palavra-passe de
     uma conta de demonstração (criar uma instituição "Demonstração" na produção).
   - **Anúncios**: não tem.
   - **Classificação de conteúdo**: questionário (app de utilidade, sem conteúdo sensível).
   - **Público-alvo**: maiores de 18.
   - **Segurança dos dados**: recolhe email e nome (conta), dados guardados no servidor
     Supabase na UE, transmitidos com encriptação, não partilhados com terceiros, não
     usados para publicidade. A pessoa pode **apagar a conta** na app (*Definições → A
     minha conta → Apagar a minha conta*).
   - **Link para apagar a conta** (a Google pede um endereço na web): o da versão web
     (secção 8), `https://<utilizador>.github.io/<repositório>/`. Explicar na loja: "Entre
     com a sua conta e vá a Definições → A minha conta → Apagar a minha conta".
   - **Política de privacidade**: URL público (ver P8.3).

### 2.3 Envio automático (uma vez)

Para o workflow enviar sozinho para o teste interno:

1. Google Cloud Console → projeto novo → ativar a **Google Play Android Developer API**.
2. *IAM → Contas de serviço* → criar uma conta → *Chaves → Adicionar chave → JSON*.
   Guardar o ficheiro.
3. Play Console → *Utilizadores e autorizações → Convidar utilizadores* → o email da conta
   de serviço, com acesso à app StockLar e a permissão **Lançar para faixas de teste**.
4. O conteúdo do JSON vai para o segredo `PLAY_SERVICE_ACCOUNT_JSON`.

Enquanto a app nunca tiver sido revista pela Google, a API só aceita versões em rascunho:
nesse caso crie a variável `PLAY_ESTADO_ENVIO` = `draft` (*Settings → Secrets and
variables → Actions → Variables*) e lance a versão na Play Console; depois apague-a.

## 3. iOS — TestFlight

1. **Apple Developer Program** (https://developer.apple.com/programs/), pago por ano.
   Para uma IPSS, inscrever como **organização** (precisa de número D-U-N-S) para a app
   aparecer com o nome da instituição.
2. *Certificates, Identifiers & Profiles → Identifiers*: novo **App ID**
   `pt.stocklar.stocklar` (sem capacidades extra).
3. **App Store Connect** (https://appstoreconnect.apple.com) → *Apps → +*: plataforma iOS,
   nome **StockLar**, idioma principal **Português (Portugal)**, o App ID acima, SKU
   `stocklar`.
4. **Chave da API**: *Users and Access → Integrations → App Store Connect API → Team Keys →
   +*, com a função **Admin** (precisa dela para a Apple criar sozinha os certificados de
   distribuição na nuvem). Descarregar o `AuthKey_XXXX.p8` (só se pode descarregar uma vez)
   e anotar o **Key ID** e o **Issuer ID**.
5. O **Team ID** está em https://developer.apple.com/account → *Membership details*.
6. **Testadores internos**: *TestFlight → Internal Testing → +* → um grupo com as pessoas
   da equipa da App Store Connect (até 100; cada uma tem de ser utilizadora em *Users and
   Access*). Instalam a app **TestFlight** no iPhone e aceitam o convite por email.
   Testadores **externos** (sem conta na App Store Connect) precisam de uma revisão
   rápida da Apple a cada versão e da conta de demonstração do ponto 2.2.4.

A pergunta sobre criptografia já está respondida no `Info.plist`
(`ITSAppUsesNonExemptEncryption = false`: a app só usa HTTPS).

Num Mac, sem o workflow:

```bash
flutter build ipa --release --dart-define-from-file=ambiente/producao.json --export-options-plist=ios/ExportOptions.plist
```

Depois envia-se o `.ipa` de `build/ios/ipa/` com a app **Transporter** (Mac App Store).
O Xcode tem de ter a conta da equipa (*Settings → Accounts*).

## 4. GitHub — segredos e workflows

Em *Settings → Secrets and variables → Actions → New repository secret*:

| Segredo | O que é |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | Token de acesso da Supabase (1.2) |
| `SUPABASE_PROJECT_REF` | Project ID do projeto de produção (1.3) |
| `SUPABASE_URL` | Project URL da Supabase de produção |
| `SUPABASE_PUBLISHABLE_KEY` | Publishable key da Supabase de produção |
| `ANTHROPIC_API_KEY` | Opcional: chave da Anthropic para ler faturas (secção 7) |
| `ANDROID_KEYSTORE_BASE64` | A chave de upload em base64 (comando abaixo) |
| `ANDROID_KEYSTORE_PASSWORD` | Palavra-passe do keystore |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | Palavra-passe da chave |
| `PLAY_SERVICE_ACCOUNT_JSON` | Conteúdo do JSON da conta de serviço (2.3) |
| `APPLE_TEAM_ID` | Team ID (3.5) |
| `APP_STORE_CONNECT_KEY_ID` | Key ID (3.4) |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID (3.4) |
| `APP_STORE_CONNECT_KEY_P8` | Conteúdo do ficheiro `AuthKey_XXXX.p8` |

Converter a chave de upload para base64 (macOS e Linux):

```bash
base64 -i stocklar-upload.jks | tr -d '\n'
```

Workflows (`.github/workflows/`):

- **Testes** — em cada envio para o GitHub: `flutter analyze`, `flutter test`,
  `supabase test db` e os testes da função `ler-fatura` (`deno test`).
- **Servidor de produção** — à mão, escrevendo APLICAR: envia as migrações para a
  Supabase de produção, publica a função `ler-fatura` e grava a chave da IA.
- **Publicar** — à mão (*Actions → Publicar → Run workflow*, escolhendo Android, iOS ou
  ambas) ou ao enviar uma etiqueta `v*`:

  ```bash
  git tag v0.1.0
  ```

  ```bash
  git push origin v0.1.0
  ```

  Faz o AAB e o APK de Android (ficam nos *Artifacts* da execução durante 30 dias) e
  envia o AAB para o teste interno; arquiva, assina e envia a app iOS para o TestFlight
  (aparece depois de a Apple a processar, 10 a 30 minutos). Sem os segredos de uma loja,
  faz o build na mesma para confirmar que compila, mas não envia.
- **Versão web** — à mão: publica a app no GitHub Pages para testar no browser (secção 8).

## 5. Versões

- O **nome da versão** (ex.: `0.1.0`) está em `pubspec.yaml` (`version: 0.1.0+1`).
  Mudá-lo quando a versão tiver novidades para quem testa.
- O **número de compilação** é o número da execução do workflow Publicar: cresce sempre,
  como as lojas exigem.
- Quem testa vê os dois no fundo das **Definições** ("StockLar · Versão 0.1.0 (12)").
- Antes de publicar uma versão com migrações novas, aplicá-las na produção com o
  workflow **Servidor de produção**.

## 6. Testes internos

O roteiro para quem testa está em [`TESTES_INTERNOS.md`](TESTES_INTERNOS.md).

## 7. Ler faturas com IA

Na receção, o botão **Ler fatura** envia a fotografia ou o PDF da fatura para a função
`ler-fatura` da Supabase, que a lê com o Claude (Anthropic) e preenche o fornecedor e as
linhas. A chave da Anthropic fica só nos segredos das funções da Supabase: nunca vai para a
app nem para o repositório.

1. Criar uma conta em https://console.anthropic.com (é diferente da conta do claude.ai),
   carregar crédito em *Billing* e criar uma chave em *API Keys → Create Key*. Copiar a
   chave (só se vê uma vez).
2. No GitHub, criar o segredo `ANTHROPIC_API_KEY` com essa chave (secção 4).
3. Confirmar que o token `SUPABASE_ACCESS_TOKEN` pode publicar funções e gravar segredos
   (1.2).
4. Correr outra vez *Actions → Servidor de produção* com **APLICAR**. Publica a função e grava
   a chave. Sem o segredo, a execução avisa ("a leitura de faturas fica desligada") e a app
   mostra "A leitura de faturas ainda não está configurada." ao tocar em *Ler fatura*.

Para trocar a chave: atualizar o segredo no GitHub e voltar a correr o workflow. Para
desligar a leitura: apagar `ANTHROPIC_API_KEY` **nos dois sítios**, no GitHub (senão o
próximo *Servidor de produção* volta a gravá-la) e em *Supabase → Edge Functions →
Secrets*. Para cortar logo o gasto, também se pode desativar a chave na consola da
Anthropic.

**Custo:** cerca de 3 a 6 cêntimos por fatura lida (imagem, catálogo de produtos e
resposta), pago à Anthropic. Na consola pode definir-se um limite de gasto mensal.

**Privacidade:** a fatura (e o nome dos produtos ativos da instituição) é enviada à
Anthropic para ser lida; a app não guarda a imagem. A política de privacidade (P8.3) tem
de o dizer.

## 8. Versão web (testar no iPhone sem TestFlight)

A mesma app, no browser, ligada à Supabase de produção. Serve para quem tem iPhone testar
enquanto não há conta da Apple (secção 3), e também abre num computador.

1. Uma vez só: no GitHub, *Settings → Pages → Build and deployment → Source:*
   **GitHub Actions**.
2. *Actions → Versão web → Run workflow* (uns 5 minutos). No fim, o endereço aparece no
   resumo da execução: `https://<utilizador>.github.io/<repositório>/`.
3. No iPhone, abrir o endereço no **Safari** → botão Partilhar → **Adicionar ao ecrã
   principal**. Fica com o ícone do StockLar e abre em ecrã inteiro, como uma app.
4. Entrar com a mesma conta da app. Os dados são os mesmos (o servidor é o mesmo).

Este endereço é também o que vai no texto dos **convites** (botão *Partilhar* na Equipa) e
o **link para apagar a conta** pedido pela Google Play (secção 2.2). Os workflows põem-no
sozinhos na app (`LINK_APP`).

Voltar a correr o workflow sempre que houver uma versão nova (quem já tem o site aberto
vê a nova ao recarregar). Diferenças para a app instalada: abre um pouco mais devagar da
primeira vez e não envia notificações. Em *Ler fatura*, "Tirar fotografia" e "Escolher
fotografia" abrem a câmara ou a galeria do iPhone.

**Atenção:** o endereço é público. Qualquer pessoa que o conheça pode criar uma conta (como
na app), mas só vê os dados da sua própria instituição. Como a leitura de faturas é paga,
defina um limite de gasto mensal na consola da Anthropic (*Billing → Limits*).

