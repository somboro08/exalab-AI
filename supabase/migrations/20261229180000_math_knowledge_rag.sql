-- ExaLab mathematics RAG knowledge base.
create extension if not exists vector with schema extensions;

create table if not exists public.math_knowledge_chunks (
  id uuid primary key default gen_random_uuid(),
  source_title text not null,
  source_type text not null,
  level text,
  institution text,
  department text,
  academic_year text,
  page_number integer,
  chunk_index integer not null,
  content text not null,
  metadata jsonb not null default '{}'::jsonb,
  embedding extensions.vector(768) not null,
  created_at timestamptz not null default now()
);

create index if not exists math_knowledge_chunks_embedding_hnsw
  on public.math_knowledge_chunks
  using hnsw (embedding extensions.vector_cosine_ops);

create index if not exists math_knowledge_chunks_level_idx
  on public.math_knowledge_chunks (level);

alter table public.math_knowledge_chunks enable row level security;
revoke all on public.math_knowledge_chunks from anon, authenticated;

create or replace function public.match_math_knowledge(
  query_embedding extensions.vector(768),
  match_count integer default 6,
  filter_level text default null
)
returns table (
  id uuid,
  source_title text,
  source_type text,
  level text,
  institution text,
  department text,
  academic_year text,
  page_number integer,
  content text,
  metadata jsonb,
  similarity double precision
)
language sql
stable
security definer
set search_path = public, extensions
as $$
  select
    chunks.id,
    chunks.source_title,
    chunks.source_type,
    chunks.level,
    chunks.institution,
    chunks.department,
    chunks.academic_year,
    chunks.page_number,
    chunks.content,
    chunks.metadata,
    1 - (chunks.embedding <=> query_embedding) as similarity
  from public.math_knowledge_chunks as chunks
  where filter_level is null or chunks.level = filter_level
  order by chunks.embedding <=> query_embedding
  limit greatest(1, least(match_count, 10));
$$;

revoke all on function public.match_math_knowledge(extensions.vector, integer, text) from public, anon, authenticated;
grant execute on function public.match_math_knowledge(extensions.vector, integer, text) to service_role;
