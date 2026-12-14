begin;
\ir _auxiliares.psql
select plan(9);

-- Especificação: a app sugere os lotes por FEFO, mas o utilizador pode alterar o lote.

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral, armazem_destino_transferencias_id as cozinha from public.armazens_predefinidos() \gset

select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[]') as arroz \gset
select public.guardar_produto(null, 'Leite', null, 'L', null, '{leite}', '[]') as leite \gset
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 6, "validade": "2027-01-10", "lote_codigo": "B"},
           {"produto_id": "%s", "quantidade": 3, "validade": "2027-01-05", "lote_codigo": "A"},
           {"produto_id": "%s", "quantidade": 5, "lote_codigo": "L1"}]', :'arroz', :'arroz', :'leite')::jsonb);
select id as lote_a from public.lotes where codigo = 'A' \gset
select id as lote_b from public.lotes where codigo = 'B' \gset
select id as lote_l from public.lotes where codigo = 'L1' \gset
reset role;

select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();

-- Escolher o lote de 10/01 em vez do de 05/01.
select results_eq(
  format($$ select lote_codigo, quantidade from public.previsualizar_transferencia(%L, %L::jsonb) $$, :'geral',
         format('[{"produto_id": "%s", "quantidade": 4, "lotes": [{"lote_id": "%s", "quantidade": 4}]}]', :'arroz', :'lote_b')),
  $$ values ('B', 4.0000::numeric(18,4)) $$,
  'a pré-visualização respeita o lote escolhido'
);
select public.registar_transferencia(:'geral', :'cozinha',
  format('[{"produto_id": "%s", "quantidade": 4, "lotes": [{"lote_id": "%s", "quantidade": 4}]}]', :'arroz', :'lote_b')::jsonb) as t1 \gset
select results_eq(
  format($$ select l.codigo, s.quantidade from public.stock_lotes s join public.lotes l on l.id = s.lote_id
            where s.armazem_id = %L order by l.codigo $$, :'cozinha'),
  $$ values ('B', 4.0000::numeric(18,4)) $$,
  'transfere do lote escolhido, não do sugerido por FEFO'
);

-- Repartir por dois lotes à escolha.
select public.registar_transferencia(:'geral', :'cozinha',
  format('[{"produto_id": "%s", "quantidade": 3, "lotes": [{"lote_id": "%s", "quantidade": 1}, {"lote_id": "%s", "quantidade": 2}]}]',
         :'arroz', :'lote_a', :'lote_b')::jsonb) as t2 \gset
select results_eq(
  format($$ select l.codigo, m.quantidade from public.movimentos m join public.lotes l on l.id = m.lote_id
            where m.documento_id = %L and m.tipo = 'transferencia_entrada' order by l.codigo $$, :'t2'),
  $$ values ('A', 1.0000::numeric(18,4)), ('B', 2.0000::numeric(18,4)) $$,
  'pode repartir a quantidade por vários lotes'
);

-- Validações dos lotes escolhidos.
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 3, "lotes": [{"lote_id": "%s", "quantidade": 2}]}]', :'arroz', :'lote_a')),
  '22023', 'Os lotes escolhidos somam 2 kg, mas a quantidade é 3 kg.', 'a soma dos lotes tem de dar a quantidade'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 3, "lotes": [{"lote_id": "%s", "quantidade": 3}]}]', :'arroz', :'lote_a')),
  '22023', 'O lote A só tem 2 kg em Armazém Geral.', 'não tira de um lote mais do que ele tem'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1, "lotes": [{"lote_id": "%s", "quantidade": 1}]}]', :'arroz', :'lote_l')),
  '22023', 'O lote escolhido não é deste produto.', 'lote de outro produto é recusado'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 2, "lotes": [{"lote_id": "%s", "quantidade": 1}, {"lote_id": "%s", "quantidade": 1}]}]',
                :'arroz', :'lote_a', :'lote_a')),
  '22023', 'O lote A está repetido.', 'lote repetido é recusado'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1, "lotes": [{"lote_id": "%s", "quantidade": 0}]}]', :'arroz', :'lote_a')),
  '22023', 'A quantidade de cada lote tem de ser maior do que zero.', 'lote com quantidade zero é recusado'
);

-- Lista de lotes vazia = FEFO, como antes.
select public.registar_transferencia(:'geral', :'cozinha',
  format('[{"produto_id": "%s", "quantidade": 1, "lotes": []}]', :'arroz')::jsonb) as t3 \gset
select results_eq(
  format($$ select l.codigo from public.movimentos m join public.lotes l on l.id = m.lote_id
            where m.documento_id = %L and m.tipo = 'transferencia_entrada' $$, :'t3'),
  $$ values ('A') $$,
  'sem lotes escolhidos, segue o FEFO'
);
reset role;

select * from finish();
rollback;
