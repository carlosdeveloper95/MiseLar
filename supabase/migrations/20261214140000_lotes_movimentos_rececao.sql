-- =============================================================================
-- Fase 3 — Lotes, movimentos, documentos, receção, anulação e stock
-- =============================================================================
-- O stock nunca é guardado: é sempre a soma dos movimentos (vista stock_lotes).
-- Os movimentos só são criados pelas funções de negócio, nunca se alteram nem
-- se apagam; um erro corrige-se com um documento de anulação.
-- =============================================================================

create type public.tipo_movimento as enum (
  'rececao', 'transferencia_saida', 'transferencia_entrada', 'consumo', 'abate', 'ajuste_contagem'
);

create type public.tipo_documento as enum (
  'rececao', 'transferencia', 'refeicao', 'contagem', 'abate', 'anulacao'
);

create type public.origem_rececao as enum ('compra', 'donativo');

-- -----------------------------------------------------------------------------
-- Tabelas
-- -----------------------------------------------------------------------------

-- Documento de origem de um conjunto de movimentos (receção, transferência…).
create table public.documentos (
  id                  uuid primary key default gen_random_uuid(),
  instituicao_id      uuid not null references public.instituicoes (id) on delete cascade,
  tipo                public.tipo_documento not null,
  -- Data a que o documento se refere (escolhida pelo utilizador).
  data                date not null,
  utilizador_id       uuid not null references public.utilizadores (id),
  criado_em           timestamptz not null default now(),
  -- Só nos documentos de anulação: o documento anulado e o motivo.
  anula_documento_id  uuid,
  motivo              text check (motivo is null or length(motivo) <= 500),
  -- Preenchido quando o documento é anulado.
  anulado_por_id      uuid,
  unique (id, instituicao_id),
  foreign key (anula_documento_id, instituicao_id) references public.documentos (id, instituicao_id),
  foreign key (anulado_por_id, instituicao_id) references public.documentos (id, instituicao_id),
  check ((tipo = 'anulacao') = (anula_documento_id is not null))
);
create index documentos_instituicao_data_idx on public.documentos (instituicao_id, data desc);

create table public.lotes (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null,
  produto_id      uuid not null,
  codigo          text not null check (length(btrim(codigo)) between 1 and 60),
  validade        date,
  -- Preço por unidade base (€/kg, €/L, €/un). Opcional.
  preco_unitario  numeric(18,6) check (preco_unitario is null or preco_unitario >= 0),
  criado_em       timestamptz not null default now(),
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  unique (id, instituicao_id),
  unique (id, produto_id)
);
create index lotes_produto_idx on public.lotes (produto_id);

create table public.movimentos (
  id              uuid primary key default gen_random_uuid(),
  instituicao_id  uuid not null,
  documento_id    uuid not null,
  -- Nulo só nas saídas sem stock (falta de stock na refeição).
  lote_id         uuid,
  produto_id      uuid not null,
  armazem_id      uuid not null,
  -- Em unidade base, com sinal: positivo entra, negativo sai.
  quantidade      numeric(18,4) not null check (quantidade <> 0),
  tipo            public.tipo_movimento not null,
  -- Data do documento; registado_em é o momento em que foi gravado.
  data            date not null,
  registado_em    timestamptz not null default now(),
  utilizador_id   uuid not null references public.utilizadores (id),
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  foreign key (armazem_id, instituicao_id) references public.armazens (id, instituicao_id),
  foreign key (lote_id, produto_id) references public.lotes (id, produto_id)
);
create index movimentos_lote_armazem_idx on public.movimentos (lote_id, armazem_id);
create index movimentos_produto_armazem_idx on public.movimentos (produto_id, armazem_id);
create index movimentos_documento_idx on public.movimentos (documento_id);
create index movimentos_instituicao_data_idx on public.movimentos (instituicao_id, data desc);

create table public.rececoes (
  documento_id    uuid primary key,
  instituicao_id  uuid not null,
  armazem_id      uuid not null,
  origem          public.origem_rececao not null,
  -- Fornecedor (compra) ou doador (donativo). Texto livre, opcional.
  fornecedor      text check (fornecedor is null or length(fornecedor) <= 200),
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (armazem_id, instituicao_id) references public.armazens (id, instituicao_id)
);

create table public.rececao_linhas (
  id                     uuid primary key default gen_random_uuid(),
  documento_id           uuid not null references public.rececoes (documento_id) on delete cascade,
  instituicao_id         uuid not null,
  produto_id             uuid not null,
  -- Nula quando se recebe a granel, na unidade base.
  embalagem_id           uuid,
  -- Cópia da embalagem no momento da receção (pode mudar depois).
  designacao_embalagem   text not null,
  fator                  numeric(18,4) not null check (fator > 0),
  quantidade_embalagens  numeric(18,4) not null check (quantidade_embalagens > 0),
  preco_embalagem        numeric(18,4) check (preco_embalagem is null or preco_embalagem >= 0),
  lote_id                uuid not null,
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  foreign key (embalagem_id, instituicao_id) references public.embalagens (id, instituicao_id),
  foreign key (lote_id, produto_id) references public.lotes (id, produto_id)
);
create index rececao_linhas_documento_idx on public.rececao_linhas (documento_id);

-- -----------------------------------------------------------------------------
-- Vistas de stock (somas de movimentos; respeitam o RLS de quem consulta)
-- -----------------------------------------------------------------------------
create view public.stock_lotes with (security_invoker = true) as
select
  m.instituicao_id,
  m.armazem_id,
  m.produto_id,
  m.lote_id,
  l.codigo as lote_codigo,
  l.validade,
  l.preco_unitario,
  sum(m.quantidade)::numeric(18,4) as quantidade
from public.movimentos m
left join public.lotes l on l.id = m.lote_id
group by m.instituicao_id, m.armazem_id, m.produto_id, m.lote_id, l.codigo, l.validade, l.preco_unitario
having sum(m.quantidade) <> 0;

comment on view public.stock_lotes is
  'Stock por lote e armazém (soma dos movimentos). lote_id nulo = falta de stock por acertar.';

create view public.stock_produtos with (security_invoker = true) as
select
  m.instituicao_id,
  m.armazem_id,
  m.produto_id,
  sum(m.quantidade)::numeric(18,4) as quantidade
from public.movimentos m
group by m.instituicao_id, m.armazem_id, m.produto_id
having sum(m.quantidade) <> 0;

-- -----------------------------------------------------------------------------
-- Regras de integridade
-- -----------------------------------------------------------------------------
create function public.tg_movimentos_imutaveis()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'Os movimentos não se alteram. Corrija com uma anulação.';
end;
$$;

create trigger movimentos_imutaveis
  before update on public.movimentos
  for each row execute function public.tg_movimentos_imutaveis();

-- Armazém com stock (positivo ou negativo) não se desativa.
create function public.tg_armazens_sem_stock_ao_desativar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.ativo and not new.ativo and exists (
    select 1 from public.movimentos m
    where m.armazem_id = new.id
    group by m.produto_id, m.lote_id
    having sum(m.quantidade) <> 0
  ) then
    raise exception 'Transfira ou acerte o stock antes de desativar este armazém.' using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger armazens_sem_stock_ao_desativar
  before update of ativo on public.armazens
  for each row execute function public.tg_armazens_sem_stock_ao_desativar();

-- A unidade base não muda depois de haver movimentos.
create function public.tg_produtos_unidade_fixa()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.unidade_base is distinct from old.unidade_base
     and exists (select 1 from public.movimentos m where m.produto_id = new.id) then
    raise exception 'Não é possível mudar a unidade base: o produto já tem movimentos.' using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger produtos_unidade_fixa
  before update of unidade_base on public.produtos
  for each row execute function public.tg_produtos_unidade_fixa();

-- -----------------------------------------------------------------------------
-- Funções auxiliares das operações de stock
-- -----------------------------------------------------------------------------

-- Dia de hoje em Portugal.
create function public.hoje()
returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone 'Europe/Lisbon')::date
$$;

-- Serializa as operações de stock de uma instituição (evita que duas
-- operações em simultâneo usem o mesmo stock).
create function public.bloquear_stock(p_instituicao uuid)
returns void
language sql
set search_path = ''
as $$
  select pg_advisory_xact_lock(hashtextextended('stock:' || p_instituicao::text, 0))
$$;

-- Armazém ativo da instituição, ou erro.
create function public.validar_armazem(p_instituicao uuid, p_armazem uuid)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_ativo boolean;
begin
  select a.ativo into v_ativo from public.armazens a
   where a.id = p_armazem and a.instituicao_id = p_instituicao;
  if v_ativo is null then
    raise exception 'Armazém não encontrado.' using errcode = '22023';
  end if;
  if not v_ativo then
    raise exception 'O armazém escolhido está desativado.' using errcode = '22023';
  end if;
end;
$$;

-- Lê um número de um campo JSON (aceita número ou texto); null se faltar.
create function public.json_numero(p_valor jsonb, p_campo text, p_mensagem text)
returns numeric
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_valor -> p_campo is null or jsonb_typeof(p_valor -> p_campo) = 'null' then
    return null;
  end if;
  return (p_valor ->> p_campo)::numeric;
exception when others then
  raise exception '%', p_mensagem using errcode = '22023';
end;
$$;

-- Lê uma data AAAA-MM-DD de um campo JSON; null se faltar.
create function public.json_data(p_valor jsonb, p_campo text, p_mensagem text)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_texto text := nullif(btrim(coalesce(p_valor ->> p_campo, '')), '');
begin
  if v_texto is null then
    return null;
  end if;
  if v_texto !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception '%', p_mensagem using errcode = '22023';
  end if;
  return v_texto::date;
exception when others then
  raise exception '%', p_mensagem using errcode = '22023';
end;
$$;

-- Lê um uuid de um campo JSON; null se faltar.
create function public.json_uuid(p_valor jsonb, p_campo text)
returns uuid
language plpgsql
immutable
set search_path = ''
as $$
begin
  return nullif(btrim(coalesce(p_valor ->> p_campo, '')), '')::uuid;
exception when others then
  raise exception 'Identificador inválido em "%".', p_campo using errcode = '22023';
end;
$$;

-- Código de lote automático: L + AAMMDD + número do dia (L261214-001).
create function public.gerar_codigo_lote(p_instituicao uuid, p_data date)
returns text
language sql
volatile
set search_path = ''
as $$
  select 'L' || to_char(p_data, 'YYMMDD') || '-' || lpad((count(*) + 1)::text, 3, '0')
  from public.lotes l
  where l.instituicao_id = p_instituicao
    and l.codigo like 'L' || to_char(p_data, 'YYMMDD') || '-%'
$$;

-- Cria o cabeçalho de um documento.
create function public.criar_documento(p_instituicao uuid, p_tipo public.tipo_documento, p_data date)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if p_data is null then
    raise exception 'Indique a data.' using errcode = '22023';
  end if;
  if p_data > public.hoje() then
    raise exception 'A data não pode ser no futuro.' using errcode = '22023';
  end if;
  insert into public.documentos (instituicao_id, tipo, data, utilizador_id)
  values (p_instituicao, p_tipo, p_data, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- Receção
-- -----------------------------------------------------------------------------
-- p_linhas: [{ "produto_id": uuid,
--              "embalagem_id": uuid | null   (null = a granel, na unidade base),
--              "quantidade": número de embalagens (> 0),
--              "lote_codigo": texto opcional (gerado se faltar),
--              "validade": "AAAA-MM-DD" opcional,
--              "preco_embalagem": número opcional (€ por embalagem) }, …]
-- Cada linha cria um lote e um movimento `rececao` (em unidade base).
create function public.registar_rececao(
  p_armazem_id  uuid,
  p_data        date,
  p_origem      public.origem_rececao,
  p_fornecedor  text,
  p_linhas      jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_documento uuid;
  e jsonb;
  v_produto record;
  v_embalagem record;
  v_embalagem_id uuid;
  v_fator numeric;
  v_designacao text;
  v_quantidade numeric;
  v_base numeric(18,4);
  v_preco numeric;
  v_validade date;
  v_codigo text;
  v_lote uuid;
begin
  perform public.bloquear_stock(v_instituicao);
  perform public.validar_armazem(v_instituicao, p_armazem_id);

  if p_origem is null then
    raise exception 'Indique se é compra ou donativo.' using errcode = '22023';
  end if;
  if p_linhas is null or jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) = 0 then
    raise exception 'Acrescente pelo menos um produto.' using errcode = '22023';
  end if;

  v_documento := public.criar_documento(v_instituicao, 'rececao', p_data);

  insert into public.rececoes (documento_id, instituicao_id, armazem_id, origem, fornecedor)
  values (v_documento, v_instituicao, p_armazem_id, p_origem, nullif(btrim(coalesce(p_fornecedor, '')), ''));

  for e in select * from jsonb_array_elements(p_linhas) loop
    -- Produto
    select p.id, p.nome, p.unidade_base, p.ativo into v_produto
      from public.produtos p
     where p.id = public.json_uuid(e, 'produto_id') and p.instituicao_id = v_instituicao;
    if v_produto.id is null then
      raise exception 'Produto não encontrado.' using errcode = '22023';
    end if;
    if not v_produto.ativo then
      raise exception 'O produto "%" está desativado.', v_produto.nome using errcode = '22023';
    end if;

    -- Embalagem (ou a granel)
    if public.json_uuid(e, 'embalagem_id') is null then
      v_fator := 1;
      v_designacao := v_produto.unidade_base::text || ' (a granel)';
      v_embalagem_id := null;
    else
      select em.id, em.designacao, em.fator, em.ativa into v_embalagem
        from public.embalagens em
       where em.id = public.json_uuid(e, 'embalagem_id') and em.produto_id = v_produto.id;
      if v_embalagem.id is null then
        raise exception 'A embalagem escolhida não é deste produto.' using errcode = '22023';
      end if;
      if not v_embalagem.ativa then
        raise exception 'A embalagem "%" está desativada.', v_embalagem.designacao using errcode = '22023';
      end if;
      v_fator := v_embalagem.fator;
      v_designacao := v_embalagem.designacao;
      v_embalagem_id := v_embalagem.id;
    end if;

    -- Quantidade, preço e validade
    v_quantidade := public.json_numero(e, 'quantidade', 'Quantidade inválida.');
    if v_quantidade is null or v_quantidade <= 0 then
      raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
    end if;
    v_base := round(v_quantidade * v_fator, 4);
    if v_base <= 0 then
      raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
    end if;

    v_preco := public.json_numero(e, 'preco_embalagem', 'Preço inválido.');
    if v_preco is not null and v_preco < 0 then
      raise exception 'O preço não pode ser negativo.' using errcode = '22023';
    end if;

    v_validade := public.json_data(e, 'validade', 'Validade inválida.');

    v_codigo := nullif(btrim(coalesce(e ->> 'lote_codigo', '')), '');
    if v_codigo is null then
      v_codigo := public.gerar_codigo_lote(v_instituicao, p_data);
    end if;

    insert into public.lotes (instituicao_id, produto_id, codigo, validade, preco_unitario)
    values (v_instituicao, v_produto.id, v_codigo, v_validade,
            case when v_preco is null then null else round(v_preco / v_fator, 6) end)
    returning id into v_lote;

    insert into public.rececao_linhas (documento_id, instituicao_id, produto_id, embalagem_id,
                                       designacao_embalagem, fator, quantidade_embalagens,
                                       preco_embalagem, lote_id)
    values (v_documento, v_instituicao, v_produto.id, v_embalagem_id,
            v_designacao, v_fator, v_quantidade, v_preco, v_lote);

    insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                   quantidade, tipo, data, utilizador_id)
    values (v_instituicao, v_documento, v_lote, v_produto.id, p_armazem_id,
            v_base, 'rececao', p_data, auth.uid());
  end loop;

  return v_documento;
end;
$$;


-- -----------------------------------------------------------------------------
-- Anulação (serve para todos os tipos de documento)
-- -----------------------------------------------------------------------------
-- Cria um documento `anulacao` com os movimentos inversos (mesmo tipo, sinal
-- trocado, mesma data do original, para os relatórios por data baterem certo).
-- Recusa se a anulação deixar algum lote com stock negativo.
create function public.anular_documento(p_documento_id uuid, p_motivo text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_documento public.documentos;
  v_anulacao uuid;
begin
  select * into v_documento
    from public.documentos d
   where d.id = p_documento_id and d.instituicao_id = v_instituicao
   for update;
  if v_documento.id is null then
    raise exception 'Documento não encontrado.' using errcode = 'P0002';
  end if;

  -- Quem não pode registar este tipo de documento também não o anula.
  if v_documento.tipo = 'rececao' then
    perform public.exigir_administracao();
  end if;

  if v_documento.tipo = 'anulacao' then
    raise exception 'Uma anulação não se anula. Registe de novo o documento.' using errcode = '22023';
  end if;
  if v_documento.anulado_por_id is not null then
    raise exception 'Este documento já foi anulado.' using errcode = '22023';
  end if;

  perform public.bloquear_stock(v_instituicao);

  if exists (
    select 1
    from (
      select m.lote_id, m.armazem_id, sum(m.quantidade) as entrou
      from public.movimentos m
      where m.documento_id = v_documento.id and m.lote_id is not null
      group by m.lote_id, m.armazem_id
      having sum(m.quantidade) > 0
    ) o
    where (select coalesce(sum(s.quantidade), 0) from public.movimentos s
            where s.lote_id = o.lote_id and s.armazem_id = o.armazem_id) < o.entrou
  ) then
    raise exception 'Não é possível anular: parte do stock deste documento já foi usada ou mudou de armazém.'
      using errcode = '22023';
  end if;

  insert into public.documentos (instituicao_id, tipo, data, utilizador_id, anula_documento_id, motivo)
  values (v_instituicao, 'anulacao', public.hoje(), auth.uid(), v_documento.id,
          nullif(btrim(coalesce(p_motivo, '')), ''))
  returning id into v_anulacao;

  insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                 quantidade, tipo, data, utilizador_id)
  select m.instituicao_id, v_anulacao, m.lote_id, m.produto_id, m.armazem_id,
         -m.quantidade, m.tipo, m.data, auth.uid()
    from public.movimentos m
   where m.documento_id = v_documento.id;

  update public.documentos set anulado_por_id = v_anulacao where id = v_documento.id;

  return v_anulacao;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios: tudo só de leitura; escrever, só pelas funções.
-- -----------------------------------------------------------------------------
revoke all on public.documentos, public.lotes, public.movimentos, public.rececoes,
              public.rececao_linhas, public.stock_lotes, public.stock_produtos
  from anon, authenticated;

grant select on public.documentos, public.lotes, public.movimentos, public.rececoes,
                public.rececao_linhas, public.stock_lotes, public.stock_produtos
  to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registar_rececao(uuid, date, public.origem_rececao, text, jsonb),
  public.anular_documento(uuid, text),
  public.hoje()
to authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.documentos     enable row level security;
alter table public.lotes          enable row level security;
alter table public.movimentos     enable row level security;
alter table public.rececoes       enable row level security;
alter table public.rececao_linhas enable row level security;

create policy documentos_ver on public.documentos
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy lotes_ver on public.lotes
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy movimentos_ver on public.movimentos
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy rececoes_ver on public.rececoes
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy rececao_linhas_ver on public.rececao_linhas
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
