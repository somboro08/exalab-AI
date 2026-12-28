-- ============================================================
-- ExaLab — Migration 002: Recherche, Notifications, Stats
-- ============================================================

-- ─── FULL TEXT SEARCH FUNCTION ──────────────────────────────
-- Fonction pour chercher des épreuves avec pondération
create or replace function search_epreuves(
  query text,
  dept text default null,
  mat text default null,
  sem integer default null,
  dev integer default null,
  ann text default null,
  cls text default null,
  lim integer default 20,
  offs integer default 0
)
returns setof epreuves as $$
begin
  return query
  select * from epreuves
  where
    (query = '' or to_tsvector('french', titre || ' ' || matiere || ' ' || ecole || ' ' || commune)
        @@ plainto_tsquery('french', query))
    and (dept is null or departement = dept)
    and (mat is null or matiere = mat)
    and (sem is null or semestre = sem)
    and (dev is null or num_devoir = dev)
    and (ann is null or annee_scolaire = ann)
    and (cls is null or classe = cls)
  order by created_at desc
  limit lim offset offs;
end;
$$ language plpgsql;

-- ─── FAVORITES ──────────────────────────────────────────────
create table public.favorites (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null,
  epreuve_id uuid references public.epreuves(id) on delete cascade not null,
  created_at timestamptz default now(),
  unique(user_id, epreuve_id)
);

alter table public.favorites enable row level security;
create policy "Users can manage own favorites" on public.favorites
  for all using (auth.uid() = user_id);

create index idx_favorites_user on public.favorites(user_id);
create index idx_favorites_epreuve on public.favorites(epreuve_id);

-- ─── NOTIFICATIONS ──────────────────────────────────────────
create table public.notifications (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users(id) on delete cascade not null,
  title text not null,
  body text not null,
  type text check (type in ('new_epreuve', 'system', 'chat')) default 'system',
  read boolean default false,
  data jsonb,
  created_at timestamptz default now()
);

alter table public.notifications enable row level security;
create policy "Users can view own notifications" on public.notifications
  for select using (auth.uid() = user_id);
create policy "Users can update own notifications" on public.notifications
  for update using (auth.uid() = user_id);

create index idx_notifications_user_unread on public.notifications(user_id, read)
  where read = false;

-- ─── USER STATS (view) ──────────────────────────────────────
create or replace view public.user_stats as
select
  u.id as user_id,
  coalesce(c.chat_count, 0) as total_chats,
  coalesce(c.message_count, 0) as total_messages,
  coalesce(f.fav_count, 0) as total_favorites,
  coalesce(e.epreuve_count, 0) as total_epreuves_published
from auth.users u
left join (
  select user_id, count(*) as chat_count,
    sum(msg_count) as message_count
  from (
    select s.user_id, count(m.id) as msg_count
    from chat_sessions s
    left join chat_messages m on m.session_id = s.id
    group by s.id, s.user_id
  ) sub
  group by user_id
) c on c.user_id = u.id
left join (
  select user_id, count(*) as fav_count
  from favorites group by user_id
) f on f.user_id = u.id
left join (
  select published_by, count(*) as epreuve_count
  from epreuves where published_by is not null
  group by published_by
) e on e.published_by = u.id;

-- ─── TRENDING EPREUVES (view) ────────────────────────────────
-- Épreuves les plus favorites
create or replace view public.trending_epreuves as
select
  e.*,
  count(f.id) as favorites_count
from epreuves e
left join favorites f on f.epreuve_id = e.id
where e.created_at > now() - interval '30 days'
group by e.id
order by favorites_count desc, e.created_at desc
limit 10;

-- ─── EPREUVE VIEWS (analytics) ──────────────────────────────
create table public.epreuve_views (
  id uuid default uuid_generate_v4() primary key,
  epreuve_id uuid references public.epreuves(id) on delete cascade not null,
  user_id uuid references auth.users(id) on delete set null,
  viewed_at timestamptz default now()
);

-- Only insert
alter table public.epreuve_views enable row level security;
create policy "Auth users can log views" on public.epreuve_views
  for insert with check (auth.uid() is not null);

-- ─── FEEDBACK ON AI RESPONSES ───────────────────────────────
create table public.message_feedback (
  id uuid default uuid_generate_v4() primary key,
  message_id uuid references public.chat_messages(id) on delete cascade not null,
  user_id uuid references auth.users(id) on delete cascade not null,
  rating integer check (rating in (1, -1)) not null,
  comment text,
  created_at timestamptz default now(),
  unique(message_id, user_id)
);

alter table public.message_feedback enable row level security;
create policy "Users can give feedback" on public.message_feedback
  for all using (auth.uid() = user_id);

-- ─── FUNCTION: notify on new epreuve ────────────────────────
-- Trigger: notify users in same dept when new epreuve added
create or replace function notify_new_epreuve()
returns trigger as $$
begin
  insert into public.notifications (user_id, title, body, type, data)
  select sp.user_id,
    'Nouvelle épreuve disponible',
    'Une épreuve de ' || new.matiere || ' (' || new.classe || ') vient d''être publiée à ' || new.ecole,
    'new_epreuve',
    jsonb_build_object('epreuve_id', new.id, 'matiere', new.matiere, 'classe', new.classe)
  from student_profiles sp
  where sp.departement = new.departement
    and sp.classe = new.classe;
  return new;
end;
$$ language plpgsql security definer;

create trigger on_new_epreuve
  after insert on public.epreuves
  for each row execute function notify_new_epreuve();

-- ─── INDEXES SUPPLÉMENTAIRES ────────────────────────────────
create index idx_epreuves_classe on public.epreuves(classe);
create index idx_epreuves_commune on public.epreuves(commune);
create index idx_epreuves_published_by on public.epreuves(published_by);
create index idx_chat_sessions_user on public.chat_sessions(user_id, updated_at desc);
create index idx_epreuve_views_epreuve on public.epreuve_views(epreuve_id);
