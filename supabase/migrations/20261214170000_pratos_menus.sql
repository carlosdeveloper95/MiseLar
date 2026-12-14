-- =============================================================================
-- Fase 5 — Pratos (fichas técnicas) e menus, com alergénios calculados
-- =============================================================================
-- Os alergénios nunca se guardam: são a união dos alergénios dos produtos
-- (vista_pratos) e dos pratos (vista_menus). Só a administração altera.
-- =============================================================================

create type public.tipo_prato as enum ('sopa', 'prato', 'sobremesa', 'outro');

create table public.pratos (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null references public.instituicoes (id) on delete cascade,
  nome            text not null check (length(btrim(nome)) between 1 and 120),
  tipo            public.tipo_prato not null,
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now(),
  unique (id, instituicao_id)
);
create unique index pratos_nome_unico on public.pratos (instituicao_id, lower(nome));

-- Ficha técnica: quantidade por pessoa de cada produto, em unidade base.
create table public.prato_ingredientes (
  id                uuid primary key default gen_random_uuid(),
  instituicao_id    uuid not null,
  prato_id          uuid not null,
  produto_id        uuid not null,
  quantidade        numeric(18,6) not null check (quantidade > 0),
  -- Unidade em que foi escrita (para mostrar "80 g" em vez de "0,08 kg").
  unidade_indicada  text not null check (unidade_indicada in ('g', 'kg', 'ml', 'L', 'un')),
  ordem             int not null default 0,
  foreign key (prato_id, instituicao_id) references public.pratos (id, instituicao_id) on delete cascade,
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  unique (prato_id, produto_id)
);
create index prato_ingredientes_produto_idx on public.prato_ingredientes (produto_id);

create table public.menus (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null references public.instituicoes (id) on delete cascade,
  nome            text not null check (length(btrim(nome)) between 1 and 120),
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now(),
  unique (id, instituicao_id)
);
create unique index menus_nome_unico on public.menus (instituicao_id, lower(nome));

create table public.menu_pratos (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null,
  menu_id         uuid not null,
  prato_id        uuid not null,
  ordem           int not null default 0,
  foreign key (menu_id, instituicao_id) references public.menus (id, instituicao_id) on delete cascade,
  foreign key (prato_id, instituicao_id) references public.pratos (id, instituicao_id),
  unique (menu_id, prato_id)
);
create index menu_pratos_prato_idx on public.menu_pratos (prato_id);

-- -----------------------------------------------------------------------------
-- Alergénios calculados (respeitam o RLS de quem consulta)
-- -----------------------------------------------------------------------------
create view public.vista_pratos with (security_invoker = true) as
select
  p.id, p.instituicao_id, p.nome, p.tipo, p.ativo, p.criado_em,
  coalesce((
    select array_agg(distinct a.alergenio order by a.alergenio)
      from public.prato_ingredientes i
      join public.produtos pr on pr.id = i.produto_id
     cross join lateral unnest(pr.alergenios) as a (alergenio)
     where i.prato_id = p.id
  ), '{}')::public.alergenio[] as alergenios
from public.pratos p;

comment on view public.vista_pratos is 'Pratos com os alergénios calculados (união dos alergénios dos ingredientes).';

create view public.vista_menus with (security_invoker = true) as
select
  m.id, m.instituicao_id, m.nome, m.ativo, m.criado_em,
  coalesce((
    select array_agg(distinct a.alergenio order by a.alergenio)
      from public.menu_pratos mp
      join public.prato_ingredientes i on i.prato_id = mp.prato_id
      join public.produtos pr on pr.id = i.produto_id
     cross join lateral unnest(pr.alergenios) as a (alergenio)
     where mp.menu_id = m.id
  ), '{}')::public.alergenio[] as alergenios
from public.menus m;

comment on view public.vista_menus is 'Menus com os alergénios calculados (união dos alergénios dos pratos).';

-- -----------------------------------------------------------------------------
-- Conversão de unidades: g/kg, ml/L, un → unidade base
-- -----------------------------------------------------------------------------
create function public.converter_para_base(
  p_quantidade        numeric,
  p_unidade_indicada  text,
  p_unidade_base      public.unidade,
  p_produto_nome      text
)
returns numeric
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_unidade text := coalesce(nullif(btrim(p_unidade_indicada), ''), p_unidade_base::text);
begin
  if lower(v_unidade) = 'l' then
    v_unidade := 'L';
  end if;
  case p_unidade_base
    when 'kg' then
      if v_unidade = 'g' then return p_quantidade / 1000; end if;
      if v_unidade = 'kg' then return p_quantidade; end if;
      raise exception 'Para "%" use g ou kg.', p_produto_nome using errcode = '22023';
    when 'L' then
      if v_unidade = 'ml' then return p_quantidade / 1000; end if;
      if v_unidade = 'L' then return p_quantidade; end if;
      raise exception 'Para "%" use ml ou L.', p_produto_nome using errcode = '22023';
    else
      if v_unidade = 'un' then return p_quantidade; end if;
      raise exception 'Para "%" use un.', p_produto_nome using errcode = '22023';
  end case;
end;
$$;

-- -----------------------------------------------------------------------------
-- Pratos
-- -----------------------------------------------------------------------------
-- p_ingredientes: [{ "produto_id": uuid, "quantidade": número por pessoa,
--                    "unidade": "g" | "kg" | "ml" | "L" | "un" (omissão: unidade base) }, …]
create function public.guardar_prato(
  p_id            uuid,
  p_nome          text,
  p_tipo          public.tipo_prato,
  p_ingredientes  jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_id uuid := p_id;
  v_nome text := nullif(btrim(coalesce(p_nome, '')), '');
  v_existentes uuid[] := '{}';
  v_vistos uuid[] := '{}';
  v_ordem int := 0;
  e jsonb;
  v_produto record;
  v_quantidade numeric;
  v_unidade text;
  v_base numeric;
begin
  if v_nome is null then
    raise exception 'Indique o nome do prato.' using errcode = '22023';
  end if;
  if p_tipo is null then
    raise exception 'Indique o tipo de prato.' using errcode = '22023';
  end if;
  if p_ingredientes is null or jsonb_typeof(p_ingredientes) <> 'array' or jsonb_array_length(p_ingredientes) = 0 then
    raise exception 'Acrescente pelo menos um ingrediente.' using errcode = '22023';
  end if;

  begin
    if v_id is null then
      insert into public.pratos (instituicao_id, nome, tipo)
      values (v_instituicao, v_nome, p_tipo)
      returning id into v_id;
    else
      update public.pratos set nome = v_nome, tipo = p_tipo
       where id = v_id and instituicao_id = v_instituicao;
      if not found then
        raise exception 'Prato não encontrado.' using errcode = 'P0002';
      end if;
    end if;
  exception when unique_violation then
    raise exception 'Já existe um prato com este nome.' using errcode = '23505';
  end;

  select coalesce(array_agg(i.produto_id), '{}') into v_existentes
    from public.prato_ingredientes i where i.prato_id = v_id;
  delete from public.prato_ingredientes where prato_id = v_id;

  for e in select * from jsonb_array_elements(p_ingredientes) loop
    select p.id, p.nome, p.unidade_base, p.ativo into v_produto
      from public.produtos p
     where p.id = public.json_uuid(e, 'produto_id') and p.instituicao_id = v_instituicao;
    if v_produto.id is null then
      raise exception 'Produto não encontrado.' using errcode = '22023';
    end if;
    if not v_produto.ativo and not (v_produto.id = any (v_existentes)) then
      raise exception 'O produto "%" está desativado.', v_produto.nome using errcode = '22023';
    end if;
    if v_produto.id = any (v_vistos) then
      raise exception 'O produto "%" está repetido.', v_produto.nome using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_produto.id;

    v_quantidade := public.json_numero(e, 'quantidade', 'Quantidade inválida.');
    if v_quantidade is null or v_quantidade <= 0 then
      raise exception 'A quantidade por pessoa tem de ser maior do que zero.' using errcode = '22023';
    end if;
    v_unidade := coalesce(nullif(btrim(e ->> 'unidade'), ''), v_produto.unidade_base::text);
    if lower(v_unidade) = 'l' then
      v_unidade := 'L';
    end if;
    v_base := round(public.converter_para_base(v_quantidade, v_unidade, v_produto.unidade_base, v_produto.nome), 6);
    if v_base <= 0 then
      raise exception 'A quantidade por pessoa é demasiado pequena.' using errcode = '22023';
    end if;

    v_ordem := v_ordem + 1;
    insert into public.prato_ingredientes (instituicao_id, prato_id, produto_id, quantidade, unidade_indicada, ordem)
    values (v_instituicao, v_id, v_produto.id, v_base, v_unidade, v_ordem);
  end loop;

  return v_id;
end;
$$;

create function public.definir_prato_ativo(p_id uuid, p_ativo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
begin
  update public.pratos set ativo = coalesce(p_ativo, true)
   where id = p_id and instituicao_id = v_instituicao;
  if not found then
    raise exception 'Prato não encontrado.' using errcode = 'P0002';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Menus
-- -----------------------------------------------------------------------------
-- p_pratos: lista de ids de pratos, pela ordem em que aparecem no menu.
create function public.guardar_menu(p_id uuid, p_nome text, p_pratos jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_id uuid := p_id;
  v_nome text := nullif(btrim(coalesce(p_nome, '')), '');
  v_existentes uuid[] := '{}';
  v_vistos uuid[] := '{}';
  v_ordem int := 0;
  v_texto text;
  v_prato_id uuid;
  v_prato record;
begin
  if v_nome is null then
    raise exception 'Indique o nome do menu.' using errcode = '22023';
  end if;
  if p_pratos is null or jsonb_typeof(p_pratos) <> 'array' or jsonb_array_length(p_pratos) = 0 then
    raise exception 'Acrescente pelo menos um prato.' using errcode = '22023';
  end if;

  begin
    if v_id is null then
      insert into public.menus (instituicao_id, nome) values (v_instituicao, v_nome)
      returning id into v_id;
    else
      update public.menus set nome = v_nome where id = v_id and instituicao_id = v_instituicao;
      if not found then
        raise exception 'Menu não encontrado.' using errcode = 'P0002';
      end if;
    end if;
  exception when unique_violation then
    raise exception 'Já existe um menu com este nome.' using errcode = '23505';
  end;

  select coalesce(array_agg(mp.prato_id), '{}') into v_existentes
    from public.menu_pratos mp where mp.menu_id = v_id;
  delete from public.menu_pratos where menu_id = v_id;

  for v_texto in select * from jsonb_array_elements_text(p_pratos) loop
    begin
      v_prato_id := v_texto::uuid;
    exception when others then
      v_prato_id := null;
    end;
    select p.id, p.nome, p.ativo into v_prato
      from public.pratos p where p.id = v_prato_id and p.instituicao_id = v_instituicao;
    if v_prato.id is null then
      raise exception 'Prato não encontrado.' using errcode = '22023';
    end if;
    if not v_prato.ativo and not (v_prato.id = any (v_existentes)) then
      raise exception 'O prato "%" está desativado.', v_prato.nome using errcode = '22023';
    end if;
    if v_prato.id = any (v_vistos) then
      raise exception 'O prato "%" está repetido.', v_prato.nome using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_prato.id;
    v_ordem := v_ordem + 1;
    insert into public.menu_pratos (instituicao_id, menu_id, prato_id, ordem)
    values (v_instituicao, v_id, v_prato.id, v_ordem);
  end loop;

  return v_id;
end;
$$;

create function public.definir_menu_ativo(p_id uuid, p_ativo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
begin
  update public.menus set ativo = coalesce(p_ativo, true)
   where id = p_id and instituicao_id = v_instituicao;
  if not found then
    raise exception 'Menu não encontrado.' using errcode = 'P0002';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios: só leitura; escrever, só pelas funções (administração).
-- -----------------------------------------------------------------------------
revoke all on public.pratos, public.prato_ingredientes, public.menus, public.menu_pratos,
              public.vista_pratos, public.vista_menus
  from anon, authenticated;
grant select on public.pratos, public.prato_ingredientes, public.menus, public.menu_pratos,
                public.vista_pratos, public.vista_menus
  to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.guardar_prato(uuid, text, public.tipo_prato, jsonb),
  public.definir_prato_ativo(uuid, boolean),
  public.guardar_menu(uuid, text, jsonb),
  public.definir_menu_ativo(uuid, boolean)
to authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.pratos             enable row level security;
alter table public.prato_ingredientes enable row level security;
alter table public.menus              enable row level security;
alter table public.menu_pratos        enable row level security;

create policy pratos_ver on public.pratos
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy prato_ingredientes_ver on public.prato_ingredientes
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy menus_ver on public.menus
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy menu_pratos_ver on public.menu_pratos
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
