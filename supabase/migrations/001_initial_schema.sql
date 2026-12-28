-- ============================================================
-- ExaLab - Supabase Schema Migration
-- ============================================================

-- Enable UUID extension
create extension if not exists "uuid-ossp";

-- ─── PROFILES ───────────────────────────────────────────────
create table public.profiles (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null unique,
  role text check (role in ('student', 'teacher')) not null,
  onboarding_complete boolean default false,
  created_at timestamptz default now()
);

alter table public.profiles enable row level security;
create policy "Users can view own profile" on public.profiles
  for select using (auth.uid() = user_id);
create policy "Users can insert own profile" on public.profiles
  for insert with check (auth.uid() = user_id);
create policy "Users can update own profile" on public.profiles
  for update using (auth.uid() = user_id);

-- ─── STUDENT PROFILES ───────────────────────────────────────
create table public.student_profiles (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null unique,
  prenom text not null,
  nom text not null,
  departement text not null,
  commune text not null,
  arrondissement text not null,
  ecole text not null,
  niveau text check (niveau in ('primaire', 'college')) not null,
  classe text not null,
  statut text check (statut in ('nouveau', 'redoublant')) default 'nouveau',
  created_at timestamptz default now()
);

alter table public.student_profiles enable row level security;
create policy "Students can manage own profile" on public.student_profiles
  for all using (auth.uid() = user_id);

-- ─── TEACHER PROFILES ───────────────────────────────────────
create table public.teacher_profiles (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null unique,
  prenom text not null,
  nom text not null,
  departement text not null,
  commune text not null,
  ecole text not null,
  matiere_principale text not null,
  grade text,
  created_at timestamptz default now()
);

alter table public.teacher_profiles enable row level security;
create policy "Teachers can manage own profile" on public.teacher_profiles
  for all using (auth.uid() = user_id);

-- ─── ÉPREUVES ───────────────────────────────────────────────
create table public.epreuves (
  id uuid default uuid_generate_v4() primary key,
  titre text not null,
  matiere text not null,
  niveau text not null,
  classe text not null,
  departement text not null,
  commune text not null,
  ecole text not null,
  annee_scolaire text not null,
  semestre integer check (semestre in (1, 2)) not null,
  num_devoir integer check (num_devoir in (1, 2)) not null,
  file_url text,
  corrige_url text,
  latex_epreuve text,
  latex_corrige text,
  nb_pages integer default 0,
  file_size_kb numeric(10,2) default 0,
  thumbnail_url text,
  published_by uuid references auth.users(id) on delete set null,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

alter table public.epreuves enable row level security;
-- Everyone can read epreuves
create policy "Anyone can view epreuves" on public.epreuves
  for select using (true);
-- Only authenticated users can insert
create policy "Auth users can publish" on public.epreuves
  for insert with check (auth.uid() is not null);
-- Only the publisher can update/delete
create policy "Publishers can update own epreuves" on public.epreuves
  for update using (auth.uid() = published_by);
create policy "Publishers can delete own epreuves" on public.epreuves
  for delete using (auth.uid() = published_by);

-- Full text search index
create index idx_epreuves_search on public.epreuves
  using gin (to_tsvector('french', titre || ' ' || matiere || ' ' || ecole));

-- Filter indexes
create index idx_epreuves_departement on public.epreuves(departement);
create index idx_epreuves_matiere on public.epreuves(matiere);
create index idx_epreuves_annee on public.epreuves(annee_scolaire);
create index idx_epreuves_semestre on public.epreuves(semestre, num_devoir);

-- ─── CHAT SESSIONS ──────────────────────────────────────────
create table public.chat_sessions (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null,
  title text not null default 'Nouvelle conversation',
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

alter table public.chat_sessions enable row level security;
create policy "Users can manage own sessions" on public.chat_sessions
  for all using (auth.uid() = user_id);

-- ─── CHAT MESSAGES ──────────────────────────────────────────
create table public.chat_messages (
  id uuid default uuid_generate_v4() primary key,
  session_id uuid references public.chat_sessions(id) on delete cascade not null,
  role text check (role in ('user', 'assistant')) not null,
  content text not null,
  attachments text[] default '{}',
  created_at timestamptz default now()
);

alter table public.chat_messages enable row level security;
create policy "Users can access own chat messages" on public.chat_messages
  for all using (
    session_id in (
      select id from public.chat_sessions where user_id = auth.uid()
    )
  );

create index idx_messages_session on public.chat_messages(session_id, created_at);

-- ─── LATEX DRAFTS ───────────────────────────────────────────
create table public.latex_drafts (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null,
  title text not null default 'Brouillon sans titre',
  content text not null default '',
  last_saved timestamptz default now(),
  published_as_epreuve_id uuid references public.epreuves(id) on delete set null,
  created_at timestamptz default now()
);

alter table public.latex_drafts enable row level security;
create policy "Users can manage own drafts" on public.latex_drafts
  for all using (auth.uid() = user_id);

-- ─── STORAGE BUCKETS ────────────────────────────────────────
insert into storage.buckets (id, name, public) values ('epreuves', 'epreuves', true);
insert into storage.buckets (id, name, public) values ('thumbnails', 'thumbnails', true);

create policy "Anyone can view epreuves files" on storage.objects
  for select using (bucket_id = 'epreuves');
create policy "Auth users can upload epreuves" on storage.objects
  for insert with check (bucket_id = 'epreuves' and auth.uid() is not null);

-- ─── FUNCTIONS ──────────────────────────────────────────────
-- Auto-update updated_at
create or replace function update_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

create trigger epreuves_updated_at before update on public.epreuves
  for each row execute function update_updated_at();
create trigger sessions_updated_at before update on public.chat_sessions
  for each row execute function update_updated_at();
