-- ============================================================
-- 展場 POS 系統 — 006 銷售／訂單安全修正（增量 migration，可對正式庫執行）
--
-- 修正內容：
--   1. pos_checkout_v3：
--        * 只有該攤位的攤主可以結帳。
--        * 每個品項必須屬於該攤位、數量需為 1～10000 的整數。
--        * 新訂單編號移除電話後三碼：[攤位ID]-[日期時間]-[訂單ID]（舊訂單不變）。
--      （不檢查庫存是否足夠：POS 允許離線先結帳，實體商品已售出，資料庫照實扣帳）
--   2. delete_sale_and_restock：只有該銷售紀錄所屬攤位的攤主可以退貨。
--   3. handle_stock_reduction：收回前端直接呼叫權限，只供 pos_checkout_v3 內部使用。
--   4. get_order_by_token_and_last_three_phone：
--        * 後三碼必須剛好是 3 位數字，改用 right(phone, 3) 精確比對（不再用 LIKE）。
--        * 回傳的訂單資料不再包含完整電話。
--   5. Orders：移除對所有人開放的 SELECT 政策，改為只有該攤位攤主可讀。
--   6. Product_Bundles / Bundle_Items：補上 WITH CHECK，避免把資料改掛到別人的攤位。
--   7. 移除不再使用的舊函式（pos_checkout、manual_add_sale、get_order_by_token_and_phone）。
--
-- 錯誤碼：權限不足用 PT403、資料不正確用 PT422、找不到用 PT404
--   （PostgREST 會以對應的 HTTP 狀態回應，不會觸發前端「400 自動登出」守衛）。
--
-- 執行方式：Supabase Dashboard → SQL Editor 貼上整份執行。可重複執行。
-- ============================================================

-- ------------------------------------------------------------
-- 0. 共用：目前登入者的 Users.id
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.current_user_id()
 RETURNS bigint
 LANGUAGE sql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT id FROM "Users" WHERE "Uid" = auth.uid() LIMIT 1;
$function$;

REVOKE ALL ON FUNCTION public.current_user_id() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_user_id() TO authenticated;

-- ------------------------------------------------------------
-- 1. 扣庫存（內部用）
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_stock_reduction(p_detail_id bigint, p_qty integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_pid BIGINT;
  v_bid BIGINT;
BEGIN
  SELECT product_id, bundle_id INTO v_pid, v_bid
  FROM "Exhibition_Product_Details"
  WHERE id = p_detail_id;

  IF v_bid IS NOT NULL THEN
    UPDATE "Products"
       SET total_inventory = total_inventory - p_qty
     WHERE id IN (SELECT product_id FROM "Bundle_Items" WHERE bundle_id = v_bid);
  ELSIF v_pid IS NOT NULL THEN
    UPDATE "Products"
       SET total_inventory = total_inventory - p_qty
     WHERE id = v_pid;
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.handle_stock_reduction(bigint, integer) FROM PUBLIC, anon, authenticated;

-- ------------------------------------------------------------
-- 2. 結帳
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.pos_checkout_v3(p_booth_id bigint, p_items jsonb, p_method text, p_phone text)
 RETURNS TABLE(r_order_id bigint, r_order_token uuid, r_order_number text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_user_id      BIGINT := public.current_user_id();
  v_order_id     BIGINT;
  v_order_token  UUID := gen_random_uuid();
  v_order_number TEXT;
  item_record    RECORD;
BEGIN
  -- 權限：必須是該攤位的攤主
  IF v_user_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM "Exhibition_Booths" WHERE id = p_booth_id AND owner_id = v_user_id
  ) THEN
    RAISE EXCEPTION '無權限對此攤位結帳' USING ERRCODE = 'PT403';
  END IF;

  -- 品項格式
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION '結帳品項不可為空' USING ERRCODE = 'PT422';
  END IF;

  -- 每個品項都必須屬於此攤位，數量 1～10000
  IF EXISTS (
    SELECT 1
      FROM jsonb_to_recordset(p_items) AS x(detail_id BIGINT, quantity INT)
      LEFT JOIN "Exhibition_Product_Details" d
             ON d.id = x.detail_id AND d.booth_id = p_booth_id
     WHERE d.id IS NULL
        OR x.quantity IS NULL
        OR x.quantity < 1
        OR x.quantity > 10000
  ) THEN
    RAISE EXCEPTION '結帳品項不正確（品項不屬於此攤位或數量錯誤）' USING ERRCODE = 'PT422';
  END IF;

  IF p_method IS NULL OR length(trim(p_method)) = 0 THEN
    RAISE EXCEPTION '缺少付款方式' USING ERRCODE = 'PT422';
  END IF;

  -- 1. 建立訂單
  INSERT INTO "Orders" (booth_id, method, phone, order_token, created_at)
  VALUES (p_booth_id, p_method, p_phone, v_order_token, now())
  RETURNING id INTO v_order_id;

  -- 2. 訂單編號：[攤位ID]-[日期時間]-[訂單ID]（不含電話，避免洩漏查詢用的後三碼）
  v_order_number := p_booth_id::text || '-' || to_char(now(), 'YYYYMMDDHH24MISS') || '-' || v_order_id::text;
  UPDATE "Orders" SET order_number = v_order_number WHERE id = v_order_id;

  -- 3. 銷售紀錄 + 扣庫存
  FOR item_record IN
    SELECT * FROM jsonb_to_recordset(p_items) AS x(detail_id BIGINT, quantity INT)
  LOOP
    INSERT INTO "Sales_Records" (order_id, detail_id, quantity)
    VALUES (v_order_id, item_record.detail_id, item_record.quantity);

    PERFORM public.handle_stock_reduction(item_record.detail_id, item_record.quantity);
  END LOOP;

  RETURN QUERY SELECT v_order_id, v_order_token, v_order_number;
END;
$function$;

REVOKE ALL ON FUNCTION public.pos_checkout_v3(bigint, jsonb, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pos_checkout_v3(bigint, jsonb, text, text) TO authenticated;

-- ------------------------------------------------------------
-- 3. 退貨
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_sale_and_restock(p_record_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_user_id   BIGINT := public.current_user_id();
  v_detail_id BIGINT;
  v_qty       INT;
  v_pid       BIGINT;
  v_bid       BIGINT;
  v_owner_id  BIGINT;
BEGIN
  SELECT sr.detail_id, sr.quantity, d.product_id, d.bundle_id, b.owner_id
    INTO v_detail_id, v_qty, v_pid, v_bid, v_owner_id
    FROM "Sales_Records" sr
    JOIN "Exhibition_Product_Details" d ON d.id = sr.detail_id
    JOIN "Exhibition_Booths" b          ON b.id = d.booth_id
   WHERE sr.id = p_record_id
   FOR UPDATE OF sr;

  IF NOT FOUND THEN
    RAISE EXCEPTION '找不到此銷售紀錄 (ID:%)', p_record_id USING ERRCODE = 'PT404';
  END IF;

  IF v_user_id IS NULL OR v_owner_id IS DISTINCT FROM v_user_id THEN
    RAISE EXCEPTION '無權限刪除此銷售紀錄' USING ERRCODE = 'PT403';
  END IF;

  IF v_bid IS NOT NULL THEN
    UPDATE "Products" SET total_inventory = total_inventory + v_qty
     WHERE id IN (SELECT product_id FROM "Bundle_Items" WHERE bundle_id = v_bid);
  ELSIF v_pid IS NOT NULL THEN
    UPDATE "Products" SET total_inventory = total_inventory + v_qty
     WHERE id = v_pid;
  END IF;

  DELETE FROM "Sales_Records" WHERE id = p_record_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.delete_sale_and_restock(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_sale_and_restock(bigint) TO authenticated;

-- ------------------------------------------------------------
-- 4. 顧客查訂單（token + 手機後三碼）
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_order_by_token_and_last_three_phone(t_token uuid, t_last_three text)
 RETURNS json
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  result json;
BEGIN
  IF t_token IS NULL OR t_last_three IS NULL OR t_last_three !~ '^[0-9]{3}$' THEN
    RETURN NULL;
  END IF;

  SELECT json_build_object(
           -- 只回傳顧客需要的欄位，不含完整電話
           'order', json_build_object(
             'order_number', o.order_number,
             'method',       o.method,
             'created_at',   o.created_at
           ),
           'items', (
             SELECT json_agg(json_build_object(
                      'quantity',     sr.quantity,
                      'price',        epd.event_price,
                      'product_name', p.name,
                      'bundle_name',  pb.name
                    ))
               FROM "Sales_Records" sr
               JOIN "Exhibition_Product_Details" epd ON sr.detail_id = epd.id
               LEFT JOIN "Products" p         ON epd.product_id = p.id
               LEFT JOIN "Product_Bundles" pb ON epd.bundle_id = pb.id
              WHERE sr.order_id = o.id
           )
         )
    INTO result
    FROM "Orders" o
   WHERE o.order_token = t_token
     AND right(o.phone, 3) = t_last_three;

  RETURN result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_order_by_token_and_last_three_phone(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_order_by_token_and_last_three_phone(uuid, text) TO anon, authenticated;

-- ------------------------------------------------------------
-- 5. Orders：只有該攤位攤主可讀
-- ------------------------------------------------------------
DROP POLICY IF EXISTS "Enable read access for all users"               ON "Orders";
DROP POLICY IF EXISTS "Enable access to order via token and phone"     ON "Orders";
DROP POLICY IF EXISTS "允許透過 Token 與電話後三碼查詢訂單"             ON "Orders";
DROP POLICY IF EXISTS "Owners can view orders of their booths"         ON "Orders";

CREATE POLICY "Owners can view orders of their booths" ON "Orders"
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM "Exhibition_Booths" b
     WHERE b.id = "Orders".booth_id
       AND b.owner_id = public.current_user_id()
  ));

-- 訂單只能透過 pos_checkout_v3 建立
REVOKE INSERT, UPDATE, DELETE ON "Orders" FROM anon, authenticated;

-- ------------------------------------------------------------
-- 6. 組合包：補上 WITH CHECK
-- ------------------------------------------------------------
DROP POLICY IF EXISTS "僅攤主可編輯組合包" ON "Product_Bundles";
CREATE POLICY "僅攤主可編輯組合包" ON "Product_Bundles"
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM "Exhibition_Booths" b
     WHERE b.id = "Product_Bundles".booth_id
       AND b.owner_id = public.current_user_id()
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM "Exhibition_Booths" b
     WHERE b.id = "Product_Bundles".booth_id
       AND b.owner_id = public.current_user_id()
  ));

DROP POLICY IF EXISTS "僅攤主可編輯組合內容" ON "Bundle_Items";
CREATE POLICY "僅攤主可編輯組合內容" ON "Bundle_Items"
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1
      FROM "Product_Bundles" pb
      JOIN "Exhibition_Booths" b ON b.id = pb.booth_id
     WHERE pb.id = "Bundle_Items".bundle_id
       AND b.owner_id = public.current_user_id()
  ))
  WITH CHECK (EXISTS (
    SELECT 1
      FROM "Product_Bundles" pb
      JOIN "Exhibition_Booths" b ON b.id = pb.booth_id
     WHERE pb.id = "Bundle_Items".bundle_id
       AND b.owner_id = public.current_user_id()
  ));

-- ------------------------------------------------------------
-- 7. 移除不再使用的舊函式（所有重載）
-- ------------------------------------------------------------
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname IN ('pos_checkout', 'manual_add_sale', 'get_order_by_token_and_phone')
  LOOP
    EXECUTE format('DROP FUNCTION %s', r.sig);
    RAISE NOTICE 'dropped %', r.sig;
  END LOOP;
END $$;
