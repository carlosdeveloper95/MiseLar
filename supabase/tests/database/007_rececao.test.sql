begin;
\ir _auxiliares.psql
select plan(38);

select has_table('public', 'lotes', 'tabela lotes existe');
select has_table('public', 'movimentos', 'tabela movimentos existe');
select has_view('public', 'stock_lotes', 'vista stock_lotes existe');
select is(
  enum_range(null::public.tipo_movimento)::text,
  '{rececao,transferencia_saida,transferencia_entrada,consumo,abate,ajuste_contagem}',
  'tipos de movimento'
);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral, armazem_destino_transferencias_id as cozinha from public.armazens_predefinidos() \gset

select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[{"designacao": "Pacote 1 kg", "fator": 1}]') as arroz \gset
select id as pacote from public.embalagens where produto_id = :'arroz' \gset
select public.guardar_produto(null, 'Leite', null, 'L', null, '{leite}', '[{"designacao": "Caixa 6 L", "fator": 6}]') as leite \gset
select id as caixa from public.embalagens where produto_id = :'leite' \gset

-- Critério de aceitação: receber 6 × "Pacote 1 kg" de arroz com validade 10/01
-- deixa 6 kg no Armazém Geral.
select public.registar_rececao(
  p_armazem_id => :'geral', p_data => current_date - 1, p_origem => 'compra', p_fornecedor => ' Makro ',
  p_linhas => format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 6, "validade": "2027-01-10"}]',
                     :'arroz', :'pacote')::jsonb
) as rec1 \gset

select results_eq(
  format($$ select quantidade from public.stock_lotes where produto_id = %L and armazem_id = %L $$, :'arroz', :'geral'),
  $$ values (6.0000::numeric(18,4)) $$,
  '6 × Pacote 1 kg deixam 6 kg de arroz no Armazém Geral'
);
select results_eq(
  format($$ select validade, preco_unitario from public.lotes where produto_id = %L $$, :'arroz'),
  $$ values ('2027-01-10'::date, null::numeric) $$,
  'o lote fica com a validade e sem preço'
);
select matches((select codigo from public.lotes where produto_id = :'arroz'), '^L\d{6}-\d{3}$',
  'sem código indicado, o código do lote é gerado (L + AAMMDD + nº)');
select results_eq(
  format($$ select tipo::text, quantidade, utilizador_id, armazem_id, data
            from public.movimentos where documento_id = %L $$, :'rec1'),
  format($$ values ('rececao', 6.0000::numeric(18,4), %L::uuid, %L::uuid, current_date - 1) $$, :'ana', :'geral'),
  'gera um movimento rececao com o utilizador, o armazém e a data'
);
select results_eq(
  format($$ select d.tipo::text, r.origem::text, r.fornecedor from public.documentos d
            join public.rececoes r on r.documento_id = d.id where d.id = %L $$, :'rec1'),
  $$ values ('rececao', 'compra', 'Makro') $$,
  'documento de receção com origem e fornecedor'
);
select results_eq(
  format($$ select designacao_embalagem, fator, quantidade_embalagens from public.rececao_linhas where documento_id = %L $$, :'rec1'),
  $$ values ('Pacote 1 kg', 1.0000::numeric(18,4), 6.0000::numeric(18,4)) $$,
  'a linha guarda a embalagem tal como estava'
);

-- Preço por embalagem convertido para preço por unidade base.
select public.registar_rececao(:'geral', current_date, 'donativo', null,
  format('[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 2, "preco_embalagem": "4.50", "lote_codigo": " AB-77 "}]',
         :'leite', :'caixa')::jsonb) as rec2 \gset
select results_eq(
  format($$ select codigo, validade, preco_unitario from public.lotes where produto_id = %L $$, :'leite'),
  $$ values ('AB-77', null::date, 0.750000::numeric) $$,
  'preço por embalagem 4,50 € / 6 L = 0,75 €/L; código limpo; sem validade'
);
select results_eq(
  format($$ select sum(quantidade) from public.stock_lotes where produto_id = %L $$, :'leite'),
  $$ values (12.0000::numeric) $$,
  '2 caixas de 6 L dão 12 L'
);

-- A granel: sem embalagem, a quantidade é na unidade base.
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": "2.5", "validade": "2027-01-05", "preco_embalagem": 1.2}]', :'arroz')::jsonb);
select results_eq(
  format($$ select sum(quantidade) from public.stock_lotes where produto_id = %L $$, :'arroz'),
  $$ values (8.5000::numeric) $$,
  'receção a granel de 2,5 kg (fica 8,5 kg)'
);
select is((select count(*)::int from public.lotes where produto_id = :'arroz'), 2, 'cada linha cria o seu lote');
select is(
  (select designacao_embalagem from public.rececao_linhas l join public.lotes lo on lo.id = l.lote_id
    where lo.produto_id = :'arroz' and lo.validade = '2027-01-05'),
  'kg (a granel)', 'linha a granel fica identificada');

-- Várias linhas no mesmo documento.
select public.registar_rececao(:'cozinha', current_date, 'compra', null,
  format('[{"produto_id": "%1$s", "embalagem_id": "%2$s", "quantidade": 1}, {"produto_id": "%3$s", "embalagem_id": "%4$s", "quantidade": 1}]',
         :'arroz', :'pacote', :'leite', :'caixa')::jsonb) as rec4 \gset
select is((select count(*)::int from public.movimentos where documento_id = :'rec4'), 2, 'duas linhas, dois movimentos');

-- Validações (nada fica gravado quando falha).
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null, '[]') $$, :'geral'),
  '22023', 'Acrescente pelo menos um produto.', 'receção sem linhas é recusada');
select throws_ok(format($$ select public.registar_rececao(%L, current_date + 1, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'geral', :'arroz'),
  '22023', 'A data não pode ser no futuro.', 'data no futuro é recusada');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 0}]') $$, :'geral', :'arroz'),
  '22023', 'A quantidade tem de ser maior do que zero.', 'quantidade zero é recusada');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1, "preco_embalagem": -1}]') $$, :'geral', :'arroz'),
  '22023', 'O preço não pode ser negativo.', 'preço negativo é recusado');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "embalagem_id": "%s", "quantidade": 1}]') $$, :'geral', :'arroz', :'caixa'),
  '22023', 'A embalagem escolhida não é deste produto.', 'embalagem de outro produto é recusada');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1, "validade": "10/01"}]') $$, :'geral', :'arroz'),
  '22023', 'Validade inválida.', 'validade mal escrita é recusada');

select public.definir_produto_ativo(:'leite', false);
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'geral', :'leite'),
  '22023', 'O produto "Leite" está desativado.', 'produto desativado é recusado');
select public.definir_produto_ativo(:'leite', true);

insert into public.armazens (nome) values ('Velho') returning id as velho \gset
update public.armazens set ativo = false where id = :'velho';
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'velho', :'arroz'),
  '22023', 'O armazém escolhido está desativado.', 'armazém desativado é recusado');

select is((select count(*)::int from public.documentos), 4, 'as receções recusadas não deixaram documentos');

-- Movimentos e lotes nunca se alteram nem se apagam, nem pela API.
select throws_ok(format($$ update public.movimentos set quantidade = 100 where documento_id = %L $$, :'rec1'),
  '42501', null, 'movimentos não se alteram');
select throws_ok(format($$ delete from public.movimentos where documento_id = %L $$, :'rec1'),
  '42501', null, 'movimentos não se apagam');
select throws_ok(format($$ insert into public.movimentos (documento_id, produto_id, armazem_id, quantidade, tipo)
    values (%L, %L, %L, 1, 'rececao') $$, :'rec1', :'arroz', :'geral'),
  '42501', null, 'a app não insere movimentos diretamente');
select throws_ok(format($$ update public.lotes set validade = '2030-01-01' where produto_id = %L $$, :'arroz'),
  '42501', null, 'lotes não se alteram diretamente');
reset role;
select throws_ok(format($$ update public.movimentos set quantidade = 100 where documento_id = %L $$, :'rec1'),
  'P0001', 'Os movimentos não se alteram. Corrija com uma anulação.', 'nem o dono da base de dados altera movimentos');

-- Regras que dependem do stock (propostas aprovadas na fase 2).
select pg_temp.entrar_como(:'ana');
select throws_ok(format($$ update public.armazens set ativo = false where id = %L $$, :'geral'),
  '23514', 'Transfira ou acerte o stock antes de desativar este armazém.', 'armazém com stock não se desativa');
select throws_ok(format($$ select public.guardar_produto(%L, 'Arroz', null, 'un', null, '{}', '[{"designacao": "Pacote 1 kg", "fator": 1}]') $$, :'arroz'),
  '23514', 'Não é possível mudar a unidade base: o produto já tem movimentos.', 'unidade base bloqueada com movimentos');
select public.guardar_produto(null, 'Sal', null, 'kg', null, '{}', '[]') as sal \gset
select lives_ok(format($$ select public.guardar_produto(%L, 'Sal', null, 'un', null, '{}', '[]') $$, :'sal'),
  'sem movimentos, a unidade base pode mudar');
reset role;

-- Perfil cozinha: consulta o stock mas não regista receções.
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select ok((select count(*) from public.stock_lotes) > 0, 'cozinha consulta o stock');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'geral', :'arroz'),
  '42501', 'Não tem permissão para receber mercadoria.', 'cozinha sem o extra não regista receções');
reset role;

-- Isolamento.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select is_empty($$ select 1 from public.stock_lotes union all select 1 from public.lotes
                   union all select 1 from public.movimentos union all select 1 from public.documentos $$,
  'B não vê stock, lotes, movimentos nem documentos de A');
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'geral', :'arroz'),
  '22023', 'Armazém não encontrado.', 'B não recebe para um armazém de A');
select armazem_rececao_id as geral_b from public.armazens_predefinidos() \gset
select throws_ok(format($$ select public.registar_rececao(%L, current_date, 'compra', null,
    '[{"produto_id": "%s", "quantidade": 1}]') $$, :'geral_b', :'arroz'),
  '22023', 'Produto não encontrado.', 'B não recebe um produto de A');
reset role;

select * from finish();
rollback;
