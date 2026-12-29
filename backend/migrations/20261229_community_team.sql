-- FTM team accounts can post under reserved names (Dec 29, 2026).
--
-- The Nov 5 hardening blocks display names that look like the coach or the
-- app team for everyone, including the team. This adds a list of team
-- accounts and lets only those accounts use the reserved names.
--
-- Nobody can add themselves: the app can only read its own row. Add a team
-- member from the Supabase SQL editor (use the email they log in with):
--
--   insert into public.community_team (user_id)
--   select id from auth.users where lower(email) = lower('EMAIL_HERE')
--   on conflict do nothing;
--
-- Safe to re-run.

create table if not exists public.community_team (
  user_id uuid primary key references auth.users (id) on delete cascade,
  added_at timestamptz not null default now()
);

alter table public.community_team enable row level security;
revoke all on public.community_team from public, anon, authenticated;
grant select on public.community_team to authenticated;

drop policy if exists "Team: read own row" on public.community_team;
create policy "Team: read own row" on public.community_team
  for select to authenticated using (user_id = auth.uid());

drop policy if exists "Community: post as yourself" on public.community_posts;
create policy "Community: post as yourself" on public.community_posts
  for insert to authenticated with check (
    user_id = auth.uid()
    and char_length(btrim(body)) between 1 and 500
    and char_length(btrim(display_name)) between 1 and 40
    and (
      lower(regexp_replace(display_name, '[^a-zA-Z]', '', 'g'))
        !~ '(mason|coach|admin|moderator|ftmteam|ftmfitness|support|official|transfit)'
      or exists (select 1 from public.community_team t where t.user_id = auth.uid())
    )
  );
