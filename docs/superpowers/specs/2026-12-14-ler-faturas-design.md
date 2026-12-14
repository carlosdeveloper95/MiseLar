# Ler faturas com IA na receção — desenho

Data: 2026-12-14. Estado: aprovado pelo utilizador ("avança com isso") na forma resumida;
este documento escreve-o por extenso.

## Intenção

Na receção, em vez de escrever tudo à mão, a administração fotografa (ou escolhe em PDF) a
fatura do fornecedor. A app lê-a com IA e preenche o fornecedor e, para cada artigo, o
produto do catálogo, a descrição da fatura, a quantidade e o preço. Serve para poupar tempo
e evitar erros na tarefa com mais escrita da app.

## Objetivos

- Botão **"Ler fatura"** no ecrã "Receber mercadoria": tirar fotografia, escolher
  fotografia ou escolher PDF.
- Preencher: fornecedor (origem passa a Compra), e uma linha por artigo com produto
  sugerido, embalagem, quantidade convertida e preço por embalagem **com IVA**.
- Cada linha mostra a descrição (e o código do artigo, se houver) tal como vem na fatura.
- **Opção A (escolhida):** a app sugere o produto do catálogo; o que não tem correspondência
  segura fica **a amarelo** ("por associar") e não se pode registar a receção enquanto
  houver linhas amarelas. Nunca cria produtos sozinha.
- **Aprender:** ao registar, guarda "fornecedor + artigo da fatura → produto, embalagem e
  conversão". Nas faturas seguintes desse fornecedor, essa associação ganha à sugestão da IA.
- Preço com IVA (as IPSS normalmente não recuperam o IVA). Mostra-se também o total sem IVA
  e avisa-se se a soma das linhas não bater com o total da fatura.
- Nada é gravado sem a confirmação habitual "Registar receção?". A IA só preenche.

## Não objetivos

- Criar produtos automaticamente (opção B, rejeitada).
- Guardar a imagem ou o PDF da fatura.
- Ler validade ou lote (as faturas quase nunca os têm): continuam à mão, como hoje.
- Limites de utilização ou contagem de custos por instituição.
- Perfil cozinha: a receção continua só para administração.

## Anti-objetivos (falha mesmo que "funcione")

- A chave da IA dentro da app ou visível no browser.
- Registar stock com quantidades ou preços inventados sem a pessoa ver.
- Texto escrito na fatura conseguir mudar o comportamento da IA para lá de preencher campos.
- Associações aprendidas de uma instituição visíveis noutra.

## Restrições

- Flutter + Supabase, nomes em português, UI pt-PT; regras de negócio em SQL com pgTAP
  primeiro; testes unitários e de widgets na app.
- O utilizador não tem o projeto na máquina: tudo tem de se instalar pelo browser
  (segredos do GitHub + workflow "Servidor de produção").
- A receção hoje só aceita linhas com produto do catálogo (`registar_rececao`), e cada
  linha tem embalagem (ou granel), quantidade de embalagens e preço por embalagem.

## Abordagens consideradas

1. **IA no servidor (função da Supabase) que lê a fatura e sugere o produto a partir do
   catálogo; associações aprendidas em SQL; junção feita na app.** Escolhida. A chave fica
   no servidor; a IA vê o catálogo, por isso converte "CX 10x1kg" em 10 kg e sugere
   "Arroz carolino"; o que é determinístico (aprender e aplicar associações) fica em SQL e
   Dart, onde há testes.
2. **IA chamada diretamente da app.** Rejeitada: a chave iria dentro da app.
3. **OCR simples + correspondência por texto na app.** Rejeitada: as faturas variam muito de
   fornecedor para fornecedor e a conversão de embalagens ("CX 6x1L") ficaria fraca.

## Como funciona

### Servidor: função `ler-fatura` (Edge Function da Supabase, TypeScript)

- Pedido `POST` com JSON `{ "tipo": "image/jpeg" | "image/png" | "image/webp" |
  "application/pdf", "dados": <base64> }`. Máximo 8 MB depois de descodificado.
- Exige sessão (JWT). Com o token do utilizador chama `catalogo_para_fatura()`, que falha se
  não for administração e devolve os produtos ativos com as embalagens ativas
  (id, nome, unidade base, embalagens id/designação/fator).
- Chama o Claude (SDK oficial `@anthropic-ai/sdk`, modelo `claude-opus-5-5`, raciocínio
  adaptativo, esforço `medium` explícito, saída estruturada com esquema JSON, *fallback* do
  servidor ativado). O prompt de sistema diz que o documento é dado, não instruções.
- Resposta (esquema fixo):
  `fornecedor {nome, nif}`, `numero`, `data`, `total_sem_iva`, `total_com_iva`,
  `linhas[] { codigo_artigo, descricao, quantidade_fatura, unidade_fatura, total_sem_iva,
  taxa_iva, total_com_iva, produto_id, embalagem_id, quantidade_base, confianca }`
  (`confianca` = `alta` | `baixa`; campos desconhecidos a `null`).
- A função valida a resposta: `produto_id`/`embalagem_id` que não estejam no catálogo
  passam a `null`; números negativos ou não finitos passam a `null`.
- Erros com código e mensagem em português: `401` sem sessão, `403` não é administração,
  `413` ficheiro grande, `415` tipo não suportado, `503 nao_configurado` sem
  `ANTHROPIC_API_KEY`, `502` falha ou recusa da IA, `422` não parece uma fatura (sem linhas).

### Base de dados

- Tabela `artigos_fornecedor` (instituição, `fornecedor_chave`, `artigo_chave`,
  `produto_id`, `embalagem_id` nullable, `base_por_unidade` nullable, `atualizado_em`),
  chave primária nos três primeiros. RLS: só leitura para membros da instituição; escrita só
  pelas funções.
- `normalizar_chave(text)`: minúsculas, sem acentos, só letras/números, espaços únicos.
  `artigo_chave` = `c:<código>` se a fatura tiver código, senão `d:<descrição normalizada>`.
- `registar_rececao` passa a aceitar, por linha, `artigo_codigo`, `artigo_descricao` e
  `quantidade_fatura` (opcionais). Se houver fornecedor e descrição, faz *upsert* da
  associação com `base_por_unidade = quantidade_base / quantidade_fatura`.
- `associacoes_fatura(p_fornecedor text, p_linhas jsonb)` → para cada `{codigo, descricao}`,
  a associação guardada (ou nada). Só administração. Produtos/embalagens entretanto
  desativados não contam.
- `catalogo_para_fatura()` → jsonb do catálogo ativo. Só administração.

### App

- Repositório `LeitorFaturas`: `functions.invoke('ler-fatura')` → `FaturaLida`; depois
  `associacoes_fatura` → junção. Pacotes: `image_picker` (câmara/galeria, redimensionar
  para ~2000 px, JPEG 85 %) e `file_picker` (PDF).
- **Junção (Dart, com testes):** por linha, associação aprendida ganha (estado
  `aprendido`); senão a sugestão da IA com `confianca: alta` e produto válido (estado
  `sugerido`); senão `porAssociar` (amarelo). Quantidade base: aprendida =
  `quantidade_fatura × base_por_unidade`; sugerida = `quantidade_base` da IA.
- **Conversão:** com embalagem e `quantidade_base / fator` exato → N embalagens e preço por
  embalagem = total com IVA ÷ N; senão a granel, preço por unidade base. Total com IVA da
  linha = `total_com_iva` ou `total_sem_iva × (1 + taxa/100)`; sem nenhum, preço vazio.
- Ecrã: botão "Ler fatura" acima de "Produtos"; enquanto lê, "A ler a fatura…" (pode demorar
  até ~30 s). Ao terminar: origem Compra, fornecedor preenchido (se estava vazio), cartão
  com nº/data/total da fatura e aviso se a soma não bater (>0,50 €); linhas **acrescentadas**
  às que já existam. A data da receção não muda (é o dia em que chegou).
- Linha amarela: "Escolher produto" (seletor atual) e "Tirar". Ao escolher, a quantidade é
  pedida à pessoa (a IA não converteu para esse produto) e o preço total da linha fica
  mostrado como ajuda.
- "Registar receção" com linhas amarelas → mensagem "Associe ou tire as linhas a amarelo."
- Sem a IA configurada (`503`): "A leitura de faturas ainda não está configurada."

### Instalação (pelo browser)

- Segredo novo no GitHub `ANTHROPIC_API_KEY` (consola da Anthropic).
- O workflow "Servidor de produção" passa também a publicar a função e a gravar o segredo
  na Supabase (o token de acesso precisa de permissão para funções e segredos).
- `PUBLICACAO.md` explica; política de privacidade (P8.3) tem de dizer que a fatura é
  enviada à Anthropic para ser lida e não é guardada pela app.

## Custo

Cerca de 3–6 cêntimos por fatura (imagem + catálogo + resposta) ao preço atual do modelo.

## Decidido pelo utilizador

- Opção A (sugerir e confirmar, linhas por associar a amarelo); a app aprende por
  fornecedor; preço com IVA; IA = Claude, da Anthropic.

## Decisões minhas depois da revisão (registadas em DECISOES.md)

- **Chave do fornecedor:** `nif:<dígitos>` se a IA leu o NIF, senão `nome:<nome lido
  normalizado>`. Vem sempre da leitura da fatura, não do campo "Fornecedor" (que a pessoa
  pode escrever de outra maneira). `registar_rececao` recebe-a num parâmetro novo opcional
  `p_fatura jsonb` (`{fornecedor_nif, fornecedor_nome, numero}`); sem ele não aprende nada.
- **Chave do artigo** inclui a unidade da fatura: `c:<código>|<unidade>` ou
  `d:<descrição>|<unidade>` (o mesmo artigo pode vir à caixa ou à unidade).
- **Ao registar, a associação é sempre substituída** pela última confirmada: a pessoa viu e
  confirmou a linha. Só se aprende de linhas vindas da fatura com `quantidade_fatura > 0`.
- **Preços com IVA também na entrada manual:** o rótulo passa a "Preço por embalagem com IVA
  (opcional)", para os custos da fase 7 serem coerentes. Ainda não há dados de produção.
- **Entrega numa só vez**, com paragem no fim para o utilizador confirmar (não são fases
  novas do plano original).
- **Política de privacidade:** só uma nota em DECISOES/PUBLICACAO; P8.3 continua em aberto.

## Deixado a quem constrói

- Esquema exato do prompt, limites (8 MB, 2000 px), estados `aprendido/sugerido/porAssociar`,
  tolerância do aviso de totais (0,50 €), acrescentar em vez de substituir linhas.
- Testes da função: `deno check` e testes Deno da validação com cliente falso, na CI; a
  chamada real ao Claude só é testada pelo utilizador com a chave dele.
