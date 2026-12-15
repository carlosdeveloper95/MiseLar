-- =============================================================================
-- Gerir utilizadores (1/2) — extras "Receber mercadoria" e "Pratos e menus"
-- =============================================================================
-- Os perfis continuam a ser administracao (tudo) e cozinha (dia a dia). A quem é
-- cozinha podem ligar-se dois extras, verificados aqui no servidor:
--   pode_receber      — registar receções, ler faturas, criar produtos novos;
--   pode_pratos_menus — criar, alterar, ativar e desativar pratos e menus.
-- Anular receções, alterar produtos existentes, armazéns, equipa, convites e
-- definições continuam só da administração.
-- =============================================================================

alter table public.membros
  add column pode_receber      boolean not null default false,
  add column pode_pratos_menus boolean not null default false;
alter table public.convites
  add column pode_receber      boolean not null default false,
  add column pode_pratos_menus boolean not null default false;

-- -----------------------------------------------------------------------------
-- Permissões da pessoa na instituição atual
-- -----------------------------------------------------------------------------
create function public.pode_receber()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select m.perfil = 'administracao' or m.pode_receber
    from public.membros m
    where m.utilizador_id = auth.uid()
      and m.instituicao_id = public.instituicao_atual()
  ), false)
$$;

create function public.pode_pratos_menus()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select m.perfil = 'administracao' or m.pode_pratos_menus
    from public.membros m
    where m.utilizador_id = auth.uid()
      and m.instituicao_id = public.instituicao_atual()
  ), false)
$$;

create function public.exigir_receber()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
begin
  if not public.pode_receber() then
    raise exception 'Não tem permissão para receber mercadoria.' using errcode = '42501';
  end if;
  return v_instituicao;
end;
$$;

create function public.exigir_pratos_menus()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_membro();
begin
  if not public.pode_pratos_menus() then
    raise exception 'Não tem permissão para alterar pratos e menus.' using errcode = '42501';
  end if;
  return v_instituicao;
end;
$$;

-- -----------------------------------------------------------------------------
-- Equipa: o convite leva os extras; a administração muda perfil e extras de uma vez
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.aceitar_convites()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    returning instituicao_id, perfil, pode_receber, pode_pratos_menus
  loop
    insert into public.membros (utilizador_id, instituicao_id, perfil, pode_receber, pode_pratos_menus)
    values (v_utilizador, c.instituicao_id, c.perfil,
            c.perfil = 'cozinha' and c.pode_receber, c.perfil = 'cozinha' and c.pode_pratos_menus)
    on conflict (utilizador_id, instituicao_id) do nothing;
    v_total := v_total + 1;
  end loop;

  return v_total;
end;
$function$;

-- Com perfil administracao os extras não contam e ficam desligados.
create function public.alterar_membro(
  p_utilizador_id  uuid,
  p_perfil         public.perfil,
  p_receber        boolean,
  p_pratos_menus   boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_atual public.perfil;
begin
  if p_perfil is null then
    raise exception 'Indique o perfil.' using errcode = '22023';
  end if;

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

  update public.membros
  set perfil = p_perfil,
      pode_receber      = p_perfil = 'cozinha' and coalesce(p_receber, false),
      pode_pratos_menus = p_perfil = 'cozinha' and coalesce(p_pratos_menus, false)
  where utilizador_id = p_utilizador_id and instituicao_id = v_instituicao;
end;
$$;

-- Os extras só existem na Cozinha. Qualquer caminho que ponha alguém na Administração
-- (incluindo alterar_perfil_membro, usado pelas versões instaladas da app) desliga-os,
-- para não voltarem ligados quando a pessoa passar outra vez a Cozinha.
create function public.tg_membros_extras_so_cozinha()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.perfil = 'administracao' then
    new.pode_receber := false;
    new.pode_pratos_menus := false;
  end if;
  return new;
end;
$$;

create trigger membros_extras_so_cozinha
  before insert or update on public.membros
  for each row execute function public.tg_membros_extras_so_cozinha();

-- -----------------------------------------------------------------------------
-- Receber mercadoria (mesmas funções, só muda a verificação de permissão)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registar_rececao(p_armazem_id uuid, p_data date, p_origem origem_rececao, p_fornecedor text, p_linhas jsonb, p_fatura jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_receber();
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
$function$;

CREATE OR REPLACE FUNCTION public.catalogo_para_fatura()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_receber();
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
$function$;

CREATE OR REPLACE FUNCTION public.associacoes_fatura(p_fatura jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_receber();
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
$function$;

-- Criar um produto novo é de quem recebe; alterar um existente continua da administração.
CREATE OR REPLACE FUNCTION public.guardar_produto(p_id uuid, p_nome text, p_categoria text, p_unidade_base unidade, p_stock_minimo numeric, p_alergenios alergenio[], p_embalagens jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := case when p_id is null then public.exigir_receber()
                                else public.exigir_administracao() end;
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
$function$;

-- -----------------------------------------------------------------------------
-- Pratos e menus
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.guardar_prato(p_id uuid, p_nome text, p_tipo tipo_prato, p_ingredientes jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_pratos_menus();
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
$function$;

CREATE OR REPLACE FUNCTION public.guardar_menu(p_id uuid, p_nome text, p_pratos jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_pratos_menus();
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
$function$;

CREATE OR REPLACE FUNCTION public.definir_prato_ativo(p_id uuid, p_ativo boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_pratos_menus();
begin
  update public.pratos set ativo = coalesce(p_ativo, true)
   where id = p_id and instituicao_id = v_instituicao;
  if not found then
    raise exception 'Prato não encontrado.' using errcode = 'P0002';
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.definir_menu_ativo(p_id uuid, p_ativo boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_instituicao uuid := public.exigir_pratos_menus();
begin
  update public.menus set ativo = coalesce(p_ativo, true)
   where id = p_id and instituicao_id = v_instituicao;
  if not found then
    raise exception 'Menu não encontrado.' using errcode = 'P0002';
  end if;
end;
$function$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
grant insert (pode_receber, pode_pratos_menus) on public.convites to authenticated;

revoke execute on function
  public.pode_receber(),
  public.pode_pratos_menus(),
  public.exigir_receber(),
  public.exigir_pratos_menus(),
  public.alterar_membro(uuid, public.perfil, boolean, boolean),
  public.tg_membros_extras_so_cozinha()
from public, anon;
grant execute on function
  public.pode_receber(),
  public.pode_pratos_menus(),
  public.alterar_membro(uuid, public.perfil, boolean, boolean)
to authenticated;
-- exigir_receber / exigir_pratos_menus só são usadas por dentro de outras funções.
-- As funções recriadas com "create or replace" mantêm os privilégios que tinham.
