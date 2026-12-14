-- Leitura de faturas com IA: associações aprendidas "artigo do fornecedor -> produto"
-- e catálogo para a função ler-fatura. Ver docs/superpowers/specs/2026-12-14-ler-faturas-design.md.

-- -----------------------------------------------------------------------------
-- Chaves normalizadas
-- -----------------------------------------------------------------------------
create function public.normalizar_chave(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(
    btrim(regexp_replace(
      regexp_replace(
        translate(lower(coalesce(p, '')),
                  'áàâãäåéèêëíìîïóòôõöúùûüçñýÿ',
                  'aaaaaaeeeeiiiiooooouuuucnyy'),
        '[^a-z0-9]+', ' ', 'g'),
      ' +', ' ', 'g')),
    '')
$$;

-- "nif:<dígitos>" (9 ou mais dígitos) ou "nome:<nome normalizado>".
create function public.chave_fornecedor_fatura(p_nif text, p_nome text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when length(regexp_replace(coalesce(p_nif, ''), '[^0-9]', '', 'g')) >= 9
      then 'nif:' || regexp_replace(p_nif, '[^0-9]', '', 'g')
    when public.normalizar_chave(p_nome) is not null
      then 'nome:' || public.normalizar_chave(p_nome)
  end
$$;

-- "c:<código>|<unidade>" ou "d:<descrição>|<unidade>".
create function public.chave_artigo_fatura(p_codigo text, p_descricao text, p_unidade text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when public.normalizar_chave(p_codigo) is not null
      then 'c:' || public.normalizar_chave(p_codigo) || '|' || coalesce(public.normalizar_chave(p_unidade), '')
    when public.normalizar_chave(p_descricao) is not null
      then 'd:' || public.normalizar_chave(p_descricao) || '|' || coalesce(public.normalizar_chave(p_unidade), '')
  end
$$;

-- -----------------------------------------------------------------------------
-- Associações aprendidas
-- -----------------------------------------------------------------------------
create table public.artigos_fornecedor (
  instituicao_id   uuid not null references public.instituicoes (id) on delete cascade,
  fornecedor_chave text not null,
  artigo_chave     text not null,
  produto_id       uuid not null references public.produtos (id) on delete cascade,
  embalagem_id     uuid references public.embalagens (id) on delete set null,
  base_por_unidade numeric(18,6) not null check (base_por_unidade > 0),
  atualizado_em    timestamptz not null default now(),
  primary key (instituicao_id, fornecedor_chave, artigo_chave)
);

alter table public.artigos_fornecedor enable row level security;
create policy artigos_fornecedor_ver on public.artigos_fornecedor
  for select to authenticated using (instituicao_id = (select public.instituicao_atual()));

revoke all on public.artigos_fornecedor from anon, authenticated;
grant select on public.artigos_fornecedor to authenticated;

-- -----------------------------------------------------------------------------
-- Catálogo ativo para a IA (só administração)
-- -----------------------------------------------------------------------------
create function public.catalogo_para_fatura()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', p.id,
             'nome', p.nome,
             'unidade_base', p.unidade_base,
             'embalagens', coalesce((
               select jsonb_agg(jsonb_build_object('id', e.id, 'designacao', e.designacao, 'fator', e.fator)
                                order by e.fator)
                 from public.embalagens e
                where e.produto_id = p.id and e.ativa), '[]'::jsonb))
           order by p.nome)
      from public.produtos p
     where p.instituicao_id = v_instituicao and p.ativo), '[]'::jsonb);
end;
$$;

-- -----------------------------------------------------------------------------
-- Associações para as linhas de uma fatura lida (só administração)
-- Entrada: {fornecedor_nif, fornecedor_nome, linhas: [{codigo, descricao, unidade}]}
-- Saída: array com o mesmo tamanho; cada posição é null ou
--        {produto_id, embalagem_id, base_por_unidade}.
-- -----------------------------------------------------------------------------
create function public.associacoes_fatura(p_fatura jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_fornecedor text := public.chave_fornecedor_fatura(p_fatura ->> 'fornecedor_nif', p_fatura ->> 'fornecedor_nome');
begin
  return coalesce((
    select jsonb_agg(
             (select jsonb_build_object('produto_id', a.produto_id, 'embalagem_id', a.embalagem_id,
                                        'base_por_unidade', a.base_por_unidade)
                from public.artigos_fornecedor a
                join public.produtos p on p.id = a.produto_id and p.ativo
                left join public.embalagens e on e.id = a.embalagem_id
               where a.instituicao_id = v_instituicao
                 and a.fornecedor_chave = v_fornecedor
                 and a.artigo_chave = public.chave_artigo_fatura(l ->> 'codigo', l ->> 'descricao', l ->> 'unidade')
                 and (a.embalagem_id is null or e.ativa))
             order by n)
      from jsonb_array_elements(coalesce(p_fatura -> 'linhas', '[]'::jsonb)) with ordinality as x(l, n)), '[]'::jsonb);
end;
$$;

-- -----------------------------------------------------------------------------
-- registar_rececao passa a aceitar a fatura lida (p_fatura) e aprende as associações.
-- O resto é igual à versão da migração 20261214140000.
-- -----------------------------------------------------------------------------
drop function public.registar_rececao(uuid, date, public.origem_rececao, text, jsonb);

create function public.registar_rececao(
  p_armazem_id  uuid,
  p_data        date,
  p_origem      public.origem_rececao,
  p_fornecedor  text,
  p_linhas      jsonb,
  p_fatura      jsonb default null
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
  v_fornecedor_chave text := public.chave_fornecedor_fatura(p_fatura ->> 'fornecedor_nif', p_fatura ->> 'fornecedor_nome');
  v_artigo_chave text;
  v_quantidade_fatura numeric;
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
    -- Aprender a associação "artigo da fatura -> produto" (só com leitura de fatura).
    if v_fornecedor_chave is not null then
      v_artigo_chave := public.chave_artigo_fatura(e ->> 'artigo_codigo', e ->> 'artigo_descricao', e ->> 'artigo_unidade');
      v_quantidade_fatura := public.json_numero(e, 'quantidade_fatura', 'Quantidade da fatura inválida.');
      -- Uma quantidade da fatura absurda (base por unidade a 0) não aprende nem impede a receção.
      if v_artigo_chave is not null and v_quantidade_fatura > 0
         and round(v_base / v_quantidade_fatura, 6) > 0 then
        insert into public.artigos_fornecedor (instituicao_id, fornecedor_chave, artigo_chave, produto_id,
                                               embalagem_id, base_por_unidade)
        values (v_instituicao, v_fornecedor_chave, v_artigo_chave, v_produto.id, v_embalagem_id,
                round(v_base / v_quantidade_fatura, 6))
        on conflict (instituicao_id, fornecedor_chave, artigo_chave) do update
          set produto_id = excluded.produto_id,
              embalagem_id = excluded.embalagem_id,
              base_por_unidade = excluded.base_por_unidade,
              atualizado_em = now();
      end if;
    end if;
  end loop;

  return v_documento;
end;
$$;

revoke execute on function
  public.normalizar_chave(text),
  public.chave_fornecedor_fatura(text, text),
  public.chave_artigo_fatura(text, text, text),
  public.catalogo_para_fatura(),
  public.associacoes_fatura(jsonb),
  public.registar_rececao(uuid, date, public.origem_rececao, text, jsonb, jsonb)
from public, anon;
grant execute on function
  public.catalogo_para_fatura(),
  public.associacoes_fatura(jsonb),
  public.registar_rececao(uuid, date, public.origem_rececao, text, jsonb, jsonb)
to authenticated;
