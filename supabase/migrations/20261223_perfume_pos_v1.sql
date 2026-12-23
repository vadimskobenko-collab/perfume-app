-- POS foundation, shared admin for Gagarin and Minina.
-- Apply once to the existing Supabase project after taking a backup.
-- Internal management accounting only; not fiscal receipts or payment acquiring.
begin;
create schema if not exists perfume_pos;
revoke all on schema perfume_pos from public, anon, authenticated;
create table if not exists perfume_pos.shifts (
 id uuid primary key default gen_random_uuid(),
 shop text not null check(shop in ('gagarin','minina')),
 opened_at timestamptz not null default now(),
 opened_by uuid not null,
 opening_cash numeric(14,2) not null check(opening_cash>=0),
 closed_at timestamptz, closed_by uuid, closing_cash numeric(14,2) check(closing_cash>=0),
 expected_cash numeric(14,2)
);
create unique index if not exists pos_one_open_shift on perfume_pos.shifts(shop) where closed_at is null;
create table if not exists perfume_pos.stock (
 shop text not null check(shop in ('gagarin','minina')),
 sku text not null, name text not null, unit text not null check(unit in ('ml','pc')),
 kind text not null check(kind in ('catalog','bottle')),
 qty numeric(14,3) not null default 0 check(qty>=0),
 avg_cost numeric(16,6) not null default 0 check(avg_cost>=0),
 updated_at timestamptz not null default now(),
 primary key(shop,sku)
);
-- Cost cards are per fragrance, not an average across the catalog.
-- The Excel import will populate actual component prices, units and proportions.
-- No assumed recipes or default zero fragrance costs.
create table if not exists perfume_pos.recipes (
 id uuid primary key default gen_random_uuid(),
 sku text not null, version integer not null check(version>0),
 components jsonb not null check(jsonb_typeof(components)='array' and jsonb_array_length(components)>0),
 source_reference text not null,
 cost_per_ml numeric(16,6) not null check(cost_per_ml>0),
 created_at timestamptz not null default now(),
 unique(sku,version)
);
create table if not exists perfume_pos.sales (
 id uuid primary key default gen_random_uuid(), request_id uuid not null,
 shop text not null check(shop in ('gagarin','minina')), shift_id uuid not null references perfume_pos.shifts(id),
 created_at timestamptz not null default now(), actor uuid not null,
 payment text not null check(payment in ('cash','card','sbp')),
 total numeric(14,2) not null check(total>=0), cost numeric(14,2) not null check(cost>=0),
 unique(shop,request_id)
);
create table if not exists perfume_pos.sale_lines (
 sale_id uuid not null references perfume_pos.sales(id), sku text not null, name text not null,
 unit text not null check(unit in ('ml','pc')), qty numeric(14,3) not null check(qty>0),
 unit_price numeric(14,2) not null check(unit_price>=0),
 unit_cost numeric(16,6) not null check(unit_cost>=0),
 recipe_id uuid references perfume_pos.recipes(id),
 line_total numeric(14,2) not null, line_cost numeric(14,2) not null,
 primary key(sale_id,sku)
);
create table if not exists perfume_pos.movements (
 id bigint generated always as identity primary key,
 shop text not null, sku text not null, created_at timestamptz not null default now(),
 actor uuid not null, kind text not null check(kind in ('receipt','count','sale')),
 delta numeric(14,3) not null, balance numeric(14,3) not null check(balance>=0),
 unit_cost numeric(16,6), reason text not null, sale_id uuid references perfume_pos.sales(id),
 request_id uuid,
 foreign key(shop,sku) references perfume_pos.stock(shop,sku),
 unique(shop,request_id)
);
alter table perfume_pos.recipes enable row level security;
alter table perfume_pos.shifts enable row level security;
alter table perfume_pos.stock enable row level security;
alter table perfume_pos.sales enable row level security;
alter table perfume_pos.sale_lines enable row level security;
alter table perfume_pos.movements enable row level security;
revoke all on all tables in schema perfume_pos from public, anon, authenticated;
revoke all on all sequences in schema perfume_pos from public, anon, authenticated;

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
 if p_action<>'state' then perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0)); end if;
 select * into sh from perfume_pos.shifts where shop=p_shop and closed_at is null;
 if p_action='state' then
   select jsonb_build_object(
    'shift',case when sh.id is null then null else to_jsonb(sh) end,
    'stock',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('effective_unit_cost',case when s.unit='ml' then (select r.cost_per_ml from perfume_pos.recipes r where r.sku=s.sku order by r.version desc limit 1) else s.avg_cost end) order by s.name) from perfume_pos.stock s where s.shop=p_shop),'[]'::jsonb),
    'recipes',coalesce((select jsonb_agg(to_jsonb(r) order by r.sku) from (select distinct on (sku) id,sku,version,cost_per_ml from perfume_pos.recipes order by sku,version desc) r),'[]'::jsonb),
    'summary',(select jsonb_build_object('count',count(*),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.sales s where s.shift_id=sh.id),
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
   select sh.opening_cash+coalesce(sum(s.total),0) into expected from perfume_pos.sales s where s.shift_id=sh.id and s.payment='cash';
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
commit;
