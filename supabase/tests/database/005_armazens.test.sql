begin;
\ir _auxiliares.psql
select plan(27);

select has_table('public', 'armazens', 'tabela armazens existe');

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

-- Instituição nova: cria Armazém Geral e Cozinha e define-os como predefinidos.
select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');

select results_eq(
  $$ select nome from public.armazens order by nome $$,
  $$ values ('Armazém Geral'), ('Cozinha') $$,
  'instituição nova tem Armazém Geral e Cozinha'
);
select id as geral from public.armazens where nome = 'Armazém Geral' \gset
select id as cozinha from public.armazens where nome = 'Cozinha' \gset

select is((select armazem_rececao_id from public.instituicoes where id = :'lar'), :'geral'::uuid,
  'Armazém Geral é o predefinido de receção');
select is((select armazem_destino_transferencias_id from public.instituicoes where id = :'lar'), :'cozinha'::uuid,
  'Cozinha é o destino predefinido das transferências');
select results_eq(
  $$ select armazem_rececao_id, armazem_destino_transferencias_id from public.armazens_predefinidos() $$,
  format($$ values (%L::uuid, %L::uuid) $$, :'geral', :'cozinha'),
  'armazens_predefinidos() devolve os definidos'
);

-- Administração cria, renomeia e desativa armazéns.
insert into public.armazens (nome) values ('Despensa do Centro de Dia') returning id as despensa \gset
select is((select instituicao_id from public.armazens where id = :'despensa'), :'lar'::uuid,
  'o armazém novo fica na instituição atual');
update public.armazens set nome = 'Despensa CD' where id = :'despensa';
select is((select nome from public.armazens where id = :'despensa'), 'Despensa CD', 'administração renomeia');
select throws_ok($$ insert into public.armazens (nome) values ('cozinha') $$, '23505', null,
  'não há dois armazéns com o mesmo nome (sem distinguir maiúsculas)');
select throws_ok($$ insert into public.armazens (nome) values ('   ') $$, '23514', null,
  'nome vazio é recusado');
select throws_ok(format('delete from public.armazens where id = %L', :'despensa'), '42501', null,
  'armazéns não se apagam (desativam-se)');

-- Escolher predefinidos.
update public.instituicoes set armazem_destino_transferencias_id = :'despensa' where id = :'lar';
select is((select armazem_destino_transferencias_id from public.instituicoes where id = :'lar'), :'despensa'::uuid,
  'administração muda o destino predefinido');
select throws_ok(
  format('update public.instituicoes set armazem_destino_transferencias_id = %L where id = %L', :'geral', :'lar'),
  '23514', null, 'receção e destino predefinidos não podem ser o mesmo armazém');

-- Desativar um predefinido: deixa de estar definido e passa a valer o primeiro ativo.
update public.armazens set ativo = false where id = :'despensa';
select is((select armazem_destino_transferencias_id from public.instituicoes where id = :'lar'), null,
  'desativar o destino predefinido limpa a escolha');
select is((select armazem_destino_transferencias_id from public.armazens_predefinidos()), :'geral'::uuid,
  'sem destino definido, usa o primeiro armazém ativo (o mais antigo)');
select throws_ok(
  format('update public.instituicoes set armazem_destino_transferencias_id = %L where id = %L', :'despensa', :'lar'),
  '23514', 'O armazém escolhido está desativado.', 'não se escolhe um armazém desativado como predefinido');

update public.armazens set ativo = false where id = :'geral';
select results_eq(
  $$ select armazem_rececao_id, armazem_destino_transferencias_id from public.armazens_predefinidos() $$,
  format($$ values (%L::uuid, %L::uuid) $$, :'cozinha', :'cozinha'),
  'sem predefinidos, ambos caem no primeiro armazém ativo'
);
update public.armazens set ativo = true where id = :'geral';
update public.instituicoes set armazem_rececao_id = :'geral', armazem_destino_transferencias_id = :'cozinha' where id = :'lar';
reset role;

-- Perfil cozinha: vê, mas não altera, nem pela API.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select is((select count(*)::int from public.armazens), 3, 'cozinha vê os armazéns');
select results_eq(
  $$ select armazem_rececao_id from public.armazens_predefinidos() $$,
  format($$ values (%L::uuid) $$, :'geral'),
  'cozinha consulta os predefinidos'
);
select throws_ok($$ insert into public.armazens (nome) values ('Pirata') $$, '42501', null,
  'cozinha não cria armazéns');
update public.armazens set nome = 'Mudado', ativo = false where id = :'cozinha';
update public.instituicoes set armazem_rececao_id = :'cozinha', armazem_destino_transferencias_id = :'geral' where id = :'lar';
reset role;
select is((select nome || ativo::text from public.armazens where id = :'cozinha'), 'Cozinhatrue',
  'o update da cozinha não alterou o armazém');
select is((select armazem_rececao_id from public.instituicoes where id = :'lar'), :'geral'::uuid,
  'o update da cozinha não alterou os predefinidos');

-- Isolamento entre instituições.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro') as outro \gset
select is((select count(*)::int from public.armazens), 2, 'B só vê os seus 2 armazéns');
select is_empty(format('select 1 from public.armazens where id = %L', :'geral'), 'B não vê armazéns de A');
update public.armazens set nome = 'Roubado' where id = :'geral';
select throws_ok(
  format('update public.instituicoes set armazem_rececao_id = %L where id = %L', :'geral', :'outro'),
  '23503', null, 'B não consegue usar um armazém de A como predefinido');
select throws_ok(
  format($$ insert into public.armazens (instituicao_id, nome) values (%L, 'Intruso') $$, :'lar'),
  '42501', null, 'B não cria armazéns na instituição A');
reset role;
select is((select nome from public.armazens where id = :'geral'), 'Armazém Geral', 'o update de B não alterou A');
select is((select count(*)::int from public.armazens where instituicao_id = :'lar'), 3, 'A continua com 3 armazéns');

select * from finish();
rollback;
