begin;
\ir _auxiliares.psql
select plan(14);

select pg_temp.criar_utilizador('ana@lar.teste.invalid') as ana \gset
select pg_temp.criar_utilizador('carla@lar.teste.invalid') as carla \gset
select pg_temp.criar_utilizador('bruno@outro.teste.invalid') as bruno \gset

select pg_temp.entrar_como(:'ana');
select public.criar_instituicao('Lar') as lar \gset
insert into public.convites (email, perfil) values ('carla@lar.teste.invalid', 'cozinha');
select armazem_rececao_id as geral from public.armazens_predefinidos() \gset
select public.guardar_produto(null, 'Arroz', null, 'kg', null, '{}', '[{"designacao": "Pacote 1 kg", "fator": 1}]') as arroz \gset

select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 6}]', :'arroz')::jsonb) as rec \gset
select public.registar_rececao(:'geral', current_date, 'compra', null,
  format('[{"produto_id": "%s", "quantidade": 4}]', :'arroz')::jsonb) as rec2 \gset

-- Cozinha não anula receções (só quem as pode registar).
reset role;
select pg_temp.entrar_como(:'carla');
select public.aceitar_convites();
select throws_ok(format($$ select public.anular_documento(%L) $$, :'rec'),
  '42501', 'Só a administração pode fazer esta operação.', 'cozinha não anula receções');
reset role;

-- Isolamento.
select pg_temp.entrar_como(:'bruno');
select public.criar_instituicao('Outro');
select throws_ok(format($$ select public.anular_documento(%L) $$, :'rec'),
  'P0002', 'Documento não encontrado.', 'B não anula documentos de A');
reset role;

select pg_temp.entrar_como(:'ana');
select public.anular_documento(:'rec', ' Engano na quantidade ') as anul \gset

select results_eq(
  format($$ select coalesce(sum(quantidade), 0) from public.stock_lotes where produto_id = %L $$, :'arroz'),
  $$ values (4.0000::numeric) $$,
  'anular a receção repõe o stock anterior (fica só a segunda receção)'
);
select results_eq(
  format($$ select tipo::text, quantidade from public.movimentos where documento_id = %L $$, :'anul'),
  $$ values ('rececao', -6.0000::numeric(18,4)) $$,
  'a anulação cria o movimento inverso, do mesmo tipo'
);
select results_eq(
  format($$ select tipo::text, anula_documento_id, motivo from public.documentos where id = %L $$, :'anul'),
  format($$ values ('anulacao', %L::uuid, 'Engano na quantidade') $$, :'rec'),
  'documento de anulação aponta para o original e guarda o motivo'
);
select is((select anulado_por_id from public.documentos where id = :'rec'), :'anul'::uuid,
  'o original fica marcado como anulado');
select is((select count(*)::int from public.movimentos where documento_id = :'rec'), 1,
  'os movimentos originais ficam intactos');

select throws_ok(format($$ select public.anular_documento(%L) $$, :'rec'),
  '22023', 'Este documento já foi anulado.', 'não se anula duas vezes');
select throws_ok(format($$ select public.anular_documento(%L) $$, :'anul'),
  '22023', 'Uma anulação não se anula. Registe de novo o documento.', 'não se anula uma anulação');

-- Não se anula uma receção cujo lote já saiu (o stock ficaria negativo).
reset role;
insert into public.documentos (instituicao_id, tipo, data, utilizador_id)
values (:'lar', 'abate', current_date, :'ana') returning id as abate \gset
insert into public.movimentos (instituicao_id, documento_id, lote_id, produto_id, armazem_id, quantidade, tipo, data, utilizador_id)
select :'lar', :'abate', lote_id, produto_id, armazem_id, -1, 'abate', current_date, :'ana'
  from public.movimentos where documento_id = :'rec2';
select pg_temp.entrar_como(:'ana');
select throws_ok(format($$ select public.anular_documento(%L) $$, :'rec2'),
  '22023', 'Não é possível anular: parte do stock deste documento já foi usada ou mudou de armazém.',
  'não anula receção já parcialmente usada');
select is((select anulado_por_id from public.documentos where id = :'rec2'), null, 'a receção continua válida');

select throws_ok(format($$ select public.anular_documento(%L) $$, gen_random_uuid()),
  'P0002', 'Documento não encontrado.', 'documento inexistente');

select is_empty($$ select 1 from public.stock_lotes where quantidade < 0 $$, 'não ficou stock negativo');
select throws_ok($$ update public.documentos set anulado_por_id = null $$, '42501', null,
  'documentos não se alteram pela API');

select * from finish();
rollback;
