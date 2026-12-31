const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const encoder = new TextEncoder();
const rateWindow = new Map<string, { startedAt: number; count: number }>();

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

async function embedQuery(apiKey: string, text: string): Promise<number[]> {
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
  if (!response.ok) throw new Error(`Embedding provider returned ${response.status}`);
  const payload = await response.json();
  const values = payload?.embedding?.values;
  if (!Array.isArray(values) || values.length !== 768) {
    throw new Error("Invalid embedding response");
  }
  return values;
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const ip = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "unknown";
  const now = Date.now();
  const current = rateWindow.get(ip);
  if (current && now - current.startedAt < 60_000 && current.count >= 24) {
    return json({ error: "Trop de demandes. Patiente un instant avant de réessayer." }, 429);
  }
  if (!current || now - current.startedAt >= 60_000) {
    rateWindow.set(ip, { startedAt: now, count: 1 });
  } else {
    current.count += 1;
  }

  try {
    const body = await request.json();
    const message = typeof body?.message === "string" ? body.message.trim() : "";
    if (!message || message.length > 12_000) {
      return json({ error: "Le message est vide ou trop long (12 000 caractères maximum)." }, 400);
    }

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!apiKey || !supabaseUrl || !serviceKey) {
      return json({ error: "Le service mathématique n'est pas encore configuré côté serveur." }, 503);
    }

    let retrieved: Array<Record<string, unknown>> = [];
    try {
      const embedding = await embedQuery(apiKey, message);
      const searchResponse = await fetch(`${supabaseUrl}/rest/v1/rpc/match_math_knowledge`, {
        method: "POST",
        headers: {
          "apikey": serviceKey,
          "Authorization": `Bearer ${serviceKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          query_embedding: embedding,
          match_count: 6,
          filter_level: typeof body?.level === "string" ? body.level : null,
        }),
      });
      if (!searchResponse.ok) throw new Error(`Vector search returned ${searchResponse.status}: ${(await searchResponse.text()).slice(0, 300)}`);
      const data = await searchResponse.json();
      retrieved = Array.isArray(data) ? data.filter((item: any) => Number(item?.similarity ?? 0) >= 0.45) : [];
    } catch (error) {
      console.error("RAG retrieval unavailable:", error);
      // The math agent remains usable when the knowledge base is empty or not migrated yet.
    }

    const systemPrompt = typeof body?.systemPrompt === "string" ? body.systemPrompt : "";
    const sourceContext = retrieved.length
      ? retrieved.map((item, index) => {
          const provenance = [
            item.source_title,
            item.source_type,
            item.level,
            item.institution,
            item.department,
            item.academic_year,
            item.page_number ? `page ${item.page_number}` : null,
          ].filter(Boolean).join(" · ");
          return `[Document ${index + 1}: ${provenance}]\n${item.content}`;
        }).join("\n\n")
      : "Aucun extrait documentaire pertinent n'a été retrouvé dans la base de connaissances pour cette question.";

    const systemInstruction = `${systemPrompt}\n\nCONTEXTE DOCUMENTAIRE RAG (documents béninois indexés) :\n${sourceContext}\n\nRÈGLES RAG : utilise les extraits uniquement s'ils sont pertinents. Ne présente jamais une information documentaire comme officielle si le document ne le prouve pas. En cas de contradiction, signale-la. N'invente jamais de référence, de page, de programme ou de source. Si aucun extrait n'est pertinent, indique que tu réponds à partir des connaissances mathématiques générales.`;

    const history = Array.isArray(body?.history) ? body.history.slice(-12) : [];
    const contents = history
      .filter((entry: any) => (entry?.role === "user" || entry?.role === "model") && typeof entry?.content === "string")
      .map((entry: any) => ({ role: entry.role, parts: [{ text: entry.content.slice(0, 12_000) }] }));
    contents.push({ role: "user", parts: [{ text: message }] });

    const generationStartedAt = Date.now();
    const response = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
        signal: request.signal,
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: systemInstruction }] },
          contents,
          generationConfig: { maxOutputTokens: 4096, thinkingConfig: { thinkingBudget: 512 } },
        }),
      },
    );
    if (!response.ok || !response.body) {
      const providerError = await response.text();
      console.error("Gemini streaming failed:", response.status, providerError.slice(0, 500));
      return json({ error: "La génération de la réponse a échoué. Réessaie dans un instant." }, 502);
    }

    console.log(`Gemini streaming HTTP ${response.status} in ${Date.now() - generationStartedAt}ms; RAG matches=${retrieved.length}`);
    const sourceList = retrieved.map((item) => ({
      title: item.source_title,
      type: item.source_type,
      level: item.level,
      institution: item.institution,
      department: item.department,
      year: item.academic_year,
      page: item.page_number,
      similarity: item.similarity,
    }));

    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        const reader = response.body!.getReader();
        const decoder = new TextDecoder();
        let pending = "";
        try {
          while (true) {
            const { value, done } = await reader.read();
            if (done) break;
            pending += decoder.decode(value, { stream: true });
            const lines = pending.split("\n");
            pending = lines.pop() ?? "";
            for (const line of lines) {
              if (!line.startsWith("data:")) continue;
              const raw = line.slice(5).trim();
              if (!raw || raw === "[DONE]") continue;
              try {
                const payload = JSON.parse(raw);
                const delta = payload?.candidates?.[0]?.content?.parts
                  ?.map((part: any) => typeof part?.text === "string" ? part.text : "")
                  .join("") ?? "";
                if (delta) controller.enqueue(encoder.encode(`data: ${JSON.stringify({ delta })}\n\n`));
              } catch (parseError) {
                console.warn("Ignoring malformed Gemini stream event:", parseError);
              }
            }
          }
          controller.enqueue(encoder.encode(`data: ${JSON.stringify({ sources: sourceList, retrieval: { enabled: true, matches: retrieved.length } })}\n\n`));
          controller.enqueue(encoder.encode("data: [DONE]\n\n"));
          controller.close();
        } catch (error) {
          console.error("Gemini stream interrupted:", error);
          controller.enqueue(encoder.encode(`data: ${JSON.stringify({ error: "Le flux IA a été interrompu. Réessaie." })}\n\n`));
          controller.close();
        } finally {
          reader.releaseLock();
        }
      },
      cancel() { response.body?.cancel(); },
    });
    return new Response(stream, {
      status: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": "text/event-stream; charset=utf-8",
        "Cache-Control": "no-cache, no-transform",
        "Connection": "keep-alive",
        "X-Accel-Buffering": "no",
      },
    });
  } catch (error) {
    console.error("math-agent error:", error);
    return json({ error: "Une erreur inattendue est survenue pendant la résolution." }, 500);
  }
});
