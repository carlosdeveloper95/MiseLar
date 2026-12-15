# StockLar (nome provisório)

Gestão de stocks para lares e Centros Sociais (IPSS): app móvel Flutter (Android e iOS)
com servidor Supabase (PostgreSQL + Auth). Toda a interface está em português de Portugal.

- `lib/` — app Flutter, organizada por funcionalidades (`lib/features/<funcionalidade>/{data,domain,presentation}`)
  e `lib/core` (tema, router, cliente Supabase, widgets comuns, utilitários).
- `supabase/migrations/` — esquema, funções e políticas RLS, em migrações SQL versionadas.
- `supabase/tests/database/` — testes pgTAP das regras de negócio e da segurança.
- `supabase/functions/ler-fatura/` — função (Deno) que lê faturas com o Claude, com testes.
- `test/` — testes unitários e de widget da app.
- `DECISOES.md` — pormenores decididos durante o desenvolvimento.
- `PUBLICACAO.md` — builds, Play Console, TestFlight e segredos do GitHub.
- `TESTES_INTERNOS.md` — roteiro para quem testa nos telemóveis.
- `docs/guia_rececao/` — guia com prints para receber mercadoria.
- `.github/workflows/` e `scripts/ci/` — testes e publicação automáticos.

## Requisitos

| Ferramenta | Versão usada | Para quê |
|---|---|---|
| Flutter | 3.50 (estável), Dart 3.14 | app |
| Docker (Desktop, OrbStack ou Engine) | recente | Supabase local |
| Supabase CLI | 3.x | base de dados local, migrações, testes |
| Deno | 2.x | testes da função `ler-fatura` |
| Android Studio / Xcode | recente | emuladores e builds |

Instalar a Supabase CLI: `brew install supabase/tap/supabase` (macOS) ou `npm install -g supabase`.

## Correr tudo localmente

### 1. Servidor (Supabase local)

Com o Docker a correr, na raiz do projeto:

```bash
supabase start
```

Na primeira vez descarrega as imagens (alguns minutos). No fim mostra os endereços e as chaves locais.
O `start` aplica todas as migrações de `supabase/migrations`.

Ver os endereços e chaves outra vez:

```bash
supabase status
```

O Supabase Studio (interface web da base de dados) fica em http://127.0.0.1:54323.

Depois de atualizar o código (`git pull`), aplicar só as migrações novas, sem perder os dados locais:

```bash
supabase migration up
```

Apagar a base de dados local e voltar a aplicar todas as migrações (perde os dados locais):

```bash
supabase db reset
```

Parar:

```bash
supabase stop
```

### 2. Testes da base de dados (pgTAP)

```bash
supabase test db
```

Testes da função que lê faturas (não chamam a IA):

```bash
cd supabase/functions/ler-fatura && deno test
```

Para experimentar a leitura de faturas localmente, pôr a chave num ficheiro fora do Git
(`supabase/functions/.env`, com `ANTHROPIC_API_KEY=...`) e servir a função:

```bash
supabase functions serve ler-fatura --env-file supabase/functions/.env
```

Sem a chave, a app mostra "A leitura de faturas ainda não está configurada.".

### 3. App

Criar o ficheiro de configuração local a partir do exemplo e colar a `PUBLISHABLE_KEY`
que aparece em `supabase status`:

```bash
cp ambiente/local.exemplo.json ambiente/local.json
```

Instalar dependências e correr num emulador ou telemóvel ligado:

```bash
flutter pub get
```

```bash
flutter run --dart-define-from-file=ambiente/local.json
```

**Emulador Android:** dentro do emulador, `127.0.0.1` é o próprio emulador. Use
`"SUPABASE_URL": "http://10.0.2.2:54321"` no `ambiente/local.json`.

**Telemóvel físico:** use o IP do computador na rede local, por exemplo
`"SUPABASE_URL": "http://192.168.1.20:54321"`.

O simulador de iOS usa `http://127.0.0.1:54321` sem alterações.

### 4. Testes e análise da app

```bash
flutter analyze
```

```bash
flutter test
```

## Primeira utilização

1. Na app, toque em **Criar conta** (localmente não é pedida confirmação de email).
2. Crie a instituição: fica com o perfil **Administração**.
3. Em **Definições → Pessoas e convites**, convide a equipa por email com o perfil
   **Administração** ou **Cozinha**. À Cozinha pode juntar os extras **Receber mercadoria**
   (rececionista) e **Pratos e menus** (chefe de cozinha). Depois de criar o convite,
   **Partilhar** envia à pessoa um texto com os passos (o endereço vem de
   `--dart-define=LINK_APP=...`; os workflows põem o da versão web).
4. A pessoa convidada cria conta com esse email e entra logo na instituição.
5. Em **Definições → Armazéns**, escolha onde se recebe a mercadoria e o destino das
   transferências (a Cozinha, de onde saem as refeições); em **Definições**, os dias de aviso
   de validade dos alertas.
6. Para trazer o catálogo e o stock de uma vez, **Definições → Importar de Excel**:
   descarregue o modelo, preencha-o e escolha o ficheiro (só a Administração). O stock entra
   como uma receção por armazém ("Stock inicial") e soma ao que já existe. Há um **Lar de
   teste** completo (armazéns, produtos, pratos, menus e stock com validades e preços) em
   `docs/exemplos/dados_teste_importacao.xlsx`. O modelo e o exemplo são gerados por
   `python3 scripts/modelo_importacao.py` (precisa de `pip install openpyxl`); as validades do
   exemplo contam a partir do dia em que se corre o script. Depois de mudar o script, corra-o
   e faça commit dos dois `.xlsx`.

## Projeto Supabase alojado (produção)

1. Criar o projeto em https://supabase.com/dashboard numa região da UE
   (por exemplo *West EU (Ireland)* ou *Central EU (Frankfurt)*).
2. Ligar o projeto local e enviar as migrações:

```bash
supabase link --project-ref <referencia-do-projeto>
```

```bash
supabase db push
```

3. Em *Authentication → Providers → Email*: manter **Confirm email** ligado e
   pôr o comprimento mínimo da palavra-passe em 8.
   Em *Authentication → Emails → Templates → Reset password*, usar o texto de
   `supabase/templates/recuperar.html` (código de 6 algarismos para recuperar a
   palavra-passe; ver `PUBLICACAO.md`, secção 1). Localmente o código aparece no Mailpit
   (http://127.0.0.1:54324).
4. Criar `ambiente/producao.json` com o URL do projeto e a *publishable key*
   (*Project Settings → API Keys*) e compilar com `--dart-define-from-file=ambiente/producao.json`.

## Builds

Precisam de `ambiente/producao.json` (modelo em `ambiente/producao.exemplo.json`). O guia
completo (chaves, Play Console, TestFlight, segredos do GitHub) está em
[`PUBLICACAO.md`](PUBLICACAO.md); o roteiro para quem testa em
[`TESTES_INTERNOS.md`](TESTES_INTERNOS.md).

Android (App Bundle para a Play Store; assinado com `android/key.properties`):

```bash
flutter build appbundle --release --dart-define-from-file=ambiente/producao.json
```

Android (APK para instalar à mão num telemóvel):

```bash
flutter build apk --release --dart-define-from-file=ambiente/producao.json
```

iOS (num Mac com Xcode; o `.ipa` envia-se com a app Transporter):

```bash
flutter build ipa --release --dart-define-from-file=ambiente/producao.json --export-options-plist=ios/ExportOptions.plist
```

Mudar o ícone: substituir `assets/icone/icone.png` (1024×1024) e
`assets/icone/primeiro_plano.png` (ícone adaptativo de Android) e correr:

```bash
dart run flutter_launcher_icons
```

### Integração contínua (GitHub Actions)

- **Testes** (`.github/workflows/testes.yml`): em cada envio, `flutter analyze`,
  `flutter test`, `supabase test db` e `deno test` da função `ler-fatura`.
- **Servidor de produção** (`.github/workflows/servidor.yml`): à mão; aplica as migrações
  no projeto Supabase de produção, publica a função `ler-fatura` e grava a chave da IA
  (sem precisar do projeto no computador; ver `PUBLICACAO.md`, secção 7).
- **Versão web** (`.github/workflows/web.yml`): à mão; publica a app no GitHub Pages
  para testar no browser, por exemplo no iPhone sem TestFlight (`PUBLICACAO.md`, secção 8).
- **Publicar** (`.github/workflows/publicar.yml`): à mão ou com uma etiqueta `v*`; faz os
  builds de Android e iOS e envia-os para o teste interno da Play Console e para o
  TestFlight, se os segredos estiverem configurados.
