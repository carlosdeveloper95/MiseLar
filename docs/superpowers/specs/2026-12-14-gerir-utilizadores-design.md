# Gerir utilizadores — desenho

Data: 2026-12-14. Estado: aprovado (2026-12-14).

## Intenção

A instituição vai ter mais pessoas a usar o StockLar no dia a dia: a administração, o
rececionista de material, o chefe de cozinha e o resto da cozinha. Hoje só há dois perfis
(Administração e Cozinha) e quem recebe mercadoria ou faz pratos e menus tem de ser
Administração — o que lhe dá também a equipa, as definições e a anulação de receções.
Além disso, entrar na equipa é frágil (o convite não chega a ninguém, a pessoa tem de
adivinhar que email usar), quem se esquece da palavra-passe fica de fora e não é possível
apagar a conta dentro da app (exigência das lojas, P8.2).

O objetivo é que cada pessoa tenha só o acesso que o seu trabalho pede, que juntar alguém
à equipa seja simples, e que ninguém fique bloqueado nem com acesso a mais.

## Objetivos

1. **Perfis base + extras.** Mantêm-se os perfis Administração (tudo) e Cozinha (dia a
   dia). A quem é Cozinha podem ligar-se dois extras:
   - **Receber mercadoria** — registar receções (incluindo ler faturas com IA), ver a
     lista de receções e criar um produto novo que chega pela primeira vez.
   - **Pratos e menus** — criar, alterar, ativar e desativar pratos e menus.
2. **Partilhar convite.** No convite pendente, "Partilhar convite" abre a folha de
   partilha do telemóvel (WhatsApp, email, SMS…) com um texto pronto.
3. **"Esqueci-me da palavra-passe"** no ecrã Entrar, com código de 6 algarismos por email.
4. **Definições → A minha conta**: mudar o nome, mudar a palavra-passe, apagar a conta.
5. **"Último acesso"** de cada pessoa no ecrã Equipa.

## Não-objetivos

- A app continua a **não enviar emails de convite** (decisão anterior). O convite é
  partilhado pela própria administração.
- Sem "desativar temporariamente": remover e voltar a convidar faz o mesmo e o histórico
  fica.
- Sem permissões configuráveis caixa a caixa (opção B, recusada) nem perfis novos
  (opção A, recusada).
- Sem registo/auditoria de alterações à equipa.
- Sem entrar com Google/Apple, sem autenticação de dois fatores.

## Anti-objetivos (falha mesmo que "funcione")

- Uma permissão que só esconde o botão: **toda a regra é verificada no servidor** (funções
  `security definer` e RLS). Quem não tem o extra não consegue fazer a operação nem
  chamando a API diretamente.
- Uma instituição que fica sem ninguém da Administração (já garantido hoje; tem de
  continuar, incluindo ao apagar a conta).
- Perder ou falsear histórico: movimentos, receções e refeições de quem sai ou apaga a
  conta ficam, com o nome substituído por "Conta apagada" no caso de apagar.
- Partir as versões da app que já estão instaladas enquanto as pessoas não atualizam.

## Decisões tomadas com o utilizador

- Opção **C — perfis base + extras** (2026-12-14). Opções consideradas:
  - **A. Perfis fixos** (Administração, Receção, Chefe de cozinha, Cozinha): o mais simples
    de escolher, mas cada combinação nova (chefe que também recebe) obriga a mexer no
    programa.
  - **B. Permissões por pessoa** (caixas para tudo): flexível, mas cada convite obriga a
    pensar, é fácil dar acesso a mais e multiplica os casos a testar.
  - **C. Perfis base + 2 extras**: cobre as funções que a instituição tem (rececionista =
    Cozinha + Receber mercadoria; chefe = Cozinha + Pratos e menus; quem faz as duas liga
    as duas), e quem convida só decide duas coisas. **Escolhida.**
- Os extras são exatamente os dois acima. A **anulação de receções**, os produtos
  existentes (alterar, ativar/desativar), armazéns, equipa, convites e definições da
  instituição ficam só da Administração.
- Partilhar convite, código para recuperar a palavra-passe, A minha conta com apagar
  conta, e último acesso — propostos e aceites.
- **Quem sai continua com o nome no histórico** (2026-12-14). Hoje quem é removido
  deixa de aparecer pelo nome em movimentos, receções, transferências e refeições (a
  política `utilizadores_ver` só mostra membros atuais). Passa a mostrar-se o **nome** de
  quem registou algo na instituição, mesmo que já não seja membro — **nunca o email**. Quem
  apagou a conta aparece como "Conta apagada". Recusada: mostrar só "Antigo membro".
- **P8.2** fica respondida: "Apagar a minha conta" em *Definições → A minha conta*, com
  confirmação; recusada se a pessoa for a única administradora de uma instituição onde
  há mais gente; os movimentos ficam com o nome apagado.

## Como funciona

### Permissões

| Operação | Administração | Cozinha | Cozinha + Receber | Cozinha + Pratos e menus |
|---|---|---|---|---|
| Servir refeições, transferências, contagens, abates, consultas | sim | sim | sim | sim |
| Registar receção, ler fatura, ecrã Receções | sim | — | sim | — |
| Criar produto novo | sim | — | sim | — |
| Alterar / ativar / desativar produto existente | sim | — | — | — |
| Anular receção | sim | — | — | — |
| Criar/alterar/ativar pratos e menus | sim | — | — | sim |
| Armazéns, equipa, convites, definições da instituição | sim | — | — | — |

Os extras só fazem sentido para Cozinha. Ao mudar alguém para Administração os extras
deixam de contar (podem ficar guardados ou ser limpos — escolha do construtor); ao mudar
de Administração para Cozinha a pessoa fica sem extras até alguém os ligar.

### Base de dados

- `membros` e `convites` ganham duas colunas booleanas, `pode_receber` e
  `pode_pratos_menus`, `not null default false`. O convite aceite passa os extras para o
  membro (`aceitar_convites`).
- Funções auxiliares, no padrão de `e_administracao()`: `pode_receber()` e
  `pode_pratos_menus()` (verdadeiras para Administração ou para Cozinha com o extra), e
  equivalentes `exigir_…` que falham com a mesma mensagem/`errcode 42501` do padrão atual
  ("Não tem permissão para …").
- Funções que hoje chamam `exigir_administracao()` e passam a pedir o extra:
  - Receber: `registar_rececao`, `catalogo_para_fatura`, `associacoes_fatura`;
    `guardar_produto` **só quando cria** um produto novo (sem id); alterar um existente
    continua a exigir Administração.
  - Pratos e menus: `guardar_prato`, `guardar_menu`, `definir_prato_ativo`,
    `definir_menu_ativo`.
  - Continuam só Administração: `anular_documento`, `definir_produto_ativo`,
    `alterar_perfil_membro`, `remover_membro`, e as políticas de armazéns, convites e
    instituições.
  - **Ler** receções continua aberto a todos os membros, como hoje (`rececoes_ver`,
    `rececao_linhas_ver`, `documentos_ver`, `artigos_fornecedor_ver`): o histórico de
    movimentos, lotes, stock, alertas e custos da Cozinha dependem destas tabelas e os
    preços já se veem no ecrã Custos. O que se restringe no servidor é **escrever**
    (registar, associar artigos, criar produto, anular). O ecrã Receções só aparece a quem
    pode receber. *(Decisão do desenho: os preços não são segredo para a Cozinha.)*
- **Nomes no histórico**: o servidor passa a dar o nome (e se a conta foi apagada) de
  qualquer pessoa que tenha registos na instituição atual, sem o email — por exemplo uma
  view só com `id`, `nome` e `apagada`, que o PostgREST consiga embutir a partir das FKs
  existentes. A tabela `utilizadores` e a sua política ficam como estão (as versões
  instaladas pedem `utilizadores(nome, email)` e continuam a funcionar, só sem o nome de
  quem saiu). A app nova usa essa via no histórico e mostra "Conta apagada" quando é o
  caso. O pgTAP prova que o email de quem saiu não se lê por nenhuma via.
- Nova função para a administração mudar perfil e extras de um membro de uma vez (por
  exemplo `alterar_membro(p_utilizador_id, p_perfil, p_receber, p_pratos_menus)`), com a
  mesma regra de "fica sempre uma pessoa da Administração". `alterar_perfil_membro` mantém-se
  para as versões da app já instaladas.
- `utilizadores` ganha `ultimo_acesso_em timestamptz`. Uma função `registar_acesso()`
  chamada pela app quando abre (e quando volta ao primeiro plano) atualiza-a, no máximo uma
  vez por hora. Não se usa `auth.users.last_sign_in_at` porque a app fica com a sessão
  aberta durante semanas e esse campo não muda.
- Apagar conta: `apagar_minha_conta()` (`security definer`):
  1. recusa se a pessoa for a única Administração de alguma instituição onde há mais
     membros (mensagem que diz qual instituição e o que fazer: passar alguém a
     Administração primeiro);
  2. se for o único membro de uma instituição, essa instituição fica sem ninguém —
     o construtor decide se a apaga (com tudo o que tem) ou a deixa órfã; a recomendação é
     **apagá-la**, porque ninguém mais a pode ver e os dados são só dessa pessoa;
  3. remove as filiações e os convites que enviou ficam (`convidado_por` passa a null);
  4. anonimiza a linha em `utilizadores` (email e nome deixam de existir; a app mostra
     "Conta apagada");
  5. apaga o utilizador de `auth.users`.
  Hoje `movimentos.utilizador_id` e outras tabelas referenciam `utilizadores` sem cascata e
  `utilizadores.id` referencia `auth.users` com cascata — apagar em `auth.users` falha ou
  apaga histórico. O construtor muda isto (por exemplo, retirar a FK
  `utilizadores → auth.users` e passar a anonimizar num trigger de remoção, ou fazer a
  remoção numa edge function com a chave secreta só no servidor). O pgTAP prova que o
  histórico fica e que o login deixa de existir.

### App

- `Sessao` ganha `podeReceber` e `podePratosMenus` (lidos de `membros`). Tudo o que hoje
  usa `eAdministracao` para receção, produto novo, pratos e menus passa a usar a permissão
  certa: rotas (`Rotas.soAdministracao` divide-se por permissão), botões, o cartão de
  alertas do Início (`podeReceber`), o ecrã Receções (anular continua só Administração).
- **Equipa**: cada pessoa mostra o perfil, os extras ligados (etiquetas) e "Último acesso:
  hoje / ontem / há 5 dias / nunca". Tocar abre a folha atual, com o perfil e dois
  interruptores para os extras (só visíveis quando o perfil é Cozinha).
- **Convidar pessoa**: a folha ganha os mesmos dois interruptores. Depois de criar o
  convite, oferece logo "Partilhar convite".
- **Partilhar convite**: texto em pt-PT com o nome da instituição, o email com que a
  pessoa tem de criar conta (sublinhando que tem de ser esse), o perfil, e os passos
  (instalar, Criar conta com esse email, confirmar o email, entrar). Inclui um link para
  instalar/abrir a app se estiver configurado no build (por exemplo o endereço da versão
  web); sem link configurado, o texto não tem link.
- **Entrar → "Esqueci-me da palavra-passe"**: pede o email, envia o código, depois pede
  código + nova palavra-passe (mínimo 8, com o mesmo campo de palavra-passe de criar conta)
  e entra. Mensagem neutra quando o email não existe (não revela quem tem conta).
- **Definições → A minha conta** (para todos os perfis): nome (editável), email (só
  leitura), "Mudar palavra-passe", "Apagar a minha conta" (confirmação escrevendo
  `APAGAR`, explica o que fica e o que desaparece; depois sai da sessão e volta a Entrar).

### Servidor de email e configuração

- O código de recuperação precisa do modelo de email *Reset password* da Supabase com
  `{{ .Token }}`. Local: `supabase/config.jsonc` aponta para um modelo em
  `supabase/templates/`. Produção: passo manual no painel (*Authentication → Emails →
  Templates*), documentado no `PUBLICACAO.md`.
- O email da Supabase sem SMTP próprio só envia para a equipa do projeto. Recuperar a
  palavra-passe só funciona para toda a gente depois de configurar SMTP (já previsto no
  `PUBLICACAO.md` §5).
- **Segurança dos convites**: o convite é aceite por quem entrar com aquele email
  confirmado. Com *Confirm email* desligado (o que o `PUBLICACAO.md` aconselha para os
  primeiros testes), a Supabase dá o email como confirmado e qualquer pessoa que crie conta
  com o email convidado entra na instituição. O `PUBLICACAO.md` passa a dizer isto
  claramente: ligar *Confirm email* (com SMTP) antes de convidar pessoas de fora do grupo
  de teste.
- A Google pede também um link na web para apagar a conta: a versão web (GitHub Pages)
  serve para isso — o mesmo ecrã A minha conta. O `PUBLICACAO.md` regista o endereço a
  indicar na loja.

## Restrições

- Mesmas regras do projeto: tabelas e colunas em português `snake_case`, UI em pt-PT,
  RLS em todas as tabelas, funções `security definer` com `search_path = ''`, nada
  executável por `anon`, revokes/grants explícitos no fim de cada migração.
- Migrações novas (nunca editar as já aplicadas em produção).
- pgTAP primeiro para cada regra do servidor; testes unitários e de widget na app.
- A chave secreta da Supabase nunca vai para a app.
- Versões antigas da app continuam a funcionar contra a base nova.
- Registar as decisões de pormenor no `DECISOES.md`; marcar P8.2 como respondida.

## Deixado ao construtor

- Nomes exatos das funções e colunas novas, e a forma de mudar as FKs para apagar contas.
- Se os extras se limpam ao passar a Administração.
- O texto exato do convite e onde vive o link de instalação (dart-define).
- Pacote para a folha de partilha (por exemplo `share_plus`) e o comportamento na web.
- A ordem das tarefas e como se dividem as migrações.
