-- Preserve fractional alcohol volumes and cost; do not rewrite historical batches.
CREATE OR REPLACE FUNCTION public.perfume_pos_mix_receipt_v1(p_shop text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare actor_id uuid:=auth.uid(); req uuid; sku_id text; q numeric; w numeric; oil_ml numeric; oil_density numeric; alc_density numeric; conc numeric; oil_g numeric; alc_g numeric; alc_ml numeric; oil jsonb; spirit jsonb; op numeric; sp numeric; totalv numeric; per_ml numeric; rid uuid; prior perfume_pos.mixing_batches_v1%rowtype; a public.aroma_supplier_links_v1%rowtype; factoryv text; qualityv text; r jsonb;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop not in ('gagarin','minina') or p_shop is null then raise exception 'Invalid shop';end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 req:=(p_data->>'request_id')::uuid;sku_id:=p_data->>'sku';
 if req is null or sku_id is null then raise exception 'Не указан аромат';end if;
 select * into prior from perfume_pos.mixing_batches_v1 x where x.shop=p_shop and x.request_id=req;
 if found then if prior.request is distinct from p_data then raise exception 'Запрос уже использован';end if;return jsonb_build_object('saved',true,'duplicate',true,'cost_per_ml',prior.cost_per_ml,'total_cost',prior.total_cost);end if;
 if exists(select 1 from perfume_pos.movements m where m.shop=p_shop and m.request_id=req) then raise exception 'Запрос уже использован';end if;
 if not exists(select 1 from public.products p where p.id::text=sku_id and p.is_active and lower(trim(coalesce(p.category,'')))<>'подарочная упаковка') then raise exception 'Аромат недоступен';end if;
 q:=(p_data->>'qty')::numeric;w:=(p_data->>'weight')::numeric;oil_ml:=(p_data->>'oil_ml')::numeric;oil_density:=(p_data->>'oil_density')::numeric;alc_density:=(p_data->>'alcohol_density')::numeric;conc:=(p_data->>'concentration')::numeric;
 if q is null or q<=0 or q>1000000 or q<>round(q,3) or w is null or w<=0 or w>1000000 or oil_ml is null or oil_ml<=0 or oil_ml>1000000 or oil_density is null or oil_density<=0 or oil_density>5 or alc_density is null or alc_density<=0 or alc_density>5 or conc is null or conc<=0 or conc>100 then raise exception 'Некорректные параметры смеси';end if;
 oil:=p_data->'oil_quote';spirit:=jsonb_build_object('title','Парфюмерная основа','code','AC-0441','url','https://aroma-euro.ru/aksessuary/voda-parfyumernaya-1-ml/','rule','fixed_purchase_price','unit','ml','price',2.50,'source','agreed_purchase_price');
 if oil is null or oil->>'unit' is distinct from 'g' then raise exception 'Укажите цену масла за грамм';end if;
 if oil->>'rule'='manual' then
  factoryv:=trim(coalesce(oil->>'factory',''));qualityv:=trim(coalesce(oil->>'quality',''));
  if factoryv='' or qualityv='' or length(factoryv)>100 or length(qualityv)>150 then raise exception 'Выберите фабрику и качество';end if;
  oil:=jsonb_build_object('rule','manual','source','manual_unverified','unit','g','price',oil->'price','factory',factoryv,'quality',qualityv,'entered_at',now());
 else
  select * into a from public.aroma_supplier_links_v1 x where x.shop=p_shop and x.sku=sku_id and x.kind='oil';if not found then raise exception 'Привяжите карточку масла';end if;
  if oil->>'url' is distinct from a.url or oil->>'code' is distinct from a.article or oil->>'rule' is distinct from 'base' then raise exception 'Не подтверждены карточки и тарифы';end if;
  if a.quote is null or a.quote->>'rule' is distinct from 'base' or a.quote->>'url' is distinct from a.url or a.quote->>'code' is distinct from a.article or a.quote->>'price' is null or (oil->>'price')::numeric is distinct from (a.quote->>'price')::numeric then raise exception 'Цена изменилась или не подтверждена. Обновите калькулятор';end if;
  oil:=a.quote;
  factoryv:=a.factory;qualityv:=a.quality;
 end if;
 op:=(oil->>'price')::numeric;sp:=2.50;
 if op is null or sp is null or op<=0 or op::text in ('NaN','Infinity','-Infinity') or sp<=0 or op>100000 or sp>100000 then raise exception 'Некорректная цена';end if;
 oil_g:=oil_ml*oil_density;alc_ml:=oil_ml*100/conc-oil_ml;alc_g:=alc_ml*alc_density;
 totalv:=round(oil_g*op+alc_ml*sp,2);per_ml:=round(totalv/q,6);
 oil:=oil||jsonb_build_object('factory',factoryv,'quality',qualityv);
 rid:=perfume_pos.set_shop_recipe_v1(p_shop,sku_id,q,per_ml,jsonb_build_object('kind','mix','request_id',req,'batch_cost_per_ml',per_ml,'oil',oil,'spirit',spirit,'concentration',conc,'actual_ml',q));
 r:=public.perfume_pos_v1(p_shop,'receipt',jsonb_build_object('sku',sku_id,'qty',q,'total_cost',0,'request_id',req,'reason','Смешивание · '||factoryv||' · '||qualityv||case when oil->>'rule'='manual' then ' · ручная цена' else ' · Aroma Euro' end));
 insert into perfume_pos.mixing_batches_v1(shop,request_id,sku,actor,actual_ml,actual_g,oil_ml,oil_g,alcohol_ml,alcohol_g,concentration,oil_quote,spirit_quote,total_cost,cost_per_ml,recipe_id,request) values(p_shop,req,sku_id,actor_id,q,w,oil_ml,oil_g,alc_ml,alc_g,conc,oil,spirit,totalv,per_ml,rid,p_data);
 return jsonb_build_object('saved',true,'cost_per_ml',per_ml,'total_cost',totalv);
end $function$
;
