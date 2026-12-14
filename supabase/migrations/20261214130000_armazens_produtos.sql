-- =============================================================================
-- Fase 2 — Armazéns, produtos, embalagens e alergénios
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Armazéns
-- -----------------------------------------------------------------------------
create table public.armazens (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null default public.instituicao_atual()
                  references public.instituicoes (id) on delete cascade,
  nome            text not null check (length(btrim(nome)) between 1 and 100),
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now(),
  -- Permite chaves estrangeiras compostas que garantem a mesma instituição.
  unique (id, instituicao_id)
);
create unique index armazens_nome_unico on public.armazens (instituicao_id, lower(nome));
comment on table public.armazens is 'Armazéns da instituição. Não se apagam: desativam-se.';

-- Armazéns predefinidos da instituição. A chave composta impede escolher um
-- armazém de outra instituição.
alter table public.instituicoes
  add column armazem_rececao_id uuid,
  add column armazem_destino_transferencias_id uuid,
  add constraint instituicoes_armazem_rececao_fk
    foreign key (armazem_rececao_id, id) references public.armazens (id, instituicao_id),
  add constraint instituicoes_armazem_destino_fk
    foreign key (armazem_destino_transferencias_id, id) references public.armazens (id, instituicao_id),
  add constraint instituicoes_predefinidos_diferentes check (
    armazem_rececao_id is null
    or armazem_destino_transferencias_id is null
    or armazem_rececao_id <> armazem_destino_transferencias_id
  );

-- Nomes sem espaços à volta.
create function public.tg_armazens_normalizar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.nome := btrim(new.nome);
  return new;
end;
$$;

create trigger armazens_normalizar
  before insert or update of nome on public.armazens
  for each row execute function public.tg_armazens_normalizar();

-- Desativar um armazém predefinido limpa essa escolha (passa a valer o
-- primeiro armazém ativo).
create function public.tg_armazens_desativar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.ativo and not new.ativo then
    update public.instituicoes
       set armazem_rececao_id = case when armazem_rececao_id = new.id then null else armazem_rececao_id end,
           armazem_destino_transferencias_id = case when armazem_destino_transferencias_id = new.id
                                                    then null else armazem_destino_transferencias_id end
     where id = new.instituicao_id
       and new.id in (armazem_rececao_id, armazem_destino_transferencias_id);
  end if;
  return new;
end;
$$;

create trigger armazens_desativar
  after update of ativo on public.armazens
  for each row execute function public.tg_armazens_desativar();

-- Só se escolhem armazéns ativos como predefinidos.
create function public.tg_instituicoes_validar_predefinidos()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.armazens a
    where not a.ativo
      and (   (a.id = new.armazem_rececao_id
               and new.armazem_rececao_id is distinct from old.armazem_rececao_id)
           or (a.id = new.armazem_destino_transferencias_id
               and new.armazem_destino_transferencias_id is distinct from old.armazem_destino_transferencias_id))
  ) then
    raise exception 'O armazém escolhido está desativado.' using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger instituicoes_validar_predefinidos
  before update of armazem_rececao_id, armazem_destino_transferencias_id on public.instituicoes
  for each row execute function public.tg_instituicoes_validar_predefinidos();

-- Predefinidos da instituição atual, com a regra: se não estiver definido,
-- usa o primeiro armazém ativo (o mais antigo; em empate, por nome).
create function public.armazens_predefinidos()
returns table (armazem_rececao_id uuid, armazem_destino_transferencias_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  with inst as (
    select i.* from public.instituicoes i where i.id = public.instituicao_atual()
  ),
  primeiro as (
    select a.id from public.armazens a
    where a.instituicao_id = (select id from inst) and a.ativo
    order by a.criado_em, a.nome, a.id
    limit 1
  )
  select
    coalesce(
      (select a.id from public.armazens a join inst on a.id = inst.armazem_rececao_id where a.ativo),
      (select id from primeiro)
    ),
    coalesce(
      (select a.id from public.armazens a join inst on a.id = inst.armazem_destino_transferencias_id where a.ativo),
      (select id from primeiro)
    )
  where exists (select 1 from inst)
$$;

-- Instituição nova: passa a criar logo "Armazém Geral" e "Cozinha".
create or replace function public.criar_instituicao(p_nome text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_utilizador uuid := auth.uid();
  v_instituicao uuid;
  v_geral uuid;
  v_cozinha uuid;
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

  insert into public.armazens (instituicao_id, nome) values (v_instituicao, 'Armazém Geral')
  returning id into v_geral;
  insert into public.armazens (instituicao_id, nome) values (v_instituicao, 'Cozinha')
  returning id into v_cozinha;

  update public.instituicoes
     set armazem_rececao_id = v_geral, armazem_destino_transferencias_id = v_cozinha
   where id = v_instituicao;

  update public.utilizadores set instituicao_atual_id = v_instituicao where id = v_utilizador;

  return v_instituicao;
end;
$$;

-- Instituições criadas antes desta migração.
do $$
declare
  i record;
  v_geral uuid;
  v_cozinha uuid;
begin
  for i in select id from public.instituicoes inst
           where not exists (select 1 from public.armazens a where a.instituicao_id = inst.id)
  loop
    insert into public.armazens (instituicao_id, nome) values (i.id, 'Armazém Geral') returning id into v_geral;
    insert into public.armazens (instituicao_id, nome) values (i.id, 'Cozinha') returning id into v_cozinha;
    update public.instituicoes
       set armazem_rececao_id = v_geral, armazem_destino_transferencias_id = v_cozinha
     where id = i.id;
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- Produtos, embalagens e alergénios
-- -----------------------------------------------------------------------------
create type public.unidade as enum ('kg', 'L', 'un');

-- Os 14 alergénios de declaração obrigatória (Reg. (UE) 1169/2011, anexo II),
-- pela ordem do regulamento.
create type public.alergenio as enum (
  'gluten', 'crustaceos', 'ovos', 'peixes', 'amendoins', 'soja', 'leite',
  'frutos_casca_rija', 'aipo', 'mostarda', 'sementes_sesamo', 'sulfitos',
  'tremoco', 'moluscos'
);

create table public.produtos (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null default public.instituicao_atual()
                  references public.instituicoes (id) on delete cascade,
  nome            text not null check (length(btrim(nome)) between 1 and 200),
  categoria       text check (categoria is null or length(btrim(categoria)) between 1 and 100),
  unidade_base    public.unidade not null,
  stock_minimo    numeric(18,4) check (stock_minimo is null or stock_minimo >= 0),
  alergenios      public.alergenio[] not null default '{}',
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now(),
  unique (id, instituicao_id)
);
create unique index produtos_nome_unico on public.produtos (instituicao_id, lower(nome));
comment on column public.produtos.stock_minimo is 'Em unidade base. Opcional.';

create table public.embalagens (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null,
  produto_id      uuid not null,
  designacao      text not null check (length(btrim(designacao)) between 1 and 100),
  fator           numeric(18,4) not null check (fator > 0),
  ativa           boolean not null default true,
  criado_em       timestamptz not null default now(),
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id) on delete cascade,
  unique (id, instituicao_id)
);
create unique index embalagens_designacao_unica on public.embalagens (produto_id, lower(designacao));
comment on column public.embalagens.fator is 'Quantas unidades base tem a embalagem (ex.: Caixa 12 un = 12).';

-- Cria ou altera um produto e as suas embalagens, numa só transação.
-- p_embalagens: [{"id": uuid opcional, "designacao": text, "fator": número}, …]
-- Embalagens que saem da lista ficam desativadas (nunca se apagam).
create function public.guardar_produto(
  p_id            uuid,
  p_nome          text,
  p_categoria     text,
  p_unidade_base  public.unidade,
  p_stock_minimo  numeric,
  p_alergenios    public.alergenio[],
  p_embalagens    jsonb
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
  v_categoria text := nullif(btrim(coalesce(p_categoria, '')), '');
  v_alergenios public.alergenio[];
  v_embalagens jsonb := coalesce(p_embalagens, '[]'::jsonb);
  v_mantidas uuid[] := '{}';
  v_designacoes text[] := '{}';
  e jsonb;
  v_emb_id uuid;
  v_designacao text;
  v_fator numeric;
begin
  if v_nome is null then
    raise exception 'Indique o nome do produto.' using errcode = '22023';
  end if;
  if p_unidade_base is null then
    raise exception 'Indique a unidade base do produto.' using errcode = '22023';
  end if;
  if p_stock_minimo is not null and p_stock_minimo < 0 then
    raise exception 'O stock mínimo não pode ser negativo.' using errcode = '22023';
  end if;
  if jsonb_typeof(v_embalagens) <> 'array' then
    raise exception 'Lista de embalagens inválida.' using errcode = '22023';
  end if;

  -- Validar as embalagens antes de gravar seja o que for.
  for e in select * from jsonb_array_elements(v_embalagens) loop
    v_designacao := nullif(btrim(coalesce(e ->> 'designacao', '')), '');
    if v_designacao is null then
      raise exception 'Indique a designação de cada embalagem.' using errcode = '22023';
    end if;
    begin
      v_fator := (e ->> 'fator')::numeric;
    exception when others then
      v_fator := null;
    end;
    if v_fator is null or v_fator <= 0 then
      raise exception 'O fator de cada embalagem tem de ser maior do que zero.' using errcode = '22023';
    end if;
    if lower(v_designacao) = any (v_designacoes) then
      raise exception 'Há duas embalagens com a mesma designação.' using errcode = '23505';
    end if;
    v_designacoes := v_designacoes || lower(v_designacao);
  end loop;

  select coalesce(array_agg(distinct a order by a), '{}')
    into v_alergenios
    from unnest(coalesce(p_alergenios, '{}')) a;

  begin
    if v_id is null then
      insert into public.produtos (instituicao_id, nome, categoria, unidade_base, stock_minimo, alergenios)
      values (v_instituicao, v_nome, v_categoria, p_unidade_base, p_stock_minimo, v_alergenios)
      returning id into v_id;
    else
      update public.produtos
         set nome = v_nome, categoria = v_categoria, unidade_base = p_unidade_base,
             stock_minimo = p_stock_minimo, alergenios = v_alergenios
       where id = v_id and instituicao_id = v_instituicao;
      if not found then
        raise exception 'Produto não encontrado.' using errcode = 'P0002';
      end if;
    end if;
  exception when unique_violation then
    raise exception 'Já existe um produto com este nome.' using errcode = '23505';
  end;

  begin
    for e in select * from jsonb_array_elements(v_embalagens) loop
      v_designacao := btrim(e ->> 'designacao');
      v_fator := (e ->> 'fator')::numeric;
      v_emb_id := nullif(e ->> 'id', '')::uuid;

      if v_emb_id is null then
        -- Sem id: reaproveita uma embalagem (desativada) com a mesma designação.
        select id into v_emb_id from public.embalagens
         where produto_id = v_id and lower(designacao) = lower(v_designacao);
      end if;

      if v_emb_id is null then
        insert into public.embalagens (instituicao_id, produto_id, designacao, fator)
        values (v_instituicao, v_id, v_designacao, v_fator)
        returning id into v_emb_id;
      else
        update public.embalagens
           set designacao = v_designacao, fator = v_fator, ativa = true
         where id = v_emb_id and produto_id = v_id;
        if not found then
          raise exception 'Embalagem não encontrada.' using errcode = 'P0002';
        end if;
      end if;
      v_mantidas := v_mantidas || v_emb_id;
    end loop;
  exception when unique_violation then
    raise exception 'Há duas embalagens com a mesma designação.' using errcode = '23505';
  end;

  update public.embalagens
     set ativa = false
   where produto_id = v_id and ativa and not (id = any (v_mantidas));

  return v_id;
end;
$$;

create function public.definir_produto_ativo(p_id uuid, p_ativo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
begin
  update public.produtos set ativo = coalesce(p_ativo, true)
   where id = p_id and instituicao_id = v_instituicao;
  if not found then
    raise exception 'Produto não encontrado.' using errcode = 'P0002';
  end if;
end;
$$;

-- Categorias já usadas (para sugerir ao escrever).
create function public.categorias_produtos()
returns table (categoria text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct p.categoria
  from public.produtos p
  where p.instituicao_id = public.instituicao_atual() and p.categoria is not null
  order by 1
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke all on public.armazens, public.produtos, public.embalagens from anon, authenticated;

grant select on public.armazens to authenticated;
grant insert (nome) on public.armazens to authenticated;
grant update (nome, ativo) on public.armazens to authenticated;

grant update (armazem_rececao_id, armazem_destino_transferencias_id) on public.instituicoes to authenticated;

-- Produtos e embalagens só se alteram pelas funções.
grant select on public.produtos, public.embalagens to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.armazens_predefinidos(),
  public.guardar_produto(uuid, text, text, public.unidade, numeric, public.alergenio[], jsonb),
  public.definir_produto_ativo(uuid, boolean),
  public.categorias_produtos()
to authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.armazens   enable row level security;
alter table public.produtos   enable row level security;
alter table public.embalagens enable row level security;

create policy armazens_ver on public.armazens
  for select to authenticated
  using (instituicao_id = (select public.instituicao_atual()));

create policy armazens_criar on public.armazens
  for insert to authenticated
  with check (instituicao_id = (select public.instituicao_atual()) and (select public.e_administracao()));

create policy armazens_alterar on public.armazens
  for update to authenticated
  using (instituicao_id = (select public.instituicao_atual()) and (select public.e_administracao()))
  with check (instituicao_id = (select public.instituicao_atual()));

create policy produtos_ver on public.produtos
  for select to authenticated
  using (instituicao_id = (select public.instituicao_atual()));

create policy embalagens_ver on public.embalagens
  for select to authenticated
  using (instituicao_id = (select public.instituicao_atual()));
