-- Contas criadas antes das migrações (por exemplo, numa instalação nova em que a app
-- foi aberta antes de correr "Servidor de produção") não têm linha em utilizadores,
-- porque o gatilho auth_utilizador_novo ainda não existia. Sem essa linha a app não
-- consegue carregar a sessão. Cria as linhas que faltam; não mexe nas que existem.
insert into public.utilizadores (id, email, nome)
select
  u.id,
  lower(coalesce(u.email, '')),
  nullif(btrim(u.raw_user_meta_data ->> 'nome'), '')
from auth.users u
on conflict (id) do nothing;
