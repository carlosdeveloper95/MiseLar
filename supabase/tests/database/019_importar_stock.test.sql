begin;
\ir _auxiliares.psql
select plan(35);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
reset role;
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
reset role;

-- Armazém e produtos vêm do próprio ficheiro; a embalagem está escrita com outras maiúsculas.
\set ficheiro '{"armazens": [{"linha": 2, "nome": "Despensa"}], "produtos": [{"linha": 2, "nome": "Arroz", "categoria": "Mercearia", "unidade": "kg", "embalagens": [{"linha": 2, "designacao": "Pacote 5 kg", "fator": 5}]}, {"linha": 3, "nome": "Leite", "categoria": "Laticínios", "unidade": "L", "embalagens": []}], "stock": [{"linha": 2, "armazem": "despensa", "produto": "ARROZ", "quantidade": 2, "embalagem": "PACOTE 5 KG", "validade": "2027-03-31", "lote": "L1", "preco": 6.5}, {"linha": 3, "armazem": "Despensa", "produto": "Leite", "quantidade": 12, "preco": 0.8}, {"linha": 4, "armazem": "Armazém Geral", "produto": "leite", "quantidade": 6}]}'

-- Só a Administração.
select pg_temp.entrar_como(:'carla');
select throws_ok(format($$ select public.importar_catalogo(%L::jsonb, false) $$, :'ficheiro'),
  '42501', 'Só a administração pode fazer esta operação.', 'a cozinha não importa stock');
reset role;

-- Pré-visualização.
select pg_temp.entrar_como(:'ana');
select public.importar_catalogo(:'ficheiro'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'stock', '{"lotes": 3, "armazens": 2, "com_stock": []}', 'pré-visualização: 3 lotes em 2 armazéns');
select is((:'r'::jsonb) -> 'erros', '[]', 'pré-visualização: sem erros');
select is(((:'r'::jsonb) ->> 'gravado')::boolean, false, 'pré-visualização: não grava');
select is((select count(*)::int from public.rececoes), 0, '... e não há receções');

-- Gravar: uma receção por armazém.
select public.importar_catalogo(:'ficheiro'::jsonb, true) as r \gset
select is(((:'r'::jsonb) ->> 'gravado')::boolean, true, 'grava');
select is((select count(*)::int from public.rececoes), 2, 'uma receção por armazém');
select is((select string_agg(distinct r.origem::text || ' / ' || r.fornecedor || ' / ' || (d.data = public.hoje())::text, ',')
             from public.rececoes r join public.documentos d on d.id = r.documento_id),
  'compra / Stock inicial / true', 'compra, fornecedor «Stock inicial», data de hoje');
select is((select a.nome from public.rececoes r join public.armazens a on a.id = r.armazem_id
            join public.rececao_linhas l on l.documento_id = r.documento_id join public.produtos p on p.id = l.produto_id
           where p.nome = 'Arroz'),
  'Despensa', 'o arroz entra no armazém do ficheiro');
select is((select l.codigo || ' ' || l.validade::text || ' ' || l.preco_unitario::text
             from public.lotes l join public.produtos p on p.id = l.produto_id where p.nome = 'Arroz'),
  'L1 2027-03-31 1.300000', 'lote com código, validade e preço por kg (6,50 € / 5)');
select is((select sum(quantidade)::text from public.stock_produtos s join public.produtos p on p.id = s.produto_id where p.nome = 'Arroz'),
  '10.0000', '2 pacotes de 5 kg = 10 kg');
select is((select count(*)::int from public.lotes l join public.produtos p on p.id = l.produto_id
            where p.nome = 'Leite' and l.codigo <> '' and l.validade is null),
  2, 'sem lote: código gerado; sem validade: fica vazia');
select is((select preco_unitario::text from public.lotes l join public.produtos p on p.id = l.produto_id
            join public.rececao_linhas rl on rl.lote_id = l.id join public.rececoes r on r.documento_id = rl.documento_id
            join public.armazens a on a.id = r.armazem_id where p.nome = 'Leite' and a.nome = 'Despensa'),
  '0.800000', 'preço a granel fica por unidade base');

-- Segunda vez: avisa que os armazéns já têm stock e soma.
select public.importar_catalogo(:'ficheiro'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'stock' -> 'com_stock', '["Armazém Geral", "Despensa"]', 'reimportar: avisa os armazéns com stock');
select public.importar_catalogo(:'ficheiro'::jsonb, true) as r \gset
select is((select sum(quantidade)::text from public.stock_produtos s join public.produtos p on p.id = s.produto_id where p.nome = 'Arroz'),
  '20.0000', 'reimportar soma ao stock');
select is((select count(*)::int from public.rececoes), 4, '... com mais uma receção por armazém');

-- Erros por linha (e nada gravado).
select public.guardar_produto(null, 'Sal', 'Mercearia', 'kg', null, '{}', '[]') as sal \gset
select public.definir_produto_ativo(:'sal', false);
\set erros '{"produtos": [{"linha": 2, "nome": "Massa", "unidade": "xx"}], "stock": [{"linha": 2, "armazem": "Cave", "produto": "Arroz", "quantidade": 1}, {"linha": 3, "armazem": "Despensa", "produto": "Feijão", "quantidade": 1}, {"linha": 4, "armazem": "Despensa", "produto": "massa", "quantidade": 1}, {"linha": 5, "armazem": "Despensa", "produto": "Arroz", "quantidade": 1, "embalagem": "Caixa"}, {"linha": 6, "armazem": "Despensa", "produto": "Sal", "quantidade": 1}, {"linha": 7, "armazem": "Despensa", "produto": "Arroz", "quantidade": 0}, {"linha": 8, "armazem": "Despensa", "produto": "Arroz", "quantidade": 1, "preco": -1}, {"linha": 9, "armazem": "", "produto": "Arroz", "quantidade": 1}, {"linha": 10, "armazem": "Despensa", "produto": "Arroz", "quantidade": 1}]}'
select public.importar_catalogo(:'erros'::jsonb, true) as r \gset
select is(((:'r'::jsonb) ->> 'gravado')::boolean, false, 'com erros não grava');
select is((select count(*)::int from public.rececoes), 4, '... nenhuma receção nova');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 2),
  'O armazém «Cave» não existe (nem no ficheiro nem na instituição).', 'armazém inexistente');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 3),
  'O produto «Feijão» não existe (nem no ficheiro nem na instituição).', 'produto inexistente');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 4),
  'O produto «massa» tem erros na folha Produtos.', 'produto com erros no ficheiro');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 5),
  'A embalagem «Caixa» não existe no produto «Arroz».', 'embalagem inexistente');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 6),
  'O produto «Sal» está desativado.', 'produto desativado');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 7),
  'A quantidade tem de ser maior do que zero.', 'quantidade zero');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 8),
  'O preço não pode ser negativo.', 'preço negativo');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 9),
  'Falta o armazém.', 'armazém em branco');
select is((select count(*)::int from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 10),
  0, 'a linha certa não tem erro');

-- Outra instituição: os seus armazéns e produtos não se veem.
reset role;
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro lar') is not null;
insert into public.armazens (nome) values ('Despensa do outro');
select public.guardar_produto(null, 'Grão do outro', 'Mercearia', 'kg', null, '{}', '[]') is not null;
reset role;
select pg_temp.entrar_como(:'ana');
select public.importar_catalogo('{"stock": [{"linha": 2, "armazem": "Despensa do outro", "produto": "Arroz", "quantidade": 1}, {"linha": 3, "armazem": "Despensa", "produto": "Grão do outro", "quantidade": 1}]}'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros',
  '[{"folha": "Stock", "linha": 2, "mensagem": "O armazém «Despensa do outro» não existe (nem no ficheiro nem na instituição)."}, {"folha": "Stock", "linha": 3, "mensagem": "O produto «Grão do outro» não existe (nem no ficheiro nem na instituição)."}]',
  'armazéns e produtos de outra instituição não existem');

-- Embalagem desativada, armazém desativado, armazém com erros no ficheiro, lote comprido.
select public.guardar_produto((select id from public.produtos where nome = 'Arroz'), 'Arroz', 'Mercearia', 'kg', null, '{}', '[]') is not null;
reset role;
insert into public.armazens (instituicao_id, nome, ativo) values (:'lar', 'Arrecadação', false);
select pg_temp.entrar_como(:'ana');
select public.importar_catalogo(jsonb_build_object(
  'armazens', jsonb_build_array(jsonb_build_object('linha', 2, 'nome', repeat('x', 101))),
  'stock', jsonb_build_array(
    jsonb_build_object('linha', 2, 'armazem', 'Despensa', 'produto', 'Arroz', 'quantidade', 1, 'embalagem', 'pacote 5 KG'),
    jsonb_build_object('linha', 3, 'armazem', 'Arrecadação', 'produto', 'Arroz', 'quantidade', 1),
    jsonb_build_object('linha', 4, 'armazem', repeat('x', 101), 'produto', 'Arroz', 'quantidade', 1),
    jsonb_build_object('linha', 5, 'armazem', 'Despensa', 'produto', 'Arroz', 'quantidade', 1, 'lote', repeat('L', 61)))), false) as r \gset
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 2),
  'A embalagem «Pacote 5 kg» do produto «Arroz» está desativada.', 'embalagem desativada');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 3),
  'O armazém «Arrecadação» está desativado.', 'armazém desativado');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 4),
  format('O armazém «%s» tem erros na folha Armazéns.', repeat('x', 101)), 'armazém com erros no ficheiro');
select is((select x ->> 'mensagem' from jsonb_array_elements((:'r'::jsonb) -> 'erros') x where (x ->> 'folha') = 'Stock' and (x ->> 'linha')::int = 5),
  'O lote tem mais de 60 caracteres.', 'lote comprido');

-- A data é a de hoje em Portugal, mesmo com o relógio da sessão noutro fuso.
select case when extract(hour from now() at time zone 'Europe/Lisbon') >= 12 then 'Pacific/Kiritimati' else 'Etc/GMT+12' end as fuso \gset
set local timezone to :'fuso';
select is(current_date <> public.hoje(), true, '(o fuso da sessão está noutro dia)');
select public.importar_catalogo('{"stock": [{"linha": 2, "armazem": "Cozinha", "produto": "Leite", "quantidade": 1}]}'::jsonb, true) as r \gset
select is((select d.data from public.rececoes r join public.documentos d on d.id = r.documento_id
            join public.armazens a on a.id = r.armazem_id where a.nome = 'Cozinha'),
  public.hoje(), 'a receção fica com a data de hoje em Portugal');
reset timezone;

-- As linhas de stock contam para o limite de 3000.
select throws_ok(format($$ select public.importar_catalogo(%L::jsonb, false) $$,
  jsonb_build_object('stock', (select jsonb_agg(jsonb_build_object('linha', g, 'armazem', 'Despensa', 'produto', 'Arroz', 'quantidade', 1))
                                 from generate_series(1, 3001) g))),
  '22023', 'O ficheiro tem demasiadas linhas (máximo 3000).', 'stock conta para as 3000 linhas');

select * from finish();
rollback;
