# Leitura de faturas: criar o produto que não existe — desenho curto

**Pedido (utilizador):** "Na leitura da fatura, ao validar os produtos, se os produtos não
existirem deve haver a possibilidade de os criar ou associar." Proposta aprovada:
"concordo, avança com os dois".

## Hoje
Uma linha lida da fatura sem produto fica "Por associar" (amarela) com **Escolher produto**
(associa a um produto existente; a app aprende a associação ao registar a receção) e
**Tirar**. Não se pode criar o produto a partir da linha.

## O que muda
- A linha amarela passa a ter **Associar a produto** (o antigo "Escolher produto"),
  **Criar produto** e **Tirar**.
- **Criar produto** abre o formulário de produto novo já preenchido com o que se leu:
  nome a partir da descrição da fatura (se vier toda em maiúsculas passa a "Primeira
  maiúscula"), unidade adivinhada pela unidade da fatura (kg → kg; L/lt/litro → L;
  un/und/uni → un; outra ou nenhuma → por escolher). A pessoa corrige e guarda.
- Ao guardar, volta à receção com a linha **já associada** ao produto novo (como se o tivesse
  escolhido); ao registar a receção a app aprende a associação, como já faz.
- Cancelar o formulário deixa a linha como estava.
- Quem pode: quem regista receções (Administração ou extra "Receber mercadoria"), que já pode
  criar produtos novos (DU.2).

## Abordagens
- **Formulário de produto existente com dados iniciais e que devolve o produto criado**
  (escolhida): reaproveita validações, embalagens e alergénios; nada novo no servidor.
- Criação rápida numa folha só com nome e unidade: mais rápida, mas sem embalagens nem
  alergénios, que depois teriam de ser acrescentados noutro ecrã. Rejeitada.

## Deixado ao construtor
Nomes, a regra exata de maiúsculas, a forma de devolver o produto ao ecrã da receção.
