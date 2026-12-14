begin;
\ir _auxiliares.psql
select plan(26);

-- Normalização das chaves
select is(public.normalizar_chave('  Arroz  CAROL. 1Kg '), 'arroz carol 1kg', 'normaliza espaços, pontuação e maiúsculas');
select is(public.normalizar_chave('Açúcar Pão'), 'acucar pao', 'tira os acentos');
select is(public.normalizar_chave('  '), null, 'texto vazio dá null');
select is(public.chave_fornecedor_fatura('PT 503 630 330', 'Makro'), 'nif:503630330', 'fornecedor pelo NIF');
select is(public.chave_fornecedor_fatura(null, 'MAKRO, S.A.'), 'nome:makro s a', 'fornecedor pelo nome sem NIF');
select is(public.chave_fornecedor_fatura('123', 'Makro'), 'nome:makro', 'NIF curto não conta');
select is(public.chave_fornecedor_fatura(null, null), null, 'sem NIF nem nome dá null');
select is(public.chave_artigo_fatura('A-12', 'Arroz', 'CX'), 'c:a 12|cx', 'artigo pelo código e unidade');
select is(public.chave_artigo_fatura(null, 'Arroz Carolino', 'kg'), 'd:arroz carolino|kg', 'artigo pela descrição sem código');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral from public.armazens_predefinidos() \gset
select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[{"designacao": "Pacote 1 kg", "fator": 1}]') as arroz \gset
select id as pacote from public.embalagens where produto_id = :'arroz' \gset
select public.guardar_produto(null, 'Sal', null, 'kg', null, '{}', '[]') as sal \gset
select public.definir_produto_ativo(:'sal', false);

-- Catálogo para a IA: só produtos ativos, com as embalagens.
select is(
  (select jsonb_agg(p ->> 'nome') from jsonb_array_elements(public.catalogo_para_fatura()) p),
  '["Arroz"]'::jsonb,
  'catálogo só com produtos ativos'
);
select is(
  public.catalogo_para_fatura() -> 0 -> 'embalagens' -> 0 ->> 'designacao',
  'Pacote 1 kg',
  'catálogo traz as embalagens'
);

-- Aprender ao registar a receção.
select public.registar_rececao(
  p_armazem_id => :'geral', p_data => current_date, p_origem => 'compra', p_fornecedor => 'Makro',
  p_linhas => format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 10, "artigo_codigo": "A-12",
                        "artigo_descricao": "ARROZ CAROL 1KG CX10", "artigo_unidade": "CX", "quantidade_fatura": 1}]',
                     :'arroz', :'pacote')::jsonb,
  p_fatura => '{"fornecedor_nif": "503630330", "fornecedor_nome": "MAKRO"}'
);
select results_eq(
  $$ select fornecedor_chave, artigo_chave, base_por_unidade from public.artigos_fornecedor $$,
  $$ values ('nif:503630330', 'c:a 12|cx', 10.000000::numeric(18,6)) $$,
  'a receção ensina a associação'
);
select is((select embalagem_id from public.artigos_fornecedor), :'pacote'::uuid, 'guarda a embalagem');

select public.registar_rececao(
  p_armazem_id => :'geral', p_data => current_date, p_origem => 'compra', p_fornecedor => 'Makro',
  p_linhas => format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 6, "artigo_codigo": "A-12",
                        "artigo_unidade": "CX", "quantidade_fatura": 1}]', :'arroz', :'pacote')::jsonb,
  p_fatura => '{"fornecedor_nif": "503630330"}'
);
select results_eq(
  $$ select count(*)::int, max(base_por_unidade) from public.artigos_fornecedor $$,
  $$ values (1, 6.000000::numeric(18,6)) $$,
  'a última receção confirmada substitui a associação'
);

select public.registar_rececao(
  p_armazem_id => :'geral', p_data => current_date, p_origem => 'compra', p_fornecedor => 'Makro',
  p_linhas => format('[{"produto_id": "%s", "quantidade": 3, "artigo_descricao": "Arroz solto",
                        "quantidade_fatura": 3}]', :'arroz')::jsonb
);
select is((select count(*)::int from public.artigos_fornecedor), 1, 'sem fatura não aprende');

-- Quantidade da fatura absurda (base por unidade arredonda a 0): regista e não aprende.
select lives_ok(
  format($$ select public.registar_rececao(
    p_armazem_id => %L, p_data => current_date, p_origem => 'compra', p_fornecedor => 'Makro',
    p_linhas => '[{"produto_id": "%s", "quantidade": 1, "artigo_descricao": "Grão",
                   "artigo_unidade": "UN", "quantidade_fatura": 10000000}]'::jsonb,
    p_fatura => '{"fornecedor_nif": "503630330"}') $$, :'geral', :'arroz'),
  'quantidade da fatura que dá base por unidade 0 não impede a receção'
);
select is((select count(*)::int from public.artigos_fornecedor), 1, 'e não aprende essa associação');

-- Consultar associações.
select is(
  public.associacoes_fatura('{"fornecedor_nif": "503630330",
     "linhas": [{"codigo": "A-12", "unidade": "CX"}, {"descricao": "Nada"}]}'),
  format('[{"produto_id": "%s", "embalagem_id": "%s", "base_por_unidade": 6.000000}, null]', :'arroz', :'pacote')::jsonb,
  'associações por linha, null quando não há'
);
select is(
  public.associacoes_fatura('{"fornecedor_nome": "Outro", "linhas": [{"codigo": "A-12", "unidade": "CX"}]}'),
  '[null]'::jsonb,
  'outro fornecedor não tem a associação'
);

select public.definir_produto_ativo(:'arroz', false);
select is(
  public.associacoes_fatura('{"fornecedor_nif": "503630330", "linhas": [{"codigo": "A-12", "unidade": "CX"}]}'),
  '[null]'::jsonb,
  'produto desativado não conta'
);
select public.definir_produto_ativo(:'arroz', true);
reset role;

-- Cozinha: nem catálogo nem associações.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select throws_ok($$ select public.catalogo_para_fatura() $$, '42501', null, 'cozinha não pede o catálogo para faturas');
select throws_ok($$ select public.associacoes_fatura('{"linhas": []}') $$, '42501', null, 'cozinha não consulta associações');
select is((select count(*)::int from public.artigos_fornecedor), 1, 'cozinha vê as associações da sua instituição');
reset role;

-- Isolamento.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select is((select count(*)::int from public.artigos_fornecedor), 0, 'outra instituição não vê as associações');
select is(
  public.associacoes_fatura('{"fornecedor_nif": "503630330", "linhas": [{"codigo": "A-12", "unidade": "CX"}]}'),
  '[null]'::jsonb,
  'outra instituição não usa as associações'
);
reset role;

select hasnt_function('public', 'registar_rececao',
  array['uuid', 'date', 'origem_rececao', 'text', 'jsonb'], 'a versão de 5 argumentos foi substituída');

select * from finish();
rollback;
