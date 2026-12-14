import { assertEquals, assertRejects, assertThrows } from "@std/assert";
import {
  ErroFatura,
  lerFatura,
  limparResposta,
  montarPedido,
  type ProdutoCatalogo,
  validarPedido,
} from "./nucleo.ts";

const catalogo: ProdutoCatalogo[] = [
  { id: "p1", nome: "Arroz carolino", unidade_base: "kg", embalagens: [{ id: "e1", designacao: "Pacote 1 kg", fator: 1 }] },
  { id: "p2", nome: "Leite", unidade_base: "L", embalagens: [{ id: "e2", designacao: "Pacote 1 L", fator: 1 }] },
];

const linhaValida = {
  codigo_artigo: "A-12",
  descricao: "ARROZ CAROL 1KG CX10",
  quantidade_fatura: 1,
  unidade_fatura: "CX",
  total_sem_iva: 10,
  taxa_iva: 6,
  total_com_iva: 10.6,
  produto_id: "p1",
  embalagem_id: "e1",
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

Deno.test("limparResposta tira ids que não estão no catálogo", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, produto_id: "outro", embalagem_id: "e1" }]), catalogo);
  assertEquals([f.linhas[0].produto_id, f.linhas[0].embalagem_id], [null, null]);
});

Deno.test("limparResposta tira embalagem de outro produto", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, embalagem_id: "e2" }]), catalogo);
  assertEquals([f.linhas[0].produto_id, f.linhas[0].embalagem_id], ["p1", null]);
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

Deno.test("limparResposta mantém o total negativo de um desconto como null", () => {
  const f = limparResposta(respostaBruta([{ ...linhaValida, descricao: "Desconto", total_com_iva: -2, produto_id: null }]), catalogo);
  assertEquals([f.linhas[0].total_com_iva, f.linhas[0].produto_id], [null, null]);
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

Deno.test("lerFatura dá 502 quando a resposta fica cortada", async () => {
  const e = await assertRejects(
    () => lerFatura(clienteFalso({ stop_reason: "max_tokens", content: [{ type: "text", text: "{" }] }), { tipo: "image/jpeg", dados: "/9j/" }, catalogo),
    ErroFatura,
  );
  assertEquals(e.status, 502);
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
