import { assertEquals, assertRejects, assertThrows } from "@std/assert";
import {
  ErroFatura,
  lerFatura,
  limparResposta,
  montarPedido,
  type ProdutoCatalogo,
  validarPedido,
} from "./nucleo.ts";

// Ids reais (uuid) no catálogo; para a IA vão referências curtas P1, E1…
const ARROZ = "0b7c2c1e-0000-4000-8000-000000000001";
const PACOTE_1KG = "0b7c2c1e-0000-4000-8000-0000000000e1";
const LEITE = "0b7c2c1e-0000-4000-8000-000000000002";
const PACOTE_1L = "0b7c2c1e-0000-4000-8000-0000000000e2";
const catalogo: ProdutoCatalogo[] = [
  { id: ARROZ, nome: "Arroz carolino", unidade_base: "kg", embalagens: [{ id: PACOTE_1KG, designacao: "Pacote 1 kg", fator: 1 }] },
  { id: LEITE, nome: "Leite", unidade_base: "L", embalagens: [{ id: PACOTE_1L, designacao: "Pacote 1 L", fator: 1 }] },
];

const linhaValida = {
  codigo_artigo: "A-12",
  descricao: "ARROZ CAROL 1KG CX10",
  quantidade_fatura: 1,
  unidade_fatura: "CX",
  total_sem_iva: 10,
  taxa_iva: 6,
  total_com_iva: 10.6,
  produto_id: "P1",
  embalagem_id: "E1",
  quantidade_base: 10,
  confianca: "alta",
};

function respostaBruta(linhas: unknown[]) {
  return {
    fornecedor: { nome: "Makro", nif: "503630330" },
    numero: "FT 2026/123",
    data: "2026-12-10",
    total_sem_iva: 10,
    total_com_iva: 10.6,
    linhas,
  };
}

function erroDe(f: () => unknown): ErroFatura {
  try {
    f();
  } catch (e) {
    if (e instanceof ErroFatura) return e;
    throw e;
  }
  throw new Error("não lançou");
}

Deno.test("validarPedido aceita um PDF em base64", () => {
  assertEquals(validarPedido({ tipo: "application/pdf", dados: "JVBERi0=" }), { tipo: "application/pdf", dados: "JVBERi0=" });
});

Deno.test("validarPedido recusa tipos não suportados com 415", () => {
  assertEquals(erroDe(() => validarPedido({ tipo: "text/plain", dados: "YQ==" })).status, 415);
});

Deno.test("validarPedido recusa pedido sem dados com 415", () => {
  assertEquals(erroDe(() => validarPedido({ tipo: "image/jpeg" })).status, 415);
});

Deno.test("validarPedido recusa ficheiros acima de 8 MB com 413", () => {
  const dados = "A".repeat(Math.ceil(((8 * 1024 * 1024 + 1) * 4) / 3) + 4);
  const e = erroDe(() => validarPedido({ tipo: "image/jpeg", dados }));
  assertEquals([e.status, e.codigo], [413, "grande"]);
});

Deno.test("montarPedido usa um bloco document para PDF e image para JPEG", () => {
  const pdf = montarPedido({ tipo: "application/pdf", dados: "JVBERi0=" }, catalogo) as any;
  const jpg = montarPedido({ tipo: "image/jpeg", dados: "/9j/" }, catalogo) as any;
  assertEquals(pdf.messages[0].content[0].type, "document");
  assertEquals(jpg.messages[0].content[0].type, "image");
  assertEquals(jpg.messages[0].content[0].source.media_type, "image/jpeg");
});

Deno.test("montarPedido usa o modelo, o esforço, o fallback e a saída estruturada", () => {
  const p = montarPedido({ tipo: "image/png", dados: "iVBO" }, catalogo) as any;
  assertEquals(p.model, "claude-opus-5-5");
  assertEquals(p.fallbacks, "default");
  assertEquals(p.betas, ["server-side-fallback-2026-07-01"]);
  assertEquals(p.output_config.effort, "medium");
  assertEquals(p.output_config.format.type, "json_schema");
  assertEquals(p.max_tokens, 16000);
  const blocos = p.messages[0].content;
  const texto = blocos[blocos.length - 1];
  assertEquals(texto.type, "text");
  assertEquals(texto.text.includes("Arroz carolino"), true);
});

Deno.test("montarPedido envia o catálogo com referências curtas, sem os uuid", () => {
  const p = montarPedido({ tipo: "image/png", dados: "iVBO" }, catalogo) as any;
  const blocos = p.messages[0].content;
  const texto: string = blocos[blocos.length - 1].text;
  assertEquals(texto.includes(ARROZ) || texto.includes(PACOTE_1KG), false);
  assertEquals(texto.includes('"P1"') && texto.includes('"E1"') && texto.includes('"P2"') && texto.includes('"E2"'), true);
});

Deno.test("limparResposta troca as referências curtas pelos ids reais", () => {
  const f = limparResposta(respostaBruta([linhaValida, { ...linhaValida, produto_id: "P2", embalagem_id: "E2" }]), catalogo);
  assertEquals([f.linhas[0].produto_id, f.linhas[0].embalagem_id], [ARROZ, PACOTE_1KG]);
  assertEquals([f.linhas[1].produto_id, f.linhas[1].embalagem_id], [LEITE, PACOTE_1L]);
});

Deno.test("limparResposta tira ids que não estão no catálogo", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, produto_id: ARROZ, embalagem_id: "E1" }, { ...linhaValida, produto_id: "P9" }]), catalogo);
  assertEquals([f.linhas[0].produto_id, f.linhas[0].embalagem_id], [null, null]);
  assertEquals(f.linhas[1].produto_id, null);
});

Deno.test("limparResposta tira embalagem de outro produto", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, embalagem_id: "E2" }]), catalogo);
  assertEquals([f.linhas[0].produto_id, f.linhas[0].embalagem_id], [ARROZ, null]);
});

Deno.test("limparResposta anula números negativos ou inválidos", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, quantidade_base: -3, total_com_iva: "abc" }]), catalogo);
  assertEquals([f.linhas[0].quantidade_base, f.linhas[0].total_com_iva], [null, null]);
});

Deno.test("limparResposta põe confiança baixa quando não é alta", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, confianca: "talvez" }]), catalogo);
  assertEquals(f.linhas[0].confianca, "baixa");
});

Deno.test("limparResposta descarta linhas sem descrição", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, descricao: "  " }, linhaValida]), catalogo);
  assertEquals(f.linhas.length, 1);
});

Deno.test("limparResposta mantém o total negativo de um desconto, sem produto", () => {
  const f = limparResposta(
    respostaBruta([{ ...linhaValida, descricao: "Desconto", total_sem_iva: -1.89, total_com_iva: -2, confianca: "alta" }]),
    catalogo,
  );
  const l = f.linhas[0];
  assertEquals([l.total_sem_iva, l.total_com_iva], [-1.89, -2]);
  assertEquals([l.produto_id, l.embalagem_id, l.quantidade_base, l.confianca], [null, null, null, "baixa"]);
});

Deno.test("limparResposta anula quantidade e taxa negativas", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, quantidade_fatura: -1, taxa_iva: -6 }]), catalogo);
  assertEquals([f.linhas[0].quantidade_fatura, f.linhas[0].taxa_iva], [null, null]);
});

function clienteFalso(resposta: unknown) {
  return { beta: { messages: { create: (_p: unknown) => Promise.resolve(resposta) } } };
}

Deno.test("lerFatura dá 502 quando o Claude recusa", async () => {
  const e = await assertRejects(
    () => lerFatura(clienteFalso({ stop_reason: "refusal", content: [] }), { tipo: "image/jpeg", dados: "/9j/" }, catalogo),
    ErroFatura,
  );
  assertEquals(e.status, 502);
});

Deno.test("lerFatura dá 422 'longa' quando a resposta fica cortada", async () => {
  const e = await assertRejects(
    () => lerFatura(clienteFalso({ stop_reason: "max_tokens", content: [{ type: "text", text: "{" }] }), { tipo: "image/jpeg", dados: "/9j/" }, catalogo),
    ErroFatura,
  );
  assertEquals([e.status, e.codigo], [422, "longa"]);
  assertEquals(e.message, "A fatura tem linhas a mais para ler de uma vez. Fotografe-a por partes (por exemplo, meia página de cada vez).");
});

Deno.test("lerFatura dá 422 quando não há linhas", async () => {
  const resposta = { stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify(respostaBruta([])) }] };
  const e = await assertRejects(() => lerFatura(clienteFalso(resposta), { tipo: "image/jpeg", dados: "/9j/" }, catalogo), ErroFatura);
  assertEquals([e.status, e.codigo], [422, "sem_linhas"]);
});

Deno.test("lerFatura devolve a fatura limpa", async () => {
  const resposta = {
    stop_reason: "end_turn",
    content: [{ type: "thinking", thinking: "" }, { type: "text", text: JSON.stringify(respostaBruta([linhaValida])) }],
  };
  const f = await lerFatura(clienteFalso(resposta), { tipo: "image/jpeg", dados: "/9j/" }, catalogo);
  assertEquals(f.fornecedor, { nome: "Makro", nif: "503630330" });
  assertEquals(f.linhas.length, 1);
  assertEquals(f.linhas[0].quantidade_base, 10);
});

Deno.test("validarPedido lança ErroFatura", () => {
  assertThrows(() => validarPedido(null), ErroFatura);
});
