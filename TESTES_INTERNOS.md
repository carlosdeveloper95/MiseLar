# Testes internos — roteiro

Para quem testa o StockLar no telemóvel (Android pela Play Store, iPhone pelo TestFlight).
Faça os passos por ordem numa instituição de teste. Cada passo diz o que deve acontecer;
se acontecer outra coisa, registe um problema (fim da página).

**Antes de começar:** duas pessoas, cada uma com o seu telemóvel e o seu email:

- **A** fica com o perfil **Administração** (cria a instituição);
- **C** fica com o perfil **Cozinha** (é convidada).

Dica: a versão que está a testar aparece no fundo de **Definições**.

---

## 1. Conta e instituição

1. **A**: instalar, *Criar conta*, confirmar o email, entrar. Criar a instituição
   "Lar de Teste". → Aparece o início com "Tarefas" e "Alertas".
2. **A**: *Definições → Pessoas e convites* → convidar o email de **C** como **Cozinha**.
3. **C**: instalar, criar conta com esse email. → Entra logo no "Lar de Teste".
4. **C**: abrir *Definições*. → Não pode mudar o nome nem os dias de aviso.

## 2. Armazéns e produtos (A)

1. *Definições → Armazéns*: devem existir **Armazém Geral** e **Cozinha**; o Geral é onde
   se recebe, a Cozinha o destino das transferências.
2. *Produtos → Novo*: **Arroz carolino**, unidade kg, mínimo 10 kg, embalagem
   **Pacote 1 kg** (fator 1).
3. Criar **Leite meio-gordo** (L, alergénio **Leite**, embalagem Pacote 1 L) e
   **Frango inteiro** (kg).
4. **C**: abrir *Produtos* e tentar criar ou alterar. → Não pode.

## 3. Receção e stock (A)

1. *Receber mercadoria* no Armazém Geral:
   - Arroz: **6 × Pacote 1 kg**, lote A, validade **10/01**, preço 1,20 €;
   - Arroz: 4 kg, lote B, validade **05/01**;
   - Leite: 10 × Pacote 1 L, validade daqui a 3 dias;
   - Frango: **4 kg**, preço 3,90 €/kg.
   → Confirmação antes de gravar. No *Stock*, o Geral tem **10 kg** de arroz (6 + 4).
2. O alerta **Abaixo do mínimo** não aparece para o arroz (10 kg ≥ 10 kg); o leite
   aparece em **A caducar**.
3. **Ler fatura** (precisa da chave da IA, `PUBLICACAO.md` secção 7): numa receção nova,
   *Ler fatura* → fotografar uma fatura real de um fornecedor.
   → Fornecedor preenchido; cartão com número, data e total da fatura; cada artigo numa
   linha, com o produto sugerido ou **a amarelo** ("Por associar"); preços **com IVA**.
   Cada amarela tem *Associar a produto*, *Criar produto* e *Tirar*. Associe as amarelas
   (escrever a quantidade) ou tire-as, confira quantidades e preços e registe.
   Numa linha de um produto que ainda não existe: *Criar produto* → o formulário abre com o
   nome da fatura (sem as maiúsculas todas) e a unidade quando a fatura a diz (KG, L, UN);
   gravar → volta à receção com a linha já associada ao produto novo. Voltar atrás sem
   gravar → a linha continua amarela.
4. Repita com **outra fatura do mesmo fornecedor** com artigos iguais: esses artigos vêm
   agora com "Como da última vez" e as quantidades certas.
5. Numa fatura com uma linha de **desconto**: aparece a amarelo com o total negativo; tire-a.
   Numa linha com o produto errado, *Trocar produto*; na fatura seguinte desse fornecedor já
   vem o produto certo.
6. Uma fatura **longa** (40 linhas ou mais): lê tudo, ou pede para fotografar por partes.
7. Fotografar algo que **não é uma fatura** → "Não encontrei artigos neste documento. É uma
   fatura?" e o formulário fica como estava.

## 4. Transferência com FEFO (C)

1. *Transferir* do Geral para a Cozinha: **4 kg de arroz**. → A sugestão tira primeiro do
   lote de **05/01** (o que caduca antes).
2. Transferir também o frango e o leite para a Cozinha.
3. *Início*: o arroz continua fora de **Abaixo do mínimo** (o mínimo conta o stock de
   todos os armazéns: continua a haver 10 kg).

## 5. Pratos e menus (A)

1. Prato **Arroz doce**: arroz **0,080 kg** por pessoa e leite 0,150 L. → O prato mostra o
   alergénio **Leite**.
2. Prato **Frango assado**: frango **0,180 kg** por pessoa.
3. Menu **Menu normal** (Frango assado + Arroz doce) e menu **Dieta** (só Frango assado).
   → O Menu normal mostra o alergénio **Leite**.

## 6. Servir refeição (C)

1. *Servir refeição*: Almoço, hoje, Cozinha. **Menu normal × 45** → *Servir*: a
   confirmação mostra **3,6 kg** de arroz (0,080 × 45). Tocar em **Corrigir**.
2. Mudar para **Menu normal × 30** e acrescentar **Dieta × 8**. Na confirmação:
   - arroz **2,4 kg** (0,080 × 30); frango **6,84 kg** (0,180 × 38);
   - há só **4 kg** de frango: aparece a vermelho que faltam **2,84 kg** e o botão diz
     **Servir mesmo assim**.
3. Servir. → No *Stock*, a Cozinha tem o frango em **−2,84 kg "Em falta (por acertar)"**;
   no início aparece o alerta **Em falta por acertar**.
4. Ver o stock da Cozinha e servir um **Lanche, Dieta × 2**. Depois, *Servir refeição →
   histórico* → abrir o lanche → **Anular refeição**. → O stock volta exatamente ao que
   estava antes do lanche.

## 7. Contagem e abate (C)

1. No alerta **Em falta por acertar**, tocar em **Contar** → abre a contagem da Cozinha.
2. Escrever no arroz o que "contou" (por exemplo menos 0,2 kg) e no frango **0** em
   "Encontrado sem lote". Deixar o resto em branco.
3. *Registar contagem* → a confirmação mostra só as diferenças. Registar. → O alerta de
   falta desaparece; no *Stock* não há valores negativos.
4. Tentar anular o **almoço** do passo 6 (a falta já foi acertada). → A app recusa e
   explica porquê.
5. *Abater*: escolher o lote de leite, quantidade **Tudo**, motivo **Estragado**. → Pede
   confirmação; depois o leite sai do stock.
6. *Movimentos*: aparecem a contagem e o abate; tocar no abate → **Anular abate** → o leite
   volta.

## 8. Consultas

1. *Movimentos*: filtrar por **Tipo = Consumo (refeição)** e por produto **Frango**.
2. *Custos*: o almoço mostra o custo e o custo por pessoa; como o lote B de arroz não tem
   preço, aparece o aviso de **consumos sem preço**. Ver também **Por dia** e **Por mês**.

## 9. Isolamento entre instituições

1. **C**: criar conta nova com outro email e criar a instituição "Outro Lar". → Não vê nada
   do "Lar de Teste" (produtos, stock, refeições).

## 10. Pessoas e contas

1. **A**: *Definições → Pessoas e convites*. → Cada pessoa mostra o perfil, o email e o
   **Último acesso** ("hoje", "ontem", "há 3 dias" ou "nunca").
2. **A**: tocar em **C**, ligar **Receber mercadoria** e *Guardar*. → Aparece a etiqueta
   "Receber mercadoria" por baixo de C.
3. **C**: fechar e voltar a abrir a app. → No início aparece *Receber mercadoria*; consegue
   registar uma receção e criar um produto novo, mas **não** consegue alterar um produto
   existente nem anular uma receção. Em *Definições → A minha conta* o perfil diz
   "Também: Receber mercadoria".
4. **A**: desligar o extra e ligar **Pratos e menus**. → **C** (depois de reabrir) já não vê
   *Receber mercadoria*, mas pode criar e alterar pratos e menus.
5. **A**: *Convidar pessoa* com um terceiro email, Cozinha, com um extra → *Criar convite* →
   **Partilhar** (na mensagem do fundo, ou o ícone ao lado do convite). → Abre a folha de
   partilha do telemóvel com um texto com o nome da instituição, o perfil, o email a usar,
   os passos e o endereço da versão web. Envie-o por WhatsApp ou email e confirme que se lê
   bem.
6. **C**: *Sair* → *Esqueci-me da palavra-passe* → email de C → *Enviar código*. → Chega um
   email com um **código de 6 algarismos** (precisa do modelo *Reset password* e do SMTP,
   `PUBLICACAO.md` secção 1). Escrever o código e uma palavra-passe nova. → Entra na app;
   da vez seguinte, entra com a nova. Um código errado mostra "O código está errado ou já
   expirou. Peça outro."
7. **C**: *Definições → A minha conta → Mudar palavra-passe*. → Pede a nova duas vezes; se
   forem diferentes avisa; ao guardar diz "Palavra-passe mudada."
8. **A** (única pessoa da Administração): *Apagar a minha conta* → escrever APAGAR. →
   **Recusa**: tem de passar outra pessoa a Administração primeiro.
9. Com uma conta de teste que registou alguma coisa (por exemplo **C** com o extra de
   receber): *Apagar a minha conta* → escrever **APAGAR** → *Apagar conta*. → Volta ao ecrã
   de entrada e já não consegue entrar com aquele email. **A** deixa de ver essa pessoa na
   Equipa, e no histórico o que ela registou aparece como "Registada por **Conta apagada**".

## 11. Importar de Excel

1. **A**: *Definições → Importar de Excel → Descarregar modelo*. → No telemóvel abre a
   folha de partilha com `modelo_importacao_stocklar.xlsx`; na web o ficheiro descarrega.
   Abre no Excel com as folhas Instruções, Armazéns, Produtos, Pratos, Menus e Stock.
2. **A**: *Escolher ficheiro* → o modelo sem nada preenchido. → "O ficheiro não tem dados
   para importar."
3. **A**: escolher `docs/exemplos/dados_teste_importacao.xlsx` (numa instituição de
   teste). → Mostra "Armazéns: 1 novo, 2 atualizados", "Produtos: 49 novos", "Pratos: 12
   novos", "Menus: 4 novos" e "Stock: 56 lotes em 3 armazéns". Nada foi gravado ainda.
4. **A**: no Excel, trocar num prato um produto por um que não existe (por exemplo
   "Batata doce") e escolher outra vez. → Erro com a folha e a linha; *Importar* fica
   desligado e nada é gravado.
5. **A**: escolher o ficheiro certo → *Importar*. → "Importação concluída."; Produtos,
   Pratos, Menus e Armazéns mostram os dados (com os alergénios nos pratos e menus). No
   Início há alertas: um lote fora de validade (Iogurte natural, lote IO-70), lotes a caducar
   e produtos abaixo do mínimo. O *Stock* mostra os lotes com validades e o histórico de
   receções tem três receções "Compra · Stock inicial", uma por armazém, com os valores.
6. **A**: escolher o mesmo ficheiro outra vez. → Só "atualizados", sem nada repetido, e um
   aviso por armazém "O «Armazém Geral» já tem stock: a importação soma ao que existe."
   (não importar, senão o stock fica a dobrar; se acontecer, anule as receções novas).
   Depois, no Excel, apagar os alergénios de um produto (célula vazia) e importar. → O
   produto continua com os alergénios. Escrever **Nenhum** nessa célula e importar. → O
   produto fica sem alergénios.
7. **A**: no Excel, na folha Stock, escrever uma embalagem que o produto não tem e uma
   validade 31/02/2027. → Erros nessas linhas; nada é gravado.
8. **C**: em *Definições* não aparece *Importar de Excel*.

## 12. Uso no dia a dia

- Sem rede (modo de avião): a app mostra uma mensagem simples em português; com a rede de
  volta, tentar outra vez funciona.
- Rodar o telemóvel e usar letra grande (definições do telemóvel): tudo legível.
- Fechar a app a meio de uma refeição e voltar: não fica nada registado sem confirmação.

---

## Como registar um problema

Para cada problema, envie:

1. a **versão** (fundo das *Definições*) e o telemóvel (marca, modelo);
2. o **perfil** (Administração ou Cozinha);
3. os **passos** para o repetir;
4. o que **esperava** e o que **aconteceu**;
5. uma **captura de ecrã**.

No TestFlight pode também enviar a captura com comentário: tire a captura e toque em
**Partilhar beta feedback**. Na Play Store, use o email combinado com a equipa.
