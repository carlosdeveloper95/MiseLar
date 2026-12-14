-- =============================================================================
-- Fase 4 — Transferências entre armazéns, por FEFO
-- =============================================================================
-- O utilizador diz o produto e a quantidade; os lotes saem por FEFO (validade
-- mais próxima primeiro, lotes sem validade no fim). Cada lote gera uma saída
-- na origem e uma entrada no destino, no mesmo documento.
-- =============================================================================

create table public.transferencias (
  documento_id        uuid primary key,
  instituicao_id      uuid not null,
  armazem_origem_id   uuid not null,
  armazem_destino_id  uuid not null,
  check (armazem_origem_id <> armazem_destino_id),
  foreign key (documento_id, instituicao_id) references public.documentos (id, instituicao_id) on delete cascade,
  foreign key (armazem_origem_id, instituicao_id) references public.armazens (id, instituicao_id),
  foreign key (armazem_destino_id, instituicao_id) references public.armazens (id, instituicao_id)
);

-- O que foi pedido (os lotes que saíram estão nos movimentos).
create table public.transferencia_linhas (
  id                     uuid primary key default gen_random_uuid(),
  documento_id           uuid not null references public.transferencias (documento_id) on delete cascade,
  instituicao_id         uuid not null,
  produto_id             uuid not null,
  -- Nula quando a quantidade foi indicada na unidade base.
  embalagem_id           uuid,
  designacao_embalagem   text not null,
  fator                  numeric(18,4) not null check (fator > 0),
  quantidade_embalagens  numeric(18,4) not null check (quantidade_embalagens > 0),
  -- Em unidade base.
  quantidade             numeric(18,4) not null check (quantidade > 0),
  foreign key (produto_id, instituicao_id) references public.produtos (id, instituicao_id),
  foreign key (embalagem_id, instituicao_id) references public.embalagens (id, instituicao_id)
);
create index transferencia_linhas_documento_idx on public.transferencia_linhas (documento_id);

-- -----------------------------------------------------------------------------
-- Auxiliares (também servem às refeições, contagens e abates)
-- -----------------------------------------------------------------------------

-- Número como uma pessoa o escreve em Portugal: 1,5 (sem zeros à direita).
create function public.formatar_numero(p_valor numeric)
returns text
language sql
immutable
set search_path = ''
as $$
  select replace(trim_scale(p_valor)::text, '.', ',')
$$;

-- Lê uma linha {produto_id, embalagem_id?, quantidade} e converte para a
-- unidade base. Aceita produtos desativados (o stock que têm ainda se mexe),
-- mas não embalagens desativadas.
create function public.ler_linha_quantidade(
  p_instituicao uuid,
  p_linha jsonb,
  out produto_id uuid,
  out produto_nome text,
  out unidade public.unidade,
  out embalagem_id uuid,
  out designacao text,
  out fator numeric,
  out quantidade numeric,
  out base numeric
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_embalagem record;
begin
  select p.id, p.nome, p.unidade_base into produto_id, produto_nome, unidade
    from public.produtos p
   where p.id = public.json_uuid(p_linha, 'produto_id') and p.instituicao_id = p_instituicao;
  if produto_id is null then
    raise exception 'Produto não encontrado.' using errcode = '22023';
  end if;

  if public.json_uuid(p_linha, 'embalagem_id') is null then
    embalagem_id := null;
    fator := 1;
    designacao := unidade::text || ' (a granel)';
  else
    select em.id, em.designacao, em.fator, em.ativa into v_embalagem
      from public.embalagens em
     where em.id = public.json_uuid(p_linha, 'embalagem_id') and em.produto_id = ler_linha_quantidade.produto_id;
    if v_embalagem.id is null then
      raise exception 'A embalagem escolhida não é deste produto.' using errcode = '22023';
    end if;
    if not v_embalagem.ativa then
      raise exception 'A embalagem "%" está desativada.', v_embalagem.designacao using errcode = '22023';
    end if;
    embalagem_id := v_embalagem.id;
    fator := v_embalagem.fator;
    designacao := v_embalagem.designacao;
  end if;

  quantidade := public.json_numero(p_linha, 'quantidade', 'Quantidade inválida.');
  if quantidade is null or quantidade <= 0 then
    raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
  end if;
  base := round(quantidade * fator, 4);
  if base <= 0 then
    raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
  end if;
end;
$$;

-- Lotes de onde sai uma quantidade, por FEFO: validade mais próxima primeiro,
-- sem validade no fim; em empate, o lote mais antigo. Só usa lotes com stock
-- positivo. Se não chegar, devolve o que há (quem chama trata da falta).
create function public.planear_fefo(p_instituicao uuid, p_armazem uuid, p_produto uuid, p_quantidade numeric)
returns table (lote_id uuid, lote_codigo text, validade date, quantidade numeric(18,4))
language sql
stable
set search_path = ''
as $$
  with disponiveis as (
    select m.lote_id, l.codigo, l.validade, l.criado_em, sum(m.quantidade) as stock
      from public.movimentos m
      join public.lotes l on l.id = m.lote_id
     where m.instituicao_id = p_instituicao
       and m.armazem_id = p_armazem
       and m.produto_id = p_produto
     group by m.lote_id, l.codigo, l.validade, l.criado_em
    having sum(m.quantidade) > 0
  ),
  ordenados as (
    select d.*,
           sum(d.stock) over (order by d.validade asc nulls last, d.criado_em, d.codigo, d.lote_id) as acumulado
      from disponiveis d
  )
  select o.lote_id, o.codigo, o.validade, least(o.stock, p_quantidade - (o.acumulado - o.stock))::numeric(18,4)
    from ordenados o
   where o.acumulado - o.stock < p_quantidade
   order by o.validade asc nulls last, o.criado_em, o.codigo, o.lote_id
$$;

-- Valida a lista de linhas (não vazia, sem produtos repetidos) e devolve-as lidas.
create function public.ler_linhas_quantidade(p_instituicao uuid, p_linhas jsonb)
returns table (
  ordem int, produto_id uuid, produto_nome text, unidade public.unidade, embalagem_id uuid,
  designacao text, fator numeric, quantidade numeric, base numeric
)
language plpgsql
stable
set search_path = ''
as $$
declare
  e jsonb;
  v_ordem int := 0;
  v_linha record;
  v_vistos uuid[] := '{}';
begin
  if p_linhas is null or jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) = 0 then
    raise exception 'Acrescente pelo menos um produto.' using errcode = '22023';
  end if;
  for e in select * from jsonb_array_elements(p_linhas) loop
    v_ordem := v_ordem + 1;
    select * into v_linha from public.ler_linha_quantidade(p_instituicao, e);
    if v_linha.produto_id = any (v_vistos) then
      raise exception 'O produto "%" está repetido. Junte as quantidades numa só linha.', v_linha.produto_nome
        using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_linha.produto_id;
    return query select v_ordem, v_linha.produto_id, v_linha.produto_nome, v_linha.unidade, v_linha.embalagem_id,
                        v_linha.designacao, v_linha.fator, v_linha.quantidade, v_linha.base;
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- Pré-visualização: que lotes vão sair (e o que falta), sem gravar nada.
-- -----------------------------------------------------------------------------
-- Uma linha por lote, pela ordem das linhas pedidas e por FEFO; se não houver
-- stock que chegue, uma linha com lote_id nulo e a quantidade em falta.
create function public.previsualizar_transferencia(p_armazem_origem_id uuid, p_linhas jsonb)
returns table (produto_id uuid, lote_id uuid, lote_codigo text, validade date, quantidade numeric(18,4))
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
  v_linha record;
  v_saiu numeric;
begin
  perform public.validar_armazem(v_instituicao, p_armazem_origem_id);
  for v_linha in select * from public.ler_linhas_quantidade(v_instituicao, p_linhas) l order by l.ordem loop
    v_saiu := 0;
    return query
      select v_linha.produto_id, f.lote_id, f.lote_codigo, f.validade, f.quantidade
        from public.planear_fefo(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.base) f;
    select coalesce(sum(f.quantidade), 0) into v_saiu
      from public.planear_fefo(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.base) f;
    if v_saiu < v_linha.base then
      return query select v_linha.produto_id, null::uuid, null::text, null::date, (v_linha.base - v_saiu)::numeric(18,4);
    end if;
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- Transferência (administração e cozinha)
-- -----------------------------------------------------------------------------
-- p_linhas: [{ "produto_id": uuid,
--              "embalagem_id": uuid | null  (null = na unidade base),
--              "quantidade": número (> 0) }, …]
-- Recusa se a origem não tiver stock que chegue (nada fica gravado).
create function public.registar_transferencia(
  p_armazem_origem_id   uuid,
  p_armazem_destino_id  uuid,
  p_linhas              jsonb,
  p_data                date default null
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
  v_origem_nome text;
  v_linha record;
  v_saiu numeric;
begin
  perform public.bloquear_stock(v_instituicao);
  perform public.validar_armazem(v_instituicao, p_armazem_origem_id);
  perform public.validar_armazem(v_instituicao, p_armazem_destino_id);
  if p_armazem_origem_id = p_armazem_destino_id then
    raise exception 'Escolha armazéns diferentes para a origem e o destino.' using errcode = '22023';
  end if;
  select a.nome into v_origem_nome from public.armazens a where a.id = p_armazem_origem_id;

  v_documento := public.criar_documento(v_instituicao, 'transferencia', v_data);
  insert into public.transferencias (documento_id, instituicao_id, armazem_origem_id, armazem_destino_id)
  values (v_documento, v_instituicao, p_armazem_origem_id, p_armazem_destino_id);

  for v_linha in select * from public.ler_linhas_quantidade(v_instituicao, p_linhas) l order by l.ordem loop
    insert into public.transferencia_linhas (documento_id, instituicao_id, produto_id, embalagem_id,
                                             designacao_embalagem, fator, quantidade_embalagens, quantidade)
    values (v_documento, v_instituicao, v_linha.produto_id, v_linha.embalagem_id,
            v_linha.designacao, v_linha.fator, v_linha.quantidade, v_linha.base);

    select coalesce(sum(f.quantidade), 0) into v_saiu
      from public.planear_fefo(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.base) f;
    if v_saiu < v_linha.base then
      raise exception 'Não há stock suficiente de "%" em %: há % % e pediu % %.',
        v_linha.produto_nome, v_origem_nome,
        public.formatar_numero(v_saiu), v_linha.unidade, public.formatar_numero(v_linha.base), v_linha.unidade
        using errcode = '22023';
    end if;

    insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                   quantidade, tipo, data, utilizador_id)
    select v_instituicao, v_documento, f.lote_id, v_linha.produto_id, x.armazem_id,
           x.sinal * f.quantidade, x.tipo, v_data, auth.uid()
      from public.planear_fefo(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.base) f
     cross join (values (p_armazem_origem_id, -1, 'transferencia_saida'::public.tipo_movimento),
                        (p_armazem_destino_id, 1, 'transferencia_entrada'::public.tipo_movimento))
                 as x (armazem_id, sinal, tipo);
  end loop;

  return v_documento;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios: só leitura; escrever, só pelas funções.
-- -----------------------------------------------------------------------------
revoke all on public.transferencias, public.transferencia_linhas from anon, authenticated;
grant select on public.transferencias, public.transferencia_linhas to authenticated;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registar_transferencia(uuid, uuid, jsonb, date),
  public.previsualizar_transferencia(uuid, jsonb)
to authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.transferencias       enable row level security;
alter table public.transferencia_linhas enable row level security;

create policy transferencias_ver on public.transferencias
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
create policy transferencia_linhas_ver on public.transferencia_linhas
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));
