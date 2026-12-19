-- Plotmark CRM Search: list of buildings / sub-communities inside a community.
-- Adds no columns and no data (needs almost no disk space). Paste into Supabase → SQL Editor → New query → Run.
create or replace function public.unit_places(c text) returns table (place text, n bigint)
language sql stable security invoker set search_path = public as $$
  select coalesce(building, project, 'Other') as place, count(*)
  from public.units where community = c
  group by 1 order by 1
$$;
revoke all on function public.unit_places(text) from public, anon;
grant execute on function public.unit_places(text) to authenticated;
