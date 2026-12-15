begin;
\ir _auxiliares.psql
select plan(49);

select has_table('public', 'pratos', 'tabela pratos existe');
select has_table('public', 'prato_ingredientes', 'tabela prato_ingredientes existe');
select has_table('public', 'menus', 'tabela menus existe');
select has_table('public', 'menu_pratos', 'tabela menu_pratos existe');
select has_view('public', 'vista_pratos', 'vista vista_pratos existe');
select has_view('public', 'vista_menus', 'vista vista_menus existe');
select is(enum_range(null::public.tipo_prato)::text, '{sopa,prato,sobremesa,outro}', 'tipos de prato');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');

select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[]') as arroz \gset
select public.guardar_produto(null, 'Frango', null, 'kg', null, '{}', '[]') as frango \gset
select public.guardar_produto(null, 'Leite', null, 'L', null, '{leite}', '[]') as leite \gset
select public.guardar_produto(null, 'Ovos', null, 'un', null, '{ovos}', '[]') as ovos \gset
select public.guardar_produto(null, 'Cenoura', null, 'kg', null, '{}', '[]') as cenoura \gset
select public.guardar_produto(null, 'Aipo', null, 'kg', null, '{aipo}', '[]') as aipo \gset
select public.guardar_produto(null, 'Natas velhas', null, 'L', null, '{leite}', '[]') as natas \gset
select public.definir_produto_ativo(:'natas', false);

-- Quantidades por pessoa escritas em g, ml ou un; guardadas em unidade base.
select public.guardar_prato(null, ' Arroz de frango ', 'prato', format('[
  {"produto_id": "%s", "quantidade": 80, "unidade": "g"},
  {"produto_id": "%s", "quantidade": "0.12", "unidade": "kg"},
  {"produto_id": "%s", "quantidade": 50, "unidade": "ml"},
  {"produto_id": "%s", "quantidade": 1, "unidade": "un"}]', :'arroz', :'frango', :'leite', :'ovos')::jsonb) as arroz_frango \gset

select results_eq(
  format($$ select pr.nome, i.quantidade, i.unidade_indicada from public.prato_ingredientes i
            join public.produtos pr on pr.id = i.produto_id where i.prato_id = %L order by i.ordem $$, :'arroz_frango'),
  $$ values ('Arroz', 0.080000::numeric(18,6), 'g'), ('Frango', 0.120000::numeric(18,6), 'kg'),
            ('Leite', 0.050000::numeric(18,6), 'ml'), ('Ovos', 1.000000::numeric(18,6), 'un') $$,
  '80 g → 0,08 kg; 0,12 kg; 50 ml → 0,05 L; 1 un — guardados em unidade base, pela ordem'
);
select results_eq(
  format($$ select nome, tipo::text, ativo from public.vista_pratos where id = %L $$, :'arroz_frango'),
  $$ values ('Arroz de frango', 'prato', true) $$,
  'prato com o nome limpo e o tipo'
);

-- Critério de aceitação: um ingrediente com leite mostra leite no prato.
select is(
  (select alergenios from public.vista_pratos where id = :'arroz_frango'),
  '{ovos,leite}'::public.alergenio[],
  'alergénios do prato = união dos ingredientes, pela ordem do regulamento'
);

-- Sem unidade indicada, usa a unidade base.
select public.guardar_prato(null, 'Sopa de legumes', 'sopa',
  format('[{"produto_id": "%s", "quantidade": 0.1}, {"produto_id": "%s", "quantidade": 0.5, "unidade": "g"}]', :'cenoura', :'aipo')::jsonb) as sopa \gset
select results_eq(
  format($$ select quantidade, unidade_indicada from public.prato_ingredientes where prato_id = %L order by ordem $$, :'sopa'),
  $$ values (0.100000::numeric(18,6), 'kg'), (0.000500::numeric(18,6), 'g') $$,
  'sem unidade fica na unidade base; 0,5 g → 0,0005 kg'
);
select is((select alergenios from public.vista_pratos where id = :'sopa'), '{aipo}'::public.alergenio[], 'sopa com aipo');

-- Conversões impossíveis e validações.
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 80, "unidade": "ml"}]', :'arroz')),
  '22023', 'Para "Arroz" use g ou kg.', 'arroz não se mede em ml'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1, "unidade": "L"}]', :'frango')),
  '22023', 'Para "Frango" use g ou kg.', 'frango não se mede em L'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 60, "unidade": "g"}]', :'ovos')),
  '22023', 'Para "Ovos" use un.', 'ovos medem-se em unidades'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1, "unidade": "kg"}]', :'leite')),
  '22023', 'Para "Leite" use ml ou L.', 'leite mede-se em ml ou L'
);
select throws_ok(
  format($$ select public.guardar_prato(null, '  ', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')),
  '22023', 'Indique o nome do prato.', 'nome vazio'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', null, %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')),
  '22023', 'Indique o tipo de prato.', 'sem tipo'
);
select throws_ok(
  $$ select public.guardar_prato(null, 'X', 'prato', '[]'::jsonb) $$,
  '22023', 'Acrescente pelo menos um ingrediente.', 'sem ingredientes'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 0, "unidade": "g"}]', :'arroz')),
  '22023', 'A quantidade por pessoa tem de ser maior do que zero.', 'quantidade zero'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 0.0001, "unidade": "g"}]', :'arroz')),
  '22023', 'A quantidade por pessoa é demasiado pequena.', 'quantidade que arredonda a zero'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1}, {"produto_id": "%s", "quantidade": 2}]', :'arroz', :'arroz')),
  '22023', 'O produto "Arroz" está repetido.', 'ingrediente repetido'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'X', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1}]', :'natas')),
  '22023', 'O produto "Natas velhas" está desativado.', 'produto desativado não entra num prato novo'
);
select throws_ok(
  format($$ select public.guardar_prato(null, 'arroz DE FRANGO', 'prato', %L::jsonb) $$,
         format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')),
  '23505', 'Já existe um prato com este nome.', 'nome repetido (sem distinguir maiúsculas)'
);

-- Menus: alergénios = união dos pratos.
select public.guardar_menu(null, ' Menu normal – Segunda ', format('["%s", "%s"]', :'sopa', :'arroz_frango')::jsonb) as menu \gset
select results_eq(
  format($$ select nome, alergenios from public.vista_menus where id = %L $$, :'menu'),
  $$ values ('Menu normal – Segunda', '{ovos,leite,aipo}'::public.alergenio[]) $$,
  'critério de aceitação: o leite do prato aparece também no menu'
);
select results_eq(
  format($$ select prato_id from public.menu_pratos where menu_id = %L order by ordem $$, :'menu'),
  format($$ values (%L::uuid), (%L::uuid) $$, :'sopa', :'arroz_frango'),
  'o menu guarda os pratos pela ordem indicada'
);
select throws_ok(
  $$ select public.guardar_menu(null, 'Y', '[]'::jsonb) $$,
  '22023', 'Acrescente pelo menos um prato.', 'menu sem pratos'
);
select throws_ok(
  format($$ select public.guardar_menu(null, 'Y', %L::jsonb) $$, format('["%s", "%s"]', :'sopa', :'sopa')),
  '22023', 'O prato "Sopa de legumes" está repetido.', 'prato repetido no menu'
);
select throws_ok(
  format($$ select public.guardar_menu(null, ' ', %L::jsonb) $$, format('["%s"]', :'sopa')),
  '22023', 'Indique o nome do menu.', 'menu sem nome'
);
select throws_ok(
  format($$ select public.guardar_menu(null, 'MENU NORMAL – SEGUNDA', %L::jsonb) $$, format('["%s"]', :'sopa')),
  '23505', 'Já existe um menu com este nome.', 'nome de menu repetido'
);

-- Os alergénios são calculados: mudar um produto muda pratos e menus.
select public.guardar_produto(:'arroz', 'Arroz', null, 'kg', null, '{gluten}', '[]');
select is((select alergenios from public.vista_menus where id = :'menu'), '{gluten,ovos,leite,aipo}'::public.alergenio[],
  'acrescentar glúten ao arroz aparece logo no prato e no menu');

-- Editar o prato substitui os ingredientes.
select public.guardar_prato(:'arroz_frango', 'Arroz de frango', 'prato',
  format('[{"produto_id": "%s", "quantidade": 90, "unidade": "g"}, {"produto_id": "%s", "quantidade": 120, "unidade": "g"}]',
         :'arroz', :'frango')::jsonb);
select results_eq(
  format($$ select count(*)::int, sum(quantidade) from public.prato_ingredientes where prato_id = %L $$, :'arroz_frango'),
  $$ values (2, 0.210000::numeric) $$,
  'editar substitui a lista de ingredientes'
);
select is((select alergenios from public.vista_menus where id = :'menu'), '{gluten,aipo}'::public.alergenio[],
  'tirar o leite e os ovos do prato tira-os também do menu');

-- Um ingrediente que já estava no prato continua, mesmo que o produto tenha sido desativado.
select public.definir_produto_ativo(:'frango', false);
select lives_ok(
  format($$ select public.guardar_prato(%L, 'Arroz de frango', 'prato', %L::jsonb) $$, :'arroz_frango',
         format('[{"produto_id": "%s", "quantidade": 100, "unidade": "g"}, {"produto_id": "%s", "quantidade": 120, "unidade": "g"}]',
                :'arroz', :'frango')),
  'editar um prato com um produto entretanto desativado'
);
select public.definir_produto_ativo(:'frango', true);

-- Desativar pratos e menus.
select public.definir_prato_ativo(:'sopa', false);
select is((select ativo from public.vista_pratos where id = :'sopa'), false, 'prato desativado');
select throws_ok(
  format($$ select public.guardar_menu(null, 'Jantar', %L::jsonb) $$, format('["%s"]', :'sopa')),
  '22023', 'O prato "Sopa de legumes" está desativado.', 'prato desativado não entra num menu novo'
);
select lives_ok(
  format($$ select public.guardar_menu(%L, 'Menu normal – Segunda', %L::jsonb) $$, :'menu',
         format('["%s", "%s"]', :'sopa', :'arroz_frango')),
  'um menu que já tinha o prato desativado ainda se edita'
);
select public.definir_menu_ativo(:'menu', false);
select is((select ativo from public.vista_menus where id = :'menu'), false, 'menu desativado');
select public.definir_menu_ativo(:'menu', true);
reset role;

-- Perfil cozinha: vê, mas não altera (nem pela API).
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select is((select count(*)::int from public.vista_pratos), 2, 'a cozinha vê os pratos');
select is((select count(*)::int from public.vista_menus), 1, 'a cozinha vê os menus');
select throws_ok(
  format($$ select public.guardar_prato(null, 'Z', 'prato', %L::jsonb) $$, format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')),
  '42501', 'Não tem permissão para alterar pratos e menus.', 'a cozinha sem o extra não cria pratos'
);
select throws_ok(
  format($$ select public.guardar_menu(%L, 'Z', %L::jsonb) $$, :'menu', format('["%s"]', :'arroz_frango')),
  '42501', 'Não tem permissão para alterar pratos e menus.', 'a cozinha sem o extra não altera menus'
);
select throws_ok(
  format($$ select public.definir_prato_ativo(%L, false) $$, :'arroz_frango'),
  '42501', 'Não tem permissão para alterar pratos e menus.', 'a cozinha sem o extra não desativa pratos'
);
select throws_ok(
  format($$ update public.prato_ingredientes set quantidade = 5 where prato_id = %L $$, :'arroz_frango'),
  '42501', null, 'a cozinha não mexe nos ingredientes pela API'
);
select throws_ok(
  format($$ insert into public.menus (instituicao_id, nome) values (%L, 'Z') $$, :'lar'),
  '42501', null, 'a API não deixa criar menus diretamente'
);
reset role;

-- Isolamento entre instituições.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select is((select count(*)::int from public.vista_pratos), 0, 'B não vê os pratos de A');
select is((select count(*)::int from public.prato_ingredientes), 0, 'B não vê os ingredientes de A');
select throws_ok(
  format($$ select public.guardar_prato(null, 'Z', 'prato', %L::jsonb) $$, format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')),
  '22023', 'Produto não encontrado.', 'B não usa produtos de A'
);
select throws_ok(
  format($$ select public.guardar_menu(null, 'Z', %L::jsonb) $$, format('["%s"]', :'arroz_frango')),
  '22023', 'Prato não encontrado.', 'B não usa pratos de A'
);
reset role;

select * from finish();
rollback;
