-- Invariantes de segurança que valem para todo o esquema público.
begin;
\ir _auxiliares.psql
select plan(9);

select has_table('public', 'instituicoes', 'tabela instituicoes existe');
select has_table('public', 'utilizadores', 'tabela utilizadores existe');
select has_table('public', 'membros', 'tabela membros existe');
select has_table('public', 'convites', 'tabela convites existe');

select is_empty(
  $$ select c.relname from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
       and not c.relrowsecurity $$,
  'todas as tabelas de public têm RLS ativo'
);

select is_empty(
  $$ select p.proname from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prosecdef
       and not coalesce('search_path=""' = any (p.proconfig), false) $$,
  'todas as funções security definer fixam search_path vazio'
);

select is_empty(
  $$ select table_name, privilege_type from information_schema.role_table_grants
     where grantee = 'anon' and table_schema = 'public' $$,
  'anon não tem privilégios em tabelas nem vistas'
);

select is_empty(
  $$ select p.proname from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and has_function_privilege('anon', p.oid, 'execute') $$,
  'anon não executa nenhuma função'
);

select is_empty(
  $$ select table_name, privilege_type from information_schema.role_table_grants
     where grantee = 'authenticated' and table_schema = 'public'
       and privilege_type in ('TRUNCATE', 'REFERENCES', 'TRIGGER') $$,
  'authenticated não tem truncate/references/trigger'
);

select * from finish();
rollback;
