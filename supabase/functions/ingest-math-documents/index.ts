const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-rag-ingestion-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

async function embed(apiKey: string, text: string): Promise<number[]> {
  const response = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-embedding-2:embedContent`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
      body: JSON.stringify({
        model: "models/gemini-embedding-2",
        content: { parts: [{ text }] },
        outputDimensionality: 768,
      }),
    },
  );
  if (!response.ok) throw new Error(`Embedding failed: ${response.status}`);
  const payload = await response.json();
  const values = payload?.embedding?.values;
  if (!Array.isArray(values) || values.length !== 768) throw new Error("Invalid embedding vector");
  return values;
}

function chunkText(text: string, maxChars = 1400, overlap = 220): string[] {
  const normalized = text.replace(/\r/g, "").replace(/[\t ]+/g, " ").trim();
  const chunks: string[] = [];
  let start = 0;
  while (start < normalized.length) {
    let end = Math.min(start + maxChars, normalized.length);
    if (end < normalized.length) {
      const boundary = normalized.lastIndexOf("\n", end);
      const sentence = normalized.lastIndexOf(". ", end);
      const split = Math.max(boundary, sentence);
      if (split > start + Math.floor(maxChars * 0.55)) end = split + 1;
    }
    const part = normalized.slice(start, end).trim();
    if (part.length >= 80) chunks.push(part);
    if (end >= normalized.length) break;
    start = Math.max(start + 1, end - overlap);
  }
  return chunks;
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const expectedSecret = Deno.env.get("RAG_INGESTION_SECRET");
  if (!expectedSecret || request.headers.get("x-rag-ingestion-secret") !== expectedSecret) {
    return json({ error: "Unauthorized" }, 401);
  }

  try {
    const { documents } = await request.json();
    if (!Array.isArray(documents) || documents.length === 0 || documents.length > 20) {
      return json({ error: "Provide between 1 and 20 documents per request." }, 400);
    }

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!apiKey || !supabaseUrl || !serviceKey) {
      return json({ error: "Server ingestion is not configured." }, 503);
    }
    const rows: Record<string, unknown>[] = [];
    for (const document of documents) {
      if (typeof document?.title !== "string" || typeof document?.content !== "string" || !document.content.trim()) {
        return json({ error: "Each document requires a title and non-empty text content." }, 400);
      }
      if (document.content.length > 80_000) {
        return json({ error: `Document too large: ${document.title}` }, 413);
      }
      const chunks = chunkText(document.content);
      for (let index = 0; index < chunks.length; index++) {
        const content = chunks[index];
        const embedding = await embed(apiKey, content);
        rows.push({
          source_title: document.title.slice(0, 300),
          source_type: typeof document.source_type === "string" ? document.source_type.slice(0, 80) : "support_pedagogique",
          level: typeof document.level === "string" ? document.level.slice(0, 80) : null,
          institution: typeof document.institution === "string" ? document.institution.slice(0, 200) : null,
          department: typeof document.department === "string" ? document.department.slice(0, 100) : null,
          academic_year: typeof document.academic_year === "string" ? document.academic_year.slice(0, 30) : null,
          page_number: Number.isInteger(document.page_number) ? document.page_number : null,
          chunk_index: index,
          content,
          metadata: document.metadata && typeof document.metadata === "object" ? document.metadata : {},
          embedding,
        });
      }
    }

    if (rows.length === 0) return json({ error: "No usable text chunks were extracted." }, 400);
    if (rows.length > 60) return json({ error: "Too many chunks in one request. Split the documents into smaller batches." }, 413);
    const insertResponse = await fetch(`${supabaseUrl}/rest/v1/math_knowledge_chunks`, {
      method: "POST",
      headers: {
        "apikey": serviceKey,
        "Authorization": `Bearer ${serviceKey}`,
        "Content-Type": "application/json",
        "Prefer": "return=minimal",
      },
      body: JSON.stringify(rows),
    });
    if (!insertResponse.ok) throw new Error(`Database insert returned ${insertResponse.status}: ${(await insertResponse.text()).slice(0, 300)}`);
    return json({ inserted_chunks: rows.length, documents: documents.length });
  } catch (error) {
    console.error("RAG ingestion error:", error);
    return json({ error: "Document ingestion failed. Check server logs and input format." }, 500);
  }
});
