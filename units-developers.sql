-- Plotmark CRM Search: developer filter. Adds one empty column (no table rewrite, almost no space).
-- Paste into Supabase → SQL Editor → New query → Run. Then re-import the new data file in the Search tab.
alter table public.units add column if not exists developer text;

-- search text now also includes the developer
create or replace function public.units_search_text() returns trigger language plpgsql
set search_path = public as $$
declare o jsonb; p text; s text;
begin
  s := concat_ws(' ', new.building, new.project, new.unit_no, new.land_no, new.developer);
  for o in select * from jsonb_array_elements(coalesce(new.owners, '[]'::jsonb)) loop
    s := s || ' ' || coalesce(o->>'n', '');
    for p in select * from jsonb_array_elements_text(coalesce(o->'p', '[]'::jsonb)) loop
      p := regexp_replace(p, '\D', '', 'g');
      s := s || ' ' || p;
      if p like '971%' then s := s || ' 0' || substr(p, 4); end if;
    end loop;
  end loop;
  new.search := lower(s);
  return new;
end $$;
drop trigger if exists units_search on public.units;
create trigger units_search before insert or update of building, project, unit_no, land_no, owners, developer
  on public.units for each row execute function public.units_search_text();

-- developers with unit counts (all of Dubai, or one community)
create or replace function public.unit_developers(c text default null) returns table (developer text, n bigint)
language sql stable security invoker set search_path = public as $$
  select coalesce(developer, 'Not known'), count(*) from public.units
  where c is null or community = c group by 1 order by 2 desc
$$;
revoke all on function public.unit_developers(text) from public, anon;
grant execute on function public.unit_developers(text) to authenticated;
