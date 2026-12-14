begin;
\ir _auxiliares.psql
select plan(20);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset

insert into public.convites (email, perfil) values ('cozinha@lar.teste.invalid', 'cozinha');
insert into public.convites (email, perfil) values ('nova@lar.teste.invalid', 'administracao');
select is((select count(*)::int from public.convites), 2, 'administração cria convites');
select is((select convidado_por from public.convites where email = 'cozinha@lar.teste.invalid'), :'ana'::uuid,
  'o convite regista quem convidou');
select throws_ok($$ insert into public.convites (email, perfil) values ('ana@lar.teste.invalid', 'cozinha') $$,
  '23505', 'Esta pessoa já pertence à instituição.', 'não se convida quem já é membro');
select throws_ok($$ insert into public.convites (email, perfil) values ('Maiusculas@lar.teste.invalid', 'cozinha') $$,
  '23514', null, 'o email do convite tem de vir normalizado em minúsculas');
reset role;

-- Email por confirmar: o convite fica pendente.
select pg_temp.criar_utilizador('nova@lar.teste.invalid', false) as nova \gset
select pg_temp.entrar_como(:'nova');
select is(public.aceitar_convites(), 0, 'com email por confirmar não aceita convites');
select is(public.instituicao_atual(), null, '... e continua sem instituição');
reset role;

-- Cozinha entra e aceita o convite.
select pg_temp.criar_utilizador('cozinha@lar.teste.invalid') as coz \gset
select pg_temp.entrar_como(:'coz');
select is(public.aceitar_convites(), 1, 'aceita o convite pendente');
select is(public.instituicao_atual(), :'lar'::uuid, 'passa a trabalhar na instituição');
select is(public.perfil_atual(), 'cozinha'::public.perfil, 'com o perfil do convite');

-- Perfil cozinha não mexe em definições nem em pessoas, nem pela API.
update public.instituicoes set nome = 'Mudado', dias_alerta_validade = 1 where id = :'lar';
select is_empty($$ select 1 from public.convites $$, 'cozinha não vê convites');
select throws_ok($$ insert into public.convites (email, perfil) values ('x@lar.teste.invalid', 'cozinha') $$,
  '42501', null, 'cozinha não cria convites');
select throws_ok(format('select public.alterar_perfil_membro(%L, %L)', :'coz', 'administracao'),
  '42501', 'Só a administração pode fazer esta operação.', 'cozinha não se promove');
select throws_ok(format('select public.remover_membro(%L)', :'ana'),
  '42501', 'Só a administração pode fazer esta operação.', 'cozinha não remove membros');
select is((select count(*)::int from public.membros), 2, 'cozinha vê os colegas da instituição');
reset role;

select is((select nome from public.instituicoes where id = :'lar'), 'Lar',
  'o update da cozinha não alterou a instituição');

-- Regras da administração sobre membros.
select pg_temp.entrar_como(:'ana');
select throws_ok(format('select public.alterar_perfil_membro(%L, %L)', :'ana', 'cozinha'),
  '23514', null, 'a última pessoa da administração não pode deixar de o ser');
select throws_ok(format('select public.remover_membro(%L)', :'ana'),
  '23514', null, 'a última pessoa da administração não pode ser removida');
select lives_ok(format('select public.alterar_perfil_membro(%L, %L)', :'coz', 'administracao'),
  'administração promove um membro');
select lives_ok(format('select public.alterar_perfil_membro(%L, %L)', :'ana', 'cozinha'),
  'havendo outra pessoa na administração, pode passar a cozinha');
reset role;
select pg_temp.entrar_como(:'coz');
select lives_ok(format('select public.remover_membro(%L)', :'ana'),
  'a nova administração remove um membro');

select * from finish();
rollback;
