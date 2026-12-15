-- =============================================================================
-- Gerir utilizadores (2/2) — último acesso, autores no histórico, apagar conta
-- =============================================================================
-- * utilizadores.ultimo_acesso_em: escrita pela app ao abrir (registar_acesso),
--   no máximo uma vez por hora. Não se usa auth.users.last_sign_in_at porque a
--   sessão fica aberta durante semanas.
-- * autores: nome de quem registou algo na instituição atual, mesmo que já não
--   seja membro; nunca o email de quem saiu. Quem apagou a conta aparece com apagada = true.
-- * Apagar a conta: a linha de utilizadores fica (o histórico aponta para ela),
--   anonimizada; o login (auth.users) desaparece.
-- =============================================================================

alter table public.utilizadores
  add column ultimo_acesso_em timestamptz,
  add column apagada_em       timestamptz;

-- O histórico (documentos, movimentos) referencia utilizadores sem cascata. Com a
-- FK para auth.users em cascata, apagar o login falhava (ou apagava histórico).
-- Passa a ser o trigger abaixo a tratar da remoção.
alter table public.utilizadores drop constraint utilizadores_id_fkey;

-- -----------------------------------------------------------------------------
-- Último acesso
-- -----------------------------------------------------------------------------
create function public.registar_acesso()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.utilizadores
  set ultimo_acesso_em = now()
  where id = auth.uid()
    and (ultimo_acesso_em is null or ultimo_acesso_em < now() - interval '1 hour')
$$;

-- -----------------------------------------------------------------------------
-- Autores do histórico (sem email)
-- -----------------------------------------------------------------------------
-- Corre com os privilégios do dono (não do invocador) para ver quem já saiu;
-- o filtro pela instituição atual está na própria view.
create view public.autores
with (security_invoker = false)
as
  select u.id,
         case
           when u.apagada_em is not null then null
           when nullif(btrim(u.nome), '') is not null then u.nome
           -- Quem ainda é membro e não tem nome: o email, que os colegas já veem.
           when exists (select 1 from public.membros m
                        where m.utilizador_id = u.id and m.instituicao_id = public.instituicao_atual())
             then u.email
         end as nome,
         u.apagada_em is not null as apagada
  from public.utilizadores u
  where exists (select 1 from public.membros m
                where m.utilizador_id = u.id and m.instituicao_id = public.instituicao_atual())
     or exists (select 1 from public.documentos d
                where d.utilizador_id = u.id and d.instituicao_id = public.instituicao_atual())
     or exists (select 1 from public.movimentos mv
                where mv.utilizador_id = u.id and mv.instituicao_id = public.instituicao_atual());
comment on view public.autores is
  'Nome de quem registou algo na instituição atual (ou é membro dela). O email só aparece para membros atuais sem nome; nunca o de quem saiu.';

-- -----------------------------------------------------------------------------
-- Apagar a conta
-- -----------------------------------------------------------------------------
-- Corre quando um login é apagado (pela app ou no painel da Supabase).
create function public.tg_auth_utilizador_apagado()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicoes uuid[];
begin
  with sai as (
    delete from public.membros where utilizador_id = old.id returning instituicao_id
  )
  select array_agg(instituicao_id) into v_instituicoes from sai;
  delete from public.convites where email = lower(coalesce(old.email, ''));
  -- Uma instituição que fica sem membros fica também sem convites por aceitar: senão
  -- quem fosse convidado entrava numa instituição sem ninguém da Administração.
  delete from public.convites c
  where c.instituicao_id = any (coalesce(v_instituicoes, '{}'))
    and not exists (select 1 from public.membros m where m.instituicao_id = c.instituicao_id);
  update public.convites set convidado_por = null where convidado_por = old.id;
  update public.utilizadores
  set email = '', nome = null, instituicao_atual_id = null, apagada_em = now()
  where id = old.id;
  return old;
end;
$$;

create trigger auth_utilizador_apagado
  after delete on auth.users
  for each row execute function public.tg_auth_utilizador_apagado();

-- Não deixa nenhuma instituição com mais gente sem Administração. Se a pessoa for
-- o único membro, a instituição fica sem membros (não se apaga o histórico).
create function public.apagar_minha_conta()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_utilizador uuid := auth.uid();
  v_nome text;
begin
  if v_utilizador is null then
    raise exception 'Sessão inválida. Volte a entrar na aplicação.' using errcode = '28000';
  end if;

  select i.nome into v_nome
  from public.membros m
  join public.instituicoes i on i.id = m.instituicao_id
  where m.utilizador_id = v_utilizador
    and m.perfil = 'administracao'
    and exists (select 1 from public.membros o
                where o.instituicao_id = m.instituicao_id and o.utilizador_id <> v_utilizador)
    and not exists (select 1 from public.membros o
                    where o.instituicao_id = m.instituicao_id and o.utilizador_id <> v_utilizador
                      and o.perfil = 'administracao')
  order by i.nome
  limit 1;

  if v_nome is not null then
    raise exception 'Não pode apagar a conta: é a única pessoa da Administração em «%». Passe outra pessoa a Administração primeiro.', v_nome
      using errcode = '23514';
  end if;

  delete from auth.users where id = v_utilizador;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke all on public.autores from anon, authenticated;
grant select on public.autores to authenticated;

revoke execute on function
  public.registar_acesso(),
  public.apagar_minha_conta(),
  public.tg_auth_utilizador_apagado()
from public, anon;
grant execute on function
  public.registar_acesso(),
  public.apagar_minha_conta()
to authenticated;
