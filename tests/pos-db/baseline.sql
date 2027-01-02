CREATE SCHEMA perfume_pos; CREATE SCHEMA auth; CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
SET check_function_bodies=off;
CREATE TABLE perfume_pos.accounting_reset_v1 (shop text NOT NULL, reset_at timestamp with time zone NOT NULL, archive jsonb NOT NULL);
CREATE TABLE perfume_pos.audit_changes (id bigint GENERATED ALWAYS AS IDENTITY NOT NULL, shop text NOT NULL, created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL, actor uuid, kind text NOT NULL, subject text NOT NULL, before_data jsonb, after_data jsonb NOT NULL);
CREATE TABLE perfume_pos.cash_movements (id uuid DEFAULT gen_random_uuid() NOT NULL, shop text NOT NULL, shift_id uuid NOT NULL, request_id uuid NOT NULL, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, delta numeric(14,2) NOT NULL, reason text NOT NULL, withdrawal_category text, already_accounted boolean DEFAULT false NOT NULL);
CREATE TABLE perfume_pos.day_corrections (id uuid DEFAULT gen_random_uuid() NOT NULL, shop text NOT NULL, day date NOT NULL, kind text NOT NULL, target_id uuid NOT NULL, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, request_id uuid NOT NULL, reason text NOT NULL, before_data jsonb NOT NULL, after_data jsonb NOT NULL, request jsonb NOT NULL);
CREATE TABLE perfume_pos.expenses (id uuid DEFAULT gen_random_uuid() NOT NULL, shop text NOT NULL, shift_id uuid, request_id uuid NOT NULL, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, payment text NOT NULL, category text NOT NULL, amount numeric(14,2) NOT NULL, reason text NOT NULL, request jsonb NOT NULL);
CREATE TABLE perfume_pos.inventory_sessions (shop text NOT NULL, id uuid NOT NULL, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, request jsonb NOT NULL, result jsonb NOT NULL);
CREATE TABLE perfume_pos.mixing_batches_v1 (shop text NOT NULL, request_id uuid NOT NULL, sku text NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, actor uuid NOT NULL, actual_ml numeric NOT NULL, actual_g numeric NOT NULL, oil_ml numeric NOT NULL, oil_g numeric NOT NULL, alcohol_ml numeric NOT NULL, alcohol_g numeric NOT NULL, concentration numeric NOT NULL, oil_quote jsonb NOT NULL, spirit_quote jsonb NOT NULL, total_cost numeric NOT NULL, cost_per_ml numeric NOT NULL, recipe_id uuid NOT NULL, request jsonb NOT NULL);
CREATE TABLE perfume_pos.movements (id bigint GENERATED ALWAYS AS IDENTITY NOT NULL, shop text NOT NULL, sku text NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, actor uuid NOT NULL, kind text NOT NULL, delta numeric(14,3) NOT NULL, balance numeric(14,3) NOT NULL, unit_cost numeric(16,6), reason text NOT NULL, sale_id uuid, request_id uuid, online_crm_id text);
CREATE TABLE perfume_pos.online_orders (shop text NOT NULL, crm_id text NOT NULL, order_no text NOT NULL, state text NOT NULL, amount numeric(14,2) NOT NULL, created_at timestamp with time zone, last_seen_at timestamp with time zone NOT NULL, completion_day date, confirmed_at timestamp with time zone, date_basis text, payment text, shift_id uuid, delivery_cost numeric(14,2), delivery_updated_at timestamp with time zone, receipt_seq bigint NOT NULL, receipt_no text GENERATED ALWAYS AS (('ИЗ'::text || lpad((receipt_seq)::text, GREATEST(6, length((receipt_seq)::text)), '0'::text))) STORED);
CREATE TABLE perfume_pos.online_stock (shop text NOT NULL, crm_id text NOT NULL, actor uuid NOT NULL, confirmed_at timestamp with time zone DEFAULT now() NOT NULL, posted_at timestamp with time zone, last_error text);
CREATE TABLE perfume_pos.online_stock_lines (shop text NOT NULL, crm_id text NOT NULL, sku text NOT NULL, name text NOT NULL, unit text NOT NULL, qty numeric(14,3) NOT NULL, unit_cost numeric(14,6), line_cost numeric(14,2), recipe_id uuid);
CREATE TABLE perfume_pos.receipt_counters (shop text NOT NULL, kind text NOT NULL, last_no bigint NOT NULL);
CREATE TABLE perfume_pos.recipes (id uuid DEFAULT gen_random_uuid() NOT NULL, sku text NOT NULL, version integer NOT NULL, components jsonb NOT NULL, source_reference text NOT NULL, cost_per_ml numeric(16,6) NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, shop text);
CREATE TABLE perfume_pos.refunds (id uuid DEFAULT gen_random_uuid() NOT NULL, shop text NOT NULL, shift_id uuid NOT NULL, sale_id uuid NOT NULL, request_id uuid NOT NULL, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, payment text NOT NULL, amount numeric(14,2) NOT NULL, restored_cost numeric(14,2) NOT NULL, restocked jsonb NOT NULL, reason text NOT NULL, request jsonb NOT NULL);
CREATE TABLE perfume_pos.reorder_settings (shop text NOT NULL, sku text NOT NULL, min_qty numeric NOT NULL, target_qty numeric NOT NULL, updated_at timestamp with time zone DEFAULT now() NOT NULL, actor uuid NOT NULL);
CREATE TABLE perfume_pos.sale_lines (sale_id uuid NOT NULL, sku text NOT NULL, name text NOT NULL, unit text NOT NULL, qty numeric(14,3) NOT NULL, unit_price numeric(16,6) NOT NULL, unit_cost numeric(16,6) NOT NULL, recipe_id uuid, line_total numeric(14,2) NOT NULL, line_cost numeric(14,2) NOT NULL);
CREATE TABLE perfume_pos.sales (id uuid DEFAULT gen_random_uuid() NOT NULL, request_id uuid NOT NULL, shop text NOT NULL, shift_id uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, actor uuid NOT NULL, payment text NOT NULL, total numeric(14,2) NOT NULL, cost numeric(14,2) NOT NULL, receipt_seq bigint NOT NULL, receipt_no text GENERATED ALWAYS AS (('РП'::text || lpad((receipt_seq)::text, GREATEST(6, length((receipt_seq)::text)), '0'::text))) STORED, at_cost boolean DEFAULT false NOT NULL, sale_comment text);
CREATE TABLE perfume_pos.shifts (id uuid DEFAULT gen_random_uuid() NOT NULL, shop text NOT NULL, opened_at timestamp with time zone DEFAULT now() NOT NULL, opened_by uuid NOT NULL, opening_cash numeric(14,2) NOT NULL, closed_at timestamp with time zone, closed_by uuid, closing_cash numeric(14,2), expected_cash numeric(14,2), close_report jsonb, operating_day date DEFAULT ((now() AT TIME ZONE 'Europe/Moscow'::text))::date NOT NULL);
CREATE TABLE perfume_pos.stock (shop text NOT NULL, sku text NOT NULL, name text NOT NULL, unit text NOT NULL, kind text NOT NULL, qty numeric(14,3) DEFAULT 0 NOT NULL, avg_cost numeric(16,6) DEFAULT 0 NOT NULL, updated_at timestamp with time zone DEFAULT now() NOT NULL);
CREATE TABLE perfume_pos.stock_operations (source_shop text NOT NULL, request_id uuid NOT NULL, action text NOT NULL, sku text NOT NULL, qty numeric(14,3) NOT NULL, destination_shop text, actor uuid NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, request jsonb NOT NULL, result jsonb NOT NULL);
CREATE TABLE public.aroma_supplier_links_v1 (shop text NOT NULL, sku text NOT NULL, kind text NOT NULL, url text NOT NULL, factory text DEFAULT ''::text NOT NULL, quality text DEFAULT ''::text NOT NULL, article text DEFAULT ''::text NOT NULL, title text DEFAULT ''::text NOT NULL, quote jsonb, updated_at timestamp with time zone DEFAULT now() NOT NULL);
CREATE TABLE public.pos_procurement_piece_articles_v1 (shop text NOT NULL, sku text NOT NULL, article text NOT NULL, updated_at timestamp with time zone DEFAULT now() NOT NULL);
CREATE TABLE public.product_shop_settings (shop text NOT NULL, product_id uuid NOT NULL, hit boolean DEFAULT false NOT NULL, sale boolean DEFAULT false NOT NULL, week_slot smallint, updated_at timestamp with time zone DEFAULT now() NOT NULL, is_new boolean DEFAULT false NOT NULL);
CREATE TABLE public.products (id uuid DEFAULT gen_random_uuid() NOT NULL, name text NOT NULL, category text DEFAULT 'Без категории'::text NOT NULL, description text DEFAULT ''::text NOT NULL, price_per_ml numeric(10,2) DEFAULT 0 NOT NULL, is_active boolean DEFAULT true NOT NULL, sort_order integer DEFAULT 0 NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, updated_at timestamp with time zone DEFAULT now() NOT NULL, week_slot smallint, name_ru text DEFAULT ''::text NOT NULL, search_aliases text DEFAULT ''::text NOT NULL);
ALTER TABLE perfume_pos.accounting_reset_v1 ADD CONSTRAINT accounting_reset_v1_pkey PRIMARY KEY (shop);
ALTER TABLE perfume_pos.accounting_reset_v1 ADD CONSTRAINT accounting_reset_v1_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.audit_changes ADD CONSTRAINT audit_changes_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.audit_changes ADD CONSTRAINT audit_changes_kind_check CHECK ((kind = ANY (ARRAY['order_change'::text, 'reorder_change'::text])));
ALTER TABLE perfume_pos.audit_changes ADD CONSTRAINT audit_changes_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT pos_withdrawal_category_check CHECK ((((delta > (0)::numeric) AND (withdrawal_category IS NULL) AND (NOT already_accounted)) OR ((delta < (0)::numeric) AND (withdrawal_category IS NOT NULL) AND (withdrawal_category = ANY (ARRAY['rent'::text, 'salary'::text, 'store'::text, 'marketing'::text, 'collection'::text, 'purchase'::text])) AND ((NOT already_accounted) OR (withdrawal_category = 'store'::text))))) NOT VALID;
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT pos_cash_comment_check CHECK ((length(TRIM(BOTH FROM reason)) > 0)) NOT VALID;
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_reason_check CHECK (((length(reason) >= 1) AND (length(reason) <= 220)));
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_delta_check CHECK ((delta <> (0)::numeric));
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.day_corrections ADD CONSTRAINT day_corrections_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.day_corrections ADD CONSTRAINT day_corrections_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.day_corrections ADD CONSTRAINT day_corrections_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_payment_check CHECK ((payment = ANY (ARRAY['cash'::text, 'card'::text, 'sbp'::text, 'bank'::text])));
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_category_check CHECK ((category = ANY (ARRAY['rent'::text, 'salary'::text, 'marketing'::text, 'utilities'::text, 'supplies'::text, 'other'::text])));
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_amount_check CHECK ((amount > (0)::numeric));
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_reason_check CHECK (((length(reason) >= 1) AND (length(reason) <= 220)));
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.inventory_sessions ADD CONSTRAINT inventory_sessions_pkey PRIMARY KEY (shop, id);
ALTER TABLE perfume_pos.inventory_sessions ADD CONSTRAINT inventory_sessions_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.mixing_batches_v1 ADD CONSTRAINT mixing_batches_v1_pkey PRIMARY KEY (shop, request_id);
ALTER TABLE perfume_pos.mixing_batches_v1 ADD CONSTRAINT mixing_batches_v1_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_kind_check CHECK ((kind = ANY (ARRAY['receipt'::text, 'count'::text, 'sale'::text, 'writeoff'::text, 'transfer_out'::text, 'transfer_in'::text, 'refund'::text, 'online_sale'::text])));
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_balance_check CHECK ((balance >= (0)::numeric));
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_order_no_check CHECK ((length(order_no) <= 100));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_state_check CHECK ((state = ANY (ARRAY['new'::text, 'confirmed'::text, 'assembling'::text, 'ready'::text, 'sent'::text, 'done'::text, 'cancelled'::text])));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_amount_check CHECK (((amount >= (0)::numeric) AND (amount <= (100000000)::numeric)));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_date_basis_check CHECK ((date_basis = ANY (ARRAY['confirmed'::text, 'observed_day'::text, 'created_day'::text])));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_check CHECK (((completion_day IS NULL) = (date_basis IS NULL)));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT pos_online_receipt_seq_positive CHECK ((receipt_seq > 0));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT pos_online_receipt_seq_unique UNIQUE (shop, receipt_seq);
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_delivery_cost_check CHECK (((delivery_cost >= (0)::numeric) AND (delivery_cost <= (100000000)::numeric)));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_payment_check CHECK ((payment = ANY (ARRAY['cash'::text, 'sbp'::text])));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_pkey PRIMARY KEY (shop, crm_id);
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_check1 CHECK (((state = 'done'::text) OR ((completion_day IS NULL) AND (confirmed_at IS NULL))));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_crm_id_check CHECK (((length(crm_id) >= 1) AND (length(crm_id) <= 128)));
ALTER TABLE perfume_pos.online_stock ADD CONSTRAINT online_stock_pkey PRIMARY KEY (shop, crm_id);
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_qty_check CHECK ((qty > (0)::numeric));
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_unit_cost_check CHECK (((unit_cost IS NULL) OR (unit_cost >= (0)::numeric)));
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_check CHECK (((unit <> 'pc'::text) OR (qty = trunc(qty))));
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_line_cost_check CHECK (((line_cost IS NULL) OR (line_cost >= (0)::numeric)));
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_unit_check CHECK ((unit = ANY (ARRAY['ml'::text, 'pc'::text])));
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_pkey PRIMARY KEY (shop, crm_id, sku);
ALTER TABLE perfume_pos.receipt_counters ADD CONSTRAINT receipt_counters_kind_check CHECK ((kind = ANY (ARRAY['retail'::text, 'online'::text])));
ALTER TABLE perfume_pos.receipt_counters ADD CONSTRAINT receipt_counters_last_no_check CHECK ((last_no >= 0));
ALTER TABLE perfume_pos.receipt_counters ADD CONSTRAINT receipt_counters_pkey PRIMARY KEY (shop, kind);
ALTER TABLE perfume_pos.receipt_counters ADD CONSTRAINT receipt_counters_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_sku_version_key UNIQUE (sku, version);
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_version_check CHECK ((version > 0));
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_components_check CHECK (((jsonb_typeof(components) = 'array'::text) AND (jsonb_array_length(components) > 0)));
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_cost_per_ml_check CHECK ((cost_per_ml > (0)::numeric));
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.recipes ADD CONSTRAINT recipes_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_payment_check CHECK ((payment = ANY (ARRAY['cash'::text, 'card'::text, 'sbp'::text])));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_amount_check CHECK ((amount >= (0)::numeric));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_restored_cost_check CHECK ((restored_cost >= (0)::numeric));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_reason_check CHECK (((length(reason) >= 1) AND (length(reason) <= 220)));
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_sale_id_key UNIQUE (sale_id);
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.reorder_settings ADD CONSTRAINT reorder_settings_min_qty_check CHECK (((min_qty >= (0)::numeric) AND (min_qty <= (1000000)::numeric)));
ALTER TABLE perfume_pos.reorder_settings ADD CONSTRAINT reorder_settings_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.reorder_settings ADD CONSTRAINT reorder_settings_check CHECK (((target_qty >= min_qty) AND (target_qty <= (1000000)::numeric)));
ALTER TABLE perfume_pos.reorder_settings ADD CONSTRAINT reorder_settings_pkey PRIMARY KEY (shop, sku);
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_unit_cost_check CHECK ((unit_cost >= (0)::numeric));
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_qty_check CHECK ((qty > (0)::numeric));
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_unit_check CHECK ((unit = ANY (ARRAY['ml'::text, 'pc'::text])));
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_pkey PRIMARY KEY (sale_id, sku);
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_unit_price_check CHECK ((unit_price >= (0)::numeric));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT pos_sales_receipt_seq_positive CHECK ((receipt_seq > 0));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_payment_check CHECK ((payment = ANY (ARRAY['cash'::text, 'card'::text, 'sbp'::text])));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT pos_cost_sale_comment CHECK (((NOT at_cost) OR ((sale_comment IS NOT NULL) AND ((length(TRIM(BOTH FROM sale_comment)) >= 1) AND (length(TRIM(BOTH FROM sale_comment)) <= 220)) AND (total = cost))));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_shop_request_id_key UNIQUE (shop, request_id);
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_cost_check CHECK ((cost >= (0)::numeric));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_total_check CHECK ((total >= (0)::numeric));
ALTER TABLE perfume_pos.sales ADD CONSTRAINT pos_sales_receipt_seq_unique UNIQUE (shop, receipt_seq);
ALTER TABLE perfume_pos.shifts ADD CONSTRAINT shifts_opening_cash_check CHECK ((opening_cash >= (0)::numeric));
ALTER TABLE perfume_pos.shifts ADD CONSTRAINT shifts_pkey PRIMARY KEY (id);
ALTER TABLE perfume_pos.shifts ADD CONSTRAINT shifts_closing_cash_check CHECK ((closing_cash >= (0)::numeric));
ALTER TABLE perfume_pos.shifts ADD CONSTRAINT shifts_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_avg_cost_check CHECK ((avg_cost >= (0)::numeric));
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_pkey PRIMARY KEY (shop, sku);
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_kind_check CHECK ((kind = ANY (ARRAY['catalog'::text, 'bottle'::text])));
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_unit_check CHECK ((unit = ANY (ARRAY['ml'::text, 'pc'::text])));
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.stock ADD CONSTRAINT stock_qty_check CHECK ((qty >= (0)::numeric));
ALTER TABLE perfume_pos.stock_operations ADD CONSTRAINT stock_operations_qty_check CHECK ((qty > (0)::numeric));
ALTER TABLE perfume_pos.stock_operations ADD CONSTRAINT stock_operations_action_check CHECK ((action = ANY (ARRAY['writeoff'::text, 'transfer'::text])));
ALTER TABLE perfume_pos.stock_operations ADD CONSTRAINT stock_operations_destination_shop_check CHECK ((destination_shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE perfume_pos.stock_operations ADD CONSTRAINT stock_operations_pkey PRIMARY KEY (source_shop, request_id);
ALTER TABLE perfume_pos.stock_operations ADD CONSTRAINT stock_operations_source_shop_check CHECK ((source_shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE public.aroma_supplier_links_v1 ADD CONSTRAINT aroma_supplier_links_v1_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE public.aroma_supplier_links_v1 ADD CONSTRAINT aroma_supplier_links_v1_url_check CHECK (((url ~ '^https://aroma-euro[.]ru/'::text) AND (length(url) <= 1000)));
ALTER TABLE public.aroma_supplier_links_v1 ADD CONSTRAINT aroma_supplier_links_v1_check CHECK ((((kind = 'spirit'::text) AND (sku = '__spirit__'::text)) OR ((kind = 'oil'::text) AND (sku <> '__spirit__'::text) AND (url ~ '^https://aroma-euro[.]ru/perfume/[^/?#]+/?$'::text) AND (length(TRIM(BOTH FROM factory)) > 0) AND (length(TRIM(BOTH FROM quality)) > 0) AND (length(TRIM(BOTH FROM article)) > 0))));
ALTER TABLE public.aroma_supplier_links_v1 ADD CONSTRAINT aroma_supplier_links_v1_pkey PRIMARY KEY (shop, sku);
ALTER TABLE public.aroma_supplier_links_v1 ADD CONSTRAINT aroma_supplier_links_v1_kind_check CHECK ((kind = ANY (ARRAY['oil'::text, 'spirit'::text])));
ALTER TABLE public.pos_procurement_piece_articles_v1 ADD CONSTRAINT pos_procurement_piece_articles_v1_article_check CHECK (((length(TRIM(BOTH FROM article)) >= 1) AND (length(TRIM(BOTH FROM article)) <= 120)));
ALTER TABLE public.pos_procurement_piece_articles_v1 ADD CONSTRAINT pos_procurement_piece_articles_v1_pkey PRIMARY KEY (shop, sku);
ALTER TABLE public.pos_procurement_piece_articles_v1 ADD CONSTRAINT pos_procurement_piece_articles_v1_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE public.pos_procurement_piece_articles_v1 ADD CONSTRAINT pos_procurement_piece_articles_v1_sku_check CHECK (((length(sku) >= 1) AND (length(sku) <= 200)));
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_check CHECK (((week_slot IS NULL) OR (NOT hit)));
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_shop_check CHECK ((shop = ANY (ARRAY['gagarin'::text, 'minina'::text])));
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_week_slot_check CHECK (((week_slot >= 1) AND (week_slot <= 3)));
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_pkey PRIMARY KEY (shop, product_id);
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_shop_week_slot_key UNIQUE (shop, week_slot);
ALTER TABLE public.products ADD CONSTRAINT products_price_per_ml_check CHECK ((price_per_ml >= (0)::numeric));
ALTER TABLE public.products ADD CONSTRAINT products_pkey PRIMARY KEY (id);
ALTER TABLE public.products ADD CONSTRAINT product_week_valid CHECK (((week_slot IS NULL) OR (((week_slot >= 1) AND (week_slot <= 3)) AND (is_active IS TRUE) AND (lower(btrim(category)) <> 'подарочная упаковка'::text))));
ALTER TABLE perfume_pos.cash_movements ADD CONSTRAINT cash_movements_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES perfume_pos.shifts(id);
ALTER TABLE perfume_pos.expenses ADD CONSTRAINT expenses_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES perfume_pos.shifts(id);
ALTER TABLE perfume_pos.mixing_batches_v1 ADD CONSTRAINT mixing_batches_v1_recipe_id_fkey FOREIGN KEY (recipe_id) REFERENCES perfume_pos.recipes(id);
ALTER TABLE perfume_pos.movements ADD CONSTRAINT pos_online_move_order_fk FOREIGN KEY (shop, online_crm_id) REFERENCES perfume_pos.online_orders(shop, crm_id);
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES perfume_pos.sales(id);
ALTER TABLE perfume_pos.movements ADD CONSTRAINT movements_shop_sku_fkey FOREIGN KEY (shop, sku) REFERENCES perfume_pos.stock(shop, sku);
ALTER TABLE perfume_pos.online_orders ADD CONSTRAINT online_orders_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES perfume_pos.shifts(id);
ALTER TABLE perfume_pos.online_stock ADD CONSTRAINT online_stock_shop_crm_id_fkey FOREIGN KEY (shop, crm_id) REFERENCES perfume_pos.online_orders(shop, crm_id);
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_recipe_id_fkey FOREIGN KEY (recipe_id) REFERENCES perfume_pos.recipes(id);
ALTER TABLE perfume_pos.online_stock_lines ADD CONSTRAINT online_stock_lines_shop_crm_id_fkey FOREIGN KEY (shop, crm_id) REFERENCES perfume_pos.online_stock(shop, crm_id);
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES perfume_pos.shifts(id);
ALTER TABLE perfume_pos.refunds ADD CONSTRAINT refunds_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES perfume_pos.sales(id);
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES perfume_pos.sales(id);
ALTER TABLE perfume_pos.sale_lines ADD CONSTRAINT sale_lines_recipe_id_fkey FOREIGN KEY (recipe_id) REFERENCES perfume_pos.recipes(id);
ALTER TABLE perfume_pos.sales ADD CONSTRAINT sales_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES perfume_pos.shifts(id);
ALTER TABLE public.product_shop_settings ADD CONSTRAINT product_shop_settings_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE;
CREATE INDEX audit_changes_shop_date_idx ON perfume_pos.audit_changes USING btree (shop, created_at DESC, id DESC);
CREATE INDEX pos_cash_shift ON perfume_pos.cash_movements USING btree (shift_id);
CREATE INDEX pos_day_corrections_day ON perfume_pos.day_corrections USING btree (shop, day, created_at DESC);
CREATE INDEX pos_expense_day ON perfume_pos.expenses USING btree (shop, created_at);
CREATE INDEX pos_expense_shift ON perfume_pos.expenses USING btree (shift_id);
CREATE UNIQUE INDEX pos_online_move_once ON perfume_pos.movements USING btree (shop, online_crm_id, sku) WHERE (kind = 'online_sale'::text);
CREATE INDEX pos_online_shift ON perfume_pos.online_orders USING btree (shift_id) WHERE (shift_id IS NOT NULL);
CREATE INDEX pos_online_completed_day ON perfume_pos.online_orders USING btree (shop, completion_day) WHERE (state = 'done'::text);
CREATE INDEX pos_recipe_shop_sku ON perfume_pos.recipes USING btree (shop, sku, version DESC);
CREATE INDEX pos_refund_shift ON perfume_pos.refunds USING btree (shift_id);
CREATE INDEX pos_refund_day ON perfume_pos.refunds USING btree (shop, created_at);
CREATE INDEX pos_shifts_operating_day ON perfume_pos.shifts USING btree (shop, operating_day);
CREATE UNIQUE INDEX pos_one_open_shift ON perfume_pos.shifts USING btree (shop) WHERE (closed_at IS NULL);
CREATE INDEX products_active_idx ON public.products USING btree (is_active);
CREATE UNIQUE INDEX product_week_slot_unique ON public.products USING btree (week_slot) WHERE (week_slot IS NOT NULL);
CREATE INDEX products_category_idx ON public.products USING btree (category);
CREATE VIEW perfume_pos.expense_ledger AS  SELECT expenses.shop,
    expenses.shift_id,
    expenses.created_at,
    expenses.payment,
    expenses.category,
    expenses.amount
   FROM perfume_pos.expenses
UNION ALL
 SELECT cash_movements.shop,
    cash_movements.shift_id,
    cash_movements.created_at,
    'cash'::text AS payment,
    cash_movements.withdrawal_category AS category,
    - cash_movements.delta AS amount
   FROM perfume_pos.cash_movements
  WHERE cash_movements.delta < 0::numeric AND (cash_movements.withdrawal_category = ANY (ARRAY['rent'::text, 'salary'::text, 'store'::text, 'marketing'::text])) AND NOT cash_movements.already_accounted;
CREATE VIEW perfume_pos.retail_ledger AS  SELECT sales.shop,
    sales.shift_id,
    sales.created_at,
    sales.payment,
    sales.total,
    sales.cost,
    1 AS sale_count,
    0 AS refund_count,
    0::numeric AS refunded
   FROM perfume_pos.sales
UNION ALL
 SELECT refunds.shop,
    refunds.shift_id,
    refunds.created_at,
    refunds.payment,
    - refunds.amount AS total,
    - refunds.restored_cost AS cost,
    0 AS sale_count,
    1 AS refund_count,
    refunds.amount AS refunded
   FROM perfume_pos.refunds;
CREATE OR REPLACE FUNCTION perfume_pos.assign_receipt_number()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare k text; n bigint;
begin
 if tg_op='UPDATE' then
  if new.receipt_seq is distinct from old.receipt_seq or new.shop is distinct from old.shop then raise exception 'Номер чека неизменяем';end if;
  return new;
 end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||new.shop,0));
 if tg_table_name='online_orders' then
  k:='online';
  select x.receipt_seq into n from perfume_pos.online_orders x where x.shop=new.shop and x.crm_id=new.crm_id;
  if found then new.receipt_seq:=n;return new;end if;
 else k:='retail';end if;
 update perfume_pos.receipt_counters c set last_no=c.last_no+1 where c.shop=new.shop and c.kind=k returning c.last_no into n;
 if not found then raise exception 'Счётчик чеков не найден';end if;
 new.receipt_seq:=n;return new;
end $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.capture_audit_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare b jsonb; a jsonb; k text; subject_id text;
begin
 if tg_table_name='reorder_settings' then
  k:='reorder_change';subject_id:=new.sku;
  a:=jsonb_build_object('min_qty',new.min_qty,'target_qty',new.target_qty);
  if tg_op='UPDATE' then b:=jsonb_build_object('min_qty',old.min_qty,'target_qty',old.target_qty);end if;
 elsif tg_table_name='online_orders' then
  k:='order_change';subject_id:=new.crm_id;
  a:=jsonb_build_object('state',new.state,'payment',new.payment,'delivery_cost',new.delivery_cost,'amount',new.amount,'order_no',new.order_no);
  if tg_op='UPDATE' then b:=jsonb_build_object('state',old.state,'payment',old.payment,'delivery_cost',old.delivery_cost,'amount',old.amount,'order_no',old.order_no);end if;
 else raise exception 'Unexpected audit source';end if;
 if b is distinct from a then
  insert into perfume_pos.audit_changes(shop,actor,kind,subject,before_data,after_data) values(new.shop,auth.uid(),k,subject_id,b,a);
 end if;
 return new;
end $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.day_sale_snapshot(p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
 select to_jsonb(s)||jsonb_build_object('refunded',exists(select 1 from perfume_pos.refunds f where f.sale_id=s.id),'lines',coalesce((select jsonb_agg(to_jsonb(l) order by l.sku) from perfume_pos.sale_lines l where l.sale_id=s.id),'[]'::jsonb)) from perfume_pos.sales s where s.id=p_id
$function$
;

CREATE OR REPLACE FUNCTION perfume_pos.on_online_done()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
begin
 if new.state='done' and exists(select 1 from perfume_pos.online_stock x where x.shop=new.shop and x.crm_id=new.crm_id and x.posted_at is null) then
  begin
   perform perfume_pos.post_online_stock(new.shop,new.crm_id,false);
  exception when others then
   update perfume_pos.online_stock x set last_error=left(sqlerrm,500) where x.shop=new.shop and x.crm_id=new.crm_id;
  end;
 end if;
 return new;
end $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.post_online_stock(p_shop text, p_id text, p_check boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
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
    select * into rec from perfume_pos.recipes r where r.sku=l.sku and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;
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
end $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.recalc_day_shift(p_shop text, p_shift uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare sh perfume_pos.shifts%rowtype; expected numeric;snap jsonb;
begin
 if p_shift is null then return;end if;
 select * into sh from perfume_pos.shifts where id=p_shift and shop=p_shop;
 if not found then raise exception 'Смена не найдена';end if;
 select sh.opening_cash
 +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
 +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
 +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
 -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash') into expected;
 if expected<0 then raise exception 'После исправления наличные смены стали бы отрицательными';end if;
 if sh.closed_at is not null then
   select jsonb_build_object(
    'retail',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shift_id=sh.id),
    'online',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0),'delivery_cost',coalesce(sum(o.delivery_cost),0),'delivery_missing',count(*) filter(where o.delivery_cost is null)) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment is not null),
    'cash_in',(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta>0),
    'cash_out',(select coalesce(-sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0),
    'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expense_ledger e where e.shift_id=sh.id),
    'withdrawal_categories',coalesce((select jsonb_agg(to_jsonb(w)) from (select c.withdrawal_category as category,-sum(c.delta) as total from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0 group by c.withdrawal_category) w),'[]'::jsonb),
    'cash_expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash')
   ) into snap;
  update perfume_pos.shifts set expected_cash=expected,close_report=snap where id=sh.id and shop=p_shop;
 end if;
end $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.search_normalize(v text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select regexp_replace(translate(lower(normalize(coalesce(v,''),NFD)), 'ё','е'), '[^[:alnum:]]+', '', 'g') $function$
;

CREATE OR REPLACE FUNCTION perfume_pos.set_shop_recipe_v1(p_shop text, p_sku text, p_qty numeric, p_cost numeric, p_meta jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare q numeric; prior numeric; v int; result uuid; avg_price numeric;
begin
 if p_qty<=0 or p_cost is null or p_cost<=0 then raise exception 'Некорректная себестоимость';end if;
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos-recipe:'||p_sku,0));
 select coalesce(s.qty,0) into q from perfume_pos.stock s where s.shop=p_shop and s.sku=p_sku;
 q:=coalesce(q,0);
 select r.cost_per_ml into prior from perfume_pos.recipes r where r.sku=p_sku and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;
 if q>0 and prior is null then raise exception 'Сначала определите себестоимость существующего остатка';end if;
 avg_price:=round((q*coalesce(prior,0)+p_qty*p_cost)/(q+p_qty),6);
 select coalesce(max(r.version),0)+1 into v from perfume_pos.recipes r where r.sku=p_sku;
 insert into perfume_pos.recipes(sku,version,components,source_reference,cost_per_ml,shop) values(p_sku,v,jsonb_build_array(p_meta),'Aroma Euro / складской учёт',avg_price,p_shop) returning id into result;
 return result;
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_analytics_v1(p_shop text, p_from date, p_to date, p_channel text DEFAULT 'all'::text, p_include_own boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_assortment_v1(p_shop text, p_days integer DEFAULT 30)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare snap jsonb; a jsonb; retail jsonb; today date:=(now() at time zone 'Europe/Moscow')::date; start_day date; result jsonb;
begin
 snap:=public.perfume_pos_v1(p_shop,'state','{}'::jsonb);
 if p_days is null or p_days not in (30,60,90) then raise exception 'Invalid period';end if;
 start_day:=today-p_days;
 a:=public.perfume_pos_analytics_v1(p_shop,start_day,today-1,'all',false);
 retail:=public.perfume_pos_analytics_v1(p_shop,start_day,today-1,'retail',false);
 with movements as (
  select m.sku,m.kind,m.delta,m.balance,(m.created_at at time zone 'Europe/Moscow')::date as day,m.created_at,m.id
  from perfume_pos.movements m join perfume_pos.stock s on s.shop=m.shop and s.sku=m.sku and s.unit='ml' where m.shop=p_shop
 ), daily as (
  select distinct on (sku,day) sku,day,balance from movements order by sku,day,created_at desc,id desc
 ), facts as (
  select sku,min(day) first_day,max(day) filter(where kind in ('sale','online_sale') and delta<0) last_sale,
   greatest(0,coalesce(sum(-delta) filter(where kind in ('sale','online_sale','refund') and day>=start_day and day<today),0)) as net_out
  from movements group by sku
 ), sold as (select x->>'sku' sku,x from jsonb_array_elements(a->'items') x),
 retail_sold as (select x->>'sku' sku,x from jsonb_array_elements(retail->'items') x),
 stock as (select x->>'sku' sku,x from jsonb_array_elements(snap->'stock') x where x->>'unit'='ml'),
 skus as (select sku from stock union select sku from sold union select sku from retail_sold),
 observation as (
  select f.sku,count(*) filter(where b.balance is not null) observed_days,
   count(*) filter(where b.balance>0) stocked_days,avg(b.balance) avg_stock
  from facts f cross join lateral generate_series(greatest(start_day,f.first_day)::timestamp,(today-1)::timestamp,interval '1 day') g(day)
  left join lateral(select d.balance from daily d where d.sku=f.sku and d.day<=g.day::date order by d.day desc limit 1) b on true group by f.sku
 )
 select coalesce(jsonb_agg(jsonb_build_object('sku',k.sku,'name',coalesce(st.x->>'name',s.x->>'name',r.x->>'name',k.sku),
 'stock',(st.x->>'qty')::numeric,'unit_cost',(st.x->>'effective_unit_cost')::numeric,
 'ml',coalesce((s.x->>'ml')::numeric,0),'retail_ml',coalesce((s.x->>'retail_ml')::numeric,0),'online_ml',coalesce((s.x->>'online_ml')::numeric,0),
 'retail_revenue',coalesce((r.x->>'revenue')::numeric,0),'retail_profit',coalesce((r.x->>'profit')::numeric,0),
 'avg_stock',o.avg_stock,'observed_days',coalesce(o.observed_days,0),'stocked_days',coalesce(o.stocked_days,0),
 'net_out',coalesce(f.net_out,0),'last_sale',f.last_sale,'first_day',f.first_day,
 'days_since_sale',case when f.first_day is not null then greatest(0,today-coalesce(f.last_sale,f.first_day)) end)), '[]'::jsonb)
 into result from skus k left join stock st using(sku) left join sold s using(sku) left join retail_sold r using(sku) left join facts f using(sku) left join observation o using(sku);
 return jsonb_build_object('items',result,'from',start_day,'to',today-1,'as_of',today,'days',p_days,'pending_online',a->'pending_online');
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_day_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare
 actor_id uuid:=auth.uid(); d date; lo timestamptz; hi timestamptz; idv uuid; req uuid; why text; desc_text text; b jsonb; a jsonb; shid uuid; kindv text; p text; amt numeric; cat text; acc boolean; oldc perfume_pos.cash_movements%rowtype; olde perfume_pos.expenses%rowtype; olds perfume_pos.sales%rowtype; oldsh perfume_pos.shifts%rowtype; oldreq perfume_pos.day_corrections%rowtype; prices jsonb; item jsonb; ln perfume_pos.sale_lines%rowtype; price numeric; totalv numeric; opening numeric; closing numeric;
begin
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501';end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop';end if;
 if p_action is null or p_action not in ('list','edit_sale','edit_cash','edit_expense','edit_shift') then raise exception 'Invalid action';end if;
 d:=(p_data->>'day')::date;
 if d is null or d<'2000-01-01'::date or d>(now() at time zone 'Europe/Moscow')::date then raise exception 'Некорректная дата';end if;
 lo:=d::timestamp at time zone 'Europe/Moscow';hi:=(d+1)::timestamp at time zone 'Europe/Moscow';
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 if p_action='list' then
 return jsonb_build_object('day',d,
 'sales',coalesce((select jsonb_agg(z.snap||jsonb_build_object('version',md5(z.snap::text)) order by z.created_at) from (select s.created_at,perfume_pos.day_sale_snapshot(s.id) snap from perfume_pos.sales s where s.shop=p_shop and s.created_at>=lo and s.created_at<hi) z),'[]'::jsonb),
 'cash',coalesce((select jsonb_agg(to_jsonb(c)||jsonb_build_object('version',md5(to_jsonb(c)::text)) order by c.created_at) from perfume_pos.cash_movements c where c.shop=p_shop and c.created_at>=lo and c.created_at<hi),'[]'::jsonb),
 'expenses',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('version',md5(to_jsonb(e)::text)) order by e.created_at) from perfume_pos.expenses e where e.shop=p_shop and e.created_at>=lo and e.created_at<hi),'[]'::jsonb),
 'shifts',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('version',md5(to_jsonb(s)::text)) order by s.opened_at) from perfume_pos.shifts s where s.shop=p_shop and s.operating_day=d),'[]'::jsonb),
 'refunds',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'sale_id',f.sale_id,'amount',f.amount,'payment',f.payment,'reason',f.reason,'created_at',f.created_at) order by f.created_at) from perfume_pos.refunds f where f.shop=p_shop and f.created_at>=lo and f.created_at<hi),'[]'::jsonb),
 'online',coalesce((select jsonb_agg(jsonb_build_object('id',o.crm_id,'receipt_no',o.receipt_no,'amount',o.amount,'payment',o.payment) order by o.created_at) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day=d),'[]'::jsonb),
 'corrections',coalesce((select jsonb_agg(jsonb_build_object('kind',c.kind,'target_id',c.target_id,'created_at',c.created_at,'reason',c.reason) order by c.created_at desc) from perfume_pos.day_corrections c where c.shop=p_shop and c.day=d),'[]'::jsonb));
 end if;
 idv:=(p_data->>'id')::uuid;req:=(p_data->>'request_id')::uuid;why:=trim(coalesce(p_data->>'correction_reason',''));
 if idv is null or req is null or why='' or length(why)>220 then raise exception 'Укажите причину исправления';end if;
 select * into oldreq from perfume_pos.day_corrections c where c.shop=p_shop and c.request_id=req;
 if found then
  if oldreq.request is distinct from p_data or oldreq.kind is distinct from p_action then raise exception 'Идентификатор уже использован';end if;
  return jsonb_build_object('saved',true,'duplicate',true);
 end if;
 if p_action='edit_sale' then
  select * into olds from perfume_pos.sales s where s.id=idv and s.shop=p_shop and s.created_at>=lo and s.created_at<hi;
  if not found then raise exception 'Чек не найден в выбранном дне';end if;
  b:=perfume_pos.day_sale_snapshot(idv);shid:=olds.shift_id;
  if (b->>'refunded')::boolean then raise exception 'Возвращённый чек нельзя исправлять отдельно от возврата';end if;
 elsif p_action='edit_cash' then
  select * into oldc from perfume_pos.cash_movements c where c.id=idv and c.shop=p_shop and c.created_at>=lo and c.created_at<hi;
  if not found then raise exception 'Операция не найдена';end if;b:=to_jsonb(oldc);shid:=oldc.shift_id;
 elsif p_action='edit_expense' then
  select * into olde from perfume_pos.expenses e where e.id=idv and e.shop=p_shop and e.created_at>=lo and e.created_at<hi;
  if not found then raise exception 'Расход не найден';end if;b:=to_jsonb(olde);shid:=olde.shift_id;
 else
  select * into oldsh from perfume_pos.shifts s where s.id=idv and s.shop=p_shop and s.operating_day=d;
  if not found then raise exception 'Смена не найдена';end if;b:=to_jsonb(oldsh);shid:=oldsh.id;
 end if;
 if p_data->>'version' is distinct from md5(b::text) then raise exception 'Операция изменилась. Обновите день и повторите';end if;
 if p_action='edit_sale' then
  p:=p_data->>'payment';prices:=p_data->'prices';
  if p is null or p not in ('cash','sbp') or prices is null or jsonb_typeof(prices)<>'array' then raise exception 'Проверьте оплату и позиции';end if;
  if jsonb_array_length(prices)<>(select count(*) from perfume_pos.sale_lines l where l.sale_id=idv) or jsonb_array_length(prices)<>(select count(distinct x->>'sku') from jsonb_array_elements(prices)x) then raise exception 'Состав чека изменился';end if;
  for item in select value from jsonb_array_elements(prices) loop
   select * into ln from perfume_pos.sale_lines l where l.sale_id=idv and l.sku=item->>'sku';
   if not found then raise exception 'Позиция не найдена';end if;
   price:=(item->>'price')::numeric;
   if price is null or price<0 or price>1000000 or (not olds.at_cost and price<>round(price,2)) or (olds.at_cost and price is distinct from ln.unit_price) or (not olds.at_cost and ln.sku like 'bottle:%' and price<>0) then raise exception 'Некорректная цена позиции';end if;
   update perfume_pos.sale_lines l set unit_price=price,line_total=round(l.qty*price,2) where l.sale_id=idv and l.sku=ln.sku;
  end loop;
  select coalesce(sum(l.line_total),0) into totalv from perfume_pos.sale_lines l where l.sale_id=idv;
  update perfume_pos.sales set payment=p,total=totalv where id=idv and shop=p_shop;
  a:=perfume_pos.day_sale_snapshot(idv);
 elsif p_action in ('edit_cash','edit_expense') then
  amt:=(p_data->>'amount')::numeric;desc_text:=trim(coalesce(p_data->>'reason',''));cat:=p_data->>'category';
  if amt is null or amt<=0 or amt>100000000 or amt<>round(amt,2) or desc_text='' or length(desc_text)>220 then raise exception 'Укажите сумму и комментарий';end if;
  if p_action='edit_cash' then
   acc:=coalesce((p_data->>'already_accounted')::boolean,false);
   if oldc.delta<0 then
    if cat is null or cat not in ('rent','salary','store','marketing','collection','purchase') or (acc and cat<>'store') then raise exception 'Некорректная категория';end if;
   else cat:=null;acc:=false;end if;
   update perfume_pos.cash_movements set delta=case when oldc.delta<0 then -amt else amt end,reason=desc_text,withdrawal_category=cat,already_accounted=acc where id=idv and shop=p_shop returning * into oldc;
   a:=to_jsonb(oldc);
  else
   p:=p_data->>'payment';
   if p is null or p not in ('sbp','bank') or cat is null or cat not in ('rent','salary','marketing','utilities','supplies','other') then raise exception 'Проверьте способ оплаты и категорию';end if;
   update perfume_pos.expenses set amount=amt,payment=p,category=cat,reason=desc_text where id=idv and shop=p_shop returning * into olde;
   a:=to_jsonb(olde);
  end if;
 else
  opening:=(p_data->>'opening_cash')::numeric;closing:=(p_data->>'closing_cash')::numeric;
  if opening is null or opening<0 or opening>100000000 or opening<>round(opening,2) or (oldsh.closed_at is not null and (closing is null or closing<0 or closing>100000000 or closing<>round(closing,2))) or (oldsh.closed_at is null and closing is not null) then raise exception 'Некорректный остаток';end if;
  update perfume_pos.shifts set opening_cash=opening,closing_cash=closing where id=idv and shop=p_shop;
 end if;
 perform perfume_pos.recalc_day_shift(p_shop,shid);
 if p_action='edit_shift' then select to_jsonb(s) into a from perfume_pos.shifts s where s.id=idv and s.shop=p_shop;end if;
 insert into perfume_pos.day_corrections(shop,day,kind,target_id,actor,request_id,reason,before_data,after_data,request) values(p_shop,d,p_action,idv,actor_id,req,why,b,a,p_data);
 return jsonb_build_object('saved',true);
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_export_v1(p_shop text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare report jsonb; trend jsonb; analytics jsonb; sales jsonb; stock jsonb; movements jsonb;
begin
 report:=public.perfume_pos_report_v1(p_shop,p_from,p_to);
 trend:=public.perfume_pos_finance_trend_v1(p_shop,p_from,p_to);
 analytics:=public.perfume_pos_analytics_v1(p_shop,p_from,p_to,'all',true);
 select coalesce(jsonb_agg(to_jsonb(x) order by x.day,x.receipt,x.kind),'[]'::jsonb) into sales from (
 select (s.created_at at time zone 'Europe/Moscow')::date as day,s.receipt_no as receipt,'retail'::text as kind,s.payment,s.total as revenue,s.cost as cost,0::numeric as delivery,s.at_cost from perfume_pos.sales s where s.shop=p_shop and (s.created_at at time zone 'Europe/Moscow')::date between p_from and p_to
 union all select (f.created_at at time zone 'Europe/Moscow')::date,s.receipt_no,'refund',f.payment,-f.amount,-f.restored_cost,0,s.at_cost from perfume_pos.refunds f join perfume_pos.sales s on s.id=f.sale_id and s.shop=f.shop where f.shop=p_shop and (f.created_at at time zone 'Europe/Moscow')::date between p_from and p_to
 union all select o.completion_day,coalesce(o.receipt_no,o.order_no),'online',o.payment,o.amount,case when m.posted_at is not null and c.n>0 and not c.missing then c.cost end,o.delivery_cost,false from perfume_pos.online_orders o left join perfume_pos.online_stock m on m.shop=o.shop and m.crm_id=o.crm_id left join lateral (select count(*) as n,sum(l.line_cost) as cost,bool_or(l.line_cost is null) as missing from perfume_pos.online_stock_lines l where l.shop=o.shop and l.crm_id=o.crm_id) c on true where o.shop=p_shop and o.state='done' and o.completion_day between p_from and p_to
 ) x;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.name,x.sku),'[]'::jsonb) into stock from (select s.sku,s.name,s.unit,s.kind,s.qty,c.unit_cost as avg_cost,case when s.qty=0 then 0 else s.qty*c.unit_cost end as value from perfume_pos.stock s cross join lateral (select case when s.unit='ml' then (select r.cost_per_ml from perfume_pos.recipes r where r.sku=s.sku and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1) else s.avg_cost end as unit_cost) c where s.shop=p_shop) x;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.day,x.kind),'[]'::jsonb) into movements from (
 select (c.created_at at time zone 'Europe/Moscow')::date as day,case when c.delta>=0 then 'cash_in' else 'cash_out' end as kind,c.withdrawal_category as category,'cash'::text as payment,c.delta as amount,c.reason,c.already_accounted from perfume_pos.cash_movements c where c.shop=p_shop and (c.created_at at time zone 'Europe/Moscow')::date between p_from and p_to
 union all select (e.created_at at time zone 'Europe/Moscow')::date,'expense',e.category,e.payment,-e.amount,e.reason,null::boolean from perfume_pos.expenses e where e.shop=p_shop and (e.created_at at time zone 'Europe/Moscow')::date between p_from and p_to
 ) x;
 return jsonb_build_object('report',report,'trend',trend,'analytics',analytics,'sales',sales,'stock',stock,'movements',movements,'stock_at',clock_timestamp());
end $function$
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
 daily as (select d.day,coalesce(r.revenue,0) retail,coalesce(o.revenue,0) online,coalesce(r.revenue,0)+coalesce(o.revenue,0) revenue,coalesce(r.cost,0)+coalesce(o.cost,0) cost,coalesce(o.delivery,0) delivery,coalesce(e.amount,0) expenses,case when coalesce(o.incomplete,0)=0 then coalesce(r.revenue,0)+coalesce(o.revenue,0)-coalesce(r.cost,0)-coalesce(o.cost,0)-coalesce(o.delivery,0)-coalesce(e.amount,0) end result,5500 as fixed_expenses, case when coalesce(o.incomplete,0)=0 then coalesce(r.revenue,0)+coalesce(o.revenue,0)-coalesce(r.cost,0)-coalesce(o.cost,0)-coalesce(o.delivery,0)-5500 end as net_profit, coalesce(o.incomplete,0) incomplete from days d left join retail r using(day) left join online o using(day) left join expenses e using(day))
 select jsonb_agg(to_jsonb(d) order by day) into output from daily d;
 return output;
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_inventory_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare
 snapshot jsonb; req uuid; prior perfume_pos.inventory_sessions%rowtype;
 lines jsonb; item jsonb; st perfume_pos.stock%rowtype; sku_id text; expected numeric; actual numeric;
 reason text; c numeric; d numeric; nm text; un text; result jsonb; output jsonb:='[]';
 shortage numeric:=0; surplus numeric:=0; missing integer:=0; changed integer:=0; movement_id uuid;
begin
 -- Reuse the existing POS owner-only authorization and per-store transaction lock.
 snapshot:=public.perfume_pos_v1(p_shop,'state','{}'::jsonb);
 if p_action='history' then
  return coalesce((select jsonb_agg(x.result||jsonb_build_object('id',x.id,'created_at',x.created_at) order by x.created_at desc) from (select * from perfume_pos.inventory_sessions s where s.shop=p_shop order by s.created_at desc limit 30) x),'[]'::jsonb);
 end if;
 if p_action is distinct from 'commit' then raise exception 'Invalid inventory action';end if;
 req:=(p_data->>'request_id')::uuid;lines:=p_data->'lines';reason:=trim(coalesce(p_data->>'reason',''));
 if req is null or reason='' or length(reason)>180 or jsonb_typeof(lines) is distinct from 'array' then raise exception 'Проверьте состав и комментарий';end if;
 if jsonb_array_length(lines) not between 1 and 1000 or (select count(distinct x->>'sku') from jsonb_array_elements(lines) x)<>jsonb_array_length(lines) then raise exception 'Некорректный список позиций';end if;
 select * into prior from perfume_pos.inventory_sessions s where s.shop=p_shop and s.id=req;
 if found then
  if prior.request is distinct from p_data then raise exception 'Идентификатор уже использован';end if;
  return prior.result||jsonb_build_object('duplicate',true);
 end if;
 for item in select value from jsonb_array_elements(lines) order by value->>'sku' loop
  sku_id:=item->>'sku';expected:=(item->>'expected_qty')::numeric;actual:=(item->>'actual_qty')::numeric;
  if expected is null or actual is null or expected<0 or actual<0 or actual>1000000 or actual<>round(actual,3) then raise exception 'Некорректный остаток';end if;
  select * into st from perfume_pos.stock s where s.shop=p_shop and s.sku=sku_id;
  if coalesce(st.qty,0) is distinct from expected or st.updated_at is distinct from (item->>'expected_updated_at')::timestamptz then raise exception 'Остатки изменились: %, начните сверку заново',sku_id;end if;
  if sku_id in ('bottle:3','bottle:5','bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then nm:='Флакон '||split_part(sku_id,':',2)||' мл';un:='pc';
  else
   select p.name,case when lower(trim(p.category))='подарочная упаковка' then 'pc' else 'ml' end into nm,un from public.products p where p.id::text=sku_id;
   if not found then raise exception 'Товар не найден: %',sku_id;end if;
  end if;
  if un='pc' and actual<>trunc(actual) then raise exception 'Введите целое количество: %',nm;end if;
  if un='ml' then select r.cost_per_ml into c from perfume_pos.recipes r where r.sku=sku_id and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;else c:=st.avg_cost;end if;
  d:=actual-expected;
  if d<>0 then
   if un='pc' and expected=0 and actual>0 then raise exception 'Сначала оформите приход с закупочной стоимостью: %',nm;end if;
   if c is null then missing:=missing+1;elsif d<0 then shortage:=shortage+round(-d*c,2);else surplus:=surplus+round(d*c,2);end if;
   changed:=changed+1;
  end if;
  movement_id:=gen_random_uuid();
  perform public.perfume_pos_v1(p_shop,'count',jsonb_build_object('sku',sku_id,'qty',actual,'expected_qty',expected,'reason','Инвентаризация '||left(req::text,8)||': '||reason,'request_id',movement_id));
  output:=output||jsonb_build_array(jsonb_build_object('sku',sku_id,'name',nm,'unit',un,'expected',expected,'actual',actual,'delta',d,'unit_cost',c,'value',case when d=0 then 0 else round(d*c,2) end));
 end loop;
 result:=jsonb_build_object('saved',true,'count',jsonb_array_length(lines),'changed',changed,'shortage',shortage,'surplus',surplus,'missing_cost',missing,'reason',reason,'lines',output);
 insert into perfume_pos.inventory_sessions(shop,id,actor,request,result) values(p_shop,req,auth.uid(),p_data,result);
 return result;
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_journal_v1(p_shop text, p_from date, p_to date, p_category text DEFAULT 'all'::text, p_query text DEFAULT ''::text, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare result jsonb; start_at timestamptz; end_at timestamptz;
begin
 -- Reuse owner-only authorization and store validation without introducing a second access model.
 perform public.perfume_pos_v1(p_shop,'state','{}'::jsonb);
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>365 or p_category is null or p_category not in ('all','sales','cash','stock','shifts','orders','settings') or length(coalesce(p_query,''))>160 or (p_before_at is null)<>(p_before_id is null) then raise exception 'Invalid journal filter';end if;
 start_at:=p_from::timestamp at time zone 'Europe/Moscow';end_at:=(p_to+1)::timestamp at time zone 'Europe/Moscow';
 with matched_products as materialized (select id::text sku from public.products where perfume_pos.search_normalize(p_query)<>'' and strpos(perfume_pos.search_normalize(concat_ws(' ',name,name_ru,search_aliases)),perfume_pos.search_normalize(p_query))>0), events as (
 select 'sale:'||s.id as eid,s.created_at as at,s.actor,'sales'::text category,'sale'::text kind,coalesce(s.receipt_no,'Чек') subject,s.total amount,s.sale_comment reason,
 jsonb_build_object('payment',s.payment,'cost',s.cost,'at_cost',s.at_cost,'lines',(select coalesce(jsonb_agg(jsonb_build_object('name',l.name,'qty',l.qty,'unit',l.unit,'total',l.line_total) order by l.name),'[]') from perfume_pos.sale_lines l where l.sale_id=s.id)) detail
 from perfume_pos.sales s where s.shop=p_shop and s.created_at>=start_at and s.created_at<end_at
 union all
 select 'refund:'||f.id,f.created_at,f.actor,'sales','refund',coalesce(s.receipt_no,'Чек'),-f.amount,f.reason,jsonb_build_object('payment',f.payment,'restored_cost',f.restored_cost)
 from perfume_pos.refunds f join perfume_pos.sales s on s.id=f.sale_id and s.shop=f.shop where f.shop=p_shop and f.created_at>=start_at and f.created_at<end_at
 union all
 select 'cash:'||c.id,c.created_at,c.actor,'cash',case when c.delta>0 then 'cash_in' else 'cash_out' end,'Наличные',c.delta,c.reason,jsonb_build_object('withdrawal_category',c.withdrawal_category,'already_accounted',c.already_accounted)
 from perfume_pos.cash_movements c where c.shop=p_shop and c.created_at>=start_at and c.created_at<end_at
 union all
 select 'expense:'||e.id,e.created_at,e.actor,'cash','expense',e.category,-e.amount,e.reason,jsonb_build_object('payment',e.payment)
 from perfume_pos.expenses e where e.shop=p_shop and e.created_at>=start_at and e.created_at<end_at
 union all
 select 'shift_open:'||s.id,s.opened_at,s.opened_by,'shifts','shift_open','Кассовая смена',null::numeric,null::text,jsonb_build_object('opening_cash',s.opening_cash)
 from perfume_pos.shifts s where s.shop=p_shop and s.opened_at>=start_at and s.opened_at<end_at
 union all
 select 'shift_close:'||s.id,s.closed_at,s.closed_by,'shifts','shift_close','Кассовая смена',null::numeric,null::text,jsonb_build_object('expected_cash',s.expected_cash,'closing_cash',s.closing_cash,'difference',s.closing_cash-s.expected_cash)
 from perfume_pos.shifts s where s.shop=p_shop and s.closed_at>=start_at and s.closed_at<end_at
 union all
 select 'move:'||m.id,m.created_at,m.actor,'stock',m.kind,coalesce(s.name,m.sku),null::numeric,m.reason,
 jsonb_build_object('sku',m.sku,'unit',s.unit,'delta',m.delta,'before_qty',m.balance-m.delta,'after_qty',m.balance,'unit_cost',m.unit_cost,'sale_id',m.sale_id,'order_id',m.online_crm_id)
 from perfume_pos.movements m join perfume_pos.stock s on s.shop=m.shop and s.sku=m.sku where m.shop=p_shop and m.created_at>=start_at and m.created_at<end_at
 union all
 select 'inventory:'||i.id,i.created_at,i.actor,'stock','inventory','Инвентаризация',null::numeric,i.result->>'reason',i.result
 from perfume_pos.inventory_sessions i where i.shop=p_shop and i.created_at>=start_at and i.created_at<end_at
 union all
 select 'order_stock:'||m.crm_id,m.confirmed_at,m.actor,'orders','order_stock',coalesce(o.order_no,o.receipt_no,m.crm_id),null::numeric,null::text,jsonb_build_object('posted_at',m.posted_at)
 from perfume_pos.online_stock m join perfume_pos.online_orders o on o.shop=m.shop and o.crm_id=m.crm_id where m.shop=p_shop and m.confirmed_at>=start_at and m.confirmed_at<end_at
 union all
 select 'audit:'||a.id,a.created_at,a.actor,case when a.kind='order_change' then 'orders' else 'settings' end,a.kind,
 case when a.kind='order_change' then coalesce(a.after_data->>'order_no',a.subject) else coalesce((select s.name from perfume_pos.stock s where s.shop=a.shop and s.sku=a.subject),(select p.name from public.products p where p.id::text=a.subject),a.subject) end,
 null::numeric,null::text,jsonb_build_object('before',a.before_data,'after',a.after_data)
 from perfume_pos.audit_changes a where a.shop=p_shop and a.created_at>=start_at and a.created_at<end_at
 ), filtered as (
 select * from events e where (p_category='all' or e.category=p_category)
 and (coalesce(trim(p_query),'')='' or perfume_pos.search_normalize(concat_ws(' ',e.subject,e.reason,e.kind,e.detail::text)) like '%'||replace(replace(replace(perfume_pos.search_normalize(p_query),'!','!!'),'%','!%'),'_','!_')||'%' escape '!' or exists (select 1 from matched_products p where (e.kind='sale' and exists(select 1 from perfume_pos.sale_lines l where 'sale:'||l.sale_id=e.eid and l.sku=p.sku)) or (e.kind='refund' and exists(select 1 from perfume_pos.refunds f join perfume_pos.sale_lines l on l.sale_id=f.sale_id where f.shop=p_shop and 'refund:'||f.id=e.eid and l.sku=p.sku)) or e.detail->>'sku'=p.sku or (e.kind='inventory' and strpos(e.detail::text,p.sku)>0) or (e.category='orders' and exists(select 1 from perfume_pos.online_stock_lines l where l.shop=p_shop and l.sku=p.sku and ('order_stock:'||l.crm_id=e.eid or exists(select 1 from perfume_pos.audit_changes a where a.shop=p_shop and 'audit:'||a.id=e.eid and a.subject=l.crm_id)))) or (e.category='settings' and exists(select 1 from perfume_pos.audit_changes a where a.shop=p_shop and 'audit:'||a.id=e.eid and a.subject=p.sku))))
 and (p_before_at is null or (e.at,e.eid)<(p_before_at,p_before_id))
 order by e.at desc,e.eid desc limit 101
 ), page as (select * from filtered order by at desc,eid desc limit 100)
 select jsonb_build_object('items',coalesce((select jsonb_agg(to_jsonb(p) order by p.at desc,p.eid desc) from page p),'[]'::jsonb),'has_more',(select count(*)>100 from filtered)) into result;
 return result;
end $function$
;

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
 oil_g:=oil_ml*oil_density;alc_g:=floor((oil_ml*100/conc-oil_ml)*alc_density);alc_ml:=alc_g/alc_density;
 totalv:=round(oil_g*op+alc_ml*sp,2);per_ml:=round(totalv/q,6);
 oil:=oil||jsonb_build_object('factory',factoryv,'quality',qualityv);
 rid:=perfume_pos.set_shop_recipe_v1(p_shop,sku_id,q,per_ml,jsonb_build_object('kind','mix','request_id',req,'batch_cost_per_ml',per_ml,'oil',oil,'spirit',spirit,'concentration',conc,'actual_ml',q));
 r:=public.perfume_pos_v1(p_shop,'receipt',jsonb_build_object('sku',sku_id,'qty',q,'total_cost',0,'request_id',req,'reason','Смешивание · '||factoryv||' · '||qualityv||case when oil->>'rule'='manual' then ' · ручная цена' else ' · Aroma Euro' end));
 insert into perfume_pos.mixing_batches_v1(shop,request_id,sku,actor,actual_ml,actual_g,oil_ml,oil_g,alcohol_ml,alcohol_g,concentration,oil_quote,spirit_quote,total_cost,cost_per_ml,recipe_id,request) values(p_shop,req,sku_id,actor_id,q,w,oil_ml,oil_g,alc_ml,alc_g,conc,oil,spirit,totalv,per_ml,rid,p_data);
 return jsonb_build_object('saved',true,'cost_per_ml',per_ml,'total_cost',totalv);
end $function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_online_stock_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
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
  if sku_id in ('bottle:3','bottle:5','bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then nm:='Флакон '||split_part(sku_id,':',2)||' мл';un:='pc';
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
end $function$
;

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
 return result || jsonb_build_object('fixed_expenses',5500,'net_profit',case when coalesce((result->>'online_cost_missing')::numeric,0)+coalesce((result->'online'->>'delivery_missing')::numeric,0)+coalesce((result->>'unknown_day')::numeric,0)=0 then (result->'retail'->>'total')::numeric+(result->'online'->>'total')::numeric-(result->'retail'->>'cost')::numeric-(result->>'online_product_cost')::numeric-(result->'online'->>'delivery_cost')::numeric-(5500) end);
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_reorder_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare
 snapshot jsonb; sku_id text; lo numeric; hi numeric; un text;
 today date:=(now() at time zone 'Europe/Moscow')::date;
 span integer; result jsonb;
begin
 snapshot:=public.perfume_pos_v1(p_shop,'state','{}'::jsonb);
 if p_action='save' then
  sku_id:=p_data->>'sku';lo:=(p_data->>'min_qty')::numeric;hi:=(p_data->>'target_qty')::numeric;
  if sku_id in ('bottle:3','bottle:5','bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then un:='pc';
  else select case when lower(trim(p.category))='подарочная упаковка' then 'pc' else 'ml' end into un from public.products p where p.id::text=sku_id;end if;
  if un is null or lo is null or hi is null or lo<0 or hi<lo or hi>1000000 or lo<>round(lo,3) or hi<>round(hi,3) or (un='pc' and (lo<>trunc(lo) or hi<>trunc(hi))) then raise exception 'Проверьте минимум и целевой запас';end if;
  insert into perfume_pos.reorder_settings(shop,sku,min_qty,target_qty,actor)
   values(p_shop,sku_id,lo,hi,auth.uid())
   on conflict(shop,sku) do update set min_qty=excluded.min_qty,target_qty=excluded.target_qty,actor=excluded.actor,updated_at=now();
  return jsonb_build_object('saved',true);
 end if;
 if p_action is distinct from 'report' then raise exception 'Invalid reorder action';end if;
 span:=coalesce((p_data->>'days')::integer,30);
 if span not in (7,14,30,60) then raise exception 'Invalid period';end if;
 with movement as (
  select m.sku,m.kind,m.delta,(m.created_at at time zone 'Europe/Moscow')::date as movement_day
  from perfume_pos.movements m where m.shop=p_shop
 ), totals as (
  select m.sku,min(m.movement_day) as first_day,
    greatest(0,coalesce(sum(-m.delta) filter(where m.kind in ('sale','online_sale','refund') and m.movement_day>=today-span and m.movement_day<today),0)) as sold,
    coalesce(sum(-m.delta) filter(where m.kind='online_sale' and m.movement_day>=today-span and m.movement_day<today),0) as online_qty
  from movement m group by m.sku
 ), skus as (
  select s.sku from perfume_pos.stock s where s.shop=p_shop
  union select r.sku from perfume_pos.reorder_settings r where r.shop=p_shop
 )
 select coalesce(jsonb_agg(jsonb_build_object('sku',k.sku,'qty',s.qty,'min_qty',r.min_qty,'target_qty',r.target_qty,'sold',coalesce(t.sold,0),'online_qty',coalesce(t.online_qty,0),'observed_days',greatest(0,least(span,today-coalesce(t.first_day,today))),'first_day',t.first_day)), '[]'::jsonb)
 into result from skus k left join perfume_pos.stock s on s.shop=p_shop and s.sku=k.sku left join perfume_pos.reorder_settings r on r.shop=p_shop and r.sku=k.sku left join totals t on t.sku=k.sku;
 return jsonb_build_object('items',result,'days',span,'as_of',today,'pending_online',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.completion_day>=today-span and not exists(select 1 from perfume_pos.online_stock s where s.shop=o.shop and s.crm_id=o.crm_id and s.posted_at is not null)));
end $function$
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
 ) into result;return result || jsonb_build_object('fixed_expenses',5500*(p_to-p_from+1),'net_profit',case when coalesce((result->>'online_cost_missing')::numeric,0)+coalesce((result->'online'->>'delivery_missing')::numeric,0)+coalesce((result->>'unknown_day')::numeric,0)=0 then (result->'retail'->>'total')::numeric+(result->'online'->>'total')::numeric-(result->'retail'->>'cost')::numeric-(result->>'online_product_cost')::numeric-(result->'online'->>'delivery_cost')::numeric-(5500*(p_to-p_from+1)) end);
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_stock_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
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
  select r.cost_per_ml into c from perfume_pos.recipes r where r.sku=sku_id and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;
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
  if source_stock.unit='pc' then target_cost:=round((dest_stock.qty*dest_stock.avg_cost+n*source_stock.avg_cost)/dest_balance,6);else target_cost:=0;if c is null then raise exception 'Сначала укажите себестоимость исходного остатка';end if;perform perfume_pos.set_shop_recipe_v1(target,sku_id,n,c,jsonb_build_object('kind','transfer','source_shop',p_shop,'request_id',req));end if;
  update perfume_pos.stock s set qty=dest_balance,avg_cost=target_cost,updated_at=now() where s.shop=target and s.sku=sku_id;
  insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,request_id)
   values(target,sku_id,actor_id,'transfer_in',n,dest_balance,c,'Перемещение из '||p_shop||': '||why,req);
 end if;
 result:=jsonb_build_object('saved',true,'source_balance',source_balance,'destination',target,'destination_balance',dest_balance,'unit_cost',c);
 insert into perfume_pos.stock_operations(source_shop,request_id,action,sku,qty,destination_shop,actor,request,result)
 values(p_shop,req,p_action,sku_id,n,target,actor_id,p_data,result);
 return result;
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_v1(p_shop text, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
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
 cost_mode boolean:=false; own_comment text; quoted_total numeric;
 cash_row perfume_pos.cash_movements%rowtype; cash_delta numeric; why text; close_snapshot jsonb; withdrawal text; accounted boolean;
 refund_row perfume_pos.refunds%rowtype; expense_row perfume_pos.expenses%rowtype; ln perfume_pos.sale_lines%rowtype;
 restock jsonb; restored jsonb:='[]'::jsonb; expense_category text;
 op_day date; op_time timestamptz; newest_closed perfume_pos.shifts%rowtype;
begin
 -- Same administrator identity as the existing catalog admin; enforce on server.
 if actor_id is distinct from '790e859f-04ee-414c-8743-f32fa3c7f532'::uuid then raise exception 'Access denied' using errcode='42501'; end if;
 if p_shop is null or p_shop not in ('gagarin','minina') then raise exception 'Invalid shop'; end if;
 if p_action is null or p_action not in ('state','open','close','receipt','count','sale','cash_in','cash_out','refund','expense','sale_detail') then raise exception 'Invalid action'; end if;
 -- All financial/stock writes serialize per store, including closing a shift.
 perform pg_advisory_xact_lock(hashtextextended('perfume-pos:'||p_shop,0));
 select * into sh from perfume_pos.shifts where shop=p_shop and closed_at is null;
 op_time:=case when sh.id is not null and sh.operating_day<>(now() at time zone 'Europe/Moscow')::date then (sh.operating_day+(now() at time zone 'Europe/Moscow')::time) at time zone 'Europe/Moscow' else now() end;
 if p_action='state' then
   select jsonb_build_object(
    'shift',case when sh.id is null then null else to_jsonb(sh) end,
    'stock',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('effective_unit_cost',case when s.unit='ml' then (select r.cost_per_ml from perfume_pos.recipes r where r.sku=s.sku and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1) else s.avg_cost end) order by s.name) from perfume_pos.stock s where s.shop=p_shop),'[]'::jsonb),
    'recipes',coalesce((select jsonb_agg(to_jsonb(r) order by r.sku) from (select distinct on (sku) id,sku,version,cost_per_ml from perfume_pos.recipes where shop=p_shop or shop is null order by sku,(shop is not null) desc,version desc) r),'[]'::jsonb),
    'summary',(select jsonb_build_object('count',coalesce(sum(s.sale_count),0),'refund_count',coalesce(sum(s.refund_count),0),'refund_total',coalesce(sum(s.refunded),0),'total',coalesce(sum(s.total),0),'cost',coalesce(sum(s.cost),0),'cash',coalesce(sum(s.total) filter(where s.payment='cash'),0),'card',coalesce(sum(s.total) filter(where s.payment='card'),0),'sbp',coalesce(sum(s.total) filter(where s.payment='sbp'),0)) from perfume_pos.retail_ledger s where s.shift_id=sh.id),
    'online_shift',(select jsonb_build_object('count',count(*),'total',coalesce(sum(o.amount),0),'cash',coalesce(sum(o.amount) filter(where o.payment='cash'),0),'sbp',coalesce(sum(o.amount) filter(where o.payment='sbp'),0)) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment is not null),
    'cash_account',case when sh.id is null then null else jsonb_build_object('expected',sh.opening_cash
    +(select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shift_id=sh.id and s.payment='cash')
    +(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.shift_id=sh.id and o.state='done' and o.payment='cash')
    +(select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id)
    -(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash'),'in', (select coalesce(sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta>0),'out',(select coalesce(-sum(c.delta),0) from perfume_pos.cash_movements c where c.shift_id=sh.id and c.delta<0),'expenses',(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shift_id=sh.id and e.payment='cash'),'refunds',(select coalesce(sum(f.amount),0) from perfume_pos.refunds f where f.shift_id=sh.id and f.payment='cash')) end,
    'recent_cash',coalesce((select jsonb_agg(to_jsonb(c) order by c.created_at desc) from (select created_at,delta,reason,shift_id,withdrawal_category,already_accounted from perfume_pos.cash_movements where shop=p_shop order by created_at desc limit 100) c),'[]'::jsonb),
    'recent_shifts',coalesce((select jsonb_agg(to_jsonb(s) order by s.closed_at desc) from (select id,opened_at,operating_day,closed_at,opening_cash,closing_cash,expected_cash,close_report from perfume_pos.shifts where shop=p_shop and closed_at is not null order by closed_at desc limit 90) s),'[]'::jsonb),
    'recent_sales',coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (select x.id,x.receipt_no,x.at_cost,x.sale_comment,x.created_at,x.payment,x.total,x.cost,exists(select 1 from perfume_pos.refunds f where f.sale_id=x.id) as refunded from perfume_pos.sales x where x.shop=p_shop order by x.created_at desc limit 100) s),'[]'::jsonb),
    'recent_refunds',coalesce((select jsonb_agg(to_jsonb(f) order by f.created_at desc) from (select rf.id,rf.sale_id,(select x.receipt_no from perfume_pos.sales x where x.id=rf.sale_id) as receipt_no,rf.created_at,rf.payment,rf.amount,rf.restored_cost,rf.reason from perfume_pos.refunds rf where rf.shop=p_shop order by rf.created_at desc limit 100) f),'[]'::jsonb),
    'recent_expenses',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at desc) from (select id,created_at,payment,category,amount,reason from perfume_pos.expenses where shop=p_shop order by created_at desc limit 100) e),'[]'::jsonb),
    'recent_moves',coalesce((select jsonb_agg(to_jsonb(m) order by m.id desc) from (select id,sku,created_at,kind,delta,balance,reason from perfume_pos.movements where shop=p_shop order by id desc limit 50) m),'[]'::jsonb)
   ) into result;
   select * into newest_closed from perfume_pos.shifts s where s.shop=p_shop and s.closed_at is not null order by s.operating_day desc,s.closed_at desc,s.id desc limit 1;
   expected:=case when sh.id is not null and (newest_closed.id is null or sh.operating_day>=newest_closed.operating_day) then (result->'cash_account'->>'expected')::numeric else coalesce(newest_closed.closing_cash,0) end;
   select (select coalesce(sum(s.total),0) from perfume_pos.retail_ledger s where s.shop=p_shop and s.payment='sbp')+(select coalesce(sum(o.amount),0) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.payment='sbp')-(select coalesce(sum(e.amount),0) from perfume_pos.expenses e where e.shop=p_shop and e.payment='sbp') into cash_value;
   return result||jsonb_build_object('main_cash',jsonb_build_object('cash',expected,'sbp',cash_value,'total',case when expected is not null then expected+cash_value end,'cash_basis',case when sh.id is not null and (newest_closed.id is null or sh.operating_day>=newest_closed.operating_day) then 'open_shift' when newest_closed.id is not null then 'last_closed' else 'initial' end,'unclassified_online',(select count(*) from perfume_pos.online_orders o where o.shop=p_shop and o.state='done' and o.payment is null)));
 elsif p_action='sale_detail' then
   sale_id:=(p_data->>'sale_id')::uuid;
   select * into prior from perfume_pos.sales s where s.id=sale_id and s.shop=p_shop;
   if not found then raise exception 'Чек не найден';end if;
   return jsonb_build_object('id',prior.id,'receipt_no',prior.receipt_no,'at_cost',prior.at_cost,'sale_comment',prior.sale_comment,'created_at',prior.created_at,'payment',prior.payment,'total',prior.total,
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
     if prior.created_at>op_time then raise exception 'Дата возврата не может быть раньше даты продажи';end if;
     method:=prior.payment;cash_value:=prior.total;
   else
     select * into expense_row from perfume_pos.expenses e where e.shop=p_shop and e.request_id=req;
     if found then
      if expense_row.request is distinct from p_data then raise exception 'Идентификатор уже использован для другой операции';end if;
      return jsonb_build_object('saved',true,'id',expense_row.id,'duplicate',true);
     end if;
     cash_value:=(p_data->>'amount')::numeric;method:=p_data->>'payment';expense_category:=p_data->>'category';
     if cash_value is null or cash_value<=0 or cash_value>100000000 or cash_value<>round(cash_value,2) or method is null or method not in ('cash','sbp','bank') or expense_category is null or expense_category not in ('rent','salary','marketing','utilities','supplies','other') then raise exception 'Проверьте сумму, категорию и способ оплаты';end if;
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
     insert into perfume_pos.expenses(shop,shift_id,request_id,actor,payment,category,amount,reason,request,created_at)
     values(p_shop,sh.id,req,actor_id,method,expense_category,cash_value,why,p_data,op_time) returning * into expense_row;
     return jsonb_build_object('saved',true,'id',expense_row.id);
   end if;
   -- Full receipt refund, only explicitly selected undamaged lines returned to stock.
   for ln in select * from perfume_pos.sale_lines l where l.sale_id=prior.id and restock ? l.sku loop
     select * into st from perfume_pos.stock s where s.shop=p_shop and s.sku=ln.sku;
     if not found or st.unit<>ln.unit then raise exception 'Складская позиция недоступна: %',ln.name;end if;
     next_qty:=st.qty+ln.qty;
     if st.unit='ml' then perform perfume_pos.set_shop_recipe_v1(p_shop,ln.sku,ln.qty,ln.unit_cost,jsonb_build_object('kind','refund','sale_id',prior.id));end if;
     update perfume_pos.stock s set qty=next_qty,avg_cost=case when st.unit='pc' then round((st.qty*st.avg_cost+ln.qty*ln.unit_cost)/next_qty,6) else st.avg_cost end,updated_at=now() where s.shop=p_shop and s.sku=ln.sku;
     insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,sale_id)
       values(p_shop,ln.sku,actor_id,'refund',ln.qty,next_qty,ln.unit_cost,left('Возврат: '||why,250),prior.id);
     total_cost:=total_cost+ln.line_cost;
     restored:=restored||jsonb_build_array(jsonb_build_object('sku',ln.sku,'qty',ln.qty,'cost',ln.line_cost));
   end loop;
   insert into perfume_pos.refunds(shop,shift_id,sale_id,request_id,actor,payment,amount,restored_cost,restocked,reason,request,created_at)
   values(p_shop,sh.id,prior.id,req,actor_id,method,prior.total,total_cost,restored,why,p_data,op_time) returning * into refund_row;
   return jsonb_build_object('saved',true,'id',refund_row.id,'amount',refund_row.amount,'restored_cost',total_cost);
 elsif p_action='open' then
   cash_value:=(p_data->>'cash')::numeric;
   if cash_value is null or cash_value<0 or cash_value>100000000 or cash_value<>round(cash_value,2) then raise exception 'Invalid cash amount'; end if;
   if sh.id is not null then raise exception 'Shift already open'; end if;
   op_day:=coalesce((p_data->>'day')::date,(now() at time zone 'Europe/Moscow')::date);
   if op_day>(now() at time zone 'Europe/Moscow')::date or op_day<'2000-01-01'::date then raise exception 'Укажите прошедшую или сегодняшнюю дату';end if;
   insert into perfume_pos.shifts(shop,opened_by,opening_cash,operating_day) values(p_shop,actor_id,cash_value,op_day) returning id into sale_id;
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
   insert into perfume_pos.cash_movements(shop,shift_id,request_id,actor,delta,reason,withdrawal_category,already_accounted,created_at) values(p_shop,sh.id,req,actor_id,cash_delta,why,withdrawal,accounted,op_time) returning * into cash_row;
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
   if sku_id like 'bottle:%' and sku_id in ('bottle:3','bottle:5','bottle:10','bottle:20','bottle:30','bottle:50','bottle:100') then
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
    select * into recipe from perfume_pos.recipes r where r.sku=sku_id and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;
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
   if found then return jsonb_build_object('id',prior.id,'receipt_no',prior.receipt_no,'at_cost',prior.at_cost,'total',prior.total,'cost',prior.cost,'duplicate',true); end if;
   if sh.id is null or sh.id is distinct from (p_data->>'shift_id')::uuid then raise exception 'Open shift required'; end if;
   if sh.opened_at<now()-interval '24 hours' then raise exception 'Close previous shift first'; end if;
   method:=p_data->>'payment';lines:=p_data->'lines';
   if method is null or method not in ('cash','sbp') or lines is null or jsonb_typeof(lines)<>'array' then raise exception 'Invalid sale'; end if;
   if jsonb_array_length(lines)<1 or jsonb_array_length(lines)>100 then raise exception 'Invalid sale lines'; end if;
   if (select count(distinct x->>'sku') from jsonb_array_elements(lines) x)<>jsonb_array_length(lines) then raise exception 'Duplicate or missing SKU'; end if;
   if p_data ? 'at_cost' and jsonb_typeof(p_data->'at_cost')<>'boolean' then raise exception 'Некорректный режим продажи';end if;
   cost_mode:=coalesce((p_data->>'at_cost')::boolean,false);
   own_comment:=nullif(trim(coalesce(p_data->>'comment','')),'');
   if cost_mode and (own_comment is null or length(own_comment)>220) then raise exception 'Укажите обязательный комментарий для продажи по себестоимости';end if;
   if cost_mode then
    quoted_total:=(p_data->>'expected_total')::numeric;
    if quoted_total is null or quoted_total<0 or quoted_total<>round(quoted_total,2) then raise exception 'Подтвердите сумму продажи по себестоимости';end if;
   end if;
   insert into perfume_pos.sales(request_id,shop,shift_id,actor,payment,total,cost,at_cost,sale_comment,created_at) values(req,p_shop,sh.id,actor_id,method,0,0,cost_mode,case when cost_mode then own_comment else null end,op_time) returning id into sale_id;
   for item in select value from jsonb_array_elements(lines) loop
    sku_id:=item->>'sku';n:=(item->>'qty')::numeric;price:=(item->>'price')::numeric;
    select * into st from perfume_pos.stock where shop=p_shop and sku=sku_id;
    if not found then raise exception 'Stock item not initialized: %',sku_id; end if;
    if n is null or n<=0 or n>st.qty or n<>round(n,3) or (st.unit='pc' and n<>trunc(n)) then raise exception 'Insufficient or invalid quantity: %',st.name; end if;
    if not cost_mode and (price is null or price<0 or price>1000000 or price<>round(price,2) or (st.kind='bottle' and price<>0)) then raise exception 'Invalid sale price'; end if;
    recipe:=null;
    cost_value:=st.avg_cost;
    if st.unit='ml' then
     select * into recipe from perfume_pos.recipes r where r.sku=sku_id and (r.shop=p_shop or r.shop is null) order by (r.shop is not null) desc,r.version desc limit 1;
     if not found then raise exception 'Fragrance recipe cost missing: %',st.name; end if;
     cost_value:=recipe.cost_per_ml;
    end if;
    if cost_mode then price:=cost_value;end if;
    total_value:=total_value+round(n*price,2);total_cost:=total_cost+round(n*cost_value,2);
    insert into perfume_pos.sale_lines(sale_id,sku,name,unit,qty,unit_price,unit_cost,recipe_id,line_total,line_cost) values(sale_id,sku_id,st.name,st.unit,n,price,cost_value,recipe.id,round(n*price,2),round(n*cost_value,2));
    update perfume_pos.stock set qty=st.qty-n,updated_at=now() where shop=p_shop and sku=sku_id;
    insert into perfume_pos.movements(shop,sku,actor,kind,delta,balance,unit_cost,reason,sale_id) values(p_shop,sku_id,actor_id,'sale',-n,st.qty-n,cost_value,case when cost_mode then 'Продажа по себестоимости' else 'Продажа' end,sale_id);
   end loop;
   if cost_mode and total_value is distinct from quoted_total then raise exception 'Себестоимость изменилась. Обновите чек и проверьте сумму';end if;
   update perfume_pos.sales set total=total_value,cost=total_cost where id=sale_id;
   return jsonb_build_object('id',sale_id,'receipt_no',(select x.receipt_no from perfume_pos.sales x where x.id=sale_id),'at_cost',cost_mode,'total',total_value,'cost',total_cost);
 end if;
 raise exception 'Invalid action';
end
$function$
;

CREATE OR REPLACE FUNCTION public.perfume_pos_weekly_payout_v1(p_shop text, p_action text, p_week date DEFAULT NULL::date, p_person text DEFAULT NULL::text, p_payment text DEFAULT NULL::text, p_amount numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'perfume_pos'
AS $function$
declare
 today date := (now() at time zone 'Europe/Moscow')::date;
 this_monday date := today-(extract(isodow from today)::int-1);
 week_start date := coalesce(p_week,case when extract(isodow from today)=1 and this_monday>date '2026-12-21' then this_monday-7 else this_monday end);
 report jsonb; s jsonb; net numeric; share numeric; artem numeric; vadim numeric;
 a_paid numeric; v_paid numeric; a_id uuid; v_id uuid; req uuid; due numeric; r jsonb; reason text;
begin
 if auth.uid() is null then raise exception 'Access denied' using errcode='42501'; end if;
 if p_shop is null or p_shop not in ('gagarin','minina') or p_action is null or p_action not in ('state','pay') then raise exception 'Invalid request'; end if;
 if week_start>this_monday or week_start<date '2026-12-21' or extract(isodow from week_start)<>1 then raise exception 'Выберите неделю начиная с 21.12.2026'; end if;
 -- Existing report performs the canonical administrator check and takes the per-shop financial lock.
 report:=public.perfume_pos_report_v1(p_shop,week_start,least(week_start+6,today));
 s:=public.perfume_pos_v1(p_shop,'state','{}'::jsonb);
 net:=(report->>'net_profit')::numeric;
 share:=case when net is not null then greatest(0,trunc(net/2,2)) end;
 a_id:=md5('weekly-payout-v1:'||p_shop||':'||week_start::text||':artem')::uuid;
 v_id:=md5('weekly-payout-v1:'||p_shop||':'||week_start::text||':vadim')::uuid;
 select sum(amount) into a_paid from (select -delta as amount from perfume_pos.cash_movements where shop=p_shop and request_id=a_id union all select amount from perfume_pos.expenses where shop=p_shop and request_id=a_id) x;
 select sum(amount) into v_paid from (select -delta as amount from perfume_pos.cash_movements where shop=p_shop and request_id=v_id union all select amount from perfume_pos.expenses where shop=p_shop and request_id=v_id) x;
 artem:=coalesce(a_paid,share); vadim:=coalesce(v_paid,share);
 if p_action='pay' then
   if extract(isodow from today)<>1 or week_start>=this_monday then raise exception 'Выплаты доступны по понедельникам (Москва)'; end if;
   if p_person is null or p_person not in ('artem','vadim') or p_payment is null or p_payment not in ('cash','sbp') then raise exception 'Выберите получателя и способ выплаты'; end if;
   if (p_person='artem' and a_paid is not null) or (p_person='vadim' and v_paid is not null) then raise exception 'Выплата за эту неделю уже зарегистрирована'; end if;
   if share is null or share<=0 then raise exception 'Нет подтверждённой чистой прибыли для выплаты'; end if;
   -- Once one share is paid, preserve its amount for the second recipient, but never exceed the current net profit.
   due:=coalesce(case when p_person='artem' then v_paid else a_paid end,share);
   if due<=0 or coalesce(a_paid,0)+coalesce(v_paid,0)+due>net or p_amount is distinct from due then raise exception 'Сумма изменилась или прибыли недостаточно. Обновите расчёт';end if;
   req:=case when p_person='artem' then a_id else v_id end;
   reason:='Выплата прибыли: '||case when p_person='artem' then 'Гагарин Артем' else 'Скобенко Вадим' end||' · '||week_start::text||' — '||(week_start+6)::text;
   if p_payment='cash' then
     if s->'shift'->>'operating_day' is distinct from today::text then raise exception 'Откройте смену на текущую дату'; end if;
     r:=public.perfume_pos_v1(p_shop,'cash_out',jsonb_build_object('shift_id',s->'shift'->>'id','request_id',req,'amount',due,'reason',reason,'category','salary','already_accounted',false));
   else
     if coalesce((s->'main_cash'->>'sbp')::numeric,0)<due then raise exception 'Недостаточно учтённых средств СБП'; end if;
     if s->'shift'->>'id' is not null and s->'shift'->>'operating_day' is distinct from today::text then raise exception 'Закройте старую смену'; end if;
     r:=public.perfume_pos_v1(p_shop,'expense',jsonb_build_object('shift_id',s->'shift'->>'id','request_id',req,'amount',due,'reason',reason,'category','salary','payment','sbp'));
   end if;
   if not coalesce((r->>'saved')::boolean,false) then raise exception 'Выплата не подтверждена';end if;
   return jsonb_build_object('saved',true,'amount',due);
 end if;
 return jsonb_build_object('week_start',week_start,'week_end',week_start+6,'today',today,'latest_week',this_monday-7,'current_week',this_monday,'complete',week_start<this_monday,'is_monday',extract(isodow from today)=1 and week_start<this_monday,'net_profit',net,'revenue',(report->'retail'->>'total')::numeric+(report->'online'->>'total')::numeric,'cost',(report->'retail'->>'cost')::numeric+(report->>'online_product_cost')::numeric+(report->'online'->>'delivery_cost')::numeric,'fixed_expenses',report->'fixed_expenses','artem_paid',a_paid,'vadim_paid',v_paid,'artem_due',case when a_paid is null then coalesce(v_paid,share) else 0 end,'vadim_due',case when v_paid is null then coalesce(a_paid,share) else 0 end,'cash',s->'main_cash'->'cash','sbp',s->'main_cash'->'sbp');
end;
$function$
;

CREATE TRIGGER pos_online_done_stock AFTER INSERT OR UPDATE ON perfume_pos.online_orders FOR EACH ROW EXECUTE FUNCTION perfume_pos.on_online_done();
CREATE TRIGGER pos_online_receipt_no BEFORE INSERT OR UPDATE ON perfume_pos.online_orders FOR EACH ROW EXECUTE FUNCTION perfume_pos.assign_receipt_number();
CREATE TRIGGER pos_online_audit AFTER INSERT OR UPDATE ON perfume_pos.online_orders FOR EACH ROW EXECUTE FUNCTION perfume_pos.capture_audit_change();
CREATE TRIGGER pos_reorder_audit AFTER INSERT OR UPDATE ON perfume_pos.reorder_settings FOR EACH ROW EXECUTE FUNCTION perfume_pos.capture_audit_change();
CREATE TRIGGER pos_sales_receipt_no BEFORE INSERT OR UPDATE ON perfume_pos.sales FOR EACH ROW EXECUTE FUNCTION perfume_pos.assign_receipt_number();