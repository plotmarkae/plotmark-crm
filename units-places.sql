-- Plotmark CRM Search: list of sub-communities / buildings inside a community, and unit numbers in number order.
-- Paste into Supabase → SQL Editor → New query → Run. Safe to run again.

-- where a unit sits inside its community: its building, or for villas its sub-community
alter table public.units add column if not exists place text
  generated always as (coalesce(nullif(building, ''), nullif(project, ''), 'Other')) stored;
-- sort key so unit 201 comes before 1003
alter table public.units add column if not exists unit_len smallint
  generated always as (length(unit_no)) stored;

create index if not exists units_place on public.units (community, place, unit_len, unit_no);

create or replace function public.unit_places(c text) returns table (place text, n bigint)
language sql stable security invoker set search_path = public as $$
  select place, count(*) from public.units where community = c group by place order by place
$$;
revoke all on function public.unit_places(text) from public, anon;
grant execute on function public.unit_places(text) to authenticated;
