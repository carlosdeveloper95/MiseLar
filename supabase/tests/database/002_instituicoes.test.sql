begin;
\ir _auxiliares.psql
select plan(17);

select pg_temp.criar_utilizador('Ana@Lar.Teste.Invalid') as ana \gset

select is((select email from public.utilizadores where id = :'ana'), 'ana@lar.teste.invalid',
  'novo utilizador de auth fica em utilizadores, com email em minúsculas');

select pg_temp.entrar_como(:'ana');

select is(public.instituicao_atual(), null, 'sem instituições, instituicao_atual() é null');
select is(public.e_administracao(), false, 'sem instituições, não é administração');

select throws_ok($$ select public.criar_instituicao('   ') $$, '22023',
  'Indique o nome da instituição.', 'nome vazio é recusado');

select public.criar_instituicao(' Lar São José ') as lar1 \gset

select is((select nome from public.instituicoes where id = :'lar1'), 'Lar São José',
  'instituição criada com o nome sem espaços à volta');
select is((select dias_alerta_validade from public.instituicoes where id = :'lar1'), 7,
  'dias de alerta de validade = 7 por omissão');
select is(public.instituicao_atual(), :'lar1'::uuid, 'quem cria passa a trabalhar na instituição');
select is(public.perfil_atual(), 'administracao'::public.perfil, 'quem cria fica com perfil administracao');

select public.criar_instituicao('Centro de Dia') as lar2 \gset
select is(public.instituicao_atual(), :'lar2'::uuid, 'a última instituição criada passa a ser a atual');
select is((select count(*)::int from public.instituicoes), 2, 'vê as duas instituições de que é membro');

select lives_ok(format('select public.definir_instituicao_atual(%L)', :'lar1'),
  'pode mudar para outra instituição sua');
select is(public.instituicao_atual(), :'lar1'::uuid, 'instituicao_atual() segue a escolha');

update public.instituicoes set dias_alerta_validade = 10 where id = :'lar1';
select is((select dias_alerta_validade from public.instituicoes where id = :'lar1'), 10,
  'administração altera os dias de alerta');

select throws_ok(
  format('update public.instituicoes set criado_em = now() where id = %L', :'lar1'),
  '42501', null, 'colunas fora das definições não são alteráveis');

update public.utilizadores set nome = 'Ana Silva' where id = :'ana';
select is((select nome from public.utilizadores where id = :'ana'), 'Ana Silva',
  'o utilizador altera o próprio nome');

select throws_ok(
  format('update public.utilizadores set instituicao_atual_id = %L where id = %L', :'lar2', :'ana'),
  '42501', null, 'instituicao_atual_id só muda pela função');

reset role;
set local role anon;
select throws_ok($$ select public.criar_instituicao('Intruso') $$, '42501', null,
  'anon não cria instituições');

select * from finish();
rollback;
