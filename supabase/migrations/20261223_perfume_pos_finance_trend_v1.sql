create function public.perfume_pos_finance_trend_v1(p_shop text,p_from date,p_to date) returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos as $$
declare output jsonb;
begin
 if auth.uid() is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_from is null or p_to is null or p_from>p_to or p_to>(now() at time zone 'Europe/Moscow')::date or p_to-p_from>365 then raise exception 'Invalid period';end if;
 with days as (select x::date as day from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') x),
 retail as (select (created_at at time zone 'Europe/Moscow')::date as day,sum(total) revenue,sum(cost) cost from perfume_pos.retail_ledger where shop=p_shop and (created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by 1),
 online as (select o.completion_day as day,sum(o.amount) revenue,sum(coalesce(o.delivery_cost,0)) delivery,sum(coalesce(c.cost,0)) cost,count(*) filter(where m.posted_at is null or coalesce(c.missing,true) or o.delivery_cost is null) incomplete from perfume_pos.online_orders o left join perfume_pos.online_stock m on m.shop=o.shop and m.crm_id=o.crm_id left join lateral (select sum(l.line_cost) cost,bool_or(l.line_cost is null) missing from perfume_pos.online_stock_lines l where l.shop=o.shop and l.crm_id=o.crm_id and m.posted_at is not null) c on true where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to group by 1),
 expenses as (select (created_at at time zone 'Europe/Moscow')::date as day,sum(amount) amount from perfume_pos.expense_ledger where shop=p_shop and (created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by 1),
 daily as (select d.day,coalesce(r.revenue,0) retail,coalesce(o.revenue,0) online,coalesce(r.revenue,0)+coalesce(o.revenue,0) revenue,coalesce(r.cost,0)+coalesce(o.cost,0) cost,coalesce(o.delivery,0) delivery,coalesce(e.amount,0) expenses,case when coalesce(o.incomplete,0)=0 then coalesce(r.revenue,0)+coalesce(o.revenue,0)-coalesce(r.cost,0)-coalesce(o.cost,0)-coalesce(o.delivery,0)-coalesce(e.amount,0) end result,coalesce(o.incomplete,0) incomplete from days d left join retail r using(day) left join online o using(day) left join expenses e using(day))
 select jsonb_agg(to_jsonb(d) order by day) into output from daily d;
 return output;
end $$;
revoke all on function public.perfume_pos_finance_trend_v1(text,date,date) from public,anon,authenticated;
grant execute on function public.perfume_pos_finance_trend_v1(text,date,date) to authenticated;