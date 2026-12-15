-- Importar o catálogo, correções da revisão:
-- * Os erros do próprio Postgres (texto demasiado comprido, número demasiado grande,
--   limites das colunas) chegam ao utilizador em português, nunca em inglês.
-- * Num produto que já existe, uma coluna opcional que não veio no ficheiro (categoria,
--   stock mínimo, alergénios) mantém o valor atual em vez de ser apagada.
-- O resto da função fica igual à de 20261215110000.

-- Traduz o erro de uma linha. As nossas mensagens (sem restrição associada) ficam;
-- as do Postgres passam a uma frase simples em português.
create function public.mensagem_importacao(p_estado text, p_restricao text, p_mensagem text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when coalesce(p_restricao, '') <> '' and p_estado = '23505' then 'Há um nome repetido.'
    when coalesce(p_restricao, '') <> '' or p_estado = '22001'
      then 'Há um texto demasiado comprido ou um valor fora dos limites.'
    when p_estado = '22003' then 'Há um número demasiado grande.'
    when p_estado in ('22023', '23505', '23514', '28000', '42501', 'P0001', 'P0002') then p_mensagem
    else 'Esta linha tem um valor que não foi possível ler.'
  end
$$;

revoke execute on function public.mensagem_importacao(text, text, text) from public, anon, authenticated;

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
begin
  v_linhas := jsonb_array_length(v_armazens)
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'embalagens', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_produtos) x)::int
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'ingredientes', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_pratos) x)::int
    + (select coalesce(sum(greatest(1, jsonb_array_length(coalesce(x -> 'pratos', '[]'::jsonb)))), 0)
         from jsonb_array_elements(v_menus) x)::int;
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
    'erros', v_erros,
    'gravado', v_gravado);
end;
$$;
