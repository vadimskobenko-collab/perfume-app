-- Payment methods and operational-day reconciliation for online orders.
begin;
alter table perfume_pos.online_orders add column if not exists payment text check(payment in ('cash','sbp'));
alter table perfume_pos.online_orders add column if not exists shift_id uuid references perfume_pos.shifts(id);
create index if not exists pos_online_shift on perfume_pos.online_orders(shift_id) where shift_id is not null;
create or replace function public.perfume_pos_v1(p_shop text,p_action text,p_data jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos
as $$
declare
 actor_id uuid := auth.uid();
 sh perfume_pos.shifts%rowtype;
 st perfume_pos.stock%rowtype;
 prior perfume_pos.sales%rowtype;
 recipe perfume_pos.recipes%rowtype;
 item jsonb; lines jsonb;
 sku_id text; item_name text; item_unit text; item_kind text; method text;
 n numeric; price numeric; cost_value numeric; next_qty numeric; delta_qty numeric;
 cash_value numeric; expected numeric; total_value numeric:=0; total_cost numeric:=0;
 sale_id uuid; req uuid; result jsonb;
begin
 -- Same administrator identity as the existing catalog admin; enforce on server.
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501'; end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop'; end if;
 if p_action is null or p_action not in ('state','open','close','receipt','count','sale') then raise exception 'Invalid action'; end if;
 -- All financial/stock writes serialize per store, including closing a shift.
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 select * into sh from perfume_pos.shifts where shop=p_shop and closed_at is null;
 if p_action='state' then
   select jsonb_build_object(
    'shift',case when sh.id is null then null else to_jsonb(sh) end,
    'stock',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('effective_unit_cost',case when s.unit='ml' then (select r.cost_per_ml from perfume_pos.recipes r where r.sku=s.sku order by r.version desc limit 1) else s.avg_cost end) order by s.name) from perfume_pos.stock s where s.shop=p_shop),'[]'::jsonb),
    'recipes',coalesce((select jsonb_agg(to_jsonb(r) order by r.sku) from (select distinct on (sku) id,sku,version,cost_per_ml from perfume_pos.recipes order by sku,version desc) r),'[]'::jsonb),
    'summary',(select jsonb_build_object('count',count(*),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.sales s where s.shift_id=sh.id),
    'online_shift',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment is not null),
    'recent_sales',coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (select id,created_at,payment,total,cost from perfume_pos.sales where shop=p_shop order by created_at desc limit 30) s),'[]'::jsonb),
    'recent_moves',coalesce((select jsonb_agg(to_jsonb(m) order by m.id desc) from (select id,sku,created_at,kind,delta,balance,reason from perfume_pos.movements where shop=p_shop order by id desc limit 50) m),'[]'::jsonb)
   ) into result;
   return result;
 elsif p_action='open' then
   cash_value:=(p_data->>'cash')::numeric;
   if cash_value is null or cash_value<0 or cash_value>100000000 or cash_value<>round(cash_value,2) then raise exception 'Invalid cash amount'; end if;
   if sh.id is not null then raise exception 'Shift already open'; end if;
   insert into perfume_pos.shifts(shop,opened_by,opening_cash) values(p_shop,actor_id,cash_value) returning id into sale_id;
   return jsonb_build_object('id',sale_id);
 elsif p_action='close' then
   if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Shift changed'; end if;
   cash_value:=(p_data->>'cash')::numeric;
   if cash_value is null or cash_value<0 or cash_value>100000000 or cash_value<>round(cash_value,2) then raise exception 'Invalid cash amount'; end if;
   select sh.opening_cash+coalesce(sum(s.total),0)+(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash') into expected from perfume_pos.sales s where s.shift_id=sh.id and s.payment='cash';
   update perfume_pos.shifts set closed_at=now(),closed_by=actor_id,closing_cash=cash_value,expected_cash=expected where id=sh.id;
   return jsonb_build_object('expected',expected,'actual',cash_value,'difference',cash_value-expected);
 elsif p_action in ('receipt','count') then
   req:=(p_data->>'request_id')::uuid;
   if req is null then raise exception 'Request ID required'; end if;
   if exists(select 1 from perfume_pos.movements m where m.shop=p_shop and m.request_id=req) then return jsonb_build_object('saved',true,'duplicate',true); end if;
   sku_id:=p_data->>'sku';
   if sku_id like 'bottle:%' and sku_id in ('bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then
    item_kind:='bottle';item_unit:='pc';item_name:='Флакон '||split_part(sku_id,':',2)||' мл';
   else
    select p.name,case when lower(trim(p.category))='подарочная упаковка' then 'pc' else 'ml' end into item_name,item_unit from public.products p where p.id::text=sku_id;
    if not found then raise exception 'Catalog item not found'; end if;
    item_kind:='catalog';
   end if;
   n:=(p_data->>'qty')::numeric;
   if n is null or n<0 or n>1000000 or n<>round(n,3) or (item_unit='pc' and n<>trunc(n)) or (p_action='receipt' and n=0) then raise exception 'Invalid quantity'; end if;
   insert into perfume_pos.stock(shop,sku,name,unit,kind) values(p_shop,sku_id,item_name,item_unit,item_kind) on conflict do nothing;
   select * into st from perfume_pos.stock where shop=p_shop and sku=sku_id;
   if item_unit='ml' then
    -- Finished fragrance quantities are independent of their recipe cost.
    -- A missing recipe stays unknown (NULL in state) and prevents selling.
    if p_action='receipt' then next_qty:=st.qty+n;delta_qty:=n;
    else
     if st.qty is distinct from (p_data->>'expected_qty')::numeric then raise exception 'Stock changed: refresh count'; end if;
     next_qty:=n;delta_qty:=n-st.qty;
    end if;
    select * into recipe from perfume_pos.recipes r where r.sku=sku_id order by r.version desc limit 1;
    cost_value:=recipe.cost_per_ml;
   elsif p_action='receipt' then
    cost_value:=(p_data->>'total_cost')::numeric;
    if cost_value is null or cost_value<0 or cost_value>100000000 or cost_value<>round(cost_value,2) then raise exception 'Invalid purchase cost'; end if;
    next_qty:=st.qty+n;delta_qty:=n;
    cost_value:=round((st.qty*st.avg_cost+cost_value)/next_qty,6);
   else
    if st.qty is distinct from (p_data->>'expected_qty')::numeric then raise exception 'Stock changed: refresh count'; end if;
    if n>st.qty and st.qty=0 then raise exception 'Use receipt to establish cost of new stock'; end if;
    next_qty:=n;delta_qty:=n-st.qty;cost_value:=st.avg_cost;
   end if;
   if length(trim(coalesce(p_data->>'reason','')))=0 then raise exception 'Reason required'; end if;
   update perfume_pos.stock set qty=next_qty,avg_cost=case when item_unit='ml' then 0 else cost_value end,name=item_name,updated_at=now() where shop=p_shop and sku=sku_id;
   insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,request_id) values(p_shop,sku_id,actor_id,p_action,delta_qty,next_qty,cost_value,left(p_data->>'reason',250),req);
   return jsonb_build_object('saved',true);
 elsif p_action='sale' then
   req:=(p_data->>'request_id')::uuid;
   if req is null then raise exception 'Request ID required'; end if;
   select * into prior from perfume_pos.sales s where s.shop=p_shop and s.request_id=req;
   if found then return jsonb_build_object('id',prior.id,'total',prior.total,'cost',prior.cost,'duplicate',true); end if;
   if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Open shift required'; end if;
   if sh.opened_at<now()-interval '24 hours' then raise exception 'Close previous shift first'; end if;
   method:=p_data->>'payment';lines:=p_data->'lines';
   if method is null or method not in ('cash','card','sbp') or lines is null or jsonb_typeof(lines)<>'array' then raise exception 'Invalid sale'; end if;
   if jsonb_array_length(lines)<1 or jsonb_array_length(lines)>100 then raise exception 'Invalid sale lines'; end if;
   if (select count(distinct x->>'sku') from jsonb_array_elements(lines) x)<>jsonb_array_length(lines) then raise exception 'Duplicate or missing SKU'; end if;
   insert into perfume_pos.sales(request_id,shop,shift_id,actor,payment,total,cost) values(req,p_shop,sh.id,actor_id,method,0,0) returning id into sale_id;
   for item in select value from jsonb_array_elements(lines) loop
    sku_id:=item->>'sku';n:=(item->>'qty')::numeric;price:=(item->>'price')::numeric;
    select * into st from perfume_pos.stock where shop=p_shop and sku=sku_id;
    if not found then raise exception 'Stock item not initialized: %',sku_id; end if;
    if n is null or n<=0 or n>st.qty or n<>round(n,3) or (st.unit='pc' and n<>trunc(n)) then raise exception 'Insufficient or invalid quantity: %',st.name; end if;
    if price is null or price<0 or price>1000000 or price<>round(price,2) or (st.kind='bottle' and price<>0) then raise exception 'Invalid sale price'; end if;
    recipe:=null;
    cost_value:=st.avg_cost;
    if st.unit='ml' then
     select * into recipe from perfume_pos.recipes r where r.sku=sku_id order by r.version desc limit 1;
     if not found then raise exception 'Fragrance recipe cost missing: %',st.name; end if;
     cost_value:=recipe.cost_per_ml;
    end if;
    total_value:=total_value+round(n*price,2);total_cost:=total_cost+round(n*cost_value,2);
    insert into perfume_pos.sale_lines(sale_id,sku,name,unit,qty,unit_price,unit_cost,recipe_id,line_total,line_cost) values(sale_id,sku_id,st.name,st.unit,n,price,cost_value,recipe.id,round(n*price,2),round(n*cost_value,2));
    update perfume_pos.stock set qty=st.qty-n,updated_at=now() where shop=p_shop and sku=sku_id;
    insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,sale_id) values(p_shop,sku_id,actor_id,'sale',-n,st.qty-n,cost_value,'Продажа',sale_id);
   end loop;
   update perfume_pos.sales set total=total_value,cost=total_cost where id=sale_id;
   return jsonb_build_object('id',sale_id,'total',total_value,'cost',total_cost);
 end if;
 raise exception 'Invalid action';
end
$$;
revoke all on function public.perfume_pos_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.perfume_pos_v1(text,text,jsonb) to authenticated;

create or replace function public.perfume_pos_online_v1(p_shop text,p_action text,p_data jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos
as $$
declare
 actor_id uuid:=auth.uid(); t timestamptz:=clock_timestamp(); seen timestamptz;
 today date:=(t at time zone 'Europe/Moscow')::date; target_day date;
 j jsonb; incoming jsonb; prior perfume_pos.online_orders%rowtype;
 oid text; ono text; st text; amt numeric; created timestamptz; ms numeric;
 comp date; confirmed timestamptz; basis text; result jsonb;
 pay text; linked_shift uuid; current_shift uuid;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop';end if;
 if p_action is null or p_action not in ('observe','confirmed','report','payment') then raise exception 'Invalid action';end if;
 if p_action<>'report' then
  perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
  t:=clock_timestamp();today:=(t at time zone 'Europe/Moscow')::date;
  select s.id into current_shift from perfume_pos.shifts s where s.shop=p_shop and s.closed_at is null and s.opened_at>=t-interval '24 hours';
  if p_action='payment' then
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
  for j in select value from jsonb_array_elements(incoming) loop
   oid:=trim(coalesce(j->>'id',''));ono:=left(coalesce(j->>'orderNo',oid),100);st:=j->>'state';
   amt:=(j->>'amount')::numeric;
   if oid='' or length(oid)>128 or st is null or st not in ('new','confirmed','assembling','ready','sent','done','cancelled') or amt is null or amt<0 or amt>100000000 or amt<>round(amt,2) then raise exception 'Invalid CRM order';end if;
   ms:=(j->>'created_ms')::numeric;created:=null;
   if ms between 946684800000 and extract(epoch from t+interval '2 minutes')*1000 then created:=to_timestamp((ms/1000)::double precision);end if;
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
  'retail',(select jsonb_build_object('count',count(*),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.sales s where s.shop=p_shop and (s.created_at at time zone 'Europe/Moscow')::date=target_day),
  'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'unclassified',coalesce(sum(o.amount) filter(where o.payment is null),0),'unclassified_count',count(*) filter(where o.payment is null),'unallocated_cash',coalesce(sum(o.amount) filter(where o.payment='cash' and o.shift_id is null),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=target_day),
  'unknown_day',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day is null),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('id',o.crm_id,'state',o.state,'day',o.completion_day,'basis',o.date_basis,'payment',o.payment,'shift_id',o.shift_id,'shift_closed',exists(select 1 from perfume_pos.shifts s where s.id=o.shift_id and s.closed_at is not null))) from (select crm_id,state,completion_day,date_basis,payment,shift_id from perfume_pos.online_orders where shop=p_shop order by last_seen_at desc limit 2000) o),'[]'::jsonb)
 ) into result;
 return result;
end
$$;
revoke all on function public.perfume_pos_online_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.perfume_pos_online_v1(text,text,jsonb) to authenticated;

commit;
