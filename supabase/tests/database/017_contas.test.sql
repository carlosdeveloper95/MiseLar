begin;
\ir _auxiliares.psql
select plan(25);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('rui@lar.teste.invalid') as rui \gset
select pg_temp.criar_utilizador('paulo@lar.teste.invalid') as paulo \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset
select pg_temp.criar_utilizador('ze@casa.teste.invalid') as ze \gset
update public.utilizadores set nome = 'Carla' where id = :'carla';
update public.utilizadores set nome = 'Rui' where id = :'rui';

-- Lar: ana (administração); carla, rui e paulo na cozinha com o extra de receber.
select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
select armazem_rececao_id as geral from public.armazens_predefinidos() \gset
select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[]') as arroz \gset
insert into public.convites (email, perfil, pode_receber) values
  ('carla@lar.teste.invalid', 'cozinha', true),
  ('rui@lar.teste.invalid', 'cozinha', true),
  ('paulo@lar.teste.invalid', 'cozinha', true);
reset role;
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro') as outro \gset
reset role;

-- Cada um entra e regista uma receção.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')::jsonb) as rec_carla \gset
reset role;
select pg_temp.entrar_como(:'rui');
select public.aceitar_convites();
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')::jsonb) as rec_rui \gset
reset role;
select pg_temp.entrar_como(:'paulo');
select public.aceitar_convites();
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1}]', :'arroz')::jsonb) as rec_paulo \gset
reset role;

-- Último acesso: no máximo uma escrita por hora.
select pg_temp.entrar_como(:'ana');
select public.registar_acesso();
reset role;
select isnt((select ultimo_acesso_em from public.utilizadores where id = :'ana'), null, 'registar_acesso guarda o último acesso');
update public.utilizadores set ultimo_acesso_em = now() - interval '30 minutes' where id = :'ana';
select pg_temp.entrar_como(:'ana');
select public.registar_acesso();
reset role;
select ok((select ultimo_acesso_em < now() - interval '29 minutes' from public.utilizadores where id = :'ana'),
  'dentro da mesma hora não volta a escrever');
update public.utilizadores set ultimo_acesso_em = now() - interval '2 hours' where id = :'ana';
select pg_temp.entrar_como(:'ana');
select public.registar_acesso();
reset role;
select is((select ultimo_acesso_em from public.utilizadores where id = :'ana'), now(), 'passada uma hora volta a escrever');

-- Autores: o nome de quem já saiu continua no histórico, nunca o email.
select pg_temp.entrar_como(:'ana');
select public.remover_membro(:'carla');
select hasnt_column('public', 'autores', 'email', 'a view autores não tem email');
select is((select nome from public.autores where id = :'carla'), 'Carla', 'o nome de quem saiu continua visível');
select is_empty(format($$ select email from public.utilizadores where id = %L $$, :'carla'),
  'o email de quem saiu não se lê em utilizadores');
reset role;
select pg_temp.entrar_como(:'bruno');
select is_empty(format($$ select 1 from public.autores where id = %L $$, :'carla'),
  'outra instituição não vê os autores do Lar');
reset role;
select ok(not has_table_privilege('anon', 'public.autores', 'select'), 'anon não lê autores');
select pg_temp.entrar_como(:'ana');
select is((select nome from public.autores where id = :'paulo'), 'paulo@lar.teste.invalid',
  'quem ainda é membro e não tem nome aparece pelo email, como hoje');
reset role;

-- Apagar a conta.
select pg_temp.entrar_como(:'ana');
select throws_ok($$ select public.apagar_minha_conta() $$, '23514',
  'Não pode apagar a conta: é a única pessoa da Administração em «Lar». Passe outra pessoa a Administração primeiro.',
  'a única administração de uma instituição com mais pessoas não apaga a conta');
reset role;
select is((select count(*)::int from auth.users where id = :'ana'), 1, '... e a conta continua lá');

select pg_temp.entrar_como(:'ze');
select public.criar_instituicao('Casa') as casa \gset
insert into public.convites (email, perfil) values ('rui@lar.teste.invalid', 'cozinha'), ('nova@casa.teste.invalid', 'cozinha');
reset role;
-- Um convite do Lar com o ze como autor (para ver que fica sem autor).
insert into public.convites (instituicao_id, email, perfil, convidado_por)
values (:'lar', 'joao@lar.teste.invalid', 'cozinha', :'ze');

select pg_temp.entrar_como(:'rui');
select lives_ok($$ select public.apagar_minha_conta() $$, 'a cozinha apaga a conta');
reset role;
select is((select count(*)::int from auth.users where id = :'rui'), 0, 'o login deixa de existir');
select is((select count(*)::int from public.membros where utilizador_id = :'rui'), 0, 'deixa de ser membro');
select is((select count(*)::int from public.documentos where id = :'rec_rui' and utilizador_id = :'rui'), 1,
  'a receção que registou continua lá');
select is((select email from public.utilizadores where id = :'rui'), '', 'o email é apagado');
select is((select count(*)::int from public.convites where email = 'rui@lar.teste.invalid'), 0,
  'os convites para o seu email desaparecem');
select pg_temp.entrar_como(:'ana');
select is((select coalesce(nome, '-') || ' ' || apagada::text from public.autores where id = :'rui'), '- true',
  'no histórico aparece como conta apagada, sem nome');
reset role;

select pg_temp.entrar_como(:'ze');
select lives_ok($$ select public.apagar_minha_conta() $$, 'o único membro de uma instituição apaga a conta');
reset role;
select is((select count(*)::int from public.instituicoes where id = :'casa'), 1, 'a instituição fica');
select is((select count(*)::int from public.membros where instituicao_id = :'casa'), 0, '... sem membros');
select is((select count(*)::int from public.convites where instituicao_id = :'casa'), 0,
  '... e sem convites por aceitar (ninguém entra numa instituição sem Administração)');
select is((select convidado_por from public.convites where email = 'joao@lar.teste.invalid'), null,
  'os convites que enviou noutras instituições ficam, sem autor');

-- Apagar diretamente em auth.users (como no painel da Supabase) também anonimiza.
select lives_ok(format($$ delete from auth.users where id = %L $$, :'paulo'), 'apagar no painel não falha');
select isnt((select apagada_em from public.utilizadores where id = :'paulo'), null, '... e marca a conta como apagada');

select * from finish();
rollback;
