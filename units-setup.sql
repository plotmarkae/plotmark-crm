-- Plotmark CRM: "Units" tab (owner data search)
-- Paste all of this into Supabase → SQL Editor → New query → Run. Safe to run again.

create extension if not exists pg_trgm with schema extensions;
set search_path = public, extensions;

create table if not exists public.units (
  id          bigint generated always as identity primary key,
  community   text not null,
  project     text,
  building    text,
  unit_no     text,
  ptype       text,            -- Apartment, Villa, Townhouse, Plot, Office, Retail
  rooms       smallint,        -- 0 = studio
  size_sqm    numeric(10,2),
  land_no     text,
  owners      jsonb not null default '[]',   -- [{n: name, o: units owned, p: [phones]}]
  search      text,            -- filled automatically: building, project, unit, land no., owner names, phones
  created_at  timestamptz not null default now()
);

-- search text, built by the database when a row is added
create or replace function public.units_search_text() returns trigger language plpgsql
set search_path = public as $$
declare o jsonb; p text; s text;
begin
  s := concat_ws(' ', new.building, new.project, new.unit_no, new.land_no);
  for o in select * from jsonb_array_elements(coalesce(new.owners, '[]'::jsonb)) loop
    s := s || ' ' || coalesce(o->>'n', '');
    for p in select * from jsonb_array_elements_text(coalesce(o->'p', '[]'::jsonb)) loop
      p := regexp_replace(p, '\D', '', 'g');                       -- 971501234567
      s := s || ' ' || p;
      if p like '971%' then s := s || ' 0' || substr(p, 4); end if; -- 0501234567
    end loop;
  end loop;
  new.search := lower(s);
  return new;
end $$;
drop trigger if exists units_search on public.units;
create trigger units_search before insert or update of building, project, unit_no, land_no, owners
  on public.units for each row execute function public.units_search_text();

create index if not exists units_search_trgm on public.units using gin (search gin_trgm_ops);
create index if not exists units_filter on public.units (community, ptype, rooms);
create index if not exists units_order on public.units (community, building, unit_no);

-- who may see it: active CRM accounts only; only the admin can change it
alter table public.units enable row level security;
revoke all on public.units from anon;
grant select, insert, update, delete on public.units to authenticated;

drop policy if exists units_read on public.units;
create policy units_read on public.units for select to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.active));
drop policy if exists units_admin on public.units;
create policy units_admin on public.units for all to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.active and p.role = 'admin'))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.active and p.role = 'admin'));

-- community list with counts (for the filter)
create or replace function public.unit_communities() returns table (community text, n bigint)
language sql stable security invoker set search_path = public as $$
  select community, count(*) from public.units group by community order by community
$$;
revoke all on function public.unit_communities() from public, anon;
grant execute on function public.unit_communities() to authenticated;

-- empty the table before a new import (admin only)
create or replace function public.units_clear() returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid() and p.active and p.role = 'admin') then
    raise exception 'Only the admin can do that' using errcode = '42501';
  end if;
  truncate public.units restart identity;
end $$;
revoke all on function public.units_clear() from public, anon;
grant execute on function public.units_clear() to authenticated;
