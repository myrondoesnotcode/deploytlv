-- Deploy Wrapped short links: deploytlv.com/tzippy/wrapped/#s=<code>
-- Stores only the packed Wrapped SUMMARY (names, counts, awards) that someone chose to share.
-- Never chat messages. Rows expire after 90 days. Safe to re-run.

create table if not exists public.wrapped_links (
  code       text primary key check (code ~ '^[a-z0-9]{7}$'),
  data       text not null check (char_length(data) <= 40000),
  h          text generated always as (md5(data)) stored,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '90 days'
);
create index if not exists wrapped_links_h on public.wrapped_links (h);
create index if not exists wrapped_links_exp on public.wrapped_links (expires_at);
alter table public.wrapped_links enable row level security;
revoke all on public.wrapped_links from anon, authenticated;  -- no direct reads or listing

-- Save a packed summary, get its short code (same summary -> same code).
create or replace function public.wrapped_save(p_data text) returns text
language plpgsql security definer set search_path = public as $$
declare c text; tries int := 0;
begin
  if p_data is null or char_length(p_data) > 40000 or p_data !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'bad data';
  end if;
  select code into c from wrapped_links where h = md5(p_data) and data = p_data and expires_at > now() limit 1;
  if c is not null then return c; end if;
  delete from wrapped_links where expires_at < now();
  loop
    c := '';
    for i in 1..7 loop
      c := c || substr('abcdefghijkmnpqrstuvwxyz23456789', 1 + floor(random() * 32)::int, 1);
    end loop;
    begin
      insert into wrapped_links (code, data) values (c, p_data);
      return c;
    exception when unique_violation then
      tries := tries + 1;
      if tries > 5 then raise; end if;
    end;
  end loop;
end $$;

-- Read one summary by its code (no way to list them).
create or replace function public.wrapped_get(p_code text) returns text
language sql stable security definer set search_path = public as $$
  select data from public.wrapped_links where code = lower(p_code) and expires_at > now();
$$;

revoke all on function public.wrapped_save(text) from public;
revoke all on function public.wrapped_get(text) from public;
grant execute on function public.wrapped_save(text) to anon, authenticated;
grant execute on function public.wrapped_get(text) to anon, authenticated;
