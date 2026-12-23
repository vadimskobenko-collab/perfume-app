create function public.perfume_pos_analytics_v1(p_shop text,p_from date,p_to date,p_channel text default 'all',p_include_own boolean default false) returns jsonb
language plpgsql security definer set search_path=pg_catalog,perfume_pos as $$
declare result jsonb;
begin
 if auth.uid() is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_channel is null or p_channel not in ('all','retail','online') or p_from is null or p_to is null or p_to<p_from or p_to-p_from>365 then raise exception 'Invalid period or shop';end if;
 with retail as (
 select l.sku,l.name,(s.created_at at time zone 'Europe/Moscow')::date as day,l.qty as ml,l.line_total as revenue,l.line_cost as cost,'retail'::text as channel,false as missing_revenue,false as missing_cost
 from perfume_pos.sales s join perfume_pos.sale_lines l on l.sale_id=s.id where s.shop=p_shop and l.unit='ml' and (p_include_own or not s.at_cost) and p_channel<>'online'
 union all
 select l.sku,l.name,(f.created_at at time zone 'Europe/Moscow')::date,-l.qty,-l.line_total,-coalesce((select (x->>'cost')::numeric from jsonb_array_elements(f.restocked) x where x->>'sku'=l.sku),0),'retail',false,false
 from perfume_pos.refunds f join perfume_pos.sales s on s.id=f.sale_id join perfume_pos.sale_lines l on l.sale_id=s.id where f.shop=p_shop and s.shop=p_shop and l.unit='ml' and (p_include_own or not s.at_cost) and p_channel<>'online'
 ), online as (
 select l.sku,l.name,o.completion_day,l.qty,null::numeric,l.line_cost,'online',true,l.line_cost is null
 from perfume_pos.online_orders o join perfume_pos.online_stock m on m.shop=o.shop and m.crm_id=o.crm_id join perfume_pos.online_stock_lines l on l.shop=m.shop and l.crm_id=m.crm_id where o.shop=p_shop and o.state='done' and m.posted_at is not null and l.unit='ml' and p_channel<>'retail'
 ), lines as (select * from retail union all select * from online),
 filtered as (select * from lines where day between p_from and p_to),
 grouped as (select sku,max(name) name,sum(ml) ml,coalesce(sum(ml) filter(where channel='retail'),0) retail_ml,coalesce(sum(ml) filter(where channel='online'),0) online_ml,case when bool_or(missing_revenue) then null else sum(revenue) end revenue,case when bool_or(missing_cost) then null else sum(cost) end cost,case when bool_or(missing_revenue or missing_cost) then null else sum(revenue)-sum(cost) end profit from filtered group by sku),
 days as (select day::date from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') day),
 daily as (select d.day,coalesce(sum(f.ml),0) ml,coalesce(sum(f.revenue),0) known_revenue from days d left join filtered f on f.day=d.day group by d.day)
 select jsonb_build_object('items',coalesce((select jsonb_agg(to_jsonb(g) order by ml desc,sku) from grouped g),'[]'::jsonb),'days',(select jsonb_agg(to_jsonb(d) order by day) from daily d),'pending_online',case when p_channel='retail' then 0 else (select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to and not exists(select 1 from perfume_pos.online_stock m where m.shop=o.shop and m.crm_id=o.crm_id and m.posted_at is not null)) end,'online_revenue_missing',exists(select 1 from filtered where missing_revenue),'missing_cost',exists(select 1 from filtered where missing_cost)) into result;
 return result;
end $$;
revoke all on function public.perfume_pos_analytics_v1(text,date,date,text,boolean) from public,anon,authenticated;
grant execute on function public.perfume_pos_analytics_v1(text,date,date,text,boolean) to authenticated;