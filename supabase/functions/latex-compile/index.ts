// ============================================================
// supabase/functions/latex-compile/index.ts
// Supabase Edge Function — Compile LaTeX to PDF
// Requires: texlive-api or a Docker container with pdflatex
// ============================================================
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

// Option A: Use a hosted TeX API (e.g. latex.ytotech.com or texlive.net)
const TEXLIVE_API = "https://texlive2020.latexonline.cc/compile";

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { latex } = await req.json();

    if (!latex || typeof latex !== "string") {
      return new Response(
        JSON.stringify({ success: false, error: "No LaTeX source provided" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Option A: TeXLive API (latexonline.cc)
    // Encode LaTeX source and request PDF compilation
    const formData = new FormData();
    const blob = new Blob([latex], { type: "text/plain" });
    formData.append("file", blob, "document.tex");

    const response = await fetch("https://texlive2020.latexonline.cc/compile", {
      method: "POST",
      body: formData,
    });

    if (response.ok) {
      const pdfBuffer = await response.arrayBuffer();
      const pdfBase64 = btoa(
        String.fromCharCode(...new Uint8Array(pdfBuffer))
      );

      return new Response(
        JSON.stringify({
          success: true,
          pdf: pdfBase64,
          pages: null, // TeXLive API doesn't return page count
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Option B: Fallback — return LaTeX source for client-side rendering
    // If compilation fails, we return the LaTeX so the client can use MathJax
    return new Response(
      JSON.stringify({
        success: false,
        error: `Compilation failed: ${response.status}`,
        fallback_latex: latex,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );

  } catch (error) {
    return new Response(
      JSON.stringify({
        success: false,
        error: error instanceof Error ? error.message : "Unknown error",
      }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
