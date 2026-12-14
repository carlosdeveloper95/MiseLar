// Lógica da função ler-fatura, sem dependências de rede (testável).
import { ESQUEMA_FATURA, PROMPT_SISTEMA } from "./esquema.ts";

export const MODELO = "claude-opus-5-5";
export const TAMANHO_MAXIMO = 8 * 1024 * 1024;
const TIPOS = ["image/jpeg", "image/png", "image/webp", "application/pdf"] as const;
export type TipoFicheiro = (typeof TIPOS)[number];

export interface PedidoFatura {
  tipo: TipoFicheiro;
  dados: string;
}

export interface ProdutoCatalogo {
  id: string;
  nome: string;
  unidade_base: string;
  embalagens: { id: string; designacao: string; fator: number }[];
}

export interface LinhaFaturaLida {
  codigo_artigo: string | null;
  descricao: string;
  quantidade_fatura: number | null;
  unidade_fatura: string | null;
  total_sem_iva: number | null;
  taxa_iva: number | null;
  total_com_iva: number | null;
  produto_id: string | null;
  embalagem_id: string | null;
  quantidade_base: number | null;
  confianca: "alta" | "baixa";
}

export interface FaturaLida {
  fornecedor: { nome: string | null; nif: string | null };
  numero: string | null;
  data: string | null;
  total_sem_iva: number | null;
  total_com_iva: number | null;
  linhas: LinhaFaturaLida[];
}

export class ErroFatura extends Error {
  constructor(readonly status: number, readonly codigo: string, mensagem: string) {
    super(mensagem);
  }
}

export interface ClienteClaude {
  beta: { messages: { create(p: unknown): Promise<unknown> } };
}

export function validarPedido(corpo: unknown): PedidoFatura {
  const c = (corpo ?? {}) as Record<string, unknown>;
  const tipo = c.tipo;
  const dados = c.dados;
  if (typeof tipo !== "string" || !(TIPOS as readonly string[]).includes(tipo) || typeof dados !== "string" || dados === "") {
    throw new ErroFatura(415, "tipo", "Use uma fotografia (JPG, PNG) ou um PDF.");
  }
  const semPadding = dados.replace(/=+$/, "");
  if (Math.floor((semPadding.length * 3) / 4) > TAMANHO_MAXIMO) {
    throw new ErroFatura(413, "grande", "O ficheiro é demasiado grande (máximo 8 MB).");
  }
  return { tipo: tipo as TipoFicheiro, dados };
}

interface ProdutoComRef {
  produto: ProdutoCatalogo;
  embalagens: Map<string, string>;
}

/** Referências curtas (P1, E1…) em vez dos uuid: menos texto para a IA ler e escrever. */
function referencias(catalogo: ProdutoCatalogo[]) {
  const produtos = new Map<string, ProdutoComRef>();
  let e = 0;
  const curto = catalogo.map((p, i) => {
    const embalagens = new Map<string, string>();
    const lista = p.embalagens.map((emb) => {
      const ref = `E${++e}`;
      embalagens.set(ref, emb.id);
      return { id: ref, designacao: emb.designacao, fator: emb.fator };
    });
    produtos.set(`P${i + 1}`, { produto: p, embalagens });
    return { id: `P${i + 1}`, nome: p.nome, unidade_base: p.unidade_base, embalagens: lista };
  });
  return { curto, produtos };
}

export function montarPedido(p: PedidoFatura, catalogo: ProdutoCatalogo[]): Record<string, unknown> {
  const ficheiro = p.tipo === "application/pdf"
    ? { type: "document", source: { type: "base64", media_type: p.tipo, data: p.dados } }
    : { type: "image", source: { type: "base64", media_type: p.tipo, data: p.dados } };
  return {
    model: MODELO,
    max_tokens: 16000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: { effort: "medium", format: { type: "json_schema", schema: ESQUEMA_FATURA } },
    system: PROMPT_SISTEMA,
    messages: [{
      role: "user",
      content: [
        ficheiro,
        { type: "text", text: `Catálogo de produtos da instituição (JSON):\n${JSON.stringify(referencias(catalogo).curto)}\n\nLê o documento acima.` },
      ],
    }],
  };
}

function texto(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const t = v.trim();
  return t === "" ? null : t;
}

function numero(v: unknown): number | null {
  return typeof v === "number" && Number.isFinite(v) ? v : null;
}

function numeroPositivo(v: unknown): number | null {
  const n = numero(v);
  return n !== null && n >= 0 ? n : null;
}

export function limparResposta(bruta: unknown, catalogo: ProdutoCatalogo[]): FaturaLida {
  const r = (bruta ?? {}) as Record<string, any>;
  const { produtos } = referencias(catalogo);
  const linhas: LinhaFaturaLida[] = [];
  for (const l of Array.isArray(r.linhas) ? r.linhas : []) {
    const descricao = texto(l?.descricao);
    if (descricao === null) continue;
    const totalSemIva = numero(l.total_sem_iva);
    const totalComIva = numero(l.total_com_iva);
    // Descontos e acertos (total negativo) nunca são um produto: ficam por associar.
    const desconto = (totalSemIva ?? 0) < 0 || (totalComIva ?? 0) < 0;
    const ref = desconto || typeof l.produto_id !== "string" ? undefined : produtos.get(l.produto_id);
    const embalagemId = typeof l.embalagem_id === "string" ? ref?.embalagens.get(l.embalagem_id) : undefined;
    linhas.push({
      codigo_artigo: texto(l.codigo_artigo),
      descricao,
      quantidade_fatura: numeroPositivo(l.quantidade_fatura),
      unidade_fatura: texto(l.unidade_fatura),
      total_sem_iva: totalSemIva,
      taxa_iva: numeroPositivo(l.taxa_iva),
      total_com_iva: totalComIva,
      produto_id: ref ? ref.produto.id : null,
      embalagem_id: embalagemId ?? null,
      quantidade_base: ref ? numeroPositivo(l.quantidade_base) : null,
      confianca: !desconto && l.confianca === "alta" ? "alta" : "baixa",
    });
  }
  return {
    fornecedor: { nome: texto(r.fornecedor?.nome), nif: texto(r.fornecedor?.nif) },
    numero: texto(r.numero),
    data: typeof r.data === "string" && /^\d{4}-\d{2}-\d{2}$/.test(r.data) ? r.data : null,
    total_sem_iva: numeroPositivo(r.total_sem_iva),
    total_com_iva: numeroPositivo(r.total_com_iva),
    linhas,
  };
}

export async function lerFatura(claude: ClienteClaude, p: PedidoFatura, catalogo: ProdutoCatalogo[]): Promise<FaturaLida> {
  const falha = new ErroFatura(502, "falha_ia", "Não foi possível ler a fatura. Tente outra vez ou preencha à mão.");
  let resposta: any;
  try {
    resposta = await claude.beta.messages.create(montarPedido(p, catalogo));
  } catch (e) {
    console.error("ler-fatura: erro do Claude", e);
    throw falha;
  }
  if (resposta?.stop_reason === "max_tokens") {
    console.error("ler-fatura: resposta cortada (max_tokens)");
    throw new ErroFatura(
      422,
      "longa",
      "A fatura tem linhas a mais para ler de uma vez. Fotografe-a por partes (por exemplo, meia página de cada vez).",
    );
  }
  if (resposta?.stop_reason !== "end_turn") {
    console.error("ler-fatura: stop_reason", resposta?.stop_reason);
    throw falha;
  }
  const bloco = (resposta.content ?? []).find((b: any) => b?.type === "text");
  let bruta: unknown;
  try {
    bruta = JSON.parse(bloco?.text ?? "");
  } catch {
    throw falha;
  }
  const fatura = limparResposta(bruta, catalogo);
  if (fatura.linhas.length === 0) {
    throw new ErroFatura(422, "sem_linhas", "Não encontrei artigos neste documento. É uma fatura?");
  }
  return fatura;
}
