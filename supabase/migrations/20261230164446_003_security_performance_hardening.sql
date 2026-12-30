-- Security and query performance hardening.
alter function public.update_updated_at() set search_path=public,pg_temp;
revoke all on function public.rls_auto_enable() from public,anon,authenticated;
create index if not exists idx_epreuve_views_user on public.epreuve_views(user_id);
create index if not exists idx_latex_drafts_user on public.latex_drafts(user_id);
create index if not exists idx_latex_drafts_published_epreuve on public.latex_drafts(published_as_epreuve_id);
create index if not exists idx_message_feedback_user on public.message_feedback(user_id);