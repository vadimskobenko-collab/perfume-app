begin;
alter table perfume_pos.cash_movements add column withdrawal_category text, add column already_accounted boolean not null default false;
alter table perfume_pos.cash_movements add constraint pos_withdrawal_category_check check(
 (delta>0 and withdrawal_category is null and not already_accounted)
 or (delta<0 and withdrawal_category is not null and withdrawal_category in ('rent','salary','store','marketing','collection','purchase') and (not already_accounted or withdrawal_category='store'))
) not valid;
alter table perfume_pos.cash_movements add constraint pos_cash_comment_check check(length(trim(reason))>0) not valid;
create view perfume_pos.expense_ledger with (security_invoker=true) as
 select shop,shift_id,created_at,payment,category,amount from perfume_pos.expenses
 union all select shop,shift_id,created_at,'cash',withdrawal_category,-delta from perfume_pos.cash_movements
 where delta<0 and withdrawal_category in ('rent','salary','store','marketing') and not already_accounted;
revoke all on perfume_pos.expense_ledger from public,anon,authenticated;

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
 cash_row perfume_pos.cash_movements%rowtype; cash_delta numeric; why text; close_snapshot jsonb; withdrawal text; accounted boolean;
 refund_row perfume_pos.refunds%rowtype; expense_row perfume_pos.expenses%rowtype; ln perfume_pos.sale_lines%rowtype;
 restock jsonb; restored jsonb:='[]'::jsonb; expense_category text;
begin
 -- Same administrator identity as the existing catalog admin; enforce on server.
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501'; end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop'; end if;
 if p_action is null or p_action not in ('state','open','close','receipt','count','sale','cash_in','cash_out','refund','expense','sale_detail') then raise exception 'Invalid action'; end if;
 -- All financial/stock writes serialize per store, including closing a shift.
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 select * into sh from perfume_pos.shifts where shop=p_shop and closed_at is null;
 if p_action='state' then
   select jsonb_build_object(
    'shift',case when sh.id is null then null else to_jsonb(sh) end,
    'stock',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('effective_unit_cost',case when s.unit='ml' then (select r.cost_per_ml from perfume_pos.recipes r where r.sku=s.sku order by r.version desc limit 1) else s.avg_cost end) order by s.name) from perfume_pos.stock s where s.shop=p_shop),'[]'::jsonb),
    'recipes',coalesce((select jsonb_agg(to_jsonb(r) order by r.sku) from (select distinct on (sku) id,sku,version,cost_per_ml from perfume_pos.recipes order by sku,version desc) r),'[]'::jsonb),
    'summary',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shift_id=sh.id),
    'online_shift',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment is not null),
    'cash_account',case when sh.id is null then null else jsonb_build_object('expected',sh.opening_cash
    +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
    +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
    +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
    -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash'),'in', (select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta>0),'out',(select coalesce(-sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0),'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash'),'refunds',(select coalesce(sum(f.amount),0) from perfume_pos.refunds f where f.shift_id=sh.id and f.payment='cash')) end,
    'recent_cash',coalesce((select jsonb_agg(to_jsonb(c) order by c.created_at desc) from (select created_at,delta,reason,shift_id,withdrawal_category,already_accounted from perfume_pos.cash_movements where shop=p_shop order by created_at desc limit 100) c),'[]'::jsonb),
    'recent_shifts',coalesce((select jsonb_agg(to_jsonb(s) order by s.closed_at desc) from (select id,opened_at,closed_at,opening_cash,closing_cash,expected_cash,close_report from perfume_pos.shifts where shop=p_shop and closed_at is not null order by closed_at desc limit 90) s),'[]'::jsonb),
    'recent_sales',coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (select x.id,x.created_at,x.payment,x.total,x.cost,exists(select 1 from perfume_pos.refunds f where f.sale_id=x.id) as refunded from perfume_pos.sales x where x.shop=p_shop order by x.created_at desc limit 100) s),'[]'::jsonb),
    'recent_refunds',coalesce((select jsonb_agg(to_jsonb(f) order by f.created_at desc) from (select rf.id,rf.sale_id,rf.created_at,rf.payment,rf.amount,rf.restored_cost,rf.reason from perfume_pos.refunds rf where rf.shop=p_shop order by rf.created_at desc limit 100) f),'[]'::jsonb),
    'recent_expenses',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at desc) from (select id,created_at,payment,category,amount,reason from perfume_pos.expenses where shop=p_shop order by created_at desc limit 100) e),'[]'::jsonb),
    'recent_moves',coalesce((select jsonb_agg(to_jsonb(m) order by m.id desc) from (select id,sku,created_at,kind,delta,balance,reason from perfume_pos.movements where shop=p_shop order by id desc limit 50) m),'[]'::jsonb)
   ) into result;
   return result;
 elsif p_action='sale_detail' then
   sale_id:=(p_data->>'sale_id')::uuid;
   select * into prior from perfume_pos.sales s where s.id=sale_id and s.shop=p_shop;
   if not found then raise exception 'Чек не найден';end if;
   return jsonb_build_object('id',prior.id,'created_at',prior.created_at,'payment',prior.payment,'total',prior.total,
     'refunded',exists(select 1 from perfume_pos.refunds f where f.sale_id=prior.id),
     'lines',coalesce((select jsonb_agg(jsonb_build_object('sku',l.sku,'name',l.name,'qty',l.qty,'unit',l.unit,'total',l.line_total,'cost',l.line_cost) order by l.name) from perfume_pos.sale_lines l where l.sale_id=prior.id),'[]'::jsonb));
 elsif p_action in ('refund','expense') then
   req:=(p_data->>'request_id')::uuid;why:=trim(coalesce(p_data->>'reason',''));
   if req is null or why='' or length(why)>220 then raise exception 'Укажите причину';end if;
   if p_action='refund' then
     select * into refund_row from perfume_pos.refunds f where f.shop=p_shop and f.request_id=req;
     if found then
      if refund_row.request is distinct from p_data then raise exception 'Идентификатор уже использован для другой операции';end if;
      return jsonb_build_object('saved',true,'id',refund_row.id,'duplicate',true);
     end if;
     select * into prior from perfume_pos.sales s where s.id=(p_data->>'sale_id')::uuid and s.shop=p_shop;
     if not found then raise exception 'Чек не найден';end if;
     if exists(select 1 from perfume_pos.refunds f where f.sale_id=prior.id) then raise exception 'Чек уже возвращён';end if;
     restock:=coalesce(p_data->'restock','[]'::jsonb);
     if jsonb_typeof(restock)<>'array' then raise exception 'Некорректный список возврата на склад';end if;
     if (select count(distinct value) from jsonb_array_elements_text(restock))<>jsonb_array_length(restock) or exists(select 1 from jsonb_array_elements_text(restock) x where not exists(select 1 from perfume_pos.sale_lines l where l.sale_id=prior.id and l.sku=x.value)) then raise exception 'Некорректные позиции возврата';end if;
     method:=prior.payment;cash_value:=prior.total;
   else
     select * into expense_row from perfume_pos.expenses e where e.shop=p_shop and e.request_id=req;
     if found then
      if expense_row.request is distinct from p_data then raise exception 'Идентификатор уже использован для другой операции';end if;
      return jsonb_build_object('saved',true,'id',expense_row.id,'duplicate',true);
     end if;
     cash_value:=(p_data->>'amount')::numeric;method:=p_data->>'payment';expense_category:=p_data->>'category';
     if cash_value is null or cash_value<=0 or cash_value>100000000 or cash_value<>round(cash_value,2) or method is null or method not in ('cash','card','sbp','bank') or expense_category is null or expense_category not in ('rent','salary','marketing','utilities','supplies','other') then raise exception 'Проверьте сумму, категорию и способ оплаты';end if;
   end if;
   if p_action='expense' and method='cash' then raise exception 'Расход наличными оформите через Изъять с категорией и комментарием';end if;
   if p_action='refund' or method='cash' then
     if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid or sh.opened_at<now()-interval '24 hours' then raise exception 'Откройте актуальную смену';end if;
   elsif (p_data->>'shift_id')::uuid is distinct from sh.id then raise exception 'Смена изменилась';end if;
   if method='cash' then
    select sh.opening_cash
    +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
    +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
    +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
    -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash') into expected;
    if expected<cash_value then raise exception 'Недостаточно наличных в кассе';end if;
   end if;
   if p_action='expense' then
     insert into perfume_pos.expenses(shop,shift_id,request_id,actor,payment,category,amount,reason,request)
     values(p_shop,sh.id,req,actor_id,method,expense_category,cash_value,why,p_data) returning * into expense_row;
     return jsonb_build_object('saved',true,'id',expense_row.id);
   end if;
   -- Full receipt refund, only explicitly selected undamaged lines returned to stock.
   for ln in select * from perfume_pos.sale_lines l where l.sale_id=prior.id and restock ? l.sku loop
     select * into st from perfume_pos.stock s where s.shop=p_shop and s.sku=ln.sku;
     if not found or st.unit<>ln.unit then raise exception 'Складская позиция недоступна: %',ln.name;end if;
     next_qty:=st.qty+ln.qty;
     update perfume_pos.stock s set qty=next_qty,avg_cost=case when st.unit='pc' then round((st.qty*st.avg_cost+ln.qty*ln.unit_cost)/next_qty,6) else st.avg_cost end,updated_at=now() where s.shop=p_shop and s.sku=ln.sku;
     insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,sale_id)
       values(p_shop,ln.sku,actor_id,'refund',ln.qty,next_qty,ln.unit_cost,left('Возврат: '||why,250),prior.id);
     total_cost:=total_cost+ln.line_cost;
     restored:=restored||jsonb_build_array(jsonb_build_object('sku',ln.sku,'qty',ln.qty,'cost',ln.line_cost));
   end loop;
   insert into perfume_pos.refunds(shop,shift_id,sale_id,request_id,actor,payment,amount,restored_cost,restocked,reason,request)
   values(p_shop,sh.id,prior.id,req,actor_id,method,prior.total,total_cost,restored,why,p_data) returning * into refund_row;
   return jsonb_build_object('saved',true,'id',refund_row.id,'amount',refund_row.amount,'restored_cost',total_cost);
 elsif p_action='open' then
   cash_value:=(p_data->>'cash')::numeric;
   if cash_value is null or cash_value<0 or cash_value>100000000 or cash_value<>round(cash_value,2) then raise exception 'Invalid cash amount'; end if;
   if sh.id is not null then raise exception 'Shift already open'; end if;
   insert into perfume_pos.shifts(shop,opened_by,opening_cash) values(p_shop,actor_id,cash_value) returning id into sale_id;
   return jsonb_build_object('id',sale_id);
 elsif p_action in ('cash_in','cash_out') then
   req:=(p_data->>'request_id')::uuid;cash_value:=(p_data->>'amount')::numeric;why:=trim(coalesce(p_data->>'reason',''));
   if req is null or cash_value is null or cash_value<=0 or cash_value>100000000 or cash_value<>round(cash_value,2) or why='' or length(why)>220 then raise exception 'Укажите сумму и причину';end if;
   cash_delta:=case when p_action='cash_in' then cash_value else -cash_value end;
   withdrawal:=p_data->>'category';accounted:=coalesce((p_data->>'already_accounted')::boolean,false);
   if p_action='cash_out' and (withdrawal is null or withdrawal not in ('rent','salary','store','marketing','collection','purchase')) then raise exception 'Выберите категорию изъятия';end if;
   if p_action='cash_in' then withdrawal:=null;accounted:=false;end if;
   if accounted and withdrawal is distinct from 'store' then raise exception 'Некорректная отметка учёта расхода';end if;
   select * into cash_row from perfume_pos.cash_movements c where c.shop=p_shop and c.request_id=req;
   if found then
     if cash_row.delta<>cash_delta or cash_row.reason<>why or cash_row.withdrawal_category is distinct from withdrawal or cash_row.already_accounted is distinct from accounted or cash_row.shift_id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Идентификатор уже использован для другой операции';end if;
     return jsonb_build_object('saved',true,'id',cash_row.id,'duplicate',true);
   end if;
   if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Откройте актуальную смену';end if;
   select sh.opening_cash
    +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
    +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
    +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
    -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash') into expected;
   if expected+cash_delta<0 then raise exception 'Недостаточно наличных в кассе';end if;
   insert into perfume_pos.cash_movements(shop,shift_id,request_id,actor,delta,reason,withdrawal_category,already_accounted) values(p_shop,sh.id,req,actor_id,cash_delta,why,withdrawal,accounted) returning * into cash_row;
   return jsonb_build_object('saved',true,'id',cash_row.id,'expected',expected+cash_delta);
 elsif p_action='close' then
   if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Shift changed'; end if;
   cash_value:=(p_data->>'cash')::numeric;
   if cash_value is null or cash_value<0 or cash_value>100000000 or cash_value<>round(cash_value,2) then raise exception 'Invalid cash amount'; end if;
   select sh.opening_cash
    +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
    +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
    +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
    -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash') into expected;
   select jsonb_build_object(
    'retail',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shift_id=sh.id),
    'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'delivery_cost',coalesce(sum(o.delivery_cost),0),'delivery_missing',count(*) filter(where o.delivery_cost is null)) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment is not null),
    'cash_in',(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta>0),
    'cash_out',(select coalesce(-sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0),
    'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expense_ledger e where e.shift_id=sh.id),
    'withdrawal_categories',coalesce((select jsonb_agg(to_jsonb(w)) from (select c.withdrawal_category as category,-sum(c.delta) as total from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0 group by c.withdrawal_category) w),'[]'::jsonb),
    'cash_expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash')
   ) into close_snapshot;
   update perfume_pos.shifts set closed_at=now(),closed_by=actor_id,closing_cash=cash_value,expected_cash=expected,close_report=close_snapshot where id=sh.id;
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
 pay text; linked_shift uuid; current_shift uuid; delivery numeric;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop';end if;
 if p_action is null or p_action not in ('observe','confirmed','report','payment','delivery') then raise exception 'Invalid action';end if;
 if p_action<>'report' then
  perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
  t:=clock_timestamp();today:=(t at time zone 'Europe/Moscow')::date;
  select s.id into current_shift from perfume_pos.shifts s where s.shop=p_shop and s.closed_at is null and s.opened_at>=t-interval '24 hours';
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
  'retail',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shop=p_shop and (s.created_at at time zone 'Europe/Moscow')::date=target_day),
  'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'unclassified',coalesce(sum(o.amount) filter(where o.payment is null),0),'unclassified_count',count(*) filter(where o.payment is null),'delivery_cost',coalesce(sum(o.delivery_cost),0),'delivery_missing',count(*) filter(where o.delivery_cost is null),'unallocated_cash',coalesce(sum(o.amount) filter(where o.payment='cash' and o.shift_id is null),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=target_day),
  'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expense_ledger e where e.shop=p_shop and (e.created_at at time zone 'Europe/Moscow')::date=target_day),
  'unknown_day',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day is null),
  'entries',coalesce((select jsonb_agg(jsonb_build_object('id',o.crm_id,'state',o.state,'day',o.completion_day,'basis',o.date_basis,'payment',o.payment,'delivery_cost',o.delivery_cost,'shift_id',o.shift_id,'shift_closed',exists(select 1 from perfume_pos.shifts s where s.id=o.shift_id and s.closed_at is not null))) from (select crm_id,state,completion_day,date_basis,payment,shift_id,delivery_cost from perfume_pos.online_orders where shop=p_shop order by last_seen_at desc limit 2000) o),'[]'::jsonb)
 ) into result;
 return result;
end
$$;
revoke all on function public.perfume_pos_online_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.perfume_pos_online_v1(text,text,jsonb) to authenticated;




create or replace function public.perfume_pos_report_v1(p_shop text,p_from date,p_to date)
returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos
as $$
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
 'unknown_day',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day is null)
 ) into result;return result;
end
$$;
revoke all on function public.perfume_pos_report_v1(text,date,date) from public,anon,authenticated;
grant execute on function public.perfume_pos_report_v1(text,date,date) to authenticated;

commit;
