-- =============================================================================
-- Fase 1 — Instituições, utilizadores, membros, perfis, convites e RLS
-- =============================================================================
-- Regras gerais (aplicam-se a todas as migrações seguintes):
--   * Todas as tabelas de `public` têm RLS ativo.
--   * O papel `anon` não tem acesso a nada; `authenticated` só recebe os
--     privilégios que forem concedidos explicitamente, tabela a tabela.
--   * As funções `security definer` usam `search_path = ''` e nomes
--     qualificados; nenhuma função é executável por `anon`.
-- =============================================================================

-- Nota: na Supabase os privilégios por omissão dão acesso a anon/authenticated a
-- tudo o que se cria em public. Por isso cada migração termina com revokes e
-- grants explícitos (e o teste 001_estrutura verifica-o).

-- -----------------------------------------------------------------------------
-- Tipos
-- -----------------------------------------------------------------------------
create type public.perfil as enum ('administracao', 'cozinha');

-- -----------------------------------------------------------------------------
-- Tabelas
-- -----------------------------------------------------------------------------
create table public.instituicoes (
  id                    uuid primary key default gen_random_uuid(),
  nome                  text not null check (length(btrim(nome)) between 1 and 200),
  dias_alerta_validade  integer not null default 7 check (dias_alerta_validade between 0 and 365),
  criado_em             timestamptz not null default now()
);
comment on table public.instituicoes is 'Centros Sociais / IPSS. Cada instituição só vê os seus dados.';

-- Espelho de auth.users com os dados que a app precisa de mostrar.
-- É a única tabela sem instituicao_id: um utilizador pode pertencer a várias.
create table public.utilizadores (
  id                    uuid primary key references auth.users (id) on delete cascade,
  email                 text not null,
  nome                  text check (nome is null or length(btrim(nome)) <= 200),
  instituicao_atual_id  uuid references public.instituicoes (id) on delete set null,
  criado_em             timestamptz not null default now()
);
comment on column public.utilizadores.instituicao_atual_id is
  'Instituição escolhida pelo utilizador. Só é alterada por definir_instituicao_atual().';

create table public.membros (
  utilizador_id   uuid not null references public.utilizadores (id) on delete cascade,
  instituicao_id  uuid not null references public.instituicoes (id) on delete cascade,
  perfil          public.perfil not null,
  criado_em       timestamptz not null default now(),
  primary key (utilizador_id, instituicao_id)
);
create index membros_instituicao_idx on public.membros (instituicao_id);

-- Convites pendentes: são aceites quando alguém entra com esse email (confirmado).
create table public.convites (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null references public.instituicoes (id) on delete cascade,
  email           text not null check (email = lower(btrim(email)) and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  perfil          public.perfil not null,
  convidado_por   uuid references public.utilizadores (id) on delete set null default auth.uid(),
  criado_em       timestamptz not null default now(),
  unique (instituicao_id, email)
);

-- -----------------------------------------------------------------------------
-- Sincronização auth.users -> utilizadores
-- -----------------------------------------------------------------------------
create function public.tg_auth_utilizador_novo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.utilizadores (id, email, nome)
  values (
    new.id,
    lower(coalesce(new.email, '')),
    nullif(btrim(new.raw_user_meta_data ->> 'nome'), '')
  )
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;

create trigger auth_utilizador_novo
  after insert or update of email on auth.users
  for each row execute function public.tg_auth_utilizador_novo();

-- -----------------------------------------------------------------------------
-- Funções auxiliares usadas pelas políticas e pelas funções de negócio
-- -----------------------------------------------------------------------------

-- Instituição em que o utilizador está a trabalhar: a escolhida, se ainda for
-- membro dela; senão, a mais antiga de que é membro; senão, null.
create function public.instituicao_atual()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.instituicao_id
  from public.membros m
  left join public.utilizadores u on u.id = m.utilizador_id
  where m.utilizador_id = auth.uid()
  order by (m.instituicao_id is not distinct from u.instituicao_atual_id) desc,
           m.criado_em,
           m.instituicao_id
  limit 1
$$;

-- Todas as instituições de que o utilizador é membro (para escolher entre elas).
create function public.minhas_instituicoes()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.instituicao_id from public.membros m where m.utilizador_id = auth.uid()
$$;

create function public.perfil_atual()
returns public.perfil
language sql
stable
security definer
set search_path = ''
as $$
  select m.perfil
  from public.membros m
  where m.utilizador_id = auth.uid()
    and m.instituicao_id = public.instituicao_atual()
$$;

create function public.e_administracao()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(public.perfil_atual() = 'administracao', false)
$$;

-- Para usar dentro das funções de negócio: devolve a instituição atual ou falha.
create function public.exigir_membro()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid;
begin
  if auth.uid() is null then
    raise exception 'Sessão inválida. Volte a entrar na aplicação.'
      using errcode = '28000';
  end if;
  v_instituicao := public.instituicao_atual();
  if v_instituicao is null then
    raise exception 'Ainda não pertence a nenhuma instituição.'
      using errcode = '42501';
  end if;
  return v_instituicao;
end;
$$;

create function public.exigir_administracao()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
begin
  if not public.e_administracao() then
    raise exception 'Só a administração pode fazer esta operação.'
      using errcode = '42501';
  end if;
  return v_instituicao;
end;
$$;

-- -----------------------------------------------------------------------------
-- Funções de negócio (RPC)
-- -----------------------------------------------------------------------------

-- Cria uma instituição; quem a cria fica com o perfil administracao e passa a
-- trabalhar nela. (Os armazéns predefinidos são criados na fase 2.)
create function public.criar_instituicao(p_nome text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_utilizador uuid := auth.uid();
  v_instituicao uuid;
begin
  if v_utilizador is null then
    raise exception 'Sessão inválida. Volte a entrar na aplicação.' using errcode = '28000';
  end if;
  if p_nome is null or length(btrim(p_nome)) = 0 then
    raise exception 'Indique o nome da instituição.' using errcode = '22023';
  end if;

  insert into public.instituicoes (nome) values (btrim(p_nome))
  returning id into v_instituicao;

  insert into public.membros (utilizador_id, instituicao_id, perfil)
  values (v_utilizador, v_instituicao, 'administracao');

  update public.utilizadores set instituicao_atual_id = v_instituicao where id = v_utilizador;

  return v_instituicao;
end;
$$;

create function public.definir_instituicao_atual(p_instituicao_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.membros
    where utilizador_id = auth.uid() and instituicao_id = p_instituicao_id
  ) then
    raise exception 'Não pertence a esta instituição.' using errcode = '42501';
  end if;
  update public.utilizadores set instituicao_atual_id = p_instituicao_id where id = auth.uid();
end;
$$;

-- Aceita os convites dirigidos ao email do utilizador (só com email confirmado).
-- Devolve o número de instituições a que passou a pertencer.
create function public.aceitar_convites()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_utilizador uuid := auth.uid();
  v_email text;
  v_total integer := 0;
  c record;
begin
  if v_utilizador is null then
    raise exception 'Sessão inválida. Volte a entrar na aplicação.' using errcode = '28000';
  end if;

  select lower(u.email) into v_email
  from auth.users u
  where u.id = v_utilizador and u.email_confirmed_at is not null;

  if v_email is null then
    return 0;
  end if;

  for c in
    delete from public.convites where email = v_email
    returning instituicao_id, perfil
  loop
    insert into public.membros (utilizador_id, instituicao_id, perfil)
    values (v_utilizador, c.instituicao_id, c.perfil)
    on conflict (utilizador_id, instituicao_id) do nothing;
    v_total := v_total + 1;
  end loop;

  return v_total;
end;
$$;

-- Garante que a instituição nunca fica sem ninguém da administração.
create function public.garantir_administrador_restante(p_instituicao uuid, p_utilizador uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.membros
    where instituicao_id = p_instituicao
      and perfil = 'administracao'
      and utilizador_id <> p_utilizador
  ) then
    raise exception 'A instituição tem de ter pelo menos uma pessoa com perfil de administração.'
      using errcode = '23514';
  end if;
end;
$$;

create function public.alterar_perfil_membro(p_utilizador_id uuid, p_perfil public.perfil)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_atual public.perfil;
begin
  select perfil into v_atual
  from public.membros
  where utilizador_id = p_utilizador_id and instituicao_id = v_instituicao
  for update;

  if v_atual is null then
    raise exception 'Esta pessoa não pertence à instituição.' using errcode = 'P0002';
  end if;

  if v_atual = 'administracao' and p_perfil <> 'administracao' then
    perform public.garantir_administrador_restante(v_instituicao, p_utilizador_id);
  end if;

  update public.membros set perfil = p_perfil
  where utilizador_id = p_utilizador_id and instituicao_id = v_instituicao;
end;
$$;

create function public.remover_membro(p_utilizador_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_atual public.perfil;
begin
  select perfil into v_atual
  from public.membros
  where utilizador_id = p_utilizador_id and instituicao_id = v_instituicao
  for update;

  if v_atual is null then
    raise exception 'Esta pessoa não pertence à instituição.' using errcode = 'P0002';
  end if;

  if v_atual = 'administracao' then
    perform public.garantir_administrador_restante(v_instituicao, p_utilizador_id);
  end if;

  delete from public.membros
  where utilizador_id = p_utilizador_id and instituicao_id = v_instituicao;
end;
$$;

-- Não faz sentido convidar quem já pertence à instituição.
create function public.tg_convites_validar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1
    from public.membros m
    join public.utilizadores u on u.id = m.utilizador_id
    where m.instituicao_id = new.instituicao_id and u.email = new.email
  ) then
    raise exception 'Esta pessoa já pertence à instituição.' using errcode = '23505';
  end if;
  return new;
end;
$$;

create trigger convites_validar
  before insert on public.convites
  for each row execute function public.tg_convites_validar();

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke all on public.instituicoes, public.utilizadores, public.membros, public.convites
  from anon, authenticated;

grant select on public.instituicoes to authenticated;
grant update (nome, dias_alerta_validade) on public.instituicoes to authenticated;

grant select on public.utilizadores to authenticated;
grant update (nome) on public.utilizadores to authenticated;

grant select on public.membros to authenticated;

grant select, delete on public.convites to authenticated;
grant insert (email, perfil) on public.convites to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.instituicao_atual(),
  public.minhas_instituicoes(),
  public.perfil_atual(),
  public.e_administracao(),
  public.criar_instituicao(text),
  public.definir_instituicao_atual(uuid),
  public.aceitar_convites(),
  public.alterar_perfil_membro(uuid, public.perfil),
  public.remover_membro(uuid)
to authenticated;
-- exigir_membro / exigir_administracao / garantir_administrador_restante só são
-- usadas por dentro de outras funções security definer.

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.instituicoes enable row level security;
alter table public.utilizadores enable row level security;
alter table public.membros      enable row level security;
alter table public.convites     enable row level security;

-- instituicoes: vê as suas; só a administração altera a instituição atual.
create policy instituicoes_ver on public.instituicoes
  for select to authenticated
  using (id in (select public.minhas_instituicoes()));

create policy instituicoes_alterar on public.instituicoes
  for update to authenticated
  using (id = (select public.instituicao_atual()) and (select public.e_administracao()))
  with check (id = (select public.instituicao_atual()));

-- utilizadores: o próprio e os colegas da instituição atual.
create policy utilizadores_ver on public.utilizadores
  for select to authenticated
  using (
    id = (select auth.uid())
    or id in (
      select m.utilizador_id from public.membros m
      where m.instituicao_id = (select public.instituicao_atual())
    )
  );

create policy utilizadores_alterar_proprio on public.utilizadores
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- membros: os da instituição atual e as próprias filiações.
-- Alterações só através de criar_instituicao / aceitar_convites /
-- alterar_perfil_membro / remover_membro.
create policy membros_ver on public.membros
  for select to authenticated
  using (
    instituicao_id = (select public.instituicao_atual())
    or utilizador_id = (select auth.uid())
  );

-- convites: só a administração da instituição atual.
create policy convites_ver on public.convites
  for select to authenticated
  using (instituicao_id = (select public.instituicao_atual()) and (select public.e_administracao()));

create policy convites_criar on public.convites
  for insert to authenticated
  with check (instituicao_id = (select public.instituicao_atual()) and (select public.e_administracao()));

create policy convites_apagar on public.convites
  for delete to authenticated
  using (instituicao_id = (select public.instituicao_atual()) and (select public.e_administracao()));

-- O insert de convites não recebe instituicao_id da app: vem da instituição atual.
alter table public.convites alter column instituicao_id set default public.instituicao_atual();
