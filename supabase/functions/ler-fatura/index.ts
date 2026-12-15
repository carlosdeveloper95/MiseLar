// Função ler-fatura: recebe uma fotografia ou PDF de uma fatura e devolve os dados lidos
// pelo Claude, já validados contra o catálogo da instituição de quem pede.
import Anthropic from "@anthropic-ai/sdk";
import { createClient } from "@supabase/supabase-js";
import { type ClienteClaude, ErroFatura, lerFatura, type ProdutoCatalogo, validarPedido } from "./nucleo.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    if (req.method !== "POST") throw new ErroFatura(405, "metodo", "Use POST.");
    const autorizacao = req.headers.get("Authorization");
    if (!autorizacao) throw new ErroFatura(401, "sem_sessao", "A sessão expirou. Entre outra vez.");

    const chave = Deno.env.get("ANTHROPIC_API_KEY");
    if (!chave) throw new ErroFatura(503, "nao_configurado", "A leitura de faturas ainda não está configurada.");

    let corpo: unknown;
    try {
      corpo = await req.json();
    } catch {
      corpo = null;
    }
    const pedido = validarPedido(corpo);

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!,
      { global: { headers: { Authorization: autorizacao } }, auth: { persistSession: false } },
    );
    const { data: catalogo, error } = await supabase.rpc("catalogo_para_fatura");
    if (error) {
      if (error.code === "42501") throw new ErroFatura(403, "sem_permissao", "Não tem permissão para receber mercadoria.");
      if (error.code === "PGRST301" || error.code === "28000") {
        throw new ErroFatura(401, "sem_sessao", "A sessão expirou. Entre outra vez.");
      }
      console.error("ler-fatura: catálogo", error);
      throw new ErroFatura(500, "erro", "Não foi possível ler a fatura. Tente outra vez ou preencha à mão.");
    }

    const claude = new Anthropic({ apiKey: chave }) as unknown as ClienteClaude;
    const fatura = await lerFatura(claude, pedido, (catalogo ?? []) as ProdutoCatalogo[]);
    return json(200, fatura);
  } catch (e) {
    if (e instanceof ErroFatura) return json(e.status, { codigo: e.codigo, mensagem: e.message });
    console.error("ler-fatura: erro inesperado", e);
    return json(500, { codigo: "erro", mensagem: "Não foi possível ler a fatura. Tente outra vez ou preencha à mão." });
  }
});
