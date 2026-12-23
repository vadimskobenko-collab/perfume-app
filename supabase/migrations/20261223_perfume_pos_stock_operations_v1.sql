begin;
alter table perfume_pos.movements drop constraint movements_kind_check;
alter table perfume_pos.movements add constraint movements_kind_check check(kind in ('receipt','count','sale','writeoff','transfer_out','transfer_in'));
create table perfume_pos.stock_operations (
 source_shop text not null check(source_shop in ('gagarin','minina')),
 request_id uuid not null,
 action text not null check(action in ('writeoff','transfer')),
 sku text not null,
 qty numeric(14,3) not null check(qty>0),
 destination_shop text check(destination_shop in ('gagarin','minina')),
 actor uuid not null,
 created_at timestamptz not null default now(),
 request jsonb not null,
 result jsonb not null,
 primary key(source_shop,request_id)
);
alter table perfume_pos.stock_operations enable row level security;
revoke all on perfume_pos.stock_operations from public,anon,authenticated;
create or replace function public.perfume_pos_stock_v1(p_shop text,p_action text,p_data jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog,perfume_pos
as $$
declare
 actor_id uuid:=auth.uid(); req uuid; sku_id text; target text; why text; n numeric;
 source_stock perfume_pos.stock%rowtype; dest_stock perfume_pos.stock%rowtype;
 previous perfume_pos.stock_operations%rowtype;
 c numeric; target_cost numeric; source_balance numeric; dest_balance numeric; result jsonb;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_action is null or p_action not in ('writeoff','transfer') then raise exception 'Invalid stock operation';end if;
 req:=(p_data->>'request_id')::uuid;sku_id:=p_data->>'sku';why:=trim(coalesce(p_data->>'reason',''));n:=(p_data->>'qty')::numeric;
 if req is null or sku_id is null or n is null or n<=0 or n>1000000 or n<>round(n,3) or why='' or length(why)>220 then raise exception 'Проверьте количество и причину';end if;
 target:=case when p_action='transfer' then case when p_shop='gagarin' then 'minina' else 'gagarin' end else null end;
 if p_action='transfer' then
  -- Same ordering for both transfer directions; same locks as retail/online writes.
  perform pg_advisory_xact_lock(hashtextextended('perfume-pos:gagarin',0));
  perform pg_advisory_xact_lock(hashtextextended('perfume-pos:minina',0));
 else perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));end if;
 select * into previous from perfume_pos.stock_operations x where x.source_shop=p_shop and x.request_id=req;
 if found then
  if previous.action<>p_action or previous.request is distinct from p_data then raise exception 'Идентификатор уже использован для другой операции';end if;
  return previous.result||jsonb_build_object('duplicate',true);
 end if;
 select * into source_stock from perfume_pos.stock s where s.shop=p_shop and s.sku=sku_id;
 if not found or n>source_stock.qty or (source_stock.unit='pc' and n<>trunc(n)) then raise exception 'Недостаточно товара или некорректное количество';end if;
 if source_stock.qty is distinct from (p_data->>'expected_qty')::numeric then raise exception 'Остаток изменился, обновите склад';end if;
 if source_stock.unit='ml' then
  select r.cost_per_ml into c from perfume_pos.recipes r where r.sku=sku_id order by r.version desc limit 1;
 else c:=source_stock.avg_cost;end if;
 source_balance:=source_stock.qty-n;
 update perfume_pos.stock s set qty=source_balance,updated_at=now() where s.shop=p_shop and s.sku=sku_id;
 insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,request_id)
 values(p_shop,sku_id,actor_id,case when p_action='transfer' then 'transfer_out' else 'writeoff' end,-n,source_balance,c,
 case when p_action='transfer' then 'Перемещение в '||target||': '||why else 'Списание: '||why end,req);
 if p_action='transfer' then
  insert into perfume_pos.stock(shop,sku,name,unit,kind,qty,avg_cost)
   values(target,sku_id,source_stock.name,source_stock.unit,source_stock.kind,0,0) on conflict do nothing;
  select * into dest_stock from perfume_pos.stock s where s.shop=target and s.sku=sku_id;
  if dest_stock.unit<>source_stock.unit or dest_stock.kind<>source_stock.kind then raise exception 'Несовместимые единицы учёта';end if;
  dest_balance:=dest_stock.qty+n;
  if source_stock.unit='pc' then target_cost:=round((dest_stock.qty*dest_stock.avg_cost+n*source_stock.avg_cost)/dest_balance,6);else target_cost:=0;end if;
  update perfume_pos.stock s set qty=dest_balance,avg_cost=target_cost,updated_at=now() where s.shop=target and s.sku=sku_id;
  insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,request_id)
   values(target,sku_id,actor_id,'transfer_in',n,dest_balance,c,'Перемещение из '||p_shop||': '||why,req);
 end if;
 result:=jsonb_build_object('saved',true,'source_balance',source_balance,'destination',target,'destination_balance',dest_balance,'unit_cost',c);
 insert into perfume_pos.stock_operations(source_shop,request_id,action,sku,qty,destination_shop,actor,request,result)
 values(p_shop,req,p_action,sku_id,n,target,actor_id,p_data,result);
 return result;
end
$$;
revoke all on function public.perfume_pos_stock_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.perfume_pos_stock_v1(text,text,jsonb) to authenticated;
commit;