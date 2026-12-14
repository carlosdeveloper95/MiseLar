begin;
\ir _auxiliares.psql
select plan(46);

select has_table('public', 'refeicoes', 'tabela refeicoes existe');
select has_table('public', 'refeicao_linhas', 'tabela refeicao_linhas existe');
select has_enum('public', 'tipo_refeicao', 'tipo enumerado tipo_refeicao existe');
select enum_has_labels('public', 'tipo_refeicao', array['pequeno_almoco', 'almoco', 'lanche', 'jantar', 'ceia'],
  'refeições: pequeno-almoço, almoço, lanche, jantar e ceia');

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
select public.guardar_produto(null, 'Ovos', null, 'un', null, '{ovos}', '[]') as ovos \gset
select public.guardar_produto(null, 'Cenoura', null, 'kg', null, '{}', '[]') as cenoura \gset

-- Stock na Cozinha. O lote B de arroz entrou primeiro, mas o A caduca antes.
select public.registar_rececao(:'cozinha', current_date, 'compra', null, format(
  '[{"produto_id": "%s", "quantidade": 6, "validade": "%s", "lote_codigo": "B"},
    {"produto_id": "%s", "quantidade": 2, "validade": "%s", "lote_codigo": "A"},
    {"produto_id": "%s", "quantidade": 4, "lote_codigo": "F"},
    {"produto_id": "%s", "quantidade": 10, "lote_codigo": "LT"},
    {"produto_id": "%s", "quantidade": 3, "validade": "%s", "lote_codigo": "CV"}]',
  :'arroz', current_date + 40, :'arroz', current_date + 20, :'frango', :'leite', :'cenoura', current_date - 1)::jsonb);
-- Arroz também no Geral: não conta para a Cozinha.
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 50, "lote_codigo": "G"}]', :'arroz')::jsonb);

select public.guardar_prato(null, 'Arroz branco', 'prato',
  format('[{"produto_id": "%s", "quantidade": 80, "unidade": "g"}]', :'arroz')::jsonb) as p_arroz \gset
select public.guardar_prato(null, 'Frango assado', 'prato',
  format('[{"produto_id": "%s", "quantidade": 120, "unidade": "g"}]', :'frango')::jsonb) as p_frango \gset
select public.guardar_prato(null, 'Arroz doce', 'sobremesa', format(
  '[{"produto_id": "%s", "quantidade": 20, "unidade": "g"},
    {"produto_id": "%s", "quantidade": 100, "unidade": "ml"},
    {"produto_id": "%s", "quantidade": 0.5, "unidade": "un"}]', :'arroz', :'leite', :'ovos')::jsonb) as p_doce \gset
select public.guardar_prato(null, 'Frango cozido', 'prato',
  format('[{"produto_id": "%s", "quantidade": 150, "unidade": "g"}]', :'frango')::jsonb) as p_cozido \gset
select public.guardar_prato(null, 'Sopa de cenoura', 'sopa',
  format('[{"produto_id": "%s", "quantidade": 50, "unidade": "g"}]', :'cenoura')::jsonb) as p_sopa \gset

select public.guardar_menu(null, 'Só arroz', format('["%s"]', :'p_arroz')::jsonb) as m_arroz \gset
select public.guardar_menu(null, 'Menu normal', format('["%s", "%s", "%s"]', :'p_arroz', :'p_frango', :'p_doce')::jsonb) as m_normal \gset
select public.guardar_menu(null, 'Dieta diabética', format('["%s", "%s"]', :'p_arroz', :'p_cozido')::jsonb) as m_dieta \gset
select public.guardar_menu(null, 'Sopa', format('["%s"]', :'p_sopa')::jsonb) as m_sopa \gset
select public.guardar_menu(null, 'Menu antigo', format('["%s"]', :'p_arroz')::jsonb) as m_antigo \gset
select public.definir_menu_ativo(:'m_antigo', false);
reset role;

-- A cozinha serve refeições.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();

-- ---------------------------------------------------------------------------
-- Pré-visualização (cálculo da saída)
-- ---------------------------------------------------------------------------
select results_eq(
  format($$ select produto_nome, quantidade from public.previsualizar_refeicao(%L, %L::jsonb) $$,
         :'cozinha', format('[{"menu_id": "%s", "pessoas": 45}]', :'m_arroz')),
  $$ values ('Arroz', 3.6000::numeric(18,4)) $$,
  'aceitação: 0,080 kg de arroz por pessoa × 45 pessoas = 3,6 kg'
);

\set linhas_almoco '[{"menu_id": "' :m_normal '", "pessoas": 30}, {"menu_id": "' :m_dieta '", "pessoas": 12}]'

select results_eq(
  format($$ select produto_nome, unidade::text, quantidade, disponivel, falta
              from public.previsualizar_refeicao(%L, %L::jsonb) $$, :'cozinha', :'linhas_almoco'),
  $$ values ('Arroz',  'kg',  3.9600::numeric(18,4), 8.0000::numeric(18,4),  0.0000::numeric(18,4)),
            ('Frango', 'kg',  5.4000::numeric(18,4), 4.0000::numeric(18,4),  1.4000::numeric(18,4)),
            ('Leite',  'L',   3.0000::numeric(18,4), 10.0000::numeric(18,4), 0.0000::numeric(18,4)),
            ('Ovos',   'un', 15.0000::numeric(18,4), 0.0000::numeric(18,4), 15.0000::numeric(18,4)) $$,
  'aceitação: "Menu normal × 30" e "Dieta diabética × 12" somam os ingredientes das duas linhas, por produto, com o disponível e a falta'
);
select results_eq(
  format($$ select produto_nome, alergenios::text[] from public.previsualizar_refeicao(%L, %L::jsonb) $$,
         :'cozinha', :'linhas_almoco'),
  $$ values ('Arroz', '{}'::text[]), ('Frango', '{}'::text[]), ('Leite', '{leite}'::text[]), ('Ovos', '{ovos}'::text[]) $$,
  'cada ingrediente traz os seus alergénios'
);
select is(
  (select count(*)::int from public.movimentos where tipo = 'consumo'),
  0,
  'pré-visualizar não cria movimentos'
);
select results_eq(
  format($$ select fora_validade from public.previsualizar_refeicao(%L, %L::jsonb) $$,
         :'cozinha', format('[{"menu_id": "%s", "pessoas": 10}]', :'m_sopa')),
  $$ values (0.5000::numeric(18,4)) $$,
  'assinala a quantidade que sairia de lotes fora de validade'
);
select results_eq(
  format($$ select disponivel, falta from public.previsualizar_refeicao(%L, %L::jsonb) $$,
         :'geral', format('[{"menu_id": "%s", "pessoas": 45}]', :'m_arroz')),
  $$ values (50.0000::numeric(18,4), 0.0000::numeric(18,4)) $$,
  'o disponível é o do armazém escolhido'
);

-- ---------------------------------------------------------------------------
-- Servir
-- ---------------------------------------------------------------------------
select string_agg(format('%s/%s/%s', produto_id, lote_id, quantidade), ',' order by produto_id, lote_id nulls first)
  as stock_antes from public.stock_lotes \gset

select public.servir_refeicao(
  p_armazem_id => :'cozinha', p_refeicao => 'almoco', p_linhas => :'linhas_almoco'::jsonb
) as r1 \gset

select results_eq(
  format($$ select d.tipo::text, d.data, d.utilizador_id, r.armazem_id, r.refeicao::text
              from public.documentos d join public.refeicoes r on r.documento_id = d.id where d.id = %L $$, :'r1'),
  format($$ values ('refeicao', current_date, %L::uuid, %L::uuid, 'almoco') $$, :'carla', :'cozinha'),
  'cria o documento da refeição (data de hoje por omissão), com o armazém e a refeição'
);
select results_eq(
  format($$ select menu_id, pessoas from public.refeicao_linhas where documento_id = %L order by ordem $$, :'r1'),
  format($$ values (%L::uuid, 30), (%L::uuid, 12) $$, :'m_normal', :'m_dieta'),
  'guarda as linhas menu × pessoas'
);
select results_eq(
  format($$ select l.codigo, m.quantidade from public.movimentos m join public.lotes l on l.id = m.lote_id
             where m.documento_id = %L and m.produto_id = %L order by m.quantidade $$, :'r1', :'arroz'),
  $$ values ('A', -2.0000::numeric(18,4)), ('B', -1.9600::numeric(18,4)) $$,
  'consome por FEFO: primeiro o lote que caduca antes'
);
select results_eq(
  format($$ select m.lote_id is null, m.quantidade from public.movimentos m
             where m.documento_id = %L and m.produto_id = %L order by m.lote_id nulls last $$, :'r1', :'frango'),
  $$ values (false, -4.0000::numeric(18,4)), (true, -1.4000::numeric(18,4)) $$,
  'aceitação: com 4 kg de frango e 5,4 kg precisos, consome os 4 kg e regista 1,4 kg sem lote'
);
select results_eq(
  format($$ select quantidade from public.stock_produtos where produto_id = %L and armazem_id = %L $$, :'frango', :'cozinha'),
  $$ values (-1.4000::numeric(18,4)) $$,
  'aceitação: o frango fica com 1,4 kg de stock negativo na Cozinha'
);
select results_eq(
  format($$ select quantidade from public.stock_lotes where produto_id = %L and armazem_id = %L and lote_id is null $$,
         :'frango', :'cozinha'),
  $$ values (-1.4000::numeric(18,4)) $$,
  'a falta aparece como stock sem lote (para os alertas e a contagem)'
);
select results_eq(
  format($$ select m.lote_id is null, m.quantidade from public.movimentos m where m.documento_id = %L and m.produto_id = %L $$,
         :'r1', :'ovos'),
  $$ values (true, -15.0000::numeric(18,4)) $$,
  'um produto sem stock nenhum sai todo como falta'
);
select is(
  (select count(*)::int from public.movimentos
    where documento_id = :'r1' and (tipo <> 'consumo' or armazem_id <> :'cozinha' or data <> current_date
                                    or utilizador_id <> :'carla' or quantidade >= 0)),
  0,
  'todos os movimentos são consumos negativos na Cozinha, com a data da refeição'
);
select is(
  (select sum(quantidade) from public.movimentos where documento_id = :'r1' and produto_id = :'leite'),
  -3.0000::numeric(18,4),
  'o leite sai 3 L'
);
select is(
  (select sum(quantidade) from public.stock_produtos where produto_id = :'arroz' and armazem_id = :'geral'),
  50.0000::numeric(18,4),
  'o stock dos outros armazéns não mexe'
);

-- ---------------------------------------------------------------------------
-- Anulação
-- ---------------------------------------------------------------------------
select public.anular_documento(:'r1', 'Registado em duplicado') as anul1 \gset
select is(
  (select string_agg(format('%s/%s/%s', produto_id, lote_id, quantidade), ',' order by produto_id, lote_id nulls first)
     from public.stock_lotes),
  :'stock_antes',
  'aceitação: anular a refeição repõe exatamente o stock anterior (lotes e faltas)'
);
select is(
  (select anulado_por_id from public.documentos where id = :'r1'),
  :'anul1'::uuid,
  'a refeição fica marcada como anulada'
);
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'r1'),
  '22023', 'Este documento já foi anulado.', 'não se anula duas vezes'
);

-- Outra data, outra refeição, servida pela administração.
reset role;
select pg_temp.entrar_como(:'ana');
select public.servir_refeicao(:'cozinha', 'jantar',
  format('[{"menu_id": "%s", "pessoas": 10}]', :'m_arroz')::jsonb, current_date - 1) as r2 \gset
select results_eq(
  format($$ select d.data, r.refeicao::text, (select count(distinct m.data) from public.movimentos m where m.documento_id = d.id)::int,
                   (select min(m.data) from public.movimentos m where m.documento_id = d.id)
              from public.documentos d join public.refeicoes r on r.documento_id = d.id where d.id = %L $$, :'r2'),
  $$ values (current_date - 1, 'jantar', 1, current_date - 1) $$,
  'a administração também serve; aceita uma data passada e os movimentos ficam com essa data'
);
select is(
  (select sum(quantidade) from public.movimentos where documento_id = :'r2'),
  -0.8000::numeric(18,4),
  'jantar de 10 pessoas com 80 g de arroz: sai 0,8 kg'
);
reset role;

-- ---------------------------------------------------------------------------
-- Validações
-- ---------------------------------------------------------------------------
select pg_temp.entrar_como(:'carla');
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', '[]'::jsonb) $$, :'cozinha'),
  '22023', 'Acrescente pelo menos um menu.', 'sem linhas'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, null, %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'Indique a refeição.', 'sem refeição'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 0}]', :'m_arroz')),
  '22023', 'O número de pessoas tem de ser um número inteiro maior do que zero.', 'zero pessoas'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 2.5}]', :'m_arroz')),
  '22023', 'O número de pessoas tem de ser um número inteiro maior do que zero.', 'pessoas não inteiro'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s"}]', :'m_arroz')),
  '22023', 'O número de pessoas tem de ser um número inteiro maior do que zero.', 'pessoas em falta'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 100000}]', :'m_arroz')),
  '22023', 'O número de pessoas é demasiado grande.', 'pessoas a mais'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}, {"menu_id": "%s", "pessoas": 3}]', :'m_arroz', :'m_arroz')),
  '22023', 'O menu "Só arroz" está repetido. Junte as pessoas numa só linha.', 'menu repetido'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_antigo')),
  '22023', 'O menu "Menu antigo" está desativado.', 'menu desativado'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', gen_random_uuid())),
  '22023', 'Menu não encontrado.', 'menu inexistente'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb, current_date + 1) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'A data não pode ser no futuro.', 'data futura'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'velha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'O armazém escolhido está desativado.', 'armazém desativado'
);
select throws_ok(
  format($$ select * from public.previsualizar_refeicao(%L, %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": -1}]', :'m_arroz')),
  '22023', 'O número de pessoas tem de ser um número inteiro maior do que zero.', 'a pré-visualização valida o mesmo'
);
select is(
  (select count(*)::int from public.refeicoes),
  2,
  'nenhuma das tentativas falhadas deixou refeições'
);
select throws_ok(
  format($$ insert into public.refeicoes (documento_id, instituicao_id, armazem_id, refeicao)
            values (%L, %L, %L, 'almoco') $$, :'r1', :'lar', :'cozinha'),
  '42501', null, 'não se escreve diretamente nas refeições'
);
select throws_ok(
  format($$ insert into public.refeicao_linhas (documento_id, instituicao_id, menu_id, pessoas, ordem)
            values (%L, %L, %L, 1, 1) $$, :'r1', :'lar', :'m_arroz'),
  '42501', null, 'nem nas linhas'
);
reset role;

-- ---------------------------------------------------------------------------
-- Isolamento entre instituições
-- ---------------------------------------------------------------------------
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select armazem_destino_transferencias_id as b_cozinha from public.armazens_predefinidos() \gset
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'Armazém não encontrado.', 'B não serve a partir da Cozinha de A'
);
select throws_ok(
  format($$ select public.servir_refeicao(%L, 'almoco', %L::jsonb) $$, :'b_cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'Menu não encontrado.', 'B não usa menus de A'
);
select throws_ok(
  format($$ select * from public.previsualizar_refeicao(%L, %L::jsonb) $$, :'b_cozinha',
         format('[{"menu_id": "%s", "pessoas": 5}]', :'m_arroz')),
  '22023', 'Menu não encontrado.', 'B não vê os ingredientes de A pela pré-visualização'
);
select is((select count(*)::int from public.refeicoes), 0, 'B não vê refeições de A');
select is((select count(*)::int from public.refeicao_linhas), 0, 'B não vê linhas de refeições de A');
select throws_ok(
  format($$ select public.anular_documento(%L) $$, :'r2'),
  'P0002', 'Documento não encontrado.', 'B não anula refeições de A'
);
reset role;

select * from finish();
rollback;
