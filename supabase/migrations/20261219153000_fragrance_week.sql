-- Run once in the shared Supabase project.
begin;
create schema fragrance_stats;
revoke all on schema fragrance_stats from public;
grant usage on schema fragrance_stats to anon,authenticated;
create table if not exists fragrance_stats.fragrance_week_events (
  event_day date not null default ((now() at time zone 'Europe/Moscow')::date),
  visitor uuid not null,
  product_key text not null,
  kind text not null check (kind in ('add','checkout')),
  shop text not null check (shop in ('gagarin','minina')),
  primary key (event_day,visitor,product_key,kind)
);
alter table fragrance_stats.fragrance_week_events enable row level security;
revoke all on fragrance_stats.fragrance_week_events from public, anon, authenticated;

create or replace function fragrance_stats.fragrance_week_record(p_shop text,p_visitor uuid,p_kind text,p_products text[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null then p_visitor := auth.uid(); end if;
  if p_visitor is null or p_shop is null or p_shop not in ('gagarin','minina')
     or p_kind is null or p_kind not in ('add','checkout')
     or coalesce(cardinality(p_products),0) not between 1 and 100
     or (p_kind='add' and cardinality(p_products)<>1) then return; end if;
  delete from fragrance_stats.fragrance_week_events where event_day < (now() at time zone 'Europe/Moscow')::date - 6;
  insert into fragrance_stats.fragrance_week_events(visitor,product_key,kind,shop)
    select p_visitor,p.id::text,p_kind,p_shop from public.products p
    where p.is_active and p.id::text=any(p_products)
      and lower(trim(coalesce(p.category::text,''))) <> 'подарочная упаковка'
    order by p.id::text
    on conflict do nothing;
end;
$$;
create or replace function fragrance_stats.fragrance_week_top()
returns table(product_key text) language sql stable security definer set search_path = '' as $$
  select e.product_key from fragrance_stats.fragrance_week_events e
  join public.products p on p.id::text=e.product_key
  where e.event_day between (now() at time zone 'Europe/Moscow')::date - 6 and (now() at time zone 'Europe/Moscow')::date
    and p.is_active and lower(trim(coalesce(p.category::text,''))) <> 'подарочная упаковка'
  group by e.product_key
  order by sum(case when e.kind='checkout' then 5 else 1 end) desc,
    count(*) filter(where e.kind='checkout') desc, e.product_key
  limit 3;
$$;
revoke all on function fragrance_stats.fragrance_week_top(),fragrance_stats.fragrance_week_record(text,uuid,text,text[]) from public;
grant execute on function fragrance_stats.fragrance_week_top(),fragrance_stats.fragrance_week_record(text,uuid,text,text[]) to anon,authenticated;
create function public.fragrance_week_record(p_shop text,p_visitor uuid,p_kind text,p_products text[])
returns void language sql security invoker set search_path = '' as $$
 select fragrance_stats.fragrance_week_record(p_shop,p_visitor,p_kind,p_products);
$$;
create function public.fragrance_week_top()
returns table(product_key text) language sql stable security invoker set search_path = '' as $$
 select * from fragrance_stats.fragrance_week_top();
$$;
revoke all on function public.fragrance_week_top(),public.fragrance_week_record(text,uuid,text,text[]) from public;
grant execute on function public.fragrance_week_top(),public.fragrance_week_record(text,uuid,text,text[]) to anon,authenticated;
notify pgrst, 'reload schema';
commit;
