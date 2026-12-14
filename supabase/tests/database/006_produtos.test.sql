begin;
\ir _auxiliares.psql
select plan(33);

select has_table('public', 'produtos', 'tabela produtos existe');
select has_table('public', 'embalagens', 'tabela embalagens existe');
select is(
  enum_range(null::public.alergenio)::text,
  '{gluten,crustaceos,ovos,peixes,amendoins,soja,leite,frutos_casca_rija,aipo,mostarda,sementes_sesamo,sulfitos,tremoco,moluscos}',
  'os 14 alergénios do Reg. (UE) 1169/2011'
);
select is(enum_range(null::public.unidade)::text, '{kg,L,un}', 'unidades base kg, L e un');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');

-- Criar produto com embalagens e alergénios.
select public.guardar_produto(
  p_id => null, p_nome => ' Arroz agulha ', p_categoria => ' Mercearia ', p_unidade_base => 'kg',
  p_stock_minimo => 5, p_alergenios => '{}',
  p_embalagens => '[{"designacao": "Pacote 1 kg", "fator": 1}, {"designacao": "Saco 5 kg", "fator": "5"}]'
) as arroz \gset

select results_eq(
  format($$ select nome, categoria, unidade_base::text, stock_minimo, ativo from public.produtos where id = %L $$, :'arroz'),
  $$ values ('Arroz agulha', 'Mercearia', 'kg', 5.0000::numeric(18,4), true) $$,
  'produto criado com os dados limpos'
);
select results_eq(
  format($$ select designacao, fator from public.embalagens where produto_id = %L order by fator $$, :'arroz'),
  $$ values ('Pacote 1 kg', 1.0000::numeric(18,4)), ('Saco 5 kg', 5.0000::numeric(18,4)) $$,
  'embalagens criadas com o fator em unidade base'
);

select public.guardar_produto(null, 'Leite meio-gordo', 'Laticínios', 'L', null,
  '{leite,leite}', '[{"designacao": "Pacote 1 L", "fator": 1}, {"designacao": "Caixa 6 L", "fator": 6}]') as leite \gset
select is((select alergenios from public.produtos where id = :'leite'), '{leite}'::public.alergenio[],
  'alergénios repetidos ficam só uma vez');
select is((select stock_minimo from public.produtos where id = :'leite'), null, 'stock mínimo é opcional');

select public.guardar_produto(null, 'Bolachas Maria', null, 'un', null,
  '{leite,gluten,ovos}', '[{"designacao": "Caixa 12 un", "fator": 12}]') as bolachas \gset
select is((select alergenios from public.produtos where id = :'bolachas'), '{gluten,ovos,leite}'::public.alergenio[],
  'alergénios guardados pela ordem do regulamento');
select is((select categoria from public.produtos where id = :'bolachas'), null, 'categoria é opcional');

-- Validações.
select throws_ok($$ select public.guardar_produto(null, '  ', null, 'kg', null, '{}', '[]') $$,
  '22023', 'Indique o nome do produto.', 'nome vazio é recusado');
select throws_ok($$ select public.guardar_produto(null, 'arroz AGULHA', null, 'kg', null, '{}', '[]') $$,
  '23505', 'Já existe um produto com este nome.', 'nome repetido é recusado');
select throws_ok($$ select public.guardar_produto(null, 'Sal', null, 'kg', -1, '{}', '[]') $$,
  '22023', 'O stock mínimo não pode ser negativo.', 'stock mínimo negativo é recusado');
select throws_ok($$ select public.guardar_produto(null, 'Sal', null, 'kg', null, '{}', '[{"designacao": "Pacote", "fator": 0}]') $$,
  '22023', 'O fator de cada embalagem tem de ser maior do que zero.', 'fator zero é recusado');
select throws_ok($$ select public.guardar_produto(null, 'Sal', null, 'kg', null, '{}', '[{"designacao": " ", "fator": 1}]') $$,
  '22023', 'Indique a designação de cada embalagem.', 'embalagem sem designação é recusada');
select throws_ok($$ select public.guardar_produto(null, 'Sal', null, 'kg', null, '{}',
    '[{"designacao": "Pacote", "fator": 1}, {"designacao": "pacote", "fator": 2}]') $$,
  '23505', 'Há duas embalagens com a mesma designação.', 'embalagens repetidas são recusadas');

-- Editar: atualiza, acrescenta e desativa embalagens (nunca as apaga).
select id as pacote from public.embalagens where produto_id = :'arroz' and designacao = 'Pacote 1 kg' \gset
select id as saco from public.embalagens where produto_id = :'arroz' and designacao = 'Saco 5 kg' \gset
select public.guardar_produto(:'arroz', 'Arroz agulha', 'Mercearia', 'kg', 10, '{}',
  format('[{"id": "%s", "designacao": "Pacote 1kg", "fator": 1}, {"designacao": "Fardo 10 kg", "fator": 10}]', :'pacote')::jsonb);
select is((select stock_minimo from public.produtos where id = :'arroz'), 10.0000::numeric(18,4), 'edição altera o stock mínimo');
select is((select designacao from public.embalagens where id = :'pacote'), 'Pacote 1kg', 'edição altera a embalagem existente');
select is((select ativa from public.embalagens where id = :'saco'), false, 'embalagem que sai da lista fica desativada');
select is((select count(*)::int from public.embalagens where produto_id = :'arroz' and ativa), 2, 'fica com 2 embalagens ativas');

-- Reativar uma embalagem desativada com a mesma designação.
select public.guardar_produto(:'arroz', 'Arroz agulha', 'Mercearia', 'kg', 10, '{}',
  format('[{"id": "%s", "designacao": "Pacote 1kg", "fator": 1}, {"designacao": "Saco 5 kg", "fator": 5}]', :'pacote')::jsonb);
select is((select ativa from public.embalagens where id = :'saco'), true, 'voltar a pôr a designação reativa a embalagem');

select lives_ok(format($$ select public.definir_produto_ativo(%L, false) $$, :'bolachas'), 'administração desativa um produto');
select is((select ativo from public.produtos where id = :'bolachas'), false, 'produto desativado');

select results_eq(
  $$ select categoria from public.categorias_produtos() $$,
  $$ values ('Laticínios'), ('Mercearia') $$,
  'categorias_produtos() lista as categorias em uso'
);
reset role;

-- Critério de aceitação: cozinha não altera produtos, nem chamando a API diretamente.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select is((select count(*)::int from public.produtos), 3, 'cozinha vê os produtos');
select throws_ok(format($$ select public.guardar_produto(%L, 'Mudado', null, 'kg', null, '{}', '[]') $$, :'arroz'),
  '42501', 'Só a administração pode fazer esta operação.', 'cozinha não edita produtos pela função');
select throws_ok(format($$ update public.produtos set nome = 'Mudado' where id = %L $$, :'arroz'),
  '42501', null, 'cozinha não altera produtos diretamente na tabela');
select throws_ok($$ insert into public.produtos (nome, unidade_base) values ('Pirata', 'kg') $$,
  '42501', null, 'cozinha não cria produtos diretamente na tabela');
select throws_ok(format($$ update public.embalagens set fator = 99 where id = %L $$, :'pacote'),
  '42501', null, 'cozinha não altera embalagens diretamente');
select throws_ok(format($$ select public.definir_produto_ativo(%L, false) $$, :'arroz'),
  '42501', 'Só a administração pode fazer esta operação.', 'cozinha não desativa produtos');
reset role;

-- Isolamento.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select is_empty($$ select 1 from public.produtos union all select 1 from public.embalagens $$,
  'B não vê produtos nem embalagens de A');
select throws_ok(format($$ select public.guardar_produto(%L, 'Roubado', null, 'kg', null, '{}', '[]') $$, :'arroz'),
  'P0002', 'Produto não encontrado.', 'B não edita produtos de A pela função');
reset role;
select is((select nome from public.produtos where id = :'arroz'), 'Arroz agulha', 'o produto de A ficou igual');

select * from finish();
rollback;
