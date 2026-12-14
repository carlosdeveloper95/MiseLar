-- =============================================================================
-- Fase 6 — Servir refeição (saída automática da cozinha)
-- =============================================================================
-- Uma refeição tem data, tipo (almoço…), armazém e linhas menu × pessoas.
-- A saída de cada produto é Σ (quantidade por pessoa × pessoas) de todos os
-- pratos de todas as linhas, e sai por FEFO como consumo. O que faltar sai
-- sem lote (stock negativo), porque a comida já foi feita; acerta-se depois
-- numa contagem. Anula-se com anular_documento (movimentos inversos).
-- =============================================================================

create type public.tipo_refeicao as enum ('pequeno_almoco', 'almoco', 'lanche', 'jantar', 'ceia');

create table public.refeicoes (
  documento_id    uuid primary key,
  instituicao_id  uuid not null,
  armazem_id      uuid not null,
  refeicao        public.tipo_refeicao not null,
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (armazem_id, instituicao_id) references public.armazens (id, instituicao_id)
);

create table public.refeicao_linhas (
  id              uuid primary key default gen_random_uuid(),
  documento_id    uuid not null references public.refeicoes (documento_id) on delete cascade,
  instituicao_id  uuid not null,
  menu_id         uuid not null,
  pessoas         int not null check (pessoas between 1 and 10000),
  ordem           int not null,
  foreign key (menu_id, instituicao_id) references public.menus (id, instituicao_id),
  unique (documento_id, menu_id)
);
create index refeicao_linhas_documento_idx on public.refeicao_linhas (documento_id);
create index refeicao_linhas_menu_idx on public.refeicao_linhas (menu_id);

-- -----------------------------------------------------------------------------
-- Auxiliares
-- -----------------------------------------------------------------------------

-- Lê as linhas [{ "menu_id": uuid, "pessoas": inteiro }] e valida-as.
create function public.ler_linhas_refeicao(p_instituicao uuid, p_linhas jsonb)
returns table (ordem int, menu_id uuid, menu_nome text, pessoas int)
language plpgsql
stable
set search_path = ''
as $$
declare
  e jsonb;
  v_ordem int := 0;
  v_menu record;
  v_texto text;
  v_vistos uuid[] := '{}';
begin
  if p_linhas is null or jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) = 0 then
    raise exception 'Acrescente pelo menos um menu.' using errcode = '22023';
  end if;
  for e in select * from jsonb_array_elements(p_linhas) loop
    v_ordem := v_ordem + 1;

    select m.id, m.nome, m.ativo into v_menu
      from public.menus m
     where m.id = public.json_uuid(e, 'menu_id') and m.instituicao_id = p_instituicao;
    if v_menu.id is null then
      raise exception 'Menu não encontrado.' using errcode = '22023';
    end if;
    if not v_menu.ativo then
      raise exception 'O menu "%" está desativado.', v_menu.nome using errcode = '22023';
    end if;
    if v_menu.id = any (v_vistos) then
      raise exception 'O menu "%" está repetido. Junte as pessoas numa só linha.', v_menu.nome using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_menu.id;

    v_texto := btrim(coalesce(e ->> 'pessoas', ''));
    if v_texto !~ '^\d+$' or v_texto ~ '^0+$' then
      raise exception 'O número de pessoas tem de ser um número inteiro maior do que zero.' using errcode = '22023';
    end if;
    if length(ltrim(v_texto, '0')) > 5 or v_texto::bigint > 10000 then
      raise exception 'O número de pessoas é demasiado grande.' using errcode = '22023';
    end if;

    return query select v_ordem, v_menu.id, v_menu.nome, v_texto::int;
  end loop;
end;
$$;

-- Quanto sai de cada produto: Σ (quantidade por pessoa × pessoas) de todos os
-- pratos de todas as linhas, arredondado a 4 casas no total de cada produto.
create function public.calcular_saida_refeicao(p_instituicao uuid, p_linhas jsonb)
returns table (produto_id uuid, quantidade numeric(18,4))
language sql
stable
set search_path = ''
as $$
  select pi.produto_id, round(sum(pi.quantidade * l.pessoas), 4)::numeric(18,4)
    from public.ler_linhas_refeicao(p_instituicao, p_linhas) l
    join public.menu_pratos mp on mp.menu_id = l.menu_id
    join public.prato_ingredientes pi on pi.prato_id = mp.prato_id
   group by pi.produto_id
  having round(sum(pi.quantidade * l.pessoas), 4) > 0
$$;

-- -----------------------------------------------------------------------------
-- Pré-visualização: o que vai sair, por produto, com o disponível e a falta.
-- -----------------------------------------------------------------------------
-- disponivel = soma dos lotes com stock positivo no armazém (as faltas antigas
-- não contam). fora_validade = quanto sairia de lotes já fora de validade na
-- data da refeição (a app avisa).
create function public.previsualizar_refeicao(p_armazem_id uuid, p_linhas jsonb, p_data date default null)
returns table (
  produto_id     uuid,
  produto_nome   text,
  unidade        public.unidade,
  alergenios     public.alergenio[],
  quantidade     numeric(18,4),
  disponivel     numeric(18,4),
  falta          numeric(18,4),
  fora_validade  numeric(18,4)
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_data date := coalesce(p_data, public.hoje());
begin
  perform public.validar_armazem(v_instituicao, p_armazem_id);
  return query
    select s.produto_id, p.nome, p.unidade_base, p.alergenios, s.quantidade,
           d.disponivel::numeric(18,4),
           greatest(s.quantidade - d.disponivel, 0)::numeric(18,4),
           f.fora_validade::numeric(18,4)
      from public.calcular_saida_refeicao(v_instituicao, p_linhas) s
      join public.produtos p on p.id = s.produto_id
     cross join lateral (
       select coalesce(sum(x.stock), 0) as disponivel
         from (select sum(m.quantidade) as stock
                 from public.movimentos m
                where m.armazem_id = p_armazem_id and m.produto_id = s.produto_id and m.lote_id is not null
                group by m.lote_id
               having sum(m.quantidade) > 0) x
     ) d
     cross join lateral (
       select coalesce(sum(a.quantidade), 0) as fora_validade
         from public.planear_fefo(v_instituicao, p_armazem_id, s.produto_id, s.quantidade) a
        where a.validade < v_data
     ) f
     order by p.nome, s.produto_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- Servir: cria o documento e os consumos (FEFO; o que faltar, sem lote).
-- -----------------------------------------------------------------------------
create function public.servir_refeicao(
  p_armazem_id  uuid,
  p_refeicao    public.tipo_refeicao,
  p_linhas      jsonb,
  p_data        date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_data date := coalesce(p_data, public.hoje());
  v_documento uuid;
  v_saida record;
  v_saiu numeric;
begin
  perform public.bloquear_stock(v_instituicao);
  perform public.validar_armazem(v_instituicao, p_armazem_id);
  if p_refeicao is null then
    raise exception 'Indique a refeição.' using errcode = '22023';
  end if;
  -- Valida as linhas antes de criar o documento.
  perform 1 from public.ler_linhas_refeicao(v_instituicao, p_linhas);

  v_documento := public.criar_documento(v_instituicao, 'refeicao', v_data);
  insert into public.refeicoes (documento_id, instituicao_id, armazem_id, refeicao)
  values (v_documento, v_instituicao, p_armazem_id, p_refeicao);

  insert into public.refeicao_linhas (documento_id, instituicao_id, menu_id, pessoas, ordem)
  select v_documento, v_instituicao, l.menu_id, l.pessoas, l.ordem
    from public.ler_linhas_refeicao(v_instituicao, p_linhas) l;

  for v_saida in select * from public.calcular_saida_refeicao(v_instituicao, p_linhas) loop
    insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                   quantidade, tipo, data, utilizador_id)
    select v_instituicao, v_documento, a.lote_id, v_saida.produto_id, p_armazem_id,
           -a.quantidade, 'consumo', v_data, auth.uid()
      from public.planear_fefo(v_instituicao, p_armazem_id, v_saida.produto_id, v_saida.quantidade) a;

    select coalesce(-sum(m.quantidade), 0) into v_saiu
      from public.movimentos m
     where m.documento_id = v_documento and m.produto_id = v_saida.produto_id;

    -- Falta de stock: a comida já foi feita, por isso regista-se na mesma.
    if v_saiu < v_saida.quantidade then
      insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                     quantidade, tipo, data, utilizador_id)
      values (v_instituicao, v_documento, null, v_saida.produto_id, p_armazem_id,
              -(v_saida.quantidade - v_saiu), 'consumo', v_data, auth.uid());
    end if;
  end loop;

  return v_documento;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios e RLS
-- -----------------------------------------------------------------------------
revoke all on public.refeicoes, public.refeicao_linhas from anon, authenticated;
grant select on public.refeicoes, public.refeicao_linhas to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.previsualizar_refeicao(uuid, jsonb, date),
  public.servir_refeicao(uuid, public.tipo_refeicao, jsonb, date)
to authenticated;

alter table public.refeicoes       enable row level security;
alter table public.refeicao_linhas enable row level security;

create policy refeicoes_ver on public.refeicoes
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy refeicao_linhas_ver on public.refeicao_linhas
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
