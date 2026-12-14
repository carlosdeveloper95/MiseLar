begin;
\ir _auxiliares.psql
select plan(35);

select has_table('public', 'transferencias', 'tabela transferencias existe');
select has_table('public', 'transferencia_linhas', 'tabela transferencia_linhas existe');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral, armazem_destino_transferencias_id as cozinha from public.armazens_predefinidos() \gset
insert into public.armazens (nome) values ('Despensa') returning id as despensa \gset
insert into public.armazens (nome) values ('Arrecadação velha') returning id as velha \gset
update public.armazens set ativo = false where id = :'velha';

select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}',
  '[{"designacao": "Pacote 1 kg", "fator": 1}, {"designacao": "Saco 0,5 kg", "fator": 0.5}]') as arroz \gset
select id as pacote from public.embalagens where produto_id = :'arroz' and fator = 1 \gset
select id as saco from public.embalagens where produto_id = :'arroz' and fator = 0.5 \gset
select public.guardar_produto(null, 'Leite', null, 'L', null, '{leite}', '[]') as leite \gset
select public.guardar_produto(null, 'Feijão', null, 'kg', null, '{}', '[]') as feijao \gset

-- Três lotes de arroz no Armazém Geral. O de 10/01 entrou primeiro, mas o
-- FEFO tem de começar pelo de 05/01; o lote sem validade fica para o fim.
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 6, "validade": "2027-01-10", "lote_codigo": "B"}]', :'arroz')::jsonb);
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 3, "validade": "2027-01-05", "lote_codigo": "A"}]', :'arroz')::jsonb);
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 2, "lote_codigo": "C"}]', :'arroz')::jsonb);
select public.registar_rececao(:'geral', current_date, 'donativo', null,
  format('[{"produto_id": "%s", "quantidade": 10, "lote_codigo": "L1"}]', :'leite')::jsonb);
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1, "lote_codigo": "F1"}]', :'feijao')::jsonb);
reset role;

-- A cozinha também faz transferências.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();

-- Pré-visualização: mostra os lotes que vão sair, por ordem FEFO.
select results_eq(
  format($$ select lote_codigo, validade, quantidade from public.previsualizar_transferencia(%L, %L::jsonb) $$,
         :'geral', format('[{"produto_id": "%s", "quantidade": 4}]', :'arroz')),
  $$ values ('A', '2027-01-05'::date, 3.0000::numeric(18,4)), ('B', '2027-01-10'::date, 1.0000::numeric(18,4)) $$,
  'a pré-visualização de 4 kg mostra 3 kg do lote de 05/01 e 1 kg do de 10/01'
);
select is(
  (select count(*)::int from public.movimentos),
  5,
  'pré-visualizar não cria movimentos'
);
select results_eq(
  format($$ select lote_id is null, quantidade from public.previsualizar_transferencia(%L, %L::jsonb) where lote_id is null $$,
         :'geral', format('[{"produto_id": "%s", "quantidade": 15}]', :'arroz')),
  $$ values (true, 4.0000::numeric(18,4)) $$,
  'sem stock suficiente, a pré-visualização mostra a falta numa linha sem lote'
);

-- Critério de aceitação: transferir 4 kg por FEFO tira primeiro o lote de 05/01.
select public.registar_transferencia(
  p_armazem_origem_id => :'geral', p_armazem_destino_id => :'cozinha',
  p_linhas => format('[{"produto_id": "%s", "quantidade": 4}]', :'arroz')::jsonb
) as t1 \gset

select results_eq(
  format($$ select l.codigo, s.quantidade from public.stock_lotes s join public.lotes l on l.id = s.lote_id
            where s.produto_id = %L and s.armazem_id = %L order by l.codigo $$, :'arroz', :'cozinha'),
  $$ values ('A', 3.0000::numeric(18,4)), ('B', 1.0000::numeric(18,4)) $$,
  'FEFO: a Cozinha recebe os 3 kg do lote de 05/01 e 1 kg do de 10/01'
);
select results_eq(
  format($$ select l.codigo, s.quantidade from public.stock_lotes s join public.lotes l on l.id = s.lote_id
            where s.produto_id = %L and s.armazem_id = %L order by l.codigo $$, :'arroz', :'geral'),
  $$ values ('B', 5.0000::numeric(18,4)), ('C', 2.0000::numeric(18,4)) $$,
  'no Armazém Geral o lote de 05/01 acaba e o de 10/01 fica com 5 kg'
);
select results_eq(
  format($$ select tipo::text, sum(quantidade), count(*)::int from public.movimentos
            where documento_id = %L group by tipo order by tipo $$, :'t1'),
  $$ values ('transferencia_entrada', 4.0000::numeric, 2), ('transferencia_saida', -4.0000::numeric, 2) $$,
  'cada lote gera uma saída na origem e uma entrada no destino'
);
select is(
  (select count(*)::int from public.movimentos m
    where m.documento_id = :'t1'
      and ((m.tipo = 'transferencia_saida' and m.armazem_id <> :'geral')
        or (m.tipo = 'transferencia_entrada' and m.armazem_id <> :'cozinha'))),
  0,
  'saídas na origem, entradas no destino'
);
select results_eq(
  format($$ select d.tipo::text, d.data, d.utilizador_id, t.armazem_origem_id, t.armazem_destino_id
            from public.documentos d join public.transferencias t on t.documento_id = d.id where d.id = %L $$, :'t1'),
  format($$ values ('transferencia', current_date, %L::uuid, %L::uuid, %L::uuid) $$, :'carla', :'geral', :'cozinha'),
  'documento de transferência com data de hoje, quem a fez, origem e destino'
);
select results_eq(
  format($$ select designacao_embalagem, fator, quantidade_embalagens, quantidade
            from public.transferencia_linhas where documento_id = %L $$, :'t1'),
  $$ values ('kg (a granel)', 1.0000::numeric(18,4), 4.0000::numeric(18,4), 4.0000::numeric(18,4)) $$,
  'a linha guarda o que foi pedido, em unidade base'
);

-- Com embalagem: 3 × Saco 0,5 kg = 1,5 kg, do lote de 10/01 (o de 05/01 já acabou).
select public.registar_transferencia(:'geral', :'cozinha',
  format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 3}]', :'arroz', :'saco')::jsonb) as t2 \gset
select results_eq(
  format($$ select l.codigo, m.quantidade from public.movimentos m join public.lotes l on l.id = m.lote_id
            where m.documento_id = %L and m.tipo = 'transferencia_entrada' $$, :'t2'),
  $$ values ('B', 1.5000::numeric(18,4)) $$,
  '3 sacos de 0,5 kg transferem 1,5 kg do lote seguinte por FEFO'
);

-- Várias linhas de uma vez; o lote sem validade é o último a sair.
select public.registar_transferencia(:'geral', :'despensa',
  format('[{"produto_id": "%s", "quantidade": 4.5}, {"produto_id": "%s", "quantidade": 2.5}]', :'arroz', :'leite')::jsonb) as t3 \gset
select results_eq(
  format($$ select l.codigo, m.quantidade from public.movimentos m join public.lotes l on l.id = m.lote_id
            where m.documento_id = %L and m.tipo = 'transferencia_entrada' order by l.codigo $$, :'t3'),
  $$ values ('B', 3.5000::numeric(18,4)), ('C', 1.0000::numeric(18,4)), ('L1', 2.5000::numeric(18,4)) $$,
  'várias linhas numa só transferência; o lote sem validade sai depois do que tem validade'
);

-- Sem stock suficiente: recusa e não mexe em nada.
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}, {"produto_id": "%s", "quantidade": 2}]', :'leite', :'arroz')),
  '22023', 'Não há stock suficiente de "Arroz" em Armazém Geral: há 1 kg e pediu 2 kg.',
  'recusa transferir mais do que há na origem'
);
select results_eq(
  format($$ select coalesce(sum(quantidade), 0) from public.stock_lotes where produto_id = %L and armazem_id = %L $$, :'leite', :'geral'),
  $$ values (7.5000::numeric) $$,
  'a recusa não deixa movimentos a meio (a linha do leite também não passou)'
);

-- Validações.
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'geral',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'Escolha armazéns diferentes para a origem e o destino.', 'origem e destino têm de ser diferentes'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'velha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'O armazém escolhido está desativado.', 'destino desativado é recusado'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, '[]'::jsonb) $$, :'geral', :'cozinha'),
  '22023', 'Acrescente pelo menos um produto.', 'sem linhas é recusado'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}, {"produto_id": "%s", "quantidade": 1}]', :'leite', :'leite')),
  '22023', 'O produto "Leite" está repetido. Junte as quantidades numa só linha.', 'produto repetido é recusado'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 0}]', :'leite')),
  '22023', 'A quantidade tem de ser maior do que zero.', 'quantidade zero é recusada'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": "muito"}]', :'leite')),
  '22023', 'Quantidade inválida.', 'quantidade que não é número é recusada'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 1}]', :'leite', :'pacote')),
  '22023', 'A embalagem escolhida não é deste produto.', 'embalagem de outro produto é recusada'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb, current_date + 1) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'A data não pode ser no futuro.', 'data no futuro é recusada'
);
select throws_ok(
  format($$ insert into public.transferencias (documento_id, instituicao_id, armazem_origem_id, armazem_destino_id)
            values (%L, %L, %L, %L) $$, :'t1', :'lar', :'geral', :'cozinha'),
  '42501', null, 'a API não deixa escrever transferências diretamente'
);
reset role;

-- Um produto desativado ainda pode sair do armazém onde tem stock.
select pg_temp.entrar_como(:'ana');
select public.definir_produto_ativo(:'feijao', false);
select lives_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'feijao')),
  'produto desativado com stock pode ser transferido'
);
reset role;

-- Anulação: a cozinha anula as suas transferências e o stock volta exatamente.
select pg_temp.entrar_como(:'carla');
select public.anular_documento(:'t3', 'Era para a Cozinha') as anul3 \gset
select results_eq(
  format($$ select l.codigo, s.quantidade from public.stock_lotes s join public.lotes l on l.id = s.lote_id
            where s.armazem_id = %L order by l.codigo $$, :'geral'),
  $$ values ('B', 3.5000::numeric(18,4)), ('C', 2.0000::numeric(18,4)), ('L1', 10.0000::numeric(18,4)) $$,
  'anular a transferência repõe os lotes na origem'
);
select is(
  (select count(*)::int from public.stock_lotes where armazem_id = :'despensa'),
  0,
  'e tira-os do destino'
);

-- Não se anula se o stock já saiu do destino.
select public.registar_transferencia(:'cozinha', :'despensa',
  format('[{"produto_id": "%s", "quantidade": 3}]', :'arroz')::jsonb);
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'t1'),
  '22023', 'Não é possível anular: parte do stock deste documento já foi usada ou mudou de armazém.',
  'não anula uma transferência cujo stock já saiu do destino'
);
reset role;

-- A pré-visualização também valida.
select pg_temp.entrar_como(:'carla');
select throws_ok(
  format($$ select * from public.previsualizar_transferencia(%L, %L::jsonb) $$, :'velha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'O armazém escolhido está desativado.', 'pré-visualizar com origem desativada é recusado'
);
select results_eq(
  format($$ select lote_id is null, quantidade from public.previsualizar_transferencia(%L, %L::jsonb) $$,
         :'despensa', format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  $$ values (true, 1.0000::numeric(18,4)) $$,
  'pré-visualizar num armazém sem o produto mostra tudo em falta'
);
reset role;

-- Isolamento entre instituições.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select armazem_rececao_id as b_geral, armazem_destino_transferencias_id as b_cozinha from public.armazens_predefinidos() \gset
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'geral', :'b_cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'Armazém não encontrado.', 'B não transfere a partir de armazéns de A'
);
select throws_ok(
  format($$ select public.registar_transferencia(%L, %L, %L::jsonb) $$, :'b_geral', :'b_cozinha',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'Produto não encontrado.', 'B não transfere produtos de A'
);
select throws_ok(
  format($$ select * from public.previsualizar_transferencia(%L, %L::jsonb) $$, :'geral',
         format('[{"produto_id": "%s", "quantidade": 1}]', :'leite')),
  '22023', 'Armazém não encontrado.', 'B não vê o stock de A pela pré-visualização'
);
select is((select count(*)::int from public.transferencias), 0, 'B não vê transferências de A');
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'t2'),
  'P0002', 'Documento não encontrado.', 'B não anula transferências de A'
);
reset role;

select * from finish();
rollback;
