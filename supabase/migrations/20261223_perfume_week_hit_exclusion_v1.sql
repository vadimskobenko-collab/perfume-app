begin;
create or replace function public.perfume_exclude_week_hit_v1()
returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if new.week_slot is not null and new.description is not null then
  new.description:=regexp_replace(new.description,'(<!--PERFUME_FILTER_META_V1:[^>]*?%22hit%22%3[Aa])true([^>]*-->\s*)$','\1false\2');
 end if;
 return new;
end $$;
revoke all on function public.perfume_exclude_week_hit_v1() from public,anon,authenticated;
create trigger perfume_exclude_week_hit_v1 before insert or update of week_slot,description on public.products for each row execute function public.perfume_exclude_week_hit_v1();
update public.products set description=description where week_slot is not null and description ~ '<!--PERFUME_FILTER_META_V1:[^>]*%22hit%22%3[Aa]true[^>]*-->\s*$';
commit;