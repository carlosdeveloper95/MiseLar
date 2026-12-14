-- =============================================================================
-- Fase 7 — Contagem, abate, alertas e custos das refeições
-- =============================================================================

-- Momentos distintos mesmo dentro da mesma transação (a anulação compara-os).
alter table public.documentos alter column criado_em set default clock_timestamp();
alter table public.movimentos alter column registado_em set default clock_timestamp();

create type public.motivo_abate as enum ('fora_validade', 'estragado', 'outro');

create table public.contagens (
  documento_id    uuid primary key,
  instituicao_id  uuid not null,
  armazem_id      uuid not null,
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (armazem_id, instituicao_id) references public.armazens (id, instituicao_id)
);

-- Uma linha por lote contado. lote_id nulo = stock sem lote: o teórico é a
-- falta por acertar e o contado é o que se encontrou sem lote conhecido
-- (fica num lote novo, novo_lote_id).
create table public.contagem_linhas (
  id              uuid primary key default gen_random_uuid(),
  documento_id    uuid not null references public.contagens (documento_id) on delete cascade,
  instituicao_id  uuid not null,
  produto_id      uuid not null,
  lote_id         uuid,
  teorico         numeric(18,4) not null,
  contado         numeric(18,4) not null check (contado >= 0),
  novo_lote_id    uuid,
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  foreign key (lote_id, produto_id) references public.lotes (id, produto_id),
  foreign key (novo_lote_id, produto_id) references public.lotes (id, produto_id)
);
create index contagem_linhas_documento_idx on public.contagem_linhas (documento_id);

create table public.abates (
  documento_id    uuid primary key,
  instituicao_id  uuid not null,
  armazem_id      uuid not null,
  motivo          public.motivo_abate not null,
  observacao      text check (observacao is null or length(observacao) <= 200),
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (armazem_id, instituicao_id) references public.armazens (id, instituicao_id)
);

-- -----------------------------------------------------------------------------
-- Contagem
-- -----------------------------------------------------------------------------
-- p_linhas: [{ "produto_id": uuid, "lote_id": uuid | null, "contado": número ≥ 0 }]
-- Para cada lote: ajuste_contagem pela diferença entre o contado e o teórico.
-- Cada produto contado fica sem falta por acertar (o stock sem lote vai a zero);
-- uma linha sem lote com contado > 0 cria um lote novo com essa quantidade.
create function public.registar_contagem(p_armazem_id uuid, p_linhas jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_data date := public.hoje();
  v_documento uuid;
  e jsonb;
  v_produto record;
  v_lote record;
  v_lote_id uuid;
  v_contado numeric;
  v_teorico numeric;
  v_novo uuid;
  v_vistos text[] := '{}';
  v_chave text;
begin
  perform public.bloquear_stock(v_instituicao);
  perform public.validar_armazem(v_instituicao, p_armazem_id);
  if p_linhas is null or jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) = 0 then
    raise exception 'Indique pelo menos uma quantidade contada.' using errcode = '22023';
  end if;

  -- Validação de todas as linhas antes de gravar.
  for e in select * from jsonb_array_elements(p_linhas) loop
    select p.id, p.nome into v_produto from public.produtos p
     where p.id = public.json_uuid(e, 'produto_id') and p.instituicao_id = v_instituicao;
    if v_produto.id is null then
      raise exception 'Produto não encontrado.' using errcode = '22023';
    end if;
    v_lote_id := public.json_uuid(e, 'lote_id');
    if v_lote_id is not null and not exists (
      select 1 from public.lotes l where l.id = v_lote_id and l.produto_id = v_produto.id
    ) then
      raise exception 'O lote escolhido não é deste produto.' using errcode = '22023';
    end if;
    v_contado := public.json_numero(e, 'contado', 'Quantidade inválida.');
    if v_contado is null then
      raise exception 'Indique a quantidade contada de "%".', v_produto.nome using errcode = '22023';
    end if;
    if v_contado < 0 then
      raise exception 'A quantidade contada não pode ser negativa.' using errcode = '22023';
    end if;
    v_chave := v_produto.id::text || '/' || coalesce(v_lote_id::text, '-');
    if v_chave = any (v_vistos) then
      raise exception 'Há linhas repetidas para "%".', v_produto.nome using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_chave;
  end loop;

  v_documento := public.criar_documento(v_instituicao, 'contagem', v_data);
  insert into public.contagens (documento_id, instituicao_id, armazem_id)
  values (v_documento, v_instituicao, p_armazem_id);

  -- Linhas com lote.
  for e in select * from jsonb_array_elements(p_linhas) where public.json_uuid(value, 'lote_id') is not null loop
    v_lote_id := public.json_uuid(e, 'lote_id');
    v_contado := round(public.json_numero(e, 'contado', 'Quantidade inválida.'), 4);
    select coalesce(sum(m.quantidade), 0) into v_teorico
      from public.movimentos m where m.lote_id = v_lote_id and m.armazem_id = p_armazem_id;
    insert into public.contagem_linhas (documento_id, instituicao_id, produto_id, lote_id, teorico, contado)
    values (v_documento, v_instituicao, public.json_uuid(e, 'produto_id'), v_lote_id, v_teorico, v_contado);
    if v_contado <> v_teorico then
      insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                     quantidade, tipo, data, utilizador_id)
      values (v_instituicao, v_documento, v_lote_id, public.json_uuid(e, 'produto_id'), p_armazem_id,
              v_contado - v_teorico, 'ajuste_contagem', v_data, auth.uid());
    end if;
  end loop;

  -- Stock sem lote de cada produto contado: a falta acerta-se e o que se
  -- encontrou sem lote entra num lote novo.
  for v_produto in
    select distinct public.json_uuid(x.value, 'produto_id') as id from jsonb_array_elements(p_linhas) x
  loop
    select coalesce(sum(m.quantidade), 0) into v_teorico
      from public.movimentos m
     where m.produto_id = v_produto.id and m.armazem_id = p_armazem_id and m.lote_id is null;
    select round(public.json_numero(x.value, 'contado', 'Quantidade inválida.'), 4) into v_contado
      from jsonb_array_elements(p_linhas) x
     where public.json_uuid(x.value, 'produto_id') = v_produto.id and public.json_uuid(x.value, 'lote_id') is null;
    v_contado := coalesce(v_contado, 0);

    if v_teorico = 0 and v_contado = 0 then
      continue;
    end if;
    if v_teorico <> 0 then
      insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                     quantidade, tipo, data, utilizador_id)
      values (v_instituicao, v_documento, null, v_produto.id, p_armazem_id, -v_teorico, 'ajuste_contagem', v_data, auth.uid());
    end if;
    v_novo := null;
    if v_contado > 0 then
      insert into public.lotes (instituicao_id, produto_id, codigo)
      values (v_instituicao, v_produto.id, public.gerar_codigo_lote(v_instituicao, v_data))
      returning id into v_novo;
      insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                     quantidade, tipo, data, utilizador_id)
      values (v_instituicao, v_documento, v_novo, v_produto.id, p_armazem_id, v_contado, 'ajuste_contagem', v_data, auth.uid());
    end if;
    insert into public.contagem_linhas (documento_id, instituicao_id, produto_id, lote_id, teorico, contado, novo_lote_id)
    values (v_documento, v_instituicao, v_produto.id, null, v_teorico, v_contado, v_novo);
  end loop;

  return v_documento;
end;
$$;

-- -----------------------------------------------------------------------------
-- Abate
-- -----------------------------------------------------------------------------
create function public.abater(
  p_armazem_id  uuid,
  p_lote_id     uuid,
  p_quantidade  numeric,
  p_motivo      public.motivo_abate,
  p_observacao  text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_data date := public.hoje();
  v_lote record;
  v_quantidade numeric := round(p_quantidade, 4);
  v_stock numeric;
  v_armazem text;
  v_observacao text := nullif(btrim(coalesce(p_observacao, '')), '');
  v_documento uuid;
begin
  perform public.bloquear_stock(v_instituicao);
  perform public.validar_armazem(v_instituicao, p_armazem_id);
  select l.id, l.codigo, l.produto_id, p.unidade_base into v_lote
    from public.lotes l join public.produtos p on p.id = l.produto_id
   where l.id = p_lote_id and l.instituicao_id = v_instituicao;
  if v_lote.id is null then
    raise exception 'Lote não encontrado.' using errcode = '22023';
  end if;
  if p_motivo is null then
    raise exception 'Indique o motivo do abate.' using errcode = '22023';
  end if;
  if v_quantidade is null or v_quantidade <= 0 then
    raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
  end if;
  if length(v_observacao) > 200 then
    raise exception 'A observação é demasiado longa (máximo 200 caracteres).' using errcode = '22023';
  end if;
  select coalesce(sum(m.quantidade), 0) into v_stock
    from public.movimentos m where m.lote_id = v_lote.id and m.armazem_id = p_armazem_id;
  if v_stock < v_quantidade then
    select a.nome into v_armazem from public.armazens a where a.id = p_armazem_id;
    raise exception 'O lote % só tem % % em %.', v_lote.codigo,
      public.formatar_numero(greatest(v_stock, 0)), v_lote.unidade_base, v_armazem using errcode = '22023';
  end if;

  v_documento := public.criar_documento(v_instituicao, 'abate', v_data);
  insert into public.abates (documento_id, instituicao_id, armazem_id, motivo, observacao)
  values (v_documento, v_instituicao, p_armazem_id, p_motivo, v_observacao);
  insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                 quantidade, tipo, data, utilizador_id)
  values (v_instituicao, v_documento, v_lote.id, v_lote.produto_id, p_armazem_id, -v_quantidade, 'abate', v_data, auth.uid());
  return v_documento;
end;
$$;

-- -----------------------------------------------------------------------------
-- Anulação: não se anula uma refeição cuja falta já foi acertada numa contagem.
-- -----------------------------------------------------------------------------
create or replace function public.anular_documento(p_documento_id uuid, p_motivo text default null)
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

  if exists (
    select 1
      from public.movimentos m
      join public.movimentos c on c.produto_id = m.produto_id and c.armazem_id = m.armazem_id
                              and c.lote_id is null and c.tipo = 'ajuste_contagem'
      join public.documentos dc on dc.id = c.documento_id
     where m.documento_id = v_documento.id and m.lote_id is null and m.quantidade < 0
       and dc.tipo = 'contagem' and dc.anulado_por_id is null
       and dc.criado_em > v_documento.criado_em
  ) then
    raise exception 'Não é possível anular: a falta de stock desta refeição já foi acertada numa contagem. Corrija com uma nova contagem.'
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
-- Alertas
-- -----------------------------------------------------------------------------
-- stock_negativo: falta por acertar (stock sem lote < 0) num armazém.
-- fora_validade / a_caducar: lotes com stock > 0 (validade < hoje / ≤ hoje + N).
-- abaixo_minimo: produto ativo com stock total (todos os armazéns) < mínimo.
create function public.alertas()
returns table (
  tipo          text,
  produto_id    uuid,
  produto_nome  text,
  unidade       public.unidade,
  armazem_id    uuid,
  armazem_nome  text,
  lote_id       uuid,
  lote_codigo   text,
  validade      date,
  quantidade    numeric(18,4),
  minimo        numeric(18,4)
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_hoje date := public.hoje();
  v_dias int;
begin
  select i.dias_alerta_validade into v_dias from public.instituicoes i where i.id = v_instituicao;

  return query
  with por_lote as (
    select m.produto_id, m.armazem_id, m.lote_id, sum(m.quantidade) as qtd
      from public.movimentos m
     where m.instituicao_id = v_instituicao
     group by m.produto_id, m.armazem_id, m.lote_id
  ),
  todos as (
    select 1 as ordem, 'stock_negativo'::text as tipo, s.produto_id, s.armazem_id, null::uuid as lote_id, s.qtd, null::numeric as minimo
      from por_lote s where s.lote_id is null and s.qtd < 0
    union all
    select case when l.validade < v_hoje then 2 else 3 end,
           case when l.validade < v_hoje then 'fora_validade' else 'a_caducar' end,
           s.produto_id, s.armazem_id, s.lote_id, s.qtd, null
      from por_lote s join public.lotes l on l.id = s.lote_id
     where s.qtd > 0 and l.validade is not null and l.validade <= v_hoje + v_dias
    union all
    select 4, 'abaixo_minimo', p.id, null, null,
           coalesce((select sum(s.qtd) from por_lote s where s.produto_id = p.id), 0), p.stock_minimo
      from public.produtos p
     where p.instituicao_id = v_instituicao and p.ativo and p.stock_minimo is not null
       and coalesce((select sum(s.qtd) from por_lote s where s.produto_id = p.id), 0) < p.stock_minimo
  )
  select t.tipo, t.produto_id, p.nome, p.unidade_base, t.armazem_id, a.nome, t.lote_id, l.codigo, l.validade,
         t.qtd::numeric(18,4), t.minimo::numeric(18,4)
    from todos t
    join public.produtos p on p.id = t.produto_id
    left join public.armazens a on a.id = t.armazem_id
    left join public.lotes l on l.id = t.lote_id
   order by t.ordem, l.validade nulls last, p.nome, l.codigo, a.nome;
end;
$$;

-- -----------------------------------------------------------------------------
-- Custo das refeições
-- -----------------------------------------------------------------------------
-- Por refeição (não anulada): custo = Σ consumo × preço do lote. Lotes sem
-- preço e faltas (sem lote) contam 0 e são contados em consumos_sem_preco.
-- Sem datas: o mês corrente.
create function public.custos_refeicoes(p_inicio date default null, p_fim date default null)
returns table (
  documento_id        uuid,
  data                date,
  refeicao            public.tipo_refeicao,
  armazem_nome        text,
  pessoas             int,
  custo               numeric(18,4),
  consumos_sem_preco  int
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_inicio date := coalesce(p_inicio, date_trunc('month', public.hoje())::date);
  v_fim date := coalesce(p_fim, (date_trunc('month', public.hoje()) + interval '1 month - 1 day')::date);
begin
  if v_inicio > v_fim then
    raise exception 'A data de início tem de ser antes da data de fim.' using errcode = '22023';
  end if;
  if v_fim - v_inicio > 366 then
    raise exception 'Escolha um período de, no máximo, um ano.' using errcode = '22023';
  end if;

  return query
  select d.id, d.data, r.refeicao, a.nome,
         (select sum(rl.pessoas)::int from public.refeicao_linhas rl where rl.documento_id = d.id),
         coalesce(round(sum(-m.quantidade * coalesce(l.preco_unitario, 0)), 4), 0)::numeric(18,4),
         count(m.id) filter (where l.preco_unitario is null)::int
    from public.documentos d
    join public.refeicoes r on r.documento_id = d.id
    join public.armazens a on a.id = r.armazem_id
    left join public.movimentos m on m.documento_id = d.id
    left join public.lotes l on l.id = m.lote_id
   where d.instituicao_id = v_instituicao and d.tipo = 'refeicao' and d.anulado_por_id is null
     and d.data between v_inicio and v_fim
   group by d.id, d.data, r.refeicao, a.nome, d.criado_em
   order by d.data, r.refeicao, d.criado_em;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios e RLS
-- -----------------------------------------------------------------------------
revoke all on public.contagens, public.contagem_linhas, public.abates from anon, authenticated;
grant select on public.contagens, public.contagem_linhas, public.abates to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registar_contagem(uuid, jsonb),
  public.abater(uuid, uuid, numeric, public.motivo_abate, text),
  public.anular_documento(uuid, text),
  public.alertas(),
  public.custos_refeicoes(date, date)
to authenticated;

alter table public.contagens       enable row level security;
alter table public.contagem_linhas enable row level security;
alter table public.abates          enable row level security;

create policy contagens_ver on public.contagens
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy contagem_linhas_ver on public.contagem_linhas
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy abates_ver on public.abates
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
