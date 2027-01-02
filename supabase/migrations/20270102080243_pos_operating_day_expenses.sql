-- Fixed expenses accrue once per existing operating day, independently per shop.
-- No sales, balances, stock or cash movements are rewritten by this migration.
create table perfume_pos.daily_expense_rates_v1 (
 shop text not null check (shop in ('gagarin','minina')),
 effective_from date not null,
 amount numeric(14,2) not null check (amount >= 0 and amount <= 100000000),
 actor uuid not null,
 updated_at timestamptz not null default clock_timestamp(),
 primary key (shop,effective_from)
);
alter table perfume_pos.daily_expense_rates_v1 enable row level security;
revoke all on perfume_pos.daily_expense_rates_v1 from public,anon,authenticated;

create function perfume_pos.fixed_expenses_v1(p_shop text,p_from date,p_to date)
returns numeric language sql stable set search_path=pg_catalog,perfume_pos as $$
 select coalesce(sum(coalesce((select r.amount from perfume_pos.daily_expense_rates_v1 r
  where r.shop=p_shop and r.effective_from<=d.operating_day
  order by r.effective_from desc limit 1),5500)),0)
 from (select distinct s.operating_day from perfume_pos.shifts s
  where s.shop=p_shop and s.operating_day between p_from and p_to) d
$$;
revoke all on function perfume_pos.fixed_expenses_v1(text,date,date) from public,anon,authenticated;

create function public.perfume_pos_expense_rate_v1(p_shop text,p_action text default 'state',p_data jsonb default '{}')
returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos as $$
declare today date:=(now() at time zone 'Europe/Moscow')::date;
 amountv numeric; existing perfume_pos.daily_expense_rates_v1%rowtype;
begin
 if auth.uid() is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then
  raise exception 'Access denied' using errcode='42501';
 end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_action is null or p_action not in ('state','save') then
  raise exception 'Invalid request';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 select * into existing from perfume_pos.daily_expense_rates_v1 r where r.shop=p_shop and r.effective_from<=today order by r.effective_from desc limit 1;
 if p_action='save' then
  amountv:=(p_data->>'amount')::numeric;
  if amountv is null or amountv::text in ('NaN','Infinity','-Infinity') or amountv<0 or amountv>100000000 or amountv<>round(amountv,2) then
   raise exception 'Укажите сумму с точностью до копейки';
  end if;
  if existing.updated_at is distinct from (p_data->>'expected_updated_at')::timestamptz then
   raise exception 'Настройка изменилась. Обновите страницу';
  end if;
  insert into perfume_pos.daily_expense_rates_v1(shop,effective_from,amount,actor)
   values(p_shop,today,amountv,auth.uid())
   on conflict(shop,effective_from) do update set amount=excluded.amount,actor=excluded.actor,updated_at=clock_timestamp()
   returning * into existing;
 end if;
 return jsonb_build_object('shop',p_shop,'amount',coalesce(existing.amount,5500),'effective_from',existing.effective_from,'updated_at',existing.updated_at,'applies_from',today);
end $$;
revoke all on function public.perfume_pos_expense_rate_v1(text,text,jsonb) from public,anon;
grant execute on function public.perfume_pos_expense_rate_v1(text,text,jsonb) to authenticated;


CREATE OR REPLACE FUNCTION public.perfume_pos_online_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare
 actor_id uuid:=auth.uid(); t timestamptz:=clock_timestamp(); seen timestamptz;
 today date:=(t at time zone 'Europe/Moscow')::date; target_day date;
 j jsonb; incoming jsonb; prior perfume_pos.online_orders%rowtype;
 oid text; ono text; st text; amt numeric; created timestamptz; ms numeric;
 comp date; confirmed timestamptz; basis text; result jsonb;
 pay text; linked_shift uuid; current_shift uuid; delivery numeric;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop';end if;
 if p_action is null or p_action not in ('observe','confirmed','report','payment','delivery') then raise exception 'Invalid action';end if;
 if p_action<>'report' then
  perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
  t:=clock_timestamp();today:=(t at time zone 'Europe/Moscow')::date;
  select s.id into current_shift from perfume_pos.shifts s where s.shop=p_shop and s.closed_at is null and s.opened_at>=t-interval '24 hours' and s.operating_day=today;
  if p_action='delivery' then
   oid:=trim(coalesce(p_data->>'id',''));delivery:=(p_data->>'delivery_cost')::numeric;
   if delivery is null or delivery<0 or delivery>100000000 or delivery<>round(delivery,2) then raise exception 'Укажите корректную стоимость доставки';end if;
   select * into prior from perfume_pos.online_orders x where x.shop=p_shop and x.crm_id=oid;
   if not found or prior.state='cancelled' then raise exception 'Заказ недоступен для изменения доставки';end if;
   update perfume_pos.online_orders x set delivery_cost=delivery,delivery_updated_at=t where x.shop=p_shop and x.crm_id=oid;
   incoming:='[]'::jsonb;seen:=t;
  elsif p_action='payment' then
   oid:=trim(coalesce(p_data->>'id',''));pay:=p_data->>'payment';
   if pay is null or pay not in ('cash','sbp') then raise exception 'Выберите наличные или СБП';end if;
   select * into prior from perfume_pos.online_orders x where x.shop=p_shop and x.crm_id=oid;
   if not found or prior.state='cancelled' then raise exception 'Заказ недоступен для изменения оплаты';end if;
   if prior.shift_id is not null and exists(select 1 from perfume_pos.shifts s where s.id=prior.shift_id and s.closed_at is not null) and prior.payment is distinct from pay then raise exception 'Способ оплаты уже учтён в закрытой смене';end if;
   linked_shift:=prior.shift_id;
   if prior.state='done' and prior.completion_day=today and linked_shift is null then
    if pay='cash' and current_shift is null then raise exception 'Откройте смену, чтобы принять наличные по заказу';end if;
    linked_shift:=current_shift;
   end if;
   update perfume_pos.online_orders x set payment=pay,shift_id=linked_shift where x.shop=p_shop and x.crm_id=oid;
   incoming:='[]'::jsonb;seen:=t;
  elsif p_action='confirmed' then
   incoming:=jsonb_build_array(p_data->'order');seen:=t;
  else
   incoming:=p_data->'orders';
   seen:=(p_data->>'snapshot_started_at')::timestamptz;
   if seen is null or seen<t-interval '15 minutes' or seen>t+interval '2 minutes' then raise exception 'Snapshot timestamp outside allowed range';end if;
   -- Clamp future timestamps so a client clock cannot suppress subsequent observations.
   seen:=least(seen,t);
  end if;
  if incoming is null or jsonb_typeof(incoming)<>'array' or jsonb_array_length(incoming)>2000 then raise exception 'Invalid orders';end if;
  for j in select value from jsonb_array_elements(incoming) with ordinality as x(value,ord) order by case when jsonb_typeof(value->'created_ms')='number' then (value->>'created_ms')::numeric end nulls last,ord loop
   oid:=trim(coalesce(j->>'id',''));ono:=left(coalesce(j->>'orderNo',oid),100);st:=j->>'state';
   amt:=(j->>'amount')::numeric;
   if oid='' or length(oid)>128 or st is null or st not in ('new','confirmed','assembling','ready','sent','done','cancelled') or amt is null or amt<0 or amt>100000000 or amt<>round(amt,2) then raise exception 'Invalid CRM order';end if;
   ms:=(j->>'created_ms')::numeric;created:=null;
   if ms between 946684800000 and extract(epoch from t+interval '2 minutes')*1000 then created:=to_timestamp((ms/1000)::double precision);end if;
   if created is null or created<(select r.reset_at from perfume_pos.accounting_reset_v1 r where r.shop=p_shop) then continue;end if;
   select * into prior from perfume_pos.online_orders o where o.shop=p_shop and o.crm_id=oid;
   if found and prior.last_seen_at>seen then continue;end if;
   comp:=null;confirmed:=null;basis:=null;pay:=prior.payment;linked_shift:=null;
   if st='done' then
    if prior.state='done' and prior.completion_day is not null then
     comp:=prior.completion_day;confirmed:=prior.confirmed_at;basis:=prior.date_basis;linked_shift:=prior.shift_id;
    elsif p_action='confirmed' and coalesce(j->>'previous','') not in ('done','') then
     comp:=today;confirmed:=t;basis:='confirmed';
    elsif prior.state is not null and prior.state<>'done' and (prior.last_seen_at at time zone 'Europe/Moscow')::date=(seen at time zone 'Europe/Moscow')::date and (seen at time zone 'Europe/Moscow')::date=today then
     comp:=today;basis:='observed_day';
    elsif created is not null and (created at time zone 'Europe/Moscow')::date=today and (seen at time zone 'Europe/Moscow')::date=today then
     -- Created today and already completed today: the day is known, the exact time is not.
     comp:=today;basis:='created_day';
    end if;
   end if;
   -- Only a newly confirmed/observed completion can be assigned automatically.
   -- Existing completed records with no shift require an explicit payment confirmation.
   if st='done' and comp=today and pay is not null and current_shift is not null and prior.state is distinct from 'done' and (basis='confirmed' or basis='observed_day') then linked_shift:=current_shift;end if;
   insert into perfume_pos.online_orders(shop,crm_id,order_no,state,amount,created_at,last_seen_at,completion_day,confirmed_at,date_basis,payment,shift_id)
    values(p_shop,oid,ono,st,amt,created,seen,comp,confirmed,basis,pay,linked_shift)
    on conflict(shop,crm_id) do update set order_no=excluded.order_no,state=excluded.state,amount=excluded.amount,
     created_at=coalesce(excluded.created_at,online_orders.created_at),last_seen_at=excluded.last_seen_at,
     completion_day=excluded.completion_day,confirmed_at=excluded.confirmed_at,date_basis=excluded.date_basis,payment=excluded.payment,shift_id=excluded.shift_id;
  end loop;
 end if;
 target_day:=coalesce((p_data->>'day')::date,today);
 if target_day>today then raise exception 'Future day';end if;
 select jsonb_build_object('day',target_day,'today',today,
  'retail',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shop=p_shop and (s.created_at at time zone 'Europe/Moscow')::date=target_day),
  'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'unclassified',coalesce(sum(o.amount) filter(where o.payment is null),0),'unclassified_count',count(*) filter(where o.payment is null),'delivery_cost',coalesce(sum(o.delivery_cost),0),'delivery_missing',count(*) filter(where o.delivery_cost is null),'unallocated_cash',coalesce(sum(o.amount) filter(where o.payment='cash' and o.shift_id is null),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=target_day),
  'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expense_ledger e where e.shop=p_shop and (e.created_at at time zone 'Europe/Moscow')::date=target_day),
  'online_product_cost',(select coalesce(sum(l.line_cost),0) from perfume_pos.online_stock_lines l join perfume_pos.online_stock m on m.shop=l.shop and m.crm_id=l.crm_id join perfume_pos.online_orders o on o.shop=m.shop and o.crm_id=m.crm_id where o.shop=p_shop and o.state='done' and o.completion_day=target_day and m.posted_at is not null),
 'online_stock_pending',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=target_day and not exists(select 1 from perfume_pos.online_stock m where m.shop=o.shop and m.crm_id=o.crm_id and m.posted_at is not null)),
 'online_cost_missing',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=target_day and (not exists(select 1 from perfume_pos.online_stock m where m.shop=o.shop and m.crm_id=o.crm_id and m.posted_at is not null) or exists(select 1 from perfume_pos.online_stock_lines l where l.shop=o.shop and l.crm_id=o.crm_id and l.line_cost is null))),
 'unknown_day',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day is null),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('id',o.crm_id,'receipt_no',o.receipt_no,'state',o.state,'day',o.completion_day,'basis',o.date_basis,'payment',o.payment,'delivery_cost',o.delivery_cost,'shift_id',o.shift_id,'shift_closed',exists(select 1 from perfume_pos.shifts s where s.id=o.shift_id and s.closed_at is not null))) from (select crm_id,receipt_no,state,completion_day,date_basis,payment,shift_id,delivery_cost from perfume_pos.online_orders where shop=p_shop order by last_seen_at desc limit 2000) o),'[]'::jsonb)
 ) into result;
 return result || jsonb_build_object('fixed_expenses',perfume_pos.fixed_expenses_v1(p_shop,target_day,target_day),'net_profit',case when coalesce((result->>'online_cost_missing')::numeric,0)+coalesce((result->'online'->>'delivery_missing')::numeric,0)+coalesce((result->>'unknown_day')::numeric,0)=0 then (result->'retail'->>'total')::numeric+(result->'online'->>'total')::numeric-(result->'retail'->>'cost')::numeric-(result->>'online_product_cost')::numeric-(result->'online'->>'delivery_cost')::numeric-perfume_pos.fixed_expenses_v1(p_shop,target_day,target_day) end);
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_report_v1(p_shop text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare result jsonb; today date:=(now() at time zone 'Europe/Moscow')::date;
begin
 if auth.uid() is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_from is null or p_to is null or p_from>p_to or p_to>today or p_to-p_from>365 then raise exception 'Выберите период не более 366 дней';end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 select jsonb_build_object('from',p_from,'to',p_to,
 'retail',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0)) from perfume_pos.retail_ledger s where s.shop=p_shop and (s.created_at at time zone 'Europe/Moscow')::date between p_from and p_to),
 'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'unclassified',coalesce(sum(o.amount) filter(where o.payment is null),0),'delivery_cost',coalesce(sum(o.delivery_cost),0),'delivery_missing',count(*) filter(where o.delivery_cost is null)) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to),
 'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expense_ledger e where e.shop=p_shop and (e.created_at at time zone 'Europe/Moscow')::date between p_from and p_to),
 'expense_categories',coalesce((select jsonb_agg(to_jsonb(x) order by x.category) from (select e.category,sum(e.amount) as total from perfume_pos.expense_ledger e where e.shop=p_shop and (e.created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by e.category) x),'[]'::jsonb),
 'withdrawal_categories',coalesce((select jsonb_agg(to_jsonb(w) order by w.category) from (select c.withdrawal_category as category,-sum(c.delta) as total from perfume_pos.cash_movements c where c.shop=p_shop and c.delta<0 and (c.created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by c.withdrawal_category) w),'[]'::jsonb),
 'online_product_cost',(select coalesce(sum(l.line_cost),0) from perfume_pos.online_stock_lines l join perfume_pos.online_stock m on m.shop=l.shop and m.crm_id=l.crm_id join perfume_pos.online_orders o on o.shop=m.shop and o.crm_id=m.crm_id where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to and m.posted_at is not null),
 'online_stock_pending',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to and not exists(select 1 from perfume_pos.online_stock m where m.shop=o.shop and m.crm_id=o.crm_id and m.posted_at is not null)),
 'online_cost_missing',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to and (not exists(select 1 from perfume_pos.online_stock m where m.shop=o.shop and m.crm_id=o.crm_id and m.posted_at is not null) or exists(select 1 from perfume_pos.online_stock_lines l where l.shop=o.shop and l.crm_id=o.crm_id and l.line_cost is null))),
 'unknown_day',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day is null)
 ) into result;return result || jsonb_build_object('fixed_expenses',perfume_pos.fixed_expenses_v1(p_shop,p_from,p_to),'net_profit',case when coalesce((result->>'online_cost_missing')::numeric,0)+coalesce((result->'online'->>'delivery_missing')::numeric,0)+coalesce((result->>'unknown_day')::numeric,0)=0 then (result->'retail'->>'total')::numeric+(result->'online'->>'total')::numeric-(result->'retail'->>'cost')::numeric-(result->>'online_product_cost')::numeric-(result->'online'->>'delivery_cost')::numeric-(perfume_pos.fixed_expenses_v1(p_shop,p_from,p_to)) end);
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_finance_trend_v1(p_shop text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare output jsonb;
begin
 if auth.uid() is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_from is null or p_to is null or p_from>p_to or p_to>(now() at time zone 'Europe/Moscow')::date or p_to-p_from>365 then raise exception 'Invalid period';end if;
 with days as (select x::date as day from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') x),
 retail as (select (created_at at time zone 'Europe/Moscow')::date as day,sum(total) revenue,sum(cost) cost from perfume_pos.retail_ledger where shop=p_shop and (created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by 1),
 online as (select o.completion_day as day,sum(o.amount) revenue,sum(coalesce(o.delivery_cost,0)) delivery,sum(coalesce(c.cost,0)) cost,count(*) filter(where m.posted_at is null or coalesce(c.missing,true) or o.delivery_cost is null) incomplete from perfume_pos.online_orders o left join perfume_pos.online_stock m on m.shop=o.shop and m.crm_id=o.crm_id left join lateral (select sum(l.line_cost) cost,bool_or(l.line_cost is null) missing from perfume_pos.online_stock_lines l where l.shop=o.shop and l.crm_id=o.crm_id and m.posted_at is not null) c on true where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to group by 1),
 expenses as (select (created_at at time zone 'Europe/Moscow')::date as day,sum(amount) amount from perfume_pos.expense_ledger where shop=p_shop and (created_at at time zone 'Europe/Moscow')::date between p_from and p_to group by 1),
 daily as (select d.day,coalesce(r.revenue,0) retail,coalesce(o.revenue,0) online,coalesce(r.revenue,0)+coalesce(o.revenue,0) revenue,coalesce(r.cost,0)+coalesce(o.cost,0) cost,coalesce(o.delivery,0) delivery,coalesce(e.amount,0) expenses,case when coalesce(o.incomplete,0)=0 then coalesce(r.revenue,0)+coalesce(o.revenue,0)-coalesce(r.cost,0)-coalesce(o.cost,0)-coalesce(o.delivery,0)-coalesce(e.amount,0) end result,perfume_pos.fixed_expenses_v1(p_shop,d.day,d.day) as fixed_expenses, case when coalesce(o.incomplete,0)=0 then coalesce(r.revenue,0)+coalesce(o.revenue,0)-coalesce(r.cost,0)-coalesce(o.cost,0)-coalesce(o.delivery,0)-perfume_pos.fixed_expenses_v1(p_shop,d.day,d.day) end as net_profit, coalesce(o.incomplete,0) incomplete from days d left join retail r using(day) left join online o using(day) left join expenses e using(day))
 select jsonb_agg(to_jsonb(d) order by day) into output from daily d;
 return output;
end $function$
;
