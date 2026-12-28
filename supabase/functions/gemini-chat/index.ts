// ============================================================
// supabase/functions/gemini-chat/index.ts
// Supabase Edge Function — Proxy for Gemini API (optional)
// Use this if you want to keep the Gemini API key server-side
// ============================================================
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const GEMINI_URL = `https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=${GEMINI_API_KEY}`;

const corsHeaders2 = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders2 });
  }

  try {
    const body = await req.json();

    const response = await fetch(GEMINI_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });

    const data = await response.json();

    return new Response(JSON.stringify(data), {
      headers: { ...corsHeaders2, "Content-Type": "application/json" },
      status: response.status,
    });
  } catch (error) {
    return new Response(
      JSON.stringify({ error: "Failed to call Gemini API" }),
      { status: 500, headers: { ...corsHeaders2, "Content-Type": "application/json" } }
    );
  }
});
