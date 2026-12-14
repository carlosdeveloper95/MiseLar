-- =============================================================================
-- Transferências: o utilizador pode alterar os lotes sugeridos por FEFO
-- =============================================================================
-- Cada linha pode trazer "lotes": [{ "lote_id": uuid, "quantidade": número }].
-- Sem essa lista (ou vazia), os lotes saem por FEFO como antes.
-- =============================================================================

-- Lotes de onde sai a quantidade de uma linha: os escolhidos (validados) ou FEFO.
create function public.alocar_linha(
  p_instituicao  uuid,
  p_armazem      uuid,
  p_produto      uuid,
  p_unidade      public.unidade,
  p_base         numeric,
  p_lotes        jsonb
)
returns table (lote_id uuid, lote_codigo text, validade date, quantidade numeric(18,4))
language plpgsql
stable
set search_path = ''
as $$
declare
  e jsonb;
  v_lote record;
  v_quantidade numeric;
  v_stock numeric;
  v_soma numeric := 0;
  v_vistos uuid[] := '{}';
  v_armazem_nome text;
begin
  if p_lotes is null or jsonb_typeof(p_lotes) <> 'array' or jsonb_array_length(p_lotes) = 0 then
    return query select * from public.planear_fefo(p_instituicao, p_armazem, p_produto, p_base);
    return;
  end if;

  select a.nome into v_armazem_nome from public.armazens a where a.id = p_armazem;

  -- Primeiro valida tudo; depois devolve.
  for e in select * from jsonb_array_elements(p_lotes) loop
    select l.id, l.codigo, l.validade, l.produto_id into v_lote
      from public.lotes l
     where l.id = public.json_uuid(e, 'lote_id') and l.instituicao_id = p_instituicao;
    if v_lote.id is null or v_lote.produto_id <> p_produto then
      raise exception 'O lote escolhido não é deste produto.' using errcode = '22023';
    end if;
    if v_lote.id = any (v_vistos) then
      raise exception 'O lote % está repetido.', v_lote.codigo using errcode = '22023';
    end if;
    v_vistos := v_vistos || v_lote.id;

    v_quantidade := round(public.json_numero(e, 'quantidade', 'Quantidade inválida.'), 4);
    if v_quantidade is null or v_quantidade <= 0 then
      raise exception 'A quantidade de cada lote tem de ser maior do que zero.' using errcode = '22023';
    end if;
    v_soma := v_soma + v_quantidade;
  end loop;

  if v_soma <> p_base then
    raise exception 'Os lotes escolhidos somam % %, mas a quantidade é % %.',
      public.formatar_numero(v_soma), p_unidade, public.formatar_numero(p_base), p_unidade
      using errcode = '22023';
  end if;

  for e in select * from jsonb_array_elements(p_lotes) loop
    select l.id, l.codigo, l.validade into v_lote from public.lotes l where l.id = public.json_uuid(e, 'lote_id');
    v_quantidade := round(public.json_numero(e, 'quantidade', 'Quantidade inválida.'), 4);
    select coalesce(sum(m.quantidade), 0) into v_stock
      from public.movimentos m
     where m.lote_id = v_lote.id and m.armazem_id = p_armazem;
    if v_stock < v_quantidade then
      raise exception 'O lote % só tem % % em %.', v_lote.codigo,
        public.formatar_numero(greatest(v_stock, 0)), p_unidade, v_armazem_nome
        using errcode = '22023';
    end if;
    return query select v_lote.id, v_lote.codigo, v_lote.validade, v_quantidade::numeric(18,4);
  end loop;
end;
$$;

create or replace function public.previsualizar_transferencia(p_armazem_origem_id uuid, p_linhas jsonb)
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
    return query
      select v_linha.produto_id, a.lote_id, a.lote_codigo, a.validade, a.quantidade
        from public.alocar_linha(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.unidade,
                                 v_linha.base, p_linhas -> (v_linha.ordem - 1) -> 'lotes') a;
    select coalesce(sum(a.quantidade), 0) into v_saiu
      from public.alocar_linha(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.unidade,
                               v_linha.base, p_linhas -> (v_linha.ordem - 1) -> 'lotes') a;
    if v_saiu < v_linha.base then
      return query select v_linha.produto_id, null::uuid, null::text, null::date, (v_linha.base - v_saiu)::numeric(18,4);
    end if;
  end loop;
end;
$$;

create or replace function public.registar_transferencia(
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

    select coalesce(sum(a.quantidade), 0) into v_saiu
      from public.alocar_linha(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.unidade,
                               v_linha.base, p_linhas -> (v_linha.ordem - 1) -> 'lotes') a;
    if v_saiu < v_linha.base then
      raise exception 'Não há stock suficiente de "%" em %: há % % e pediu % %.',
        v_linha.produto_nome, v_origem_nome,
        public.formatar_numero(v_saiu), v_linha.unidade, public.formatar_numero(v_linha.base), v_linha.unidade
        using errcode = '22023';
    end if;

    insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id,
                                   quantidade, tipo, data, utilizador_id)
    select v_instituicao, v_documento, a.lote_id, v_linha.produto_id, x.armazem_id,
           x.sinal * a.quantidade, x.tipo, v_data, auth.uid()
      from public.alocar_linha(v_instituicao, p_armazem_origem_id, v_linha.produto_id, v_linha.unidade,
                               v_linha.base, p_linhas -> (v_linha.ordem - 1) -> 'lotes') a
     cross join (values (p_armazem_origem_id, -1, 'transferencia_saida'::public.tipo_movimento),
                        (p_armazem_destino_id, 1, 'transferencia_entrada'::public.tipo_movimento))
                 as x (armazem_id, sinal, tipo);
  end loop;

  return v_documento;
end;
$$;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registar_transferencia(uuid, uuid, jsonb, date),
  public.previsualizar_transferencia(uuid, jsonb)
to authenticated;
