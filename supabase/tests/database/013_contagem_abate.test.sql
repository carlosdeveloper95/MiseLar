begin;
\ir _auxiliares.psql
select plan(44);

select has_table('public', 'contagens', 'tabela contagens existe');
select has_table('public', 'contagem_linhas', 'tabela contagem_linhas existe');
select has_table('public', 'abates', 'tabela abates existe');
select enum_has_labels('public', 'motivo_abate', array['fora_validade', 'estragado', 'outro'],
  'motivos de abate: fora de validade, estragado, outro');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral, armazem_destino_transferencias_id as cozinha from public.armazens_predefinidos() \gset
insert into public.armazens (nome) values ('Arrecadação velha') returning id as velha \gset
update public.armazens set ativo = false where id = :'velha';

select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[]') as arroz \gset
select public.guardar_produto(null, 'Frango', null, 'kg', null, '{}', '[]') as frango \gset
select public.guardar_produto(null, 'Leite', null, 'L', null, '{leite}', '[]') as leite \gset

select public.registar_rececao(:'cozinha', current_date, 'compra', null, format(
  '[{"produto_id": "%s", "quantidade": 5, "validade": "%s", "lote_codigo": "A"},
    {"produto_id": "%s", "quantidade": 3, "validade": "%s", "lote_codigo": "B"},
    {"produto_id": "%s", "quantidade": 4, "lote_codigo": "F"},
    {"produto_id": "%s", "quantidade": 6, "lote_codigo": "LT"}]',
  :'arroz', current_date + 30, :'arroz', current_date + 60, :'frango', :'leite')::jsonb);
select id as lote_a from public.lotes where codigo = 'A' \gset
select id as lote_b from public.lotes where codigo = 'B' \gset
select id as lote_f from public.lotes where codigo = 'F' \gset
select id as lote_lt from public.lotes where codigo = 'LT' \gset

select public.guardar_prato(null, 'Frango assado', 'prato',
  format('[{"produto_id": "%s", "quantidade": 150, "unidade": "g"}]', :'frango')::jsonb) as p_frango \gset
select public.guardar_prato(null, 'Leite creme', 'sobremesa',
  format('[{"produto_id": "%s", "quantidade": 200, "unidade": "ml"}]', :'leite')::jsonb) as p_leite \gset
select public.guardar_menu(null, 'Frango', format('["%s"]', :'p_frango')::jsonb) as m_frango \gset
select public.guardar_menu(null, 'Leite creme', format('["%s"]', :'p_leite')::jsonb) as m_leite \gset
reset role;

select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();

-- 36 × 150 g = 5,4 kg de frango; só há 4 kg: ficam 1,4 kg em falta.
select public.servir_refeicao(:'cozinha', 'almoco',
  format('[{"menu_id": "%s", "pessoas": 36}]', :'m_frango')::jsonb) as r1 \gset

-- ---------------------------------------------------------------------------
-- Contagem
-- ---------------------------------------------------------------------------
-- A cozinha conta: lote A tem 4,5 kg (menos 0,5), lote B está certo e
-- encontrou 0,6 kg de frango sem lote conhecido.
select public.registar_contagem(:'cozinha', format(
  '[{"produto_id": "%s", "lote_id": "%s", "contado": 4.5},
    {"produto_id": "%s", "lote_id": "%s", "contado": "3"},
    {"produto_id": "%s", "lote_id": null, "contado": 0.6}]',
  :'arroz', :'lote_a', :'arroz', :'lote_b', :'frango')::jsonb) as c1 \gset

select results_eq(
  format($$ select d.tipo::text, d.data, d.utilizador_id, c.armazem_id
              from public.documentos d join public.contagens c on c.documento_id = d.id where d.id = %L $$, :'c1'),
  format($$ values ('contagem', current_date, %L::uuid, %L::uuid) $$, :'carla', :'cozinha'),
  'a cozinha regista a contagem (documento de hoje, no armazém escolhido)'
);
select results_eq(
  format($$ select coalesce(l.codigo, '-'), m.quantidade from public.movimentos m
              left join public.lotes l on l.id = m.lote_id
             where m.documento_id = %L and m.produto_id = %L $$, :'c1', :'arroz'),
  $$ values ('A', -0.5000::numeric(18,4)) $$,
  'gera ajuste_contagem só pela diferença (o lote B estava certo)'
);
select is(
  (select count(*)::int from public.movimentos where documento_id = :'c1' and tipo <> 'ajuste_contagem'),
  0,
  'todos os movimentos da contagem são ajuste_contagem'
);
select results_eq(
  format($$ select m.lote_id is null, m.quantidade from public.movimentos m
             where m.documento_id = %L and m.produto_id = %L order by m.lote_id nulls first $$, :'c1', :'frango'),
  $$ values (true, 1.4000::numeric(18,4)), (false, 0.6000::numeric(18,4)) $$,
  'acerta a falta sem lote (+1,4 kg) e põe o que foi encontrado num lote novo (+0,6 kg)'
);
select is(
  (select count(*)::int from public.stock_lotes where produto_id = :'frango' and armazem_id = :'cozinha' and lote_id is null),
  0,
  'depois da contagem já não há falta de frango por acertar'
);
select results_eq(
  format($$ select s.quantidade, l.validade is null, l.codigo like 'L%%' from public.stock_lotes s
              join public.lotes l on l.id = s.lote_id where s.produto_id = %L $$, :'frango'),
  $$ values (0.6000::numeric(18,4), true, true) $$,
  'o frango encontrado fica num lote com código automático e sem validade'
);
select results_eq(
  format($$ select p.nome, coalesce(l.codigo, '-'), cl.teorico, cl.contado from public.contagem_linhas cl
              join public.produtos p on p.id = cl.produto_id left join public.lotes l on l.id = cl.lote_id
             where cl.documento_id = %L order by p.nome, l.codigo nulls first $$, :'c1'),
  $$ values ('Arroz', 'A', 5.0000::numeric(18,4), 4.5000::numeric(18,4)),
            ('Arroz', 'B', 3.0000::numeric(18,4), 3.0000::numeric(18,4)),
            ('Frango', '-', -1.4000::numeric(18,4), 0.6000::numeric(18,4)) $$,
  'guarda o stock teórico e o contado de cada linha'
);
select is(
  (select sum(quantidade) from public.stock_produtos where produto_id = :'leite' and armazem_id = :'cozinha'),
  6.0000::numeric(18,4),
  'produtos que não se contaram não mexem'
);

-- P6.2: a falta da refeição já foi acertada por esta contagem.
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'r1'),
  '22023', 'Não é possível anular: a falta de stock desta refeição já foi acertada numa contagem. Corrija com uma nova contagem.',
  'não se anula uma refeição cuja falta já foi acertada numa contagem'
);
-- Anular a contagem devolve tudo como estava e volta a deixar anular a refeição.
select public.anular_documento(:'c1');
select results_eq(
  format($$ select coalesce(l.codigo, '-'), s.quantidade from public.stock_lotes s left join public.lotes l on l.id = s.lote_id
             where s.armazem_id = %L and s.produto_id in (%L, %L) order by l.codigo nulls first $$, :'cozinha', :'arroz', :'frango'),
  $$ values ('-', -1.4000::numeric(18,4)), ('A', 5.0000::numeric(18,4)), ('B', 3.0000::numeric(18,4)) $$,
  'anular a contagem repõe os lotes e a falta'
);
select lives_ok(
  format($$ select public.anular_documento(%L) $$, :'r1'),
  'com a contagem anulada, a refeição já se pode anular'
);
select is(
  (select quantidade from public.stock_lotes where lote_id = :'lote_f' and armazem_id = :'cozinha'),
  4.0000::numeric(18,4),
  'e o frango volta aos 4 kg'
);

-- Contar um produto acerta a falta mesmo sem linha "sem lote".
select public.servir_refeicao(:'cozinha', 'jantar',
  format('[{"menu_id": "%s", "pessoas": 40}]', :'m_leite')::jsonb) as r2 \gset
select is(
  (select quantidade from public.stock_lotes where produto_id = :'leite' and lote_id is null),
  -2.0000::numeric(18,4),
  'o jantar deixou 2 L de leite em falta'
);
select public.registar_contagem(:'cozinha',
  format('[{"produto_id": "%s", "lote_id": "%s", "contado": 0}]', :'leite', :'lote_lt')::jsonb) as c2 \gset
select is(
  (select count(*)::int from public.stock_lotes where produto_id = :'leite'),
  0,
  'contar o leite (0 no lote LT) acerta a falta: fica sem stock e sem falta'
);
select results_eq(
  format($$ select lote_id is null, teorico, contado from public.contagem_linhas where documento_id = %L order by lote_id nulls first $$, :'c2'),
  $$ values (true, -2.0000::numeric(18,4), 0.0000::numeric(18,4)), (false, 0.0000::numeric(18,4), 0.0000::numeric(18,4)) $$,
  'a falta acertada fica registada nas linhas da contagem'
);

-- Validações
select throws_ok(
  format($$ select public.registar_contagem(%L, '[]'::jsonb) $$, :'cozinha'),
  '22023', 'Indique pelo menos uma quantidade contada.', 'contagem vazia'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": -1}]', :'arroz', :'lote_a')),
  '22023', 'A quantidade contada não pode ser negativa.', 'contado negativo'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s"}]', :'arroz', :'lote_a')),
  '22023', 'Indique a quantidade contada de "Arroz".', 'contado em falta'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": 1}]', :'arroz', :'lote_f')),
  '22023', 'O lote escolhido não é deste produto.', 'lote de outro produto'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": 1}, {"produto_id": "%s", "lote_id": "%s", "contado": 2}]',
                :'arroz', :'lote_a', :'arroz', :'lote_a')),
  '22023', 'Há linhas repetidas para "Arroz".', 'linhas repetidas'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'velha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": 1}]', :'arroz', :'lote_a')),
  '22023', 'O armazém escolhido está desativado.', 'armazém desativado'
);

-- ---------------------------------------------------------------------------
-- Abate
-- ---------------------------------------------------------------------------
select public.abater(:'cozinha', :'lote_a', 1.5, 'fora_validade') as ab1 \gset
select results_eq(
  format($$ select d.tipo::text, a.armazem_id, a.motivo::text, a.observacao, m.lote_id, m.quantidade, m.tipo::text
              from public.documentos d join public.abates a on a.documento_id = d.id
              join public.movimentos m on m.documento_id = d.id where d.id = %L $$, :'ab1'),
  format($$ values ('abate', %L::uuid, 'fora_validade', null::text, %L::uuid, -1.5000::numeric(18,4), 'abate') $$,
         :'cozinha', :'lote_a'),
  'a cozinha abate 1,5 kg do lote A: documento, motivo e movimento abate'
);
select is(
  (select quantidade from public.stock_lotes where lote_id = :'lote_a' and armazem_id = :'cozinha'),
  3.5000::numeric(18,4),
  'o lote A fica com 3,5 kg'
);
select public.abater(:'cozinha', :'lote_b', 3, 'outro', '  Caiu ao chão  ') as ab2 \gset
select is(
  (select observacao from public.abates where documento_id = :'ab2'),
  'Caiu ao chão',
  'guarda a observação (sem espaços a mais)'
);
select is(
  (select count(*)::int from public.stock_lotes where lote_id = :'lote_b'),
  0,
  'abater o lote todo deixa-o sem stock'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 4, 'estragado') $$, :'cozinha', :'lote_a'),
  '22023', 'O lote A só tem 3,5 kg em Cozinha.', 'não abate mais do que há no lote'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 1, 'estragado') $$, :'geral', :'lote_a'),
  '22023', 'O lote A só tem 0 kg em Armazém Geral.', 'não abate de um armazém onde o lote não está'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 0, 'estragado') $$, :'cozinha', :'lote_a'),
  '22023', 'A quantidade tem de ser maior do que zero.', 'quantidade zero'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 1, null) $$, :'cozinha', :'lote_a'),
  '22023', 'Indique o motivo do abate.', 'sem motivo'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 1, 'outro', %L) $$, :'cozinha', :'lote_a', repeat('x', 201)),
  '22023', 'A observação é demasiado longa (máximo 200 caracteres).', 'observação longa'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 1, 'estragado') $$, :'cozinha', gen_random_uuid()),
  '22023', 'Lote não encontrado.', 'lote inexistente'
);
select lives_ok(
  format($$ select public.anular_documento(%L) $$, :'ab1'),
  'um abate anula-se'
);
select is(
  (select quantidade from public.stock_lotes where lote_id = :'lote_a' and armazem_id = :'cozinha'),
  5.0000::numeric(18,4),
  'e o stock do lote volta'
);
select throws_ok(
  format($$ insert into public.abates (documento_id, instituicao_id, armazem_id, motivo) values (%L, %L, %L, 'outro') $$,
         :'ab1', :'lar', :'cozinha'),
  '42501', null, 'não se escreve diretamente nos abates'
);
select throws_ok(
  format($$ insert into public.contagem_linhas (documento_id, instituicao_id, produto_id, teorico, contado)
            values (%L, %L, %L, 0, 0) $$, :'c2', :'lar', :'arroz'),
  '42501', null, 'nem nas contagens'
);
reset role;

-- ---------------------------------------------------------------------------
-- Isolamento
-- ---------------------------------------------------------------------------
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select armazem_destino_transferencias_id as b_cozinha from public.armazens_predefinidos() \gset
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": 0}]', :'arroz', :'lote_a')),
  '22023', 'Armazém não encontrado.', 'B não conta armazéns de A'
);
select throws_ok(
  format($$ select public.registar_contagem(%L, %L::jsonb) $$, :'b_cozinha',
         format('[{"produto_id": "%s", "lote_id": "%s", "contado": 0}]', :'arroz', :'lote_a')),
  '22023', 'Produto não encontrado.', 'B não conta produtos de A'
);
select throws_ok(
  format($$ select public.abater(%L, %L, 1, 'estragado') $$, :'b_cozinha', :'lote_a'),
  '22023', 'Lote não encontrado.', 'B não abate lotes de A'
);
select is((select count(*)::int from public.contagens) + (select count(*)::int from public.abates)
          + (select count(*)::int from public.contagem_linhas), 0, 'B não vê contagens nem abates de A');
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'ab2'),
  'P0002', 'Documento não encontrado.', 'B não anula abates de A'
);
reset role;

select * from finish();
rollback;
