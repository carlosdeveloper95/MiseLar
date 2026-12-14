-- Critério de aceitação: um utilizador de uma instituição nunca vê nem altera
-- dados de outra, nem chamando a API diretamente.
begin;
\ir _auxiliares.psql
select plan(16);

select pg_temp.criar_utilizador('ana@lar-a.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('bruno@lar-b.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Lar B') as lar_b \gset
insert into public.convites (email, perfil) values ('carla@lar-b.teste.invalid', 'cozinha');
reset role;

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar A') as lar_a \gset

select is((select count(*)::int from public.instituicoes), 1, 'A só vê a sua instituição');
select is_empty(format('select 1 from public.instituicoes where id = %L', :'lar_b'),
  'A não vê a instituição B');
select is_empty(format('select 1 from public.membros where instituicao_id = %L', :'lar_b'),
  'A não vê os membros de B');
select is_empty(format('select 1 from public.utilizadores where id = %L', :'bruno'),
  'A não vê os utilizadores de B');
select is_empty($$ select 1 from public.convites $$, 'A não vê os convites de B');

update public.instituicoes set nome = 'Pirata' where id = :'lar_b';
delete from public.convites where email = 'carla@lar-b.teste.invalid';

select throws_ok(format('select public.definir_instituicao_atual(%L)', :'lar_b'),
  '42501', 'Não pertence a esta instituição.', 'A não consegue entrar na instituição B');

select throws_ok(
  format($$ insert into public.convites (instituicao_id, email, perfil)
            values (%L, 'espiao@x.teste.invalid', 'administracao') $$, :'lar_b'),
  '42501', null, 'A não consegue criar convites indicando a instituição B');

select throws_ok(format('select public.alterar_perfil_membro(%L, %L)', :'bruno', 'cozinha'),
  'P0002', 'Esta pessoa não pertence à instituição.', 'A não altera o perfil de membros de B');

select throws_ok(format('select public.remover_membro(%L)', :'bruno'),
  'P0002', 'Esta pessoa não pertence à instituição.', 'A não remove membros de B');

-- Convidar o email de alguém de B não lhe dá acesso a A sem ele aceitar,
-- e não dá a A acesso a B.
insert into public.convites (email, perfil) values ('bruno@lar-b.teste.invalid', 'cozinha');
select is((select count(*)::int from public.convites), 1, 'A só vê os convites que criou');

reset role;

select is((select nome from public.instituicoes where id = :'lar_b'), 'Lar B',
  'o update de A não alterou a instituição B');
select is((select count(*)::int from public.convites where instituicao_id = :'lar_b'), 1,
  'o delete de A não apagou convites de B');
select is((select count(*)::int from public.membros where instituicao_id = :'lar_b'), 1,
  'B continua só com o Bruno');

-- O mesmo, visto do lado de B.
select pg_temp.entrar_como(:'bruno');
select is((select count(*)::int from public.instituicoes), 1, 'B só vê a sua instituição');
select is_empty(format('select 1 from public.utilizadores where id = %L', :'ana'),
  'B não vê os utilizadores de A');
select is(public.instituicao_atual(), :'lar_b'::uuid, 'B continua na sua instituição');

select * from finish();
rollback;
