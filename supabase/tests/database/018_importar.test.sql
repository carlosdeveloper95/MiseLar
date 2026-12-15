begin;
\ir _auxiliares.psql
select plan(36);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
reset role;
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
reset role;

-- Ficheiro de exemplo: 1 armazém novo + 1 que já existe, 2 produtos, 1 prato, 1 menu.
\set ficheiro '{"armazens": [{"linha": 2, "nome": "Câmara frigorífica"}, {"linha": 3, "nome": "armazém geral"}], "produtos": [{"linha": 2, "nome": "Arroz", "categoria": "Mercearia", "unidade": "kg", "stock_minimo": 10, "alergenios": ["gluten"], "embalagens": [{"linha": 2, "designacao": "Pacote 1 kg", "fator": 1}]}, {"linha": 3, "nome": "Leite", "categoria": "Laticínios", "unidade": "L", "stock_minimo": null, "alergenios": ["leite"], "embalagens": []}], "pratos": [{"linha": 2, "nome": "Arroz doce", "tipo": "sobremesa", "ingredientes": [{"linha": 2, "produto": "arroz", "quantidade": 80, "unidade": "g"}, {"linha": 3, "produto": "LEITE", "quantidade": 150, "unidade": "ml"}]}], "menus": [{"linha": 2, "nome": "Normal", "pratos": [{"linha": 2, "prato": "Arroz doce"}]}]}'

-- Só a Administração.
select pg_temp.entrar_como(:'carla');
select throws_ok(format($$ select public.importar_catalogo(%L::jsonb, false) $$, :'ficheiro'),
  '42501', 'Só a administração pode fazer esta operação.', 'a cozinha não importa');
reset role;

-- Pré-visualização: resumo sem gravar.
select pg_temp.entrar_como(:'ana');
select public.importar_catalogo(:'ficheiro'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'armazens', '{"criar": 1, "atualizar": 1}', 'pré-visualização: armazéns');
select is((:'r'::jsonb) -> 'produtos', '{"criar": 2, "atualizar": 0}', 'pré-visualização: produtos');
select is((:'r'::jsonb) -> 'pratos', '{"criar": 1, "atualizar": 0}', 'pré-visualização: pratos');
select is((:'r'::jsonb) -> 'menus', '{"criar": 1, "atualizar": 0}', 'pré-visualização: menus');
select is((:'r'::jsonb) -> 'erros', '[]', 'pré-visualização: sem erros');
select is(((:'r'::jsonb) ->> 'gravado')::boolean, false, 'pré-visualização: não grava');
select is((select count(*)::int from public.produtos), 0, '... e não há produtos');
select is((select count(*)::int from public.armazens where nome = 'Câmara frigorífica'), 0, '... nem o armazém novo');

-- Gravar.
select public.importar_catalogo(:'ficheiro'::jsonb, true) as r \gset
select is(((:'r'::jsonb) ->> 'gravado')::boolean, true, 'grava');
select is((select count(*)::int from public.armazens), 3, 'fica com 3 armazéns (2 predefinidos + 1)');
select is((select alergenios::text || ' ' || stock_minimo::text from public.produtos where nome = 'Arroz'),
  '{gluten} 10.0000', 'produto com alergénios e stock mínimo');
select is((select designacao || ' ' || fator::text from public.embalagens e join public.produtos p on p.id = e.produto_id where p.nome = 'Arroz'),
  'Pacote 1 kg 1.0000', 'com a embalagem');
select is((select i.quantidade::text || ' ' || i.unidade_indicada from public.prato_ingredientes i join public.produtos p on p.id = i.produto_id where p.nome = 'Arroz'),
  '0.080000 g', '80 g por pessoa guardado em kg');
select is((select string_agg(p.nome, ',' order by mp.ordem) from public.menu_pratos mp join public.pratos p on p.id = mp.prato_id),
  'Arroz doce', 'o menu tem os pratos do ficheiro');

-- O mesmo ficheiro outra vez: só atualiza.
select public.importar_catalogo(:'ficheiro'::jsonb, true) as r \gset
select is((:'r'::jsonb) -> 'produtos', '{"criar": 0, "atualizar": 2}', 'reimportar: produtos atualizados');
select is((:'r'::jsonb) -> 'menus', '{"criar": 0, "atualizar": 1}', 'reimportar: menus atualizados');
select is((select count(*)::int from public.produtos) || ' ' || (select count(*)::int from public.embalagens)
          || ' ' || (select count(*)::int from public.pratos) || ' ' || (select count(*)::int from public.menus),
  '2 1 1 1', 'reimportar não duplica');

-- Atualizar: stock mínimo e fator mudam; a embalagem que não vem no ficheiro fica ativa;
-- maiúsculas diferentes não duplicam.
select public.guardar_produto((select id from public.produtos where nome = 'Arroz'), 'Arroz', 'Mercearia', 'kg', 10, '{gluten}',
  '[{"designacao": "Pacote 1 kg", "fator": 1}, {"designacao": "Saco 5 kg", "fator": 5}]');
select public.importar_catalogo('{"produtos": [{"linha": 2, "nome": "ARROZ", "categoria": "Mercearia", "unidade": "kg", "stock_minimo": 20, "alergenios": ["gluten"], "embalagens": [{"linha": 2, "designacao": "pacote 1 kg", "fator": 2}]}]}'::jsonb, true) as r \gset
select is((:'r'::jsonb) -> 'produtos', '{"criar": 0, "atualizar": 1}', 'outras maiúsculas: atualiza');
select is((select nome || ' ' || stock_minimo::text from public.produtos where lower(nome) = 'arroz'), 'Arroz 20.0000',
  'stock mínimo atualizado, nome mantido');
select is((select fator::text from public.embalagens where lower(designacao) = 'pacote 1 kg'), '2.0000', 'fator atualizado');
select is((select ativa from public.embalagens where designacao = 'Saco 5 kg'), true, 'a embalagem que não vem no ficheiro continua ativa');

-- Referências que não existem: erro na linha certa e nada é gravado.
select public.importar_catalogo('{"armazens": [{"linha": 2, "nome": "Despensa"}], "pratos": [{"linha": 4, "nome": "Sopa", "tipo": "sopa", "ingredientes": [{"linha": 4, "produto": "Leite", "quantidade": 100, "unidade": "ml"}, {"linha": 5, "produto": "Inexistente", "quantidade": 1, "unidade": "un"}]}], "menus": [{"linha": 3, "nome": "Dieta", "pratos": [{"linha": 3, "prato": "Arroz doce"}, {"linha": 4, "prato": "Bacalhau"}]}]}'::jsonb, true) as r \gset
select is((:'r'::jsonb) -> 'erros',
  '[{"folha": "Pratos", "linha": 5, "mensagem": "O produto «Inexistente» não existe (nem no ficheiro nem na instituição)."}, {"folha": "Menus", "linha": 4, "mensagem": "O prato «Bacalhau» não existe (nem no ficheiro nem na instituição)."}]',
  'erros com folha e linha');
select is(((:'r'::jsonb) ->> 'gravado')::boolean, false, 'com erros não grava');
select is((select count(*)::int from public.armazens where nome = 'Despensa'), 0, '... nem o que estava certo');

-- Um prato que só usa produtos que já existem na base funciona.
select public.importar_catalogo('{"pratos": [{"linha": 2, "nome": "Leite quente", "tipo": "outro", "ingredientes": [{"linha": 2, "produto": "leite", "quantidade": 200, "unidade": "ml"}]}]}'::jsonb, true) as r \gset
select is(((:'r'::jsonb) ->> 'gravado')::boolean, true, 'prato com produto que já existe');

-- Unidade incompatível no ingrediente.
select public.importar_catalogo('{"pratos": [{"linha": 2, "nome": "Mau", "tipo": "outro", "ingredientes": [{"linha": 3, "produto": "Arroz", "quantidade": 10, "unidade": "ml"}]}]}'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros', '[{"folha": "Pratos", "linha": 3, "mensagem": "Para \"Arroz\" use g ou kg."}]', 'unidade incompatível');

-- Mudar a unidade de um produto com movimentos.
select armazem_rececao_id as geral from public.armazens_predefinidos() \gset
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 1}]', (select id from public.produtos where nome = 'Leite'))::jsonb);
select public.importar_catalogo('{"produtos": [{"linha": 7, "nome": "Leite", "unidade": "kg", "alergenios": [], "embalagens": []}]}'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros', '[{"folha": "Produtos", "linha": 7, "mensagem": "Não é possível mudar a unidade base: o produto já tem movimentos."}]',
  'não muda a unidade de um produto com movimentos');

-- Um produto desativado é atualizado mas continua desativado.
select public.definir_produto_ativo((select id from public.produtos where nome = 'Leite'), false);
select public.importar_catalogo('{"produtos": [{"linha": 2, "nome": "Leite", "categoria": "Bebidas", "unidade": "L", "alergenios": ["leite"], "embalagens": []}]}'::jsonb, true) as r \gset
select is((select categoria || ' ' || ativo::text from public.produtos where nome = 'Leite'), 'Bebidas false', 'desativado continua desativado');

-- Um produto ou prato do ficheiro que falhou: os que o usam apontam para a linha com o erro.
select public.importar_catalogo('{
  "produtos": [{"linha": 4, "nome": "Batata doce", "unidade": "kgs", "alergenios": [], "embalagens": []}],
  "pratos": [{"linha": 6, "nome": "Puré doce", "tipo": "prato", "ingredientes": [{"linha": 6, "produto": "batata doce", "quantidade": 100, "unidade": "g"}]}],
  "menus": [{"linha": 3, "nome": "Outono", "pratos": [{"linha": 3, "prato": "PURÉ DOCE"}]}]
}'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros', '[
  {"folha": "Produtos", "linha": 4, "mensagem": "A unidade «kgs» não existe. Use kg, L ou un."},
  {"folha": "Pratos", "linha": 6, "mensagem": "O produto «batata doce» tem erros na folha Produtos."},
  {"folha": "Menus", "linha": 3, "mensagem": "O prato «PURÉ DOCE» tem erros na folha Pratos."}
]', 'o que falhou no ficheiro não aparece como inexistente');

-- Colunas que não vieram no ficheiro: o produto que já existe mantém esses valores.
select public.importar_catalogo('{"produtos": [{"linha": 2, "nome": "Farinha", "categoria": "Mercearia", "unidade": "kg", "stock_minimo": 5, "alergenios": ["gluten"], "embalagens": []}]}'::jsonb, true);
select public.importar_catalogo('{"produtos": [{"linha": 2, "nome": "farinha", "unidade": "kg", "embalagens": [{"linha": 2, "designacao": "Saco 25 kg", "fator": 25}]}]}'::jsonb, true) as r \gset
select is((:'r'::jsonb) -> 'erros', '[]', 'sem as colunas opcionais: sem erros');
select is((select categoria || ' ' || stock_minimo::text || ' ' || alergenios::text from public.produtos where nome = 'Farinha'),
  'Mercearia 5.0000 {gluten}', 'sem as colunas opcionais: categoria, stock mínimo e alergénios ficam');

-- Erros do próprio Postgres (limites das colunas) chegam em português.
select public.importar_catalogo(format('{"armazens": [{"linha": 4, "nome": "%s"}]}', repeat('a', 101))::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros', '[{"folha": "Armazéns", "linha": 4, "mensagem": "Há um texto demasiado comprido ou um valor fora dos limites."}]',
  'nome demasiado comprido: mensagem em português');
select public.importar_catalogo('{"produtos": [{"linha": 5, "nome": "Sal grosso", "unidade": "kg", "stock_minimo": 1e15, "embalagens": []}]}'::jsonb, false) as r \gset
select is((:'r'::jsonb) -> 'erros', '[{"folha": "Produtos", "linha": 5, "mensagem": "Há um número demasiado grande."}]',
  'número demasiado grande: mensagem em português');

-- Demasiadas linhas.
select throws_ok(
  format($$ select public.importar_catalogo(%L::jsonb, false) $$,
         jsonb_build_object('armazens', (select jsonb_agg(jsonb_build_object('linha', g, 'nome', 'A' || g)) from generate_series(1, 3001) g))),
  '22023', 'O ficheiro tem demasiadas linhas (máximo 3000).', 'mais de 3000 linhas');
reset role;

select is(has_function_privilege('anon', 'public.importar_catalogo(jsonb, boolean)', 'execute'), false, 'anon não executa');

select * from finish();
rollback;
