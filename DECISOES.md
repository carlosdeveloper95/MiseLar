# Decisões

Pormenores decididos durante o desenvolvimento, que não estavam no enunciado.
Cada entrada diz o que se decidiu e porquê. As que mudam comportamento e ainda
precisam de confirmação estão marcadas com **(por confirmar)**.

## Fase 1 — Base, autenticação, instituições e perfis

### Estrutura

- **D1.1** O projeto Flutter fica na raiz do repositório, com `supabase/` ao lado de `lib/`.
- **D1.2** Nome do pacote Dart: `stocklar`. Identificador provisório das apps:
  `pt.stocklar.stocklar` **(por confirmar na fase 8, quando o nome e o domínio forem finais)**.
- **D1.3** O Flutter 3.50 tirou o Material do SDK: a app importa
  `package:material_ui/material_ui.dart` em vez de `package:flutter/material.dart`
  (o go_router já faz o mesmo).
- **D1.4** A configuração (URL e chave do Supabase) entra por `--dart-define-from-file`
  e não fica no código. Usa-se a *publishable key* (a `anonKey` está obsoleta no supabase_flutter).
- **D1.5** Riverpod sem geração de código, com repetição automática desligada
  (`ProviderScope(retry: …)`): os erros aparecem logo com o botão "Tentar outra vez".

### Instituições e utilizadores

- **D1.6** Qualquer pessoa com conta pode criar uma instituição e fica com o perfil
  `administracao` nela. É a forma de "instalar em minutos" sem intervenção nossa.
- **D1.7** Uma pessoa pode pertencer a várias instituições (por exemplo, quem gere
  dois equipamentos). A instituição em que está a trabalhar guarda-se em
  `utilizadores.instituicao_atual_id` e muda-se em Definições.
  `instituicao_atual()` devolve essa, se a pessoa ainda for membro; senão a mais antiga
  de que é membro; senão `null`.
- **D1.8** Tabela `utilizadores` (espelho de `auth.users`, preenchida por trigger) para a app
  poder mostrar o nome e o email dos colegas. É a única tabela sem `instituicao_id`
  (uma pessoa pode pertencer a várias); só se vê o próprio e os colegas da instituição atual.
- **D1.9** Uma instituição tem sempre pelo menos uma pessoa com perfil `administracao`:
  não se pode despromover nem remover a última.
- **D1.10** Dias de alerta de validade guardam-se em `instituicoes.dias_alerta_validade`
  (0 a 365, 7 por omissão). Os armazéns predefinidos entram na fase 2.

### Convites

- **D1.11** Convidar = criar uma linha em `convites` (email + perfil). Quando alguém entra
  na app com esse email **confirmado**, a função `aceitar_convites()` torna-o membro e apaga o
  convite. A app chama-a sempre que carrega a sessão.
  **Não se envia email** de convite por agora (confirmado): a administração avisa a pessoa
  ("instala a app e cria conta com este email"). Enviar o email automaticamente exige
  uma Edge Function com a chave de serviço.
- **D1.12** Só se aceitam convites com email confirmado, para que ninguém crie conta com o
  email de outra pessoa e fique com o acesso dela. No projeto alojado a confirmação de email
  tem de estar ligada; localmente está desligada (o Supabase local confirma logo).
- **D1.13** Não se pode convidar quem já é membro, nem criar dois convites para o mesmo
  email na mesma instituição.

### Segurança

- **D1.14** `anon` não tem acesso a nenhuma tabela nem função. `authenticated` só tem os
  privilégios concedidos tabela a tabela e coluna a coluna (por exemplo, nas instituições
  só pode alterar `nome` e `dias_alerta_validade`, e o RLS só o deixa à administração).
  Um teste pgTAP (`001_estrutura`) verifica estas regras para todas as tabelas e funções,
  incluindo as das fases seguintes.
- **D1.15** As alterações a membros (perfil, remoção) e a escolha de instituição só se fazem por
  funções `security definer`; a tabela `membros` não tem políticas de escrita.
- **D1.16** Erros: as funções SQL levantam mensagens em português simples, que a app mostra
  tal como vêm. Mensagens técnicas do Postgres são substituídas por frases genéricas.
- **D1.17** Palavra-passe com pelo menos 8 caracteres (app e `supabase/config.jsonc`).
  Recuperação da palavra-passe por email fica para depois: precisa de *deep links* na app
  **(por confirmar em que fase)**.

### Números e datas

- **D1.18** Ao ler quantidades: com vírgula, a vírgula é decimal e os pontos são milhares
  (`1.234,5`); sem vírgula, o ponto é decimal (`0.080`), porque muitos teclados numéricos
  só têm ponto. Espaços são ignorados.
- **D1.19** Ao mostrar quantidades: vírgula decimal, até 3 casas sem zeros à direita, e
  milhares separados por espaço a partir de 5 algarismos (regra pt-PT: `1234,5`, `12 345,5`).
  Euros com 2 casas: `12,50 €`.

### Interface

- **D1.20** Tema "azulejo": azul-cobalto como única cor forte sobre fundo branco-azulado;
  amarelo-gema para avisos de validade, vermelho-tomate para faltas e erros, verde para
  "tudo bem". Letra Atkinson Hyperlegible Next (incluída na app, licença OFL), desenhada para
  leitura fácil. Botões com 56 px de altura.
- **D1.21** Só tema claro na v1.

## Fase 2 — Armazéns, produtos, embalagens e alergénios

### Armazéns

- **D2.1** Armazéns não se apagam: desativam-se (e podem ser reativados). O nome é único na
  instituição, sem distinguir maiúsculas.
- **D2.2** "Primeiro armazém ativo" (regra quando falta um predefinido) = o mais antigo
  (data de criação; em empate, por nome). É calculado no servidor por `armazens_predefinidos()`.
- **D2.3** Desativar um armazém predefinido limpa essa escolha; passa a valer a regra do
  primeiro armazém ativo. Não se pode escolher um armazém desativado como predefinido.
- **D2.4** Quando os dois predefinidos estão escolhidos, têm de ser armazéns diferentes
  (uma transferência não pode ter origem igual ao destino). Se só houver um armazém ativo,
  a regra do primeiro ativo dá o mesmo nos dois; o ecrã de transferência avisa.
- **D2.5** Os armazéns e os predefinidos estão em Definições → Armazéns (com atalho no Início).
  A cozinha vê-os; só a administração altera.
- **D2.6** Instituições criadas antes desta migração receberam também "Armazém Geral" e
  "Cozinha" como predefinidos.

### Produtos

- **D2.7** Categoria é texto livre e opcional, com sugestões das categorias já usadas na
  instituição (não há uma lista de categorias para gerir). Produtos sem categoria aparecem
  em "Sem categoria", no fim da lista.
- **D2.8** O nome do produto é único na instituição, sem distinguir maiúsculas.
- **D2.9** Produto e embalagens guardam-se juntos pela função `guardar_produto`, numa só
  transação. A API só deixa ler as tabelas `produtos` e `embalagens`; escrever, só pelas
  funções, que exigem o perfil `administracao`.
- **D2.10** Produtos não se apagam: desativam-se. Desativados não aparecem na lista
  (há um filtro "Mostrar desativados") e não vão aparecer para escolher nas receções e pratos.
- **D2.11** Embalagens não se apagam: tirá-las da lista do produto desativa-as (as receções
  antigas continuam a referi-las). Voltar a pôr a mesma designação reativa a embalagem.
  A designação é única dentro do produto.
- **D2.12** Alergénios guardam-se no próprio produto (lista do enum `alergenio`), sempre pela
  ordem do regulamento e sem repetições.
- **D2.13** Os valores `numeric` são pedidos à API como texto (`coluna::text`) e lidos para
  `Decimal`, para nunca passarem por `double`.

### Por decidir na fase 3

- **D2.14** Proponho **bloquear a mudança de unidade base** de um produto que já tenha
  movimentos (os fatores e o stock deixariam de fazer sentido) **(por confirmar)**.
- **D2.15** Proponho que a receção ofereça sempre, além das embalagens, a própria unidade
  base ("kg avulso"), para registar produto a granel **(por confirmar)**.
- **D2.16** Desativar um armazém que ainda tem stock: proponho **não deixar**, com a mensagem
  "Transfira ou acerte o stock antes de desativar" **(por confirmar)**.
