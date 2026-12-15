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

### Confirmadas no início da fase 3

- **D2.14** Não se pode mudar a unidade base de um produto que já tenha movimentos
  ("Não é possível mudar a unidade base: o produto já tem movimentos.") **(confirmado)**.
- **D2.15** A receção oferece sempre, além das embalagens ativas, a unidade base a granel
  (ex.: "kg a granel"); nesse caso a linha fica sem embalagem e com fator 1 **(confirmado)**.
- **D2.16** Não se pode desativar um armazém com stock ("Transfira ou acerte o stock antes de
  desativar este armazém.") **(confirmado)**.

## Fase 3 — Lotes, movimentos, receção e consulta de stock

### Documentos e movimentos

- **D3.1** Cada operação de stock cria um **documento** (`documentos`: tipo, data, quem
  registou) e os movimentos ficam ligados a ele. É o documento que se anula.
- **D3.2** Os movimentos guardam a **data do documento** (`data`, a data em que a coisa
  aconteceu) e o momento do registo (`registado_em`). Relatórios usam `data`.
- **D3.3** A data de um documento não pode ser no futuro ("A data não pode ser no futuro.").
  "Hoje" é sempre o dia de Lisboa. No ecrã, a data da receção pode recuar até um ano.
- **D3.4** Movimentos nunca se alteram nem apagam (há um gatilho que o impede, mesmo para quem
  tenha acesso direto à base de dados) e a API não deixa inserir movimentos: só as funções.
- **D3.5** Operações de stock da mesma instituição esperam umas pelas outras (bloqueio por
  instituição durante a transação), para o stock nunca ser calculado a meio de outra operação.

### Receção e lotes

- **D3.6** A receção é só do perfil `administracao`, como diz a especificação (a lista da
  cozinha não a inclui). A cozinha não vê o atalho nem o histórico de receções. **(confirmado)**
- **D3.7** Cada linha da receção cria **o seu próprio lote**, mesmo que o código seja igual ao
  de outro lote (os códigos dos fornecedores repetem-se). O lote guarda validade e preço. **(confirmado)**
- **D3.8** Sem código de lote, a app cria um: `L` + data da receção `AAMMDD` + `-` + número
  sequencial do dia (ex.: `L261214-001`).
- **D3.9** Pode receber-se produto já fora de validade (o ecrã avisa a amarelo/vermelho e a
  confirmação diz "já passou"); não se bloqueia porque pode ser para registar e abater logo. **(confirmado)**
- **D3.10** O preço é **por embalagem** (ou por unidade base, a granel) e é opcional
  (donativos). O preço unitário do lote = preço ÷ fator, guardado com 6 casas decimais.
  As quantidades em unidade base guardam-se com 4 casas.
- **D3.11** Produtos ou embalagens desativados não se podem receber. O mesmo produto pode
  aparecer em mais de uma linha (ex.: dois lotes com validades diferentes); ao escolher, a
  lista só assinala "Já está na lista".

### Anulação

- **D3.12** Anular cria um documento `anulacao` com os movimentos inversos: o mesmo tipo,
  quantidade com sinal trocado e a **data do movimento original** (o stock de cada dia passado
  fica certo). O documento original fica marcado como anulado; o motivo é opcional.
- **D3.13** Só anula quem pode registar esse tipo de documento (receção → administração).
  Uma anulação não se anula: regista-se de novo o documento.
- **D3.14** Não se anula uma receção se parte desse stock já foi usada ou mudou de armazém
  (o lote ficaria negativo). A mensagem explica isso. **(confirmado)**

### Consulta de stock

- **D3.15** O stock nunca se guarda: a vista `stock_lotes` soma os movimentos por armazém,
  produto e lote; lotes a zero não aparecem.
- **D3.16** O ecrã Stock (todos os perfis) mostra, por produto, o total e os lotes por ordem
  FEFO (validade mais próxima primeiro; sem validade no fim). Filtro por armazém ("Todos" por
  omissão) e pesquisa. Cores: amarelo "A caducar" até aos dias de alerta da instituição
  (inclusive), vermelho "Fora de validade" a partir do dia seguinte à validade (no próprio dia
  ainda se usa). Faltas (stock negativo sem lote) aparecem a vermelho "Em falta (por acertar)".
- **D3.17** Corrigido: o cliente Supabase ordena por omissão de forma **descendente**; todas
  as listas passaram a pedir `ascending: true` explicitamente (afetava armazéns e produtos).
- **D3.18** Os testes pgTAP usam emails do domínio reservado `teste.invalid`, para não
  colidirem com contas criadas à mão na base local (os testes correm sem `db reset`).

## Fase 4 — Transferências entre armazéns (FEFO)

No início da fase 4 ficaram confirmadas D3.6 (receção só da administração), D3.7 (cada linha
de receção é um lote), D3.9 (aceitar produto fora de validade, com aviso) e D3.14 (não anular
se o stock já foi usado).

- **D4.1** Transferem a administração e a cozinha (como na especificação). Por omissão, a
  origem é o armazém de receção e o destino o armazém de destino das transferências; há um
  botão para trocar os dois. Origem e destino têm de ser diferentes e estar ativos.
- **D4.2** ~~Os lotes saem sempre por FEFO, sem escolha manual de lote.~~ **Corrigida na
  fase 5:** isto contrariava a especificação (§5: "O utilizador pode alterar o lote"). Agora a
  app **sugere** os lotes por FEFO (validade mais próxima primeiro, lotes sem validade no fim;
  em empate, o lote que entrou primeiro e depois o código) e preenche-os a partir da
  quantidade; o utilizador pode "Alterar lotes" e distribuir a quantidade pelos lotes que
  quiser, ou "Repor sugestão". O servidor aceita `"lotes": [{"lote_id", "quantidade"}]` em
  cada linha e valida: lotes do produto, com stock que chegue na origem, sem repetidos, com
  quantidades positivas e a somar exatamente a quantidade da linha. Sem `lotes`, usa FEFO.
  Mudar a quantidade, a embalagem ou a origem volta à sugestão FEFO.
- **D4.3** Só contam lotes com stock positivo. As faltas por acertar (stock negativo sem lote)
  não entram no "disponível".
- **D4.4** Se a origem não tiver stock que chegue, a transferência é **recusada inteira**
  (nada fica gravado), com a mensagem "Não há stock suficiente de "Arroz" em Armazém Geral:
  há 1 kg e pediu 2 kg." Não se transfere stock que o sistema não tem; acerta-se primeiro com
  uma contagem. (É diferente da refeição, onde a especificação manda registar a falta.)
- **D4.5** A quantidade escreve-se na unidade base (por omissão) ou numa embalagem do produto
  (ex.: 3 × Saco 0,5 kg = 1,5 kg). Guarda-se o que foi pedido e, nos movimentos, os lotes.
- **D4.6** Cada produto só aparece uma vez por transferência ("Junte as quantidades numa só
  linha."); a lista para escolher só mostra produtos com stock na origem, com o disponível.
- **D4.7** A transferência é sempre de hoje: o ecrã não pede data (a função aceita uma data
  passada, para uso futuro, mas nunca futura).
- **D4.8** Um produto desativado que ainda tem stock pode ser transferido (para esvaziar o
  armazém); embalagens desativadas não se podem usar.
- **D4.9** Antes de confirmar, a app pede ao servidor a pré-visualização FEFO
  (`previsualizar_transferencia`) e mostra de que lotes sai cada produto. Se entretanto o stock
  mudou e já não chega, explica o que falta e não regista.
- **D4.10** Qualquer perfil vê o histórico de transferências e anula transferências (quem as
  pode registar, anula-as). Só se anula se os lotes ainda estiverem no destino.
- **D4.11** As funções auxiliares (`ler_linha_quantidade`, `planear_fefo`) ficam prontas para
  servir também as refeições (fase 6), contagens e abates (fase 7).

## Fase 5 — Pratos e menus

No início da fase 5 ficaram confirmadas D4.4 (recusar transferências sem stock que chegue) e
D4.7 (transferência sempre de hoje). D4.2 foi corrigida (ver acima).

- **D5.1** O prato tem nome, tipo (Sopa, Prato, Sobremesa, Outro) e pelo menos um
  ingrediente. O nome é único na instituição (sem distinguir maiúsculas). O menu tem nome
  (único) e pelo menos um prato.
- **D5.2** A quantidade por pessoa guarda-se **em unidade base** com 6 casas decimais
  (`numeric(18,6)`: 0,5 g = 0,0005 kg), e guarda-se também a unidade em que foi escrita
  (`unidade_indicada`) para a mostrar igual ("80 g", não "0,08 kg").
- **D5.3** Unidades aceites por unidade base: kg → g ou kg; L → ml ou L; un → un. Por omissão
  o ecrã propõe **g** e **ml** (é como se pensa uma dose por pessoa). A conversão faz-se no
  servidor (`converter_para_base`); uma unidade errada dá "Para "Arroz" use g ou kg.".
  Quantidades que arredondam a zero são recusadas ("demasiado pequena").
- **D5.4** O mesmo produto não pode aparecer duas vezes no mesmo prato, nem o mesmo prato duas
  vezes no mesmo menu (junta-se numa só linha).
- **D5.5** Pratos e menus **não se apagam, desativam-se** (como produtos e armazéns), para não
  estragar o histórico de refeições da fase 6. Um prato desativado deixa de aparecer para
  escolher em menus; um menu desativado deixa de aparecer para servir.
- **D5.6** Produtos (ou pratos) desativados não se podem acrescentar de novo, mas um prato (ou
  menu) que já os tem continua a poder ser editado e guardado.
- **D5.7** Os alergénios **não se guardam**: as vistas `vista_pratos` e `vista_menus`
  calculam-nos (união dos alergénios dos ingredientes / dos pratos), por isso mudar os
  alergénios de um produto muda logo os pratos e menus que o usam. No formulário são
  recalculados no momento, ao acrescentar ou tirar ingredientes/pratos, e aparecem no topo.
- **D5.8** No menu, os pratos ordenam-se por tipo (Sopa, Prato, Sobremesa, Outro) e, dentro de
  cada tipo, pela ordem em que foram escolhidos. Não há reordenação manual.
- **D5.9** Ao editar um prato, os ingredientes são substituídos todos de uma vez (o servidor
  apaga e volta a inserir dentro da mesma transação).
- **D5.10** A cozinha vê pratos e menus (com ingredientes e alergénios) mas não os altera: o
  ecrã fica só de leitura, as rotas "Novo prato"/"Novo menu" não abrem, e o servidor recusa
  ("Só a administração pode fazer esta operação."), incluindo escrita direta nas tabelas.

## Fase 6 — Servir refeição

No início da fase 6 ficaram confirmadas D5.5 (pratos e menus desativam-se, não se apagam),
D5.6 (inativos só ficam onde já estavam) e D5.8 (pratos do menu ordenados por tipo).

- **D6.1** Servem refeições a administração e a cozinha; qualquer uma anula (como nas
  transferências). A anulação usa o `anular_documento` de sempre: cria os consumos inversos,
  nos mesmos lotes, e as faltas sem lote também se anulam. O stock fica exatamente como antes.
- **D6.2** A data vem com hoje e pode escolher-se uma data passada (no ecrã, até 60 dias
  atrás; no servidor, nunca no futuro). Os movimentos ficam com a data da refeição.
- **D6.3** A refeição vem proposta pela hora a que se regista (regista-se depois de servir):
  até às 11h pequeno-almoço, até às 15h30 almoço, até às 18h30 lanche, até às 21h30 jantar,
  depois ceia (e até às 5h ainda ceia).
- **D6.4** O armazém vem com o destino predefinido das transferências (a Cozinha) e pode
  mudar-se para outro armazém ativo.
- **D6.5** Cada linha é um menu ativo × pessoas (número inteiro de 1 a 10 000); o mesmo menu
  não se repete ("Junte as pessoas numa só linha."). Um menu desativado não se serve; um prato
  desativado que ainda esteja num menu ativo sai na mesma (faz parte do menu).
- **D6.6** A saída de cada produto é Σ (quantidade por pessoa × pessoas) de todos os pratos de
  todas as linhas, arredondada a 4 casas no total do produto (0,080 kg × 45 = 3,6 kg).
- **D6.7** "Disponível" na pré-visualização é a soma dos lotes com stock positivo no armazém
  (as faltas antigas não contam). A saída segue o FEFO da fase 4.
- **D6.8** Falta de stock: a confirmação mostra o que falta a vermelho e o botão passa a
  "Servir mesmo assim". O que falta sai num só movimento `consumo` sem lote por produto (stock
  negativo), que aparece no Stock e no histórico; o ecrã de alertas é da fase 7.
- **D6.9** Se já houver uma refeição igual registada (mesmo dia, refeição e armazém, não
  anulada), a confirmação avisa, mas não impede: pode haver dois registos legítimos.
- **D6.10** A pré-visualização diz quanto sairia de lotes fora de validade (na data da
  refeição) e a confirmação avisa. Ver pergunta P6.1.
- **D6.11** Guarda-se a refeição (data, refeição, armazém) e as linhas menu × pessoas; o que
  saiu está nos movimentos. Mudar depois um prato ou um menu não muda refeições passadas (é a
  base do relatório de custos da fase 7).

### Perguntas em aberto

- **P6.1** O FEFO da especificação não exclui lotes fora de validade, por isso uma refeição
  pode consumir primeiro um lote já caducado (a app avisa). Prefere que as refeições (e as
  transferências) **saltem os lotes fora de validade**, deixando-os para o abate?
- **P6.2** Na fase 7, se uma falta já tiver sido acertada por contagem e depois se anular a
  refeição que a criou, a anulação devolve essa quantidade como stock sem lote. Proposta:
  nessa fase, a contagem passa a ser a única forma de acertar e a anulação de uma refeição
  com faltas já acertadas fica recusada.

## Fase 7 — Contagem, abate, alertas e consultas

Respostas às perguntas da fase 6 (com "avança com as propostas"):

- **P6.1 → mantém-se.** O FEFO continua a usar todos os lotes com stock, incluindo os fora de
  validade; a confirmação da refeição avisa e o alerta "Fora de validade" leva ao abate.
- **P6.2 → adotada.** Anular uma refeição (ou outro documento) com faltas sem lote é recusado
  se, depois dela, uma contagem não anulada acertou a falta desse produto nesse armazém:
  "Não é possível anular: a falta de stock desta refeição já foi acertada numa contagem.
  Corrija com uma nova contagem." Anulando primeiro a contagem, a refeição já se anula.

Decisões:

- **D7.1 Contagem.** A data é sempre hoje. Um campo em branco é "não contei" e não mexe nesse
  lote; só se cria `ajuste_contagem` pela diferença (contado − teórico). Guarda-se o teórico e
  o contado de cada linha (`contagem_linhas`). Botão "Confere" copia o teórico de um produto.
- **D7.2 Faltas na contagem.** Contar um produto (pelo menos uma linha) acerta a falta sem
  lote desse produto nesse armazém para zero. O que se encontrou "sem lote" (ou de um produto
  acrescentado à mão) entra num lote novo com código automático, sem validade nem preço.
- **D7.3 Abate.** Um lote por abate, no máximo o stock desse lote no armazém. Motivo
  obrigatório (Fora de validade, Estragado, Outro) e observação opcional (até 200 caracteres).
  O ecrã propõe "Fora de validade" quando o lote já caducou e mostra primeiro os lotes
  caducados.
- **D7.4** Contagens e abates fazem-se e anulam-se por qualquer membro (cozinha incluída), no
  detalhe do movimento (ecrã Movimentos). Os outros documentos anulam-se no seu histórico.
- **D7.5 Alertas.** "Em falta por acertar" = saldo sem lote negativo num armazém; "Fora de
  validade" = validade anterior a hoje; "A caducar" = caduca hoje ou nos próximos N dias
  (Definições, 7 por omissão); "Abaixo do mínimo" = produto ativo com stock total (todos os
  armazéns) abaixo do mínimo. Só lotes com stock positivo. Ordem: falta, fora de validade, a
  caducar (pela validade), abaixo do mínimo (pelo nome). Cada alerta leva à ação: falta →
  Contagem desse armazém; fora de validade → Abate desse lote; abaixo do mínimo → Receção
  para a administração (ação "Receber"; ver P7.2) e Stock para a cozinha, que não recebe;
  a caducar → Stock.
- **D7.6 Movimentos.** Filtros por datas (últimos 30 dias por omissão), armazém, tipo e
  produto; mais recentes primeiro, de 100 em 100 ("Ver mais"). As anulações aparecem como
  "Anulação · <tipo>".
- **D7.7 Custos.** Custo = Σ (quantidade consumida × preço por unidade base do lote); refeições
  anuladas não contam. Custo por pessoa = custo ÷ pessoas servidas (soma das linhas menu ×
  pessoas), também nos totais por dia e por mês (média por pessoa servida e refeição). Lotes
  sem preço contam 0 € e o relatório avisa quantos consumos estão nessa situação; os consumos
  em falta (sem lote) também contam como "sem preço". Vistas: por refeição e por dia (um mês
  de cada vez) e por mês (um ano de cada vez); o servidor aceita no máximo um ano por pedido.
- **D7.8** Na contagem e no abate o armazém vem com o destino das transferências (a
  Cozinha), ou o do alerta de onde se veio.
- **D7.9** `documentos.criado_em` e `movimentos.registado_em` passam a usar `clock_timestamp()`
  (hora real do registo), para a ordem entre documentos gravados na mesma transação ser certa.
- **D7.10** Novo atalho no início: Contagem e Abater em Tarefas; Stock, Movimentos e Custos
  numa nova secção Consultas.

### Respostas

- **P7.1 → sim.** O custo por pessoa é por pessoa servida; não há custo por utente e por dia.
- **P7.2 → sim.** O alerta "Abaixo do mínimo" leva à Receção para a administração.

## Fase 8 — Publicação e testes internos

No início da fase 8 ficaram respondidas P7.1 e P7.2 (ver fase 7).

- **D8.1** A versão release de Android não tinha permissão de Internet (o Flutter só a põe
  nas versões debug e profile): sem ela, a app instalada pela loja não falava com o
  servidor. Acrescentada ao `AndroidManifest.xml` principal.
- **D8.2** Identificador `pt.stocklar.stocklar` nas duas lojas (o que já estava). Ver P8.1.
- **D8.3** Assinatura Android com chave de upload e *Play App Signing*. A chave vem de
  `android/key.properties` ou, no GitHub, de segredos; sem ela, a release fica assinada
  com a chave de debug (serve para testar, não para a loja).
- **D8.4** iOS: assinatura automática gerida pela Apple com a chave da API da App Store
  Connect (sem certificados para guardar à mão); `ITSAppUsesNonExemptEncryption = false`
  (só HTTPS), para o TestFlight não perguntar a cada versão.
- **D8.5** Builds e envios no **GitHub Actions** (workflow *Publicar*, à mão ou com uma
  etiqueta `v*`): o iOS precisa de um Mac e o GitHub tem-nos. Sem os segredos de uma
  loja, o build faz-se na mesma (para confirmar que compila) e não é enviado. O workflow
  *Testes* corre `flutter analyze`, `flutter test` e `supabase test db` em cada envio.
- **D8.6** O número de compilação é o número da execução do workflow (cresce sempre); o
  nome da versão vem do `pubspec.yaml` e fica `0.1.0` nos testes internos.
- **D8.7** Ícone provisório (acompanha o nome provisório): caixa branca com etiqueta
  amarela sobre azul-cobalto, as cores da app; com fundo adaptativo em Android.
- **D8.8** A versão aparece no fundo das Definições ("StockLar · Versão 0.1.0 (12)"), para
  quem testa dizer em que versão viu um problema.
- **D8.9** Faixas de teste: **teste interno** da Play Console (até 100 contas Google, sem
  revisão da Google) e **testadores internos** do TestFlight (pessoas da equipa da App
  Store Connect, sem revisão da Apple). O roteiro de testes segue os critérios de aceitação.
- **D8.10** Revisão a 360 dp (telemóveis pequenos, o tamanho das capturas da Play Store):
  na confirmação da refeição, os botões passam a ficar um por cima do outro em ecrãs
  estreitos (o texto "Servir mesmo assim" partia-se); nos custos, os segmentos passam a
  "Refeição / Dia / Mês". O ecrã de entrada mostra o ícone da app em vez da letra "S".
- **D8.11** O workflow Publicar confirma no APK o pacote, a versão e a permissão de
  Internet, para o erro de D8.1 não voltar.
- **D8.12** Workflow **Servidor de produção** (à mão, com a palavra APLICAR): envia as
  migrações para a Supabase de produção com um token de acesso, para se poder montar e
  atualizar o servidor só com o browser. Não envia `config.jsonc` (as definições de
  autenticação da produção mudam-se no painel da Supabase).
- **D8.13** Contas criadas antes de as migrações chegarem ao servidor não tinham linha em
  `utilizadores` (o gatilho ainda não existia) e a app ficava em "Não foi possível
  carregar". A migração `20261214200000_utilizadores_em_falta` cria as linhas que faltam,
  sem mexer nas que já existem. Pode correr mais do que uma vez.
- **D8.15** O workflow Publicar usa o **Java 21**: o lint do Android Gradle Plugin 9 chama
  APIs do Java 21 e, com o 17, o build do Android falhava ao analisar o plugin da câmara
  (`image_picker_android`). A app continua compilada para Java 17.
- **D8.14** Versão **web** no GitHub Pages (workflow *Versão web*, à mão) para quem tem
  iPhone testar sem conta da Apple. Ligada à mesma Supabase de produção. Os ficheiros do
  motor gráfico vão com o site (`--no-web-resources-cdn`), sem depender de outro servidor.
  O endereço é público; quem não tem conta só vê o ecrã de entrada.

### Perguntas em aberto

- **P8.1** O identificador da app nas lojas (`pt.stocklar.stocklar`) **não se pode mudar**
  depois do primeiro envio, e o nome "StockLar" é provisório. Fica este, ou prefere outro
  (por exemplo com o domínio da instituição, `pt.<dominio>.stocklar`) antes do primeiro envio?
- **P8.2** ~~Apagar a conta dentro da app~~ — **respondida** (2026-12-14): "Apagar a minha
  conta" em *Definições → A minha conta*; ver a secção "Gerir utilizadores" (DU.1, DU.8).
- **P8.3** As duas lojas pedem um **URL de política de privacidade**. Quem a escreve e onde
  fica (site da instituição)? Posso preparar um rascunho com o que a app recolhe (email,
  nome, dados de stock da instituição, servidor na UE) para ser revisto.
- **P8.4** Os envios precisam das contas pagas e dos segredos da secção 4 do
  `PUBLICACAO.md` (contas Google Play e Apple Developer, de preferência em nome da
  instituição). Quem as cria?

## Ler faturas com IA

Pedido: ler a fatura do fornecedor com IA e preencher fornecedor, artigo, descrição,
quantidade e preço. Desenho aprovado em
`docs/superpowers/specs/2026-12-14-ler-faturas-design.md`.

- **DF.1** Opção A: a IA **sugere** e a pessoa **confirma**. Linhas que a app não sabe
  associar ficam **a amarelo** ("Por associar") e a receção não se regista enquanto
  houver alguma. A app nunca cria produtos sozinha.
- **DF.2** A app **aprende por fornecedor**: ao registar uma receção lida de uma fatura,
  guarda "este artigo deste fornecedor = este produto/embalagem, X unidades base por
  unidade faturada" (`artigos_fornecedor`). Na fatura seguinte, essa associação ganha à
  sugestão da IA ("Como da última vez"). A última associação confirmada substitui a anterior.
- **DF.3** Chave do fornecedor: `nif:<dígitos>` quando o NIF lido tem 9 ou mais dígitos,
  senão `nome:<nome normalizado>`; tirada sempre da **leitura**, não do campo escrito à mão
  (escrever "Makro" em vez de "MAKRO Cash & Carry" não muda o que se aprende). Chave do
  artigo: `c:<código>|<unidade>` ou `d:<descrição>|<unidade>` (minúsculas, sem acentos nem
  pontuação); a unidade faz parte da chave (a mesma referência à caixa e à unidade são
  artigos diferentes).
- **DF.4** Os preços na receção passam a ser **com IVA** (os rótulos dizem-no). Preço por
  embalagem = total da linha com IVA ÷ n.º de embalagens; se a quantidade não der
  embalagens inteiras, a linha vai a granel com preço por unidade base. Aviso quando a soma
  das linhas difere do total da fatura em mais de 0,50 €.
- **DF.5** A IA é o Claude (Anthropic), chamado por uma função da Supabase (`ler-fatura`)
  com a chave nos segredos das funções. A função só aceita quem é da administração, recebe
  imagens JPEG/PNG/WebP ou PDF até 8 MB, manda o catálogo ativo da instituição para a IA
  sugerir produtos e **limpa a resposta**: ids que não são do catálogo (ou embalagens de
  outro produto) passam a vazio e a linha fica amarela. O texto da fatura é tratado como
  dados, nunca como instruções.
- **DF.6** Ler outra fatura na mesma receção **acrescenta** linhas; a receção aprende com o
  fornecedor da última fatura lida. A data da receção não muda (é o dia em que chegou).
- **DF.7** Preço preenchido com 2 casas quando é exato ao cêntimo (1,20), senão com até 4.
  Nas linhas a amarelo (ou associadas depois) mostra-se o total da linha da fatura, para
  ajudar a escrever o preço.
- **DF.8** Fotografias reduzidas na app a 2000 px e JPEG 85 % antes de enviar (menos dados
  e mais barato, sem perder a leitura).
- **DF.9** Custo estimado: 3 a 6 cêntimos por fatura. A fatura é enviada à Anthropic para ser
  lida e não é guardada pela app; a política de privacidade (P8.3) tem de o dizer.
- **DF.10** Linhas de **desconto** ou acerto (total negativo) ficam com o total negativo, a
  amarelo e sem produto (nunca entram como preço); contam na soma que se compara com o total
  da fatura.
- **DF.11** Nas linhas lidas da fatura há **Trocar produto**: se o produto aprendido ou
  sugerido estiver errado, troca-se ali (e não tirando a linha e acrescentando à mão), para
  a receção ensinar a associação certa e o erro não voltar na fatura seguinte.
- **DF.12** O catálogo vai para a IA com referências curtas (P1, E1…) em vez dos
  identificadores internos: menos texto a ler e a escrever, mais rápido e mais barato. Se a
  resposta ficar cortada (fatura muito longa), a mensagem pede para fotografar por partes.
- **DF.13** Uma quantidade da fatura absurda (que daria 0 unidades base por unidade) não é
  aprendida e não impede o registo.
- **DF.14** Numa linha a amarelo há três botões: **Associar a produto** (o antigo *Escolher
  produto*), **Criar produto** e **Tirar**. *Criar produto* abre o formulário de produto novo
  com o nome tirado da descrição da fatura (em "Primeira maiúscula" quando a fatura a traz
  toda em maiúsculas) e a unidade base adivinhada pela unidade da fatura: kg/kgs/kilo/quilo →
  kg; l/lt/lts/litro → L; un/und/uni/unid/unidade → un; outra (CX, PACK…) fica por escolher.
  Ao gravar, volta à receção com a linha associada ao produto novo; voltar atrás sem gravar
  deixa a linha amarela. Pode quem pode receber mercadoria (como já acontecia com
  *Produtos → Novo*). A app continua a não criar produtos sozinha (DF.1).
- **DF.15** Depois de *Criar produto*, a quantidade e o preço da linha escrevem-se à mão, como
  depois de *Associar a produto* (a app não adivinha embalagens de um produto acabado de criar).

## Gerir utilizadores

Pedido: a melhor forma de gerir os utilizadores. Escolhida a opção **C — perfis base +
extras** (Administração e Cozinha, mais "Receber mercadoria" e "Pratos e menus" para a
Cozinha). Desenho aprovado em `docs/superpowers/specs/2026-12-14-gerir-utilizadores-design.md`.

- **DU.1** Quem apaga a conta e era o **único membro** de uma instituição deixa-a sem
  membros (os dados ficam; ninguém os vê). Se houver outras pessoas e for a única da
  Administração, a conta **não** se apaga: tem de passar outra pessoa a Administração
  primeiro.
- **DU.2** **Ver** as receções registadas continua aberto a toda a equipa; só **registar**
  (e criar produtos novos e ler faturas) precisa de "Receber mercadoria". Anular receções
  e alterar produtos existentes continuam só da Administração.
- **DU.3** Os colegas veem o **último acesso** uns dos outros na Equipa ("hoje", "ontem",
  "há 3 dias", "nunca"), como já veem o email. Guarda-se no máximo uma vez por hora.
- **DU.4** O link no texto do convite é o da **versão web** (`LINK_APP`, posto pelos
  workflows: `https://<utilizador>.github.io/<repositório>/`); de lá a pessoa cria a conta
  ou segue para a loja quando a app estiver publicada.
- **DU.5** Os extras só existem para a Cozinha: ao passar alguém a Administração, os
  interruptores desaparecem e os extras guardados ficam desligados (a Administração já
  pode tudo).
- **DU.6** No histórico (receções, transferências, refeições, movimentos) o autor vem da
  vista `autores`, que **nunca** dá o email de quem saiu: quem apagou a conta aparece como
  "Conta apagada"; quem saiu sem nome, "Antigo membro"; quem ainda é membro e não tem nome
  aparece pelo email (como antes, e como na Equipa).
- **DU.7** Recuperar a palavra-passe com um **código de 6 algarismos** enviado por email
  (em vez de um link), porque o link abriria o browser e não a app. A mensagem é sempre a
  mesma, haja ou não conta com aquele email.
- **DU.8** Apagar a conta: escrever **APAGAR** para confirmar. Apaga o email e o nome e
  tira a pessoa de todas as instituições; o que registou fica, com "Conta apagada".

### Decisões de execução

- Os testes antigos que esperavam "Só a administração…" para a Cozinha passam às mensagens
  novas ("Não tem permissão para receber mercadoria." / "…alterar pratos e menus.").
- As funções recriadas partem da definição que está na base, só com a verificação trocada.
- Ao apagar a conta, também se limpa a instituição atual da pessoa e o "convidado por" nos
  convites que enviou.
- Os avisos e listas vazias deixam de dizer "a administração" onde quem cria pode ser a
  Cozinha com um extra.
- O campo de palavra-passe aceita um rótulo ("Nova palavra-passe"); os erros de código
  expirado e de palavra-passe igual à anterior têm mensagens próprias.
- Depois de apagar a conta, a saída da sessão é recusada pelo servidor (a conta já não
  existe), mas a app limpa a sessão e volta a *Entrar* na mesma (verificado no browser).

## Importar de Excel

Pedido: importar produtos (e também armazéns, pratos e menus) de uma folha de Excel, com
um modelo e dados de teste. Desenho aprovado em
`docs/superpowers/specs/2026-12-15-importar-excel-design.md`.

- **DE.1** Só a **Administração** importa (*Definições → Importar de Excel*). Antes de
  gravar, a app mostra o que muda em cada folha e os erros por linha; com algum erro,
  **nada** é gravado. A importação nunca apaga nem desativa.
- **DE.2** A app lê o `.xlsx` e verifica o formato (cabeçalhos, números, unidades, tipos,
  alergénios); erros de leitura **não** vão ao servidor. O servidor
  (`importar_catalogo`) verifica as referências e grava pelas mesmas funções da app
  (`guardar_produto`, `guardar_prato`, `guardar_menu`).
- **DE.3** Num produto que já existe, as embalagens do ficheiro acrescentam-se ou mudam
  de unidades; uma que estava **desativada** e volta a aparecer no ficheiro é **reativada**.
  As outras ficam como estão.
- **DE.4** Um armazém repetido no ficheiro é recusado pela app ("O armazém «X» está
  repetido."). Num produto em várias linhas (uma por embalagem), só se compara a
  **Unidade**; categoria, stock mínimo e alergénios vêm da primeira linha.
- **DE.5** Quando um prato usa um produto do ficheiro que tem erros (ou um menu usa um
  prato do ficheiro com erros), a mensagem diz "O produto «X» tem erros na folha
  Produtos." em vez de "não existe".
- **DE.6** Um ficheiro sem linhas de dados (o modelo por preencher) dá "O ficheiro não tem
  dados para importar." Mostram-se até **20** erros e depois "E mais N erros."
- **DE.7** A app aceita ficheiros cujas folhas o Excel guarda em caminho absoluto (como os
  gerados por algumas ferramentas, por exemplo o openpyxl), que o pacote `excel` sozinho
  não lia.
- **DE.8** O modelo vazio vem dentro da app (`assets/modelos/modelo_importacao.xlsx`):
  *Descarregar modelo* partilha-o no telemóvel e descarrega-o na web, com o nome
  `modelo_importacao_stocklar.xlsx`. Os dados de teste (3 armazéns, 49 produtos, 12 pratos,
  4 menus) estão em `docs/exemplos/dados_teste_importacao.xlsx`; os dois ficheiros são
  gerados por `python3 scripts/modelo_importacao.py`.
- **DE.9** Num produto que já existe, uma coluna opcional que **não está na folha**
  (Categoria, Stock mínimo ou Alergénios) deixa esse valor como está. Nos **alergénios**,
  também a **célula vazia** os deixa como estão (decidido pelo utilizador, por segurança);
  para os tirar todos escreve-se **«Nenhum»** (sozinho na célula). Na Categoria e no Stock
  mínimo, a célula vazia continua a querer dizer "fica vazio", como diz o desenho.
- **DE.10** Células com **fórmulas** numéricas ou com **erros do Excel** (#REF!, #N/A…) dão
  "A coluna «X» tem uma fórmula. Escreva só o valor (copiar e colar valores)." ou "…tem um
  erro do Excel (#REF!)." e essa linha não é lida.
- **DE.11** Os erros do próprio servidor numa linha (texto demasiado comprido, número
  demasiado grande, valor fora dos limites) aparecem numa frase simples em português,
  nunca na mensagem técnica.

### Decisões de execução

- O pacote `excel` (4.0.6, o mais recente) obriga a versões mais antigas de `archive`,
  `image` e `xml`; a análise e todos os testes passam.
- A correção das mensagens (DE.5) vem numa migração nova
  (`20261215110000_importar_catalogo_mensagens.sql`) e não na primeira, para o caso de esta
  já ter sido aplicada no servidor de produção.
- Se a base mudar entre a verificação e o *Importar* e aparecerem erros, o ecrã mostra-os
  em vez de "Importação concluída."
- As correções DE.9 a DE.11 vêm noutra migração nova
  (`20261215120000_importar_catalogo_correcoes.sql`), pela mesma razão.

### Importar stock

Pedido: um ficheiro Excel para criar um Lar de teste com tudo o que é preciso para testar,
incluindo stock. Desenho aprovado em `docs/superpowers/specs/2026-12-15-importar-stock-design.md`.

- **DE.12** Folha nova **Stock** no mesmo ficheiro e no mesmo ecrã: uma linha por lote, com
  Armazém, Produto, Quantidade (obrigatórios), Embalagem, Validade, Lote e Preço. Sem
  embalagem, a quantidade e o preço são na unidade base; com embalagem (tem de existir no
  produto, maiúsculas não contam), em embalagens e preço por embalagem.
- **DE.13** O stock entra como **uma receção por armazém**, de **compra**, com a data de
  hoje e o fornecedor **"Stock inicial"**. Não há um tipo de origem novo: as versões da app
  já instaladas não o conheceriam e deixariam de abrir o histórico.
- **DE.14** O stock **soma** ao que existe (nunca substitui). Se um armazém do ficheiro já
  tiver stock, a pré-visualização avisa "O «X» já tem stock: a importação soma ao que
  existe." mas deixa importar. Para corrigir depois: anular a receção ou fazer uma contagem.
- **DE.15** O resumo mostra "Stock: N lotes em M armazéns". Tudo ou nada como o resto da
  importação; as linhas de stock contam para as 3000.
- **DE.16** Validade aceita data do Excel, `dd/mm/aaaa` (também com um dígito no dia e no mês)
  ou `aaaa-mm-dd`; uma data que não existe (31/02) dá "Validade inválida. Use dd/mm/aaaa.".
  Pode-se importar um lote já fora de validade (como na receção, D3.9).
- **DE.17** Um armazém ou produto do Stock pode vir nas outras folhas do mesmo ficheiro; se
  tiver erros lá, o erro do Stock diz "tem erros na folha …". Produto ou armazém desativado e
  embalagem desativada dão erro na linha.
- **DE.18** O ficheiro de exemplo é um **Lar de teste** completo: 3 armazéns, 49 produtos,
  12 pratos, 4 menus e 56 lotes com preços, alguns a caducar nos próximos dias, um já fora de
  validade e vários produtos abaixo do stock mínimo (para ver os alertas, abater e os
  custos). As validades contam a partir do dia em que o ficheiro é gerado (está escrito nas
  Instruções); para datas frescas, voltar a correr o script. As pessoas não vêm no Excel:
  convidam-se em *Definições → Pessoas e convites*.
- Migração nova `20261215130000_importar_stock.sql` (a função é recriada; o resto fica igual).
  Na pré-visualização a receção também é feita e desfeita, para os erros dela aparecerem
  antes de gravar.
