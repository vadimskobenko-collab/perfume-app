begin;
alter table perfume_pos.movements drop constraint movements_kind_check;
alter table perfume_pos.movements add constraint movements_kind_check check(kind in ('receipt','count','sale','writeoff','transfer_out','transfer_in','refund','online_sale'));
create table perfume_pos.online_stock (
 shop text not null, crm_id text not null, actor uuid not null, confirmed_at timestamptz not null default now(), posted_at timestamptz, last_error text,
 primary key(shop,crm_id), foreign key(shop,crm_id) references perfume_pos.online_orders(shop,crm_id)
);
create table perfume_pos.online_stock_lines (
 shop text not null, crm_id text not null, sku text not null, name text not null, unit text not null check(unit in ('ml','pc')), qty numeric(14,3) not null check(qty>0),
 unit_cost numeric(14,6), line_cost numeric(14,2), recipe_id uuid references perfume_pos.recipes(id),
 primary key(shop,crm_id,sku), foreign key(shop,crm_id) references perfume_pos.online_stock(shop,crm_id),
 check(unit<>'pc' or qty=trunc(qty)),check(unit_cost is null or unit_cost>=0),check(line_cost is null or line_cost>=0)
);
alter table perfume_pos.online_stock enable row level security;
alter table perfume_pos.online_stock_lines enable row level security;
revoke all on perfume_pos.online_stock,perfume_pos.online_stock_lines from public,anon,authenticated;
alter table perfume_pos.movements add column online_crm_id text;
alter table perfume_pos.movements add constraint pos_online_move_order_fk foreign key(shop,online_crm_id) references perfume_pos.online_orders(shop,crm_id);
create unique index pos_online_move_once on perfume_pos.movements(shop,online_crm_id,sku) where kind='online_sale';

-- Called only by trusted admin RPC / trigger. Caller owns the same per-shop transaction lock.
create function perfume_pos.post_online_stock(p_shop text,p_id text,p_check boolean default false) returns jsonb
language plpgsql set search_path=pg_catalog,perfume_pos as $$
declare m perfume_pos.online_stock%rowtype; o perfume_pos.online_orders%rowtype;
 l perfume_pos.online_stock_lines%rowtype; st perfume_pos.stock%rowtype; rec perfume_pos.recipes%rowtype;
 c numeric; rid uuid; missing int:=0; known numeric:=0;
begin
 select * into m from perfume_pos.online_stock x where x.shop=p_shop and x.crm_id=p_id;
 if not found then raise exception 'Подтвердите комплектацию заказа';end if;
 select * into o from perfume_pos.online_orders x where x.shop=p_shop and x.crm_id=p_id;
 if not found or o.state='cancelled' then raise exception 'Заказ недоступен';end if;
 if m.posted_at is not null then return jsonb_build_object('posted',true,'duplicate',true);end if;
 if not p_check and o.state<>'done' then raise exception 'Заказ ещё не выполнен';end if;
 if not exists(select 1 from perfume_pos.online_stock_lines x where x.shop=p_shop and x.crm_id=p_id) then raise exception 'Комплектация пуста';end if;
 for l in select * from perfume_pos.online_stock_lines x where x.shop=p_shop and x.crm_id=p_id order by x.sku loop
   select * into st from perfume_pos.stock x where x.shop=p_shop and x.sku=l.sku;
   if not found or st.qty<l.qty or st.unit<>l.unit then raise exception 'Недостаточно остатка: %',l.name;end if;
   rid:=null;c:=null;
   if l.unit='ml' then
    select * into rec from perfume_pos.recipes r where r.sku=l.sku order by r.version desc limit 1;
    if found then c:=rec.cost_per_ml;rid:=rec.id;end if;
   else c:=st.avg_cost;end if;
   if c is null then missing:=missing+1;else known:=known+round(l.qty*c,2);end if;
   if not p_check then
     update perfume_pos.stock x set qty=st.qty-l.qty,updated_at=now() where x.shop=p_shop and x.sku=l.sku;
     update perfume_pos.online_stock_lines x set unit_cost=c,line_cost=round(l.qty*c,2),recipe_id=rid where x.shop=p_shop and x.crm_id=p_id and x.sku=l.sku;
     insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,online_crm_id)
     values(p_shop,l.sku,m.actor,'online_sale',-l.qty,st.qty-l.qty,c,left('Интернет-заказ № '||o.order_no,250),p_id);
   end if;
 end loop;
 if not p_check then update perfume_pos.online_stock x set posted_at=now(),last_error=null where x.shop=p_shop and x.crm_id=p_id;end if;
 return jsonb_build_object('posted',not p_check,'ready',true,'known_cost',known,'missing_cost',missing);
end $$;
revoke all on function perfume_pos.post_online_stock(text,text,boolean) from public,anon,authenticated;

create function perfume_pos.on_online_done() returns trigger language plpgsql set search_path=pg_catalog,perfume_pos as $$
begin
 if new.state='done' and exists(select 1 from perfume_pos.online_stock x where x.shop=new.shop and x.crm_id=new.crm_id and x.posted_at is null) then
  begin
   perform perfume_pos.post_online_stock(new.shop,new.crm_id,false);
  exception when others then
   update perfume_pos.online_stock x set last_error=left(sqlerrm,500) where x.shop=new.shop and x.crm_id=new.crm_id;
  end;
 end if;
 return new;
end $$;
revoke all on function perfume_pos.on_online_done() from public,anon,authenticated;
create trigger pos_online_done_stock after insert or update on perfume_pos.online_orders for each row execute function perfume_pos.on_online_done();

create function public.perfume_pos_online_stock_v1(p_shop text,p_action text,p_data jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,perfume_pos as $$
declare actor_id uuid:=auth.uid(); oid text; sku_id text; n numeric; nm text; un text; j jsonb; lines jsonb;
 o perfume_pos.online_orders%rowtype; m perfume_pos.online_stock%rowtype; result jsonb;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_action is null or p_action not in ('list','save','check','post') then raise exception 'Invalid action';end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 if p_action='list' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',s.crm_id,'posted_at',s.posted_at,'last_error',s.last_error,'lines',coalesce((select jsonb_agg(jsonb_build_object('sku',l.sku,'name',l.name,'qty',l.qty,'unit',l.unit,'line_cost',l.line_cost) order by l.name) from perfume_pos.online_stock_lines l where l.shop=s.shop and l.crm_id=s.crm_id),'[]'::jsonb),'known_cost',coalesce((select sum(l.line_cost) from perfume_pos.online_stock_lines l where l.shop=s.shop and l.crm_id=s.crm_id),0),'missing_cost',(select count(*) from perfume_pos.online_stock_lines l where l.shop=s.shop and l.crm_id=s.crm_id and l.line_cost is null))) from perfume_pos.online_stock s where s.shop=p_shop),'[]'::jsonb);
 end if;
 oid:=trim(coalesce(p_data->>'id',''));
 select * into o from perfume_pos.online_orders x where x.shop=p_shop and x.crm_id=oid;
 if not found or o.state='cancelled' then raise exception 'Заказ недоступен';end if;
 select * into m from perfume_pos.online_stock x where x.shop=p_shop and x.crm_id=oid;
 if p_action='check' then return perfume_pos.post_online_stock(p_shop,oid,true);end if;
 if p_action='post' then return perfume_pos.post_online_stock(p_shop,oid,false);end if;
 if m.posted_at is not null then raise exception 'Склад уже списан, состав зафиксирован';end if;
 lines:=p_data->'lines';
 if lines is null or jsonb_typeof(lines)<>'array' or jsonb_array_length(lines)<1 or jsonb_array_length(lines)>100 then raise exception 'Укажите комплектацию заказа';end if;
 if (select count(distinct value->>'sku') from jsonb_array_elements(lines))<>jsonb_array_length(lines) then raise exception 'Повторяющиеся позиции';end if;
 if not exists(select 1 from jsonb_array_elements(lines) x where x->>'sku' not like 'bottle:%') then raise exception 'Добавьте товар из каталога';end if;
 insert into perfume_pos.online_stock(shop,crm_id,actor) values(p_shop,oid,actor_id)
 on conflict(shop,crm_id) do update set actor=excluded.actor,confirmed_at=now(),last_error=null;
 delete from perfume_pos.online_stock_lines x where x.shop=p_shop and x.crm_id=oid;
 for j in select value from jsonb_array_elements(lines) loop
  sku_id:=j->>'sku';n:=(j->>'qty')::numeric;
  if sku_id in ('bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then nm:='Флакон '||split_part(sku_id,':',2)||' мл';un:='pc';
  else
   select p.name,case when lower(trim(p.category))='подарочная упаковка' then 'pc' else 'ml' end into nm,un from public.products p where p.id::text=sku_id;
   if not found then raise exception 'Позиция не найдена в каталоге';end if;
  end if;
  if n is null or n<=0 or n>1000000 or n<>round(n,3) or un='pc' and n<>trunc(n) then raise exception 'Некорректное количество: %',nm;end if;
  insert into perfume_pos.online_stock_lines(shop,crm_id,sku,name,unit,qty) values(p_shop,oid,sku_id,nm,un,n);
 end loop;
 if o.state='done' then
  begin
   return perfume_pos.post_online_stock(p_shop,oid,false)||jsonb_build_object('saved',true);
  exception when others then
   update perfume_pos.online_stock x set last_error=left(sqlerrm,500) where x.shop=p_shop and x.crm_id=oid;
   return jsonb_build_object('saved',true,'posted',false,'error',sqlerrm);
  end;
 end if;
 return jsonb_build_object('saved',true,'posted',false);
end $$;
revoke all on function public.perfume_pos_online_stock_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.perfume_pos_online_stock_v1(text,text,jsonb) to authenticated;
commit;