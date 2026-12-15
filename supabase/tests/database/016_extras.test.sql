begin;
\ir _auxiliares.psql
select plan(31);

-- Administração (ana) e três pessoas da cozinha:
--   carla sem extras, rui com "Receber mercadoria", pedro com "Pratos e menus".
select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('rui@lar.teste.invalid') as rui \gset
select pg_temp.criar_utilizador('pedro@lar.teste.invalid') as pedro \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
select armazem_rececao_id as geral from public.armazens_predefinidos() \gset
select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[{"designacao": "Pacote 1 kg", "fator": 1}]') as arroz \gset
select id as pacote from public.embalagens where produto_id = :'arroz' \gset
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 5}]', :'arroz', :'pacote')::jsonb) as rec_ana \gset
insert into public.convites (email, perfil, pode_receber, pode_pratos_menus) values
  ('carla@lar.teste.invalid', 'cozinha', false, false),
  ('rui@lar.teste.invalid',   'cozinha', true,  false),
  ('pedro@lar.teste.invalid', 'cozinha', false, true);
select is(public.pode_receber(), true, 'a administração pode receber');
select is(public.pode_pratos_menus(), true, 'a administração pode alterar pratos e menus');
reset role;

select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
reset role;
select pg_temp.entrar_como(:'rui');
select public.aceitar_convites();
reset role;
select pg_temp.entrar_como(:'pedro');
select public.aceitar_convites();
reset role;

select is((select pode_receber from public.membros where utilizador_id = :'rui'), true,
  'o convite aceite passa o extra Receber mercadoria');
select is((select pode_pratos_menus from public.membros where utilizador_id = :'pedro'), true,
  'o convite aceite passa o extra Pratos e menus');

-- Cozinha sem extras.
select pg_temp.entrar_como(:'carla');
select is(public.pode_receber(), false, 'cozinha sem extras não pode receber');
select is(public.pode_pratos_menus(), false, 'cozinha sem extras não altera pratos e menus');
select throws_ok(
  format($$ select public.registar_rececao(%L, current_date, 'compra', null,
            '[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 1}]'::jsonb) $$, :'geral', :'arroz', :'pacote'),
  '42501', 'Não tem permissão para receber mercadoria.', 'cozinha sem extras não regista receções');
select throws_ok(
  $$ select public.guardar_produto(null, 'Feijão', null, 'kg', null, '{}', '[]') $$,
  '42501', 'Não tem permissão para receber mercadoria.', 'cozinha sem extras não cria produtos');
select throws_ok(
  format($$ select public.guardar_prato(null, 'Sopa', 'sopa', '[{"produto_id": "%s", "quantidade": 80, "unidade": "g"}]'::jsonb) $$, :'arroz'),
  '42501', 'Não tem permissão para alterar pratos e menus.', 'cozinha sem extras não cria pratos');
reset role;

-- Cozinha com "Receber mercadoria".
select pg_temp.entrar_como(:'rui');
select is(public.pode_receber(), true, 'com o extra pode receber');
select is(public.pode_pratos_menus(), false, '... mas não altera pratos e menus');
select lives_ok(
  format($$ select public.registar_rececao(%L, current_date, 'compra', 'Makro',
            '[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 2}]'::jsonb) $$, :'geral', :'arroz', :'pacote'),
  'com o extra regista receções');
select lives_ok($$ select public.guardar_produto(null, 'Feijão', null, 'kg', null, '{}', '[]') $$,
  'com o extra cria um produto novo');
select lives_ok($$ select public.catalogo_para_fatura() $$, 'com o extra lê o catálogo para a fatura');
select lives_ok($$ select public.associacoes_fatura('{"linhas": []}') $$, 'com o extra lê as associações da fatura');
select throws_ok(
  format($$ select public.guardar_produto(%L, 'Arroz agulha', null, 'kg', null, '{}', '[]') $$, :'arroz'),
  '42501', 'Só a administração pode fazer esta operação.', 'com o extra não altera produtos existentes');
select throws_ok(format($$ select public.anular_documento(%L) $$, :'rec_ana'),
  '42501', null, 'com o extra não anula receções');
select throws_ok(
  format($$ select public.guardar_prato(null, 'Sopa', 'sopa', '[{"produto_id": "%s", "quantidade": 80, "unidade": "g"}]'::jsonb) $$, :'arroz'),
  '42501', 'Não tem permissão para alterar pratos e menus.', 'com o extra de receber não cria pratos');
reset role;

-- Cozinha com "Pratos e menus".
select pg_temp.entrar_como(:'pedro');
select lives_ok(
  format($$ select public.guardar_prato(null, 'Sopa', 'sopa', '[{"produto_id": "%s", "quantidade": 80, "unidade": "g"}]'::jsonb) $$, :'arroz'),
  'com o extra cria pratos');
reset role;
select id as sopa from public.pratos where nome = 'Sopa' \gset
select pg_temp.entrar_como(:'pedro');
select lives_ok(format($$ select public.guardar_menu(null, 'Menu', '["%s"]'::jsonb) $$, :'sopa'),
  'com o extra cria menus');
reset role;
select id as menu from public.menus where nome = 'Menu' \gset
select pg_temp.entrar_como(:'pedro');
select lives_ok(format($$ select public.definir_menu_ativo(%L, false) $$, :'menu'), 'com o extra desativa menus');
select lives_ok(format($$ select public.definir_prato_ativo(%L, false) $$, :'sopa'), 'com o extra desativa pratos');
select throws_ok(
  format($$ select public.registar_rececao(%L, current_date, 'compra', null,
            '[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 1}]'::jsonb) $$, :'geral', :'arroz', :'pacote'),
  '42501', 'Não tem permissão para receber mercadoria.', 'com o extra de pratos não regista receções');
reset role;

-- alterar_membro: perfil e extras de uma vez, só pela administração.
select pg_temp.entrar_como(:'ana');
select lives_ok(format($$ select public.alterar_membro(%L, 'cozinha', true, false) $$, :'carla'),
  'a administração liga um extra');
reset role;
select is((select pode_receber from public.membros where utilizador_id = :'carla'), true, '... e fica ligado');
select pg_temp.entrar_como(:'carla');
select throws_ok(format($$ select public.alterar_membro(%L, 'cozinha', true, true) $$, :'carla'),
  '42501', 'Só a administração pode fazer esta operação.', 'a cozinha não altera extras');
reset role;
select pg_temp.entrar_como(:'ana');
select throws_ok(format($$ select public.alterar_membro(%L, 'cozinha', false, false) $$, :'ana'),
  '23514', 'A instituição tem de ter pelo menos uma pessoa com perfil de administração.',
  'a única administração não passa a cozinha');
select lives_ok(format($$ select public.alterar_membro(%L, 'administracao', true, true) $$, :'rui'),
  'passa alguém a administração');
reset role;
select is((select perfil::text || pode_receber::text || pode_pratos_menus::text from public.membros where utilizador_id = :'rui'),
  'administracaofalsefalse', 'na administração os extras ficam desligados');
select pg_temp.entrar_como(:'ana');
select lives_ok(format($$ select public.alterar_perfil_membro(%L, 'cozinha') $$, :'pedro'),
  'alterar_perfil_membro continua a existir para as versões instaladas');
-- Pelas versões instaladas: o pedro (com Pratos e menus) passa a Administração e volta.
select public.alterar_perfil_membro(:'pedro', 'administracao');
select public.alterar_perfil_membro(:'pedro', 'cozinha');
reset role;
select is((select pode_receber or pode_pratos_menus from public.membros where utilizador_id = :'pedro'), false,
  'quem passa pela Administração volta à Cozinha sem extras');

select * from finish();
rollback;
