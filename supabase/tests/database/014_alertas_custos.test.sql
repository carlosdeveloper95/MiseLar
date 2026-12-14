begin;
\ir _auxiliares.psql
select plan(13);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral, armazem_destino_transferencias_id as cozinha from public.armazens_predefinidos() \gset

select public.guardar_produto(null, 'Arroz', null, 'kg', 10, '{}', '[]') as arroz \gset
select public.guardar_produto(null, 'Leite', null, 'L', 2, '{leite}', '[]') as leite \gset
select public.guardar_produto(null, 'Frango', null, 'kg', null, '{}', '[]') as frango \gset
select public.guardar_produto(null, 'Massa', null, 'kg', 1, '{gluten}', '[]') as massa \gset
select public.guardar_produto(null, 'Produto antigo', null, 'kg', 5, '{}', '[]') as antigo \gset
select public.definir_produto_ativo(:'antigo', false);

-- Preços por unidade base (a granel, preço por embalagem = preço por kg/L).
select public.registar_rececao(:'cozinha', current_date, 'compra', null, format(
  '[{"produto_id": "%s", "quantidade": 2, "validade": "%s", "lote_codigo": "A", "preco_embalagem": 1.5},
    {"produto_id": "%s", "quantidade": 1, "validade": "%s", "lote_codigo": "B", "preco_embalagem": 2},
    {"produto_id": "%s", "quantidade": 3, "validade": "%s", "lote_codigo": "C"},
    {"produto_id": "%s", "quantidade": 4, "validade": "%s", "lote_codigo": "LT", "preco_embalagem": 0.8},
    {"produto_id": "%s", "quantidade": 1, "validade": "%s", "lote_codigo": "L2"},
    {"produto_id": "%s", "quantidade": 2, "lote_codigo": "F", "preco_embalagem": 5}]',
  :'arroz', current_date + 3, :'arroz', current_date + 7, :'arroz', current_date + 8,
  :'leite', current_date - 1, :'leite', current_date, :'frango')::jsonb);
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1, "validade": "%s", "lote_codigo": "G"}]', :'arroz', current_date + 100)::jsonb);

select public.guardar_prato(null, 'Arroz branco', 'prato',
  format('[{"produto_id": "%s", "quantidade": 100, "unidade": "g"}]', :'arroz')::jsonb) as p_arroz \gset
select public.guardar_prato(null, 'Frango assado', 'prato',
  format('[{"produto_id": "%s", "quantidade": 150, "unidade": "g"}]', :'frango')::jsonb) as p_frango \gset
select public.guardar_menu(null, 'Arroz', format('["%s"]', :'p_arroz')::jsonb) as m_arroz \gset
select public.guardar_menu(null, 'Frango', format('["%s"]', :'p_frango')::jsonb) as m_frango \gset
reset role;

select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
-- Ontem: lanche de 5 × 100 g de arroz = 0,5 kg do lote A (1,50 €/kg) = 0,75 €.
select public.servir_refeicao(:'cozinha', 'lanche', format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')::jsonb,
                              current_date - 1) as r_lanche \gset
-- Hoje: almoço de 20 × 150 g de frango = 3 kg; há 2 kg a 5 €/kg = 10 €; 1 kg em falta (sem preço).
select public.servir_refeicao(:'cozinha', 'almoco', format('[{"menu_id": "%s", "pessoas": 20}]', :'m_frango')::jsonb) as r_almoco \gset
-- Hoje: jantar de 10 × 100 g de arroz = 1 kg do lote A = 1,50 €.
select public.servir_refeicao(:'cozinha', 'jantar', format('[{"menu_id": "%s", "pessoas": 10}]', :'m_arroz')::jsonb) as r_jantar \gset
-- Uma ceia anulada não conta.
select public.servir_refeicao(:'cozinha', 'ceia', format('[{"menu_id": "%s", "pessoas": 1}]', :'m_arroz')::jsonb) as r_ceia \gset
select public.anular_documento(:'r_ceia');

-- ---------------------------------------------------------------------------
-- Alertas
-- ---------------------------------------------------------------------------
select results_eq(
  $$ select tipo, produto_nome, lote_codigo, quantidade, minimo from public.alertas() $$,
  $$ values ('stock_negativo', 'Frango', null::text, -1.0000::numeric(18,4), null::numeric(18,4)),
            ('fora_validade', 'Leite', 'LT', 4.0000::numeric(18,4), null::numeric(18,4)),
            ('a_caducar', 'Leite', 'L2', 1.0000::numeric(18,4), null::numeric(18,4)),
            ('a_caducar', 'Arroz', 'A', 0.5000::numeric(18,4), null::numeric(18,4)),
            ('a_caducar', 'Arroz', 'B', 1.0000::numeric(18,4), null::numeric(18,4)),
            ('abaixo_minimo', 'Arroz', null::text, 5.5000::numeric(18,4), 10.0000::numeric(18,4)),
            ('abaixo_minimo', 'Massa', null::text, 0.0000::numeric(18,4), 1.0000::numeric(18,4)) $$,
  'alertas: falta por acertar, fora de validade, a caducar em ≤ 7 dias (o de daqui a 8 não) e abaixo do mínimo (somando todos os armazéns; produtos desativados não contam)'
);
select results_eq(
  $$ select armazem_nome, unidade::text, validade from public.alertas() where tipo = 'fora_validade' $$,
  $$ values ('Cozinha', 'L', current_date - 1) $$,
  'cada alerta diz o armazém, a unidade e a validade'
);
reset role;
select pg_temp.entrar_como(:'ana');
update public.instituicoes set dias_alerta_validade = 2 where id = :'lar';
select results_eq(
  $$ select lote_codigo from public.alertas() where tipo = 'a_caducar' $$,
  $$ values ('L2') $$,
  'os dias de alerta são os da instituição (com 2 dias, só o que caduca hoje)'
);
reset role;

-- ---------------------------------------------------------------------------
-- Custos das refeições
-- ---------------------------------------------------------------------------
select pg_temp.entrar_como(:'carla');
select results_eq(
  $$ select data, refeicao::text, armazem_nome, pessoas, custo, consumos_sem_preco
       from public.custos_refeicoes(current_date - 1, current_date) $$,
  $$ values (current_date - 1, 'lanche', 'Cozinha', 5, 0.7500::numeric(18,4), 0),
            (current_date, 'almoco', 'Cozinha', 20, 10.0000::numeric(18,4), 1),
            (current_date, 'jantar', 'Cozinha', 10, 1.5000::numeric(18,4), 0) $$,
  'custo de cada refeição = Σ consumo × preço do lote; a falta (sem lote) conta 0 e fica assinalada; as anuladas não entram'
);
select results_eq(
  $$ select refeicao::text from public.custos_refeicoes(current_date, current_date) $$,
  $$ values ('almoco'), ('jantar') $$,
  'filtra pelas datas'
);
select is(
  (select count(*)::int from public.custos_refeicoes(null, null)),
  (select count(*)::int from public.documentos d
    where d.tipo = 'refeicao' and d.anulado_por_id is null and date_trunc('month', d.data) = date_trunc('month', current_date)),
  'sem datas, usa o mês corrente'
);
select throws_ok(
  $$ select * from public.custos_refeicoes(current_date, current_date - 1) $$,
  '22023', 'A data de início tem de ser antes da data de fim.', 'datas trocadas'
);
select throws_ok(
  $$ select * from public.custos_refeicoes(current_date - 400, current_date) $$,
  '22023', 'Escolha um período de, no máximo, um ano.', 'período demasiado longo'
);

-- Lote sem preço conta 0 e é assinalado.
select public.servir_refeicao(:'cozinha', 'ceia', format('[{"menu_id": "%s", "pessoas": 30}]', :'m_arroz')::jsonb) as r_ceia2 \gset
select results_eq(
  format($$ select custo, consumos_sem_preco from public.custos_refeicoes(current_date, current_date) where documento_id = %L $$, :'r_ceia2'),
  $$ values (2.7500::numeric(18,4), 1) $$,
  '3 kg por FEFO: 0,5 kg do lote A a 1,50 € + 1 kg do B a 2 € + 1,5 kg do C sem preço (0 €, assinalado)'
);
reset role;

-- Isolamento
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select is((select count(*)::int from public.alertas()), 0, 'B não vê alertas de A');
select is((select count(*)::int from public.custos_refeicoes(current_date - 1, current_date)), 0, 'B não vê custos de A');
reset role;

-- Sem instituição não há alertas.
select pg_temp.entrar_como(pg_temp.criar_utilizador('sem@lar.teste.invalid'));
select throws_ok($$ select * from public.alertas() $$, '42501', null, 'quem não é membro não consulta alertas');
select throws_ok($$ select * from public.custos_refeicoes(null, null) $$, '42501', null, 'nem custos');
reset role;

select * from finish();
rollback;
