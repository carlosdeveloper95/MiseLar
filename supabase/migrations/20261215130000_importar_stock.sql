-- Importar stock: a folha Stock do Excel (uma linha por lote) entra como receções.
-- * Uma receção por armazém, de compra, com o fornecedor «Stock inicial» e a data de hoje
--   (sem valor novo em origem_rececao: as versões instaladas da app não o conheceriam).
-- * O stock soma ao que existe; a resposta diz que armazéns já tinham stock.
-- * Tudo ou nada, como o resto da importação; as linhas de stock contam para as 3000.
-- O resto da função fica igual à de 20261215120000.

create or replace function public.importar_catalogo(p_dados jsonb, p_gravar boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_instituicao uuid := public.exigir_administracao();
  v_dados jsonb := coalesce(p_dados, '{}'::jsonb);
  v_armazens jsonb := coalesce(v_dados -> 'armazens', '[]'::jsonb);
  v_produtos jsonb := coalesce(v_dados -> 'produtos', '[]'::jsonb);
  v_pratos jsonb := coalesce(v_dados -> 'pratos', '[]'::jsonb);
  v_menus jsonb := coalesce(v_dados -> 'menus', '[]'::jsonb);
  v_stock jsonb := coalesce(v_dados -> 'stock', '[]'::jsonb);
  v_erros jsonb := '[]'::jsonb;
  v_linhas int;
  v_gravado boolean := false;
  a_criar int := 0; a_atualizar int := 0;
  p_criar int := 0; p_atualizar int := 0;
  r_criar int := 0; r_atualizar int := 0;
  m_criar int := 0; m_atualizar int := 0;
  e jsonb;
  i jsonb;
  v_nome text;
  v_id uuid;
  v_nome_atual text;
  v_unidade text;
  v_estado text;
  v_restricao text;
  v_categoria text;
  v_minimo numeric;
  v_alergenios_atuais public.alergenio[];
  v_alergenios public.alergenio[];
  v_desconhecido text;
  v_emb_ficheiro jsonb;
  v_embalagens jsonb;
  v_tipo text;
  v_lista jsonb;
  v_falta boolean;
  v_produto record;
  v_ref_id uuid;
  v_armazem record;
  v_emb record;
  v_quantidade numeric;
  v_preco numeric;
  v_texto text;
  v_lote text;
  -- Linhas de stock válidas, por armazém: {armazem_id: {"primeira": linha, "nome": nome, "linhas": [...]}}
  v_grupos jsonb := '{}'::jsonb;
  v_com_stock jsonb := '[]'::jsonb;
  v_lotes int := 0;
  v_grupo record;
begin
  v_linhas := jsonb_array_length(v_armazens)
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'embalagens', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_produtos) x)::int
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'ingredientes', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_pratos) x)::int
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'pratos', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_menus) x)::int
    + jsonb_array_length(v_stock);
  if v_linhas > 3000 then
    raise exception 'O ficheiro tem demasiadas linhas (máximo 3000).' using errcode = '22023';
  end if;

  begin
    -- ---------------------------------------------------------------- Armazéns
    for e in select * from jsonb_array_elements(v_armazens) loop
      begin
        v_nome := nullif(btrim(coalesce(e ->> 'nome', '')), '');
        if v_nome is null then
          raise exception 'Falta o nome.' using errcode = '22023';
        end if;
        if exists (select 1 from public.armazens a
                    where a.instituicao_id = v_instituicao and lower(a.nome) = lower(v_nome)) then
          a_atualizar := a_atualizar + 1;
        else
          insert into public.armazens (instituicao_id, nome) values (v_instituicao, v_nome);
          a_criar := a_criar + 1;
        end if;
      exception when others then
        get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
        v_erros := v_erros || jsonb_build_object('folha', 'Armazéns', 'linha', (e ->> 'linha')::int,
          'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
      end;
    end loop;

    -- ---------------------------------------------------------------- Produtos
    for e in select * from jsonb_array_elements(v_produtos) loop
      begin
        v_nome := nullif(btrim(coalesce(e ->> 'nome', '')), '');
        if v_nome is null then
          raise exception 'Falta o nome.' using errcode = '22023';
        end if;
        v_unidade := btrim(coalesce(e ->> 'unidade', ''));
        if lower(v_unidade) = 'l' then
          v_unidade := 'L';
        end if;
        if v_unidade not in ('kg', 'L', 'un') then
          raise exception 'A unidade «%» não existe. Use kg, L ou un.', v_unidade using errcode = '22023';
        end if;
        select x into v_desconhecido
          from jsonb_array_elements_text(coalesce(e -> 'alergenios', '[]'::jsonb)) x
         where x not in (select unnest(enum_range(null::public.alergenio))::text)
         limit 1;
        if v_desconhecido is not null then
          raise exception 'O alergénio «%» não existe.', v_desconhecido using errcode = '22023';
        end if;
        v_alergenios := array(select x::public.alergenio
                                from jsonb_array_elements_text(coalesce(e -> 'alergenios', '[]'::jsonb)) x);
        v_emb_ficheiro := coalesce(e -> 'embalagens', '[]'::jsonb);

        v_id := null;
        v_nome_atual := null;
        select p.id, p.nome, p.categoria, p.stock_minimo, p.alergenios
          into v_id, v_nome_atual, v_categoria, v_minimo, v_alergenios_atuais
          from public.produtos p
         where p.instituicao_id = v_instituicao and lower(p.nome) = lower(v_nome);

        if v_id is null then
          v_embalagens := (select coalesce(jsonb_agg(jsonb_build_object('designacao', x ->> 'designacao', 'fator', x -> 'fator')), '[]'::jsonb)
                             from jsonb_array_elements(v_emb_ficheiro) x);
          perform public.guardar_produto(null, v_nome, e ->> 'categoria', v_unidade::public.unidade,
                                         (e ->> 'stock_minimo')::numeric, v_alergenios, v_embalagens);
          p_criar := p_criar + 1;
        else
          -- As embalagens ativas ficam (com o fator do ficheiro, se lá estiverem);
          -- as do ficheiro que ainda não existem acrescentam-se. Nenhuma é desativada.
          v_embalagens :=
            (select coalesce(jsonb_agg(jsonb_build_object(
                      'id', em.id, 'designacao', em.designacao,
                      'fator', coalesce((select x -> 'fator' from jsonb_array_elements(v_emb_ficheiro) x
                                          where lower(btrim(x ->> 'designacao')) = lower(em.designacao)
                                          limit 1), to_jsonb(em.fator)))
                      order by em.criado_em), '[]'::jsonb)
               from public.embalagens em
              where em.produto_id = v_id and em.ativa)
            || (select coalesce(jsonb_agg(jsonb_build_object('designacao', x ->> 'designacao', 'fator', x -> 'fator')), '[]'::jsonb)
                  from jsonb_array_elements(v_emb_ficheiro) x
                 where not exists (select 1 from public.embalagens em
                                    where em.produto_id = v_id and em.ativa
                                      and lower(em.designacao) = lower(btrim(x ->> 'designacao'))));
          -- Uma coluna que não veio no ficheiro (chave ausente) mantém o valor atual.
          perform public.guardar_produto(v_id, v_nome_atual,
                                         case when e ? 'categoria' then e ->> 'categoria' else v_categoria end,
                                         v_unidade::public.unidade,
                                         case when e ? 'stock_minimo' then (e ->> 'stock_minimo')::numeric else v_minimo end,
                                         case when e ? 'alergenios' then v_alergenios else v_alergenios_atuais end,
                                         v_embalagens);
          p_atualizar := p_atualizar + 1;
        end if;
      exception when others then
        get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
        v_erros := v_erros || jsonb_build_object('folha', 'Produtos', 'linha', (e ->> 'linha')::int,
          'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
      end;
    end loop;

    -- ---------------------------------------------------------------- Pratos
    for e in select * from jsonb_array_elements(v_pratos) loop
      begin
        v_nome := nullif(btrim(coalesce(e ->> 'nome', '')), '');
        if v_nome is null then
          raise exception 'Falta o nome.' using errcode = '22023';
        end if;
        v_tipo := lower(btrim(coalesce(e ->> 'tipo', '')));
        if v_tipo not in ('sopa', 'prato', 'sobremesa', 'outro') then
          raise exception 'O tipo «%» não existe. Use Sopa, Prato, Sobremesa ou Outro.', e ->> 'tipo' using errcode = '22023';
        end if;

        v_lista := '[]'::jsonb;
        v_falta := false;
        for i in select * from jsonb_array_elements(coalesce(e -> 'ingredientes', '[]'::jsonb)) loop
          select p.id, p.nome, p.unidade_base into v_produto
            from public.produtos p
           where p.instituicao_id = v_instituicao and lower(p.nome) = lower(btrim(coalesce(i ->> 'produto', '')));
          if v_produto.id is null then
            v_erros := v_erros || jsonb_build_object('folha', 'Pratos', 'linha', (i ->> 'linha')::int,
              'mensagem', format(
                case when exists (select 1 from jsonb_array_elements(v_produtos) x
                                   where lower(btrim(x ->> 'nome')) = lower(btrim(coalesce(i ->> 'produto', ''))))
                     then 'O produto «%s» tem erros na folha Produtos.'
                     else 'O produto «%s» não existe (nem no ficheiro nem na instituição).' end,
                btrim(coalesce(i ->> 'produto', ''))));
            v_falta := true;
            continue;
          end if;
          v_unidade := coalesce(nullif(btrim(i ->> 'unidade'), ''), v_produto.unidade_base::text);
          if lower(v_unidade) = 'l' then
            v_unidade := 'L';
          end if;
          begin
            perform public.converter_para_base((i ->> 'quantidade')::numeric, v_unidade, v_produto.unidade_base, v_produto.nome);
          exception when others then
            get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
            v_erros := v_erros || jsonb_build_object('folha', 'Pratos', 'linha', (i ->> 'linha')::int,
              'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
            v_falta := true;
            continue;
          end;
          v_lista := v_lista || jsonb_build_object('produto_id', v_produto.id, 'quantidade', i -> 'quantidade', 'unidade', v_unidade);
        end loop;
        continue when v_falta;

        v_id := null;
        v_nome_atual := null;
        select p.id, p.nome into v_id, v_nome_atual
          from public.pratos p
         where p.instituicao_id = v_instituicao and lower(p.nome) = lower(v_nome);
        perform public.guardar_prato(v_id, coalesce(v_nome_atual, v_nome), v_tipo::public.tipo_prato, v_lista);
        if v_id is null then
          r_criar := r_criar + 1;
        else
          r_atualizar := r_atualizar + 1;
        end if;
      exception when others then
        get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
        v_erros := v_erros || jsonb_build_object('folha', 'Pratos', 'linha', (e ->> 'linha')::int,
          'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
      end;
    end loop;

    -- ---------------------------------------------------------------- Menus
    for e in select * from jsonb_array_elements(v_menus) loop
      begin
        v_nome := nullif(btrim(coalesce(e ->> 'nome', '')), '');
        if v_nome is null then
          raise exception 'Falta o nome.' using errcode = '22023';
        end if;

        v_lista := '[]'::jsonb;
        v_falta := false;
        for i in select * from jsonb_array_elements(coalesce(e -> 'pratos', '[]'::jsonb)) loop
          v_ref_id := null;
          select p.id into v_ref_id
            from public.pratos p
           where p.instituicao_id = v_instituicao and lower(p.nome) = lower(btrim(coalesce(i ->> 'prato', '')));
          if v_ref_id is null then
            v_erros := v_erros || jsonb_build_object('folha', 'Menus', 'linha', (i ->> 'linha')::int,
              'mensagem', format(
                case when exists (select 1 from jsonb_array_elements(v_pratos) x
                                   where lower(btrim(x ->> 'nome')) = lower(btrim(coalesce(i ->> 'prato', ''))))
                     then 'O prato «%s» tem erros na folha Pratos.'
                     else 'O prato «%s» não existe (nem no ficheiro nem na instituição).' end,
                btrim(coalesce(i ->> 'prato', ''))));
            v_falta := true;
            continue;
          end if;
          v_lista := v_lista || to_jsonb(v_ref_id::text);
        end loop;
        continue when v_falta;

        v_id := null;
        v_nome_atual := null;
        select m.id, m.nome into v_id, v_nome_atual
          from public.menus m
         where m.instituicao_id = v_instituicao and lower(m.nome) = lower(v_nome);
        perform public.guardar_menu(v_id, coalesce(v_nome_atual, v_nome), v_lista);
        if v_id is null then
          m_criar := m_criar + 1;
        else
          m_atualizar := m_atualizar + 1;
        end if;
      exception when others then
        get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
        v_erros := v_erros || jsonb_build_object('folha', 'Menus', 'linha', (e ->> 'linha')::int,
          'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
      end;
    end loop;

    -- ---------------------------------------------------------------- Stock
    -- Cada linha é um lote. As válidas juntam-se por armazém (pela ordem do ficheiro) e
    -- entram como uma receção de compra com o fornecedor «Stock inicial», com a data de hoje
    -- em Portugal (public.hoje(), como nas outras operações de stock).
    for e in select * from jsonb_array_elements(v_stock) loop
      begin
        v_texto := nullif(btrim(coalesce(e ->> 'armazem', '')), '');
        if v_texto is null then
          raise exception 'Falta o armazém.' using errcode = '22023';
        end if;
        select a.id, a.nome, a.ativo into v_armazem
          from public.armazens a
         where a.instituicao_id = v_instituicao and lower(a.nome) = lower(v_texto);
        if v_armazem.id is null then
          if exists (select 1 from jsonb_array_elements(v_armazens) x where lower(btrim(x ->> 'nome')) = lower(v_texto)) then
            raise exception 'O armazém «%» tem erros na folha Armazéns.', v_texto using errcode = '22023';
          end if;
          raise exception 'O armazém «%» não existe (nem no ficheiro nem na instituição).', v_texto using errcode = '22023';
        end if;
        if not v_armazem.ativo then
          raise exception 'O armazém «%» está desativado.', v_armazem.nome using errcode = '22023';
        end if;

        v_texto := nullif(btrim(coalesce(e ->> 'produto', '')), '');
        if v_texto is null then
          raise exception 'Falta o produto.' using errcode = '22023';
        end if;
        select p.id, p.nome, p.ativo into v_produto
          from public.produtos p
         where p.instituicao_id = v_instituicao and lower(p.nome) = lower(v_texto);
        if v_produto.id is null then
          if exists (select 1 from jsonb_array_elements(v_produtos) x where lower(btrim(x ->> 'nome')) = lower(v_texto)) then
            raise exception 'O produto «%» tem erros na folha Produtos.', v_texto using errcode = '22023';
          end if;
          raise exception 'O produto «%» não existe (nem no ficheiro nem na instituição).', v_texto using errcode = '22023';
        end if;
        if not v_produto.ativo then
          raise exception 'O produto «%» está desativado.', v_produto.nome using errcode = '22023';
        end if;

        -- Embalagem (sem embalagem: a granel, na unidade base). Uma ativa ganha a uma desativada.
        v_ref_id := null;
        v_texto := nullif(btrim(coalesce(e ->> 'embalagem', '')), '');
        if v_texto is not null then
          select em.id, em.designacao, em.ativa into v_emb
            from public.embalagens em
           where em.produto_id = v_produto.id and lower(em.designacao) = lower(v_texto)
           order by em.ativa desc
           limit 1;
          if v_emb.id is null then
            raise exception 'A embalagem «%» não existe no produto «%».', v_texto, v_produto.nome using errcode = '22023';
          end if;
          if not v_emb.ativa then
            raise exception 'A embalagem «%» do produto «%» está desativada.', v_emb.designacao, v_produto.nome using errcode = '22023';
          end if;
          v_ref_id := v_emb.id;
        end if;

        v_quantidade := public.json_numero(e, 'quantidade', 'Quantidade inválida.');
        if v_quantidade is null or v_quantidade <= 0 then
          raise exception 'A quantidade tem de ser maior do que zero.' using errcode = '22023';
        end if;
        v_preco := public.json_numero(e, 'preco', 'Preço inválido.');
        if v_preco is not null and v_preco < 0 then
          raise exception 'O preço não pode ser negativo.' using errcode = '22023';
        end if;
        perform public.json_data(e, 'validade', 'Validade inválida. Use dd/mm/aaaa.');
        v_lote := nullif(btrim(coalesce(e ->> 'lote', '')), '');
        if length(v_lote) > 60 then
          raise exception 'O lote tem mais de 60 caracteres.' using errcode = '22023';
        end if;

        if not v_grupos ? v_armazem.id::text then
          v_grupos := v_grupos || jsonb_build_object(v_armazem.id::text,
            jsonb_build_object('primeira', (e ->> 'linha')::int, 'nome', v_armazem.nome, 'linhas', '[]'::jsonb));
        end if;
        v_grupos := jsonb_set(v_grupos, array[v_armazem.id::text, 'linhas'],
          (v_grupos #> array[v_armazem.id::text, 'linhas']) || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
            'produto_id', v_produto.id, 'embalagem_id', v_ref_id, 'quantidade', v_quantidade,
            'preco_embalagem', v_preco, 'validade', e -> 'validade', 'lote_codigo', v_lote))));
        v_lotes := v_lotes + 1;
      exception when others then
        get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
        v_erros := v_erros || jsonb_build_object('folha', 'Stock', 'linha', (e ->> 'linha')::int,
          'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
      end;
    end loop;

    -- Armazéns que já tinham stock antes desta importação (para avisar que soma).
    v_com_stock := (select coalesce(jsonb_agg(a.nome order by a.nome), '[]'::jsonb)
                      from public.armazens a
                     where v_grupos ? a.id::text
                       and exists (select 1 from public.stock_produtos s where s.armazem_id = a.id and s.quantidade > 0));

    -- Só se não houver erros: uma receção por armazém (também na pré-visualização, que é
    -- desfeita no fim, para os erros da própria receção aparecerem antes de gravar).
    if jsonb_array_length(v_erros) = 0 then
      for v_grupo in select key, value from jsonb_each(v_grupos) order by (value ->> 'primeira')::int loop
        begin
          perform public.registar_rececao(v_grupo.key::uuid, public.hoje(), 'compra', 'Stock inicial',
                                          v_grupo.value -> 'linhas');
        exception when others then
          get stacked diagnostics v_estado = returned_sqlstate, v_restricao = constraint_name;
          v_erros := v_erros || jsonb_build_object('folha', 'Stock', 'linha', (v_grupo.value ->> 'primeira')::int,
            'mensagem', public.mensagem_importacao(v_estado, v_restricao, sqlerrm));
        end;
      end loop;
    end if;

    -- Pré-visualização ou erros: desfaz tudo o que se fez acima.
    v_gravado := coalesce(p_gravar, false) and jsonb_array_length(v_erros) = 0;
    if not v_gravado then
      raise exception 'desfazer importação' using errcode = 'IMP01';
    end if;
  exception when sqlstate 'IMP01' then
    null;
  end;

  return jsonb_build_object(
    'armazens', jsonb_build_object('criar', a_criar, 'atualizar', a_atualizar),
    'produtos', jsonb_build_object('criar', p_criar, 'atualizar', p_atualizar),
    'pratos', jsonb_build_object('criar', r_criar, 'atualizar', r_atualizar),
    'menus', jsonb_build_object('criar', m_criar, 'atualizar', m_atualizar),
    'stock', jsonb_build_object('lotes', v_lotes, 'armazens', (select count(*) from jsonb_object_keys(v_grupos))::int,
                                'com_stock', v_com_stock),
    'erros', v_erros,
    'gravado', v_gravado);
end;
$$;
