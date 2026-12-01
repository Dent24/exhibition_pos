-- ============================================================
-- 007 管理員功能
--
--   1. Users 新增 is_admin 欄位。前端無法寫入（005 已限制可寫欄位），
--      只能由管理員透過 admin_update_user_roles 或在 SQL Editor 設定。
--   2. is_admin()：判斷目前登入者是否為管理員。
--   3. 管理用 RPC（皆 SECURITY DEFINER，函式內先檢查 is_admin）：
--        * admin_list_users()                       使用者列表（含 Email、最後登入、復原碼狀態）
--        * admin_update_user_roles(...)             調整攤主 / 賣家 / 管理員角色
--        * admin_issue_recovery_code(p_user_id)     幫使用者換發復原碼並解除鎖定
--        * admin_save_exhibition(...)               新增 / 修改展覽
--        * admin_delete_exhibition(p_id)            刪除展覽（已有攤位時拒絕）
--   錯誤一律使用 PT403 / PT404 / PT422，避免回傳 400 觸發前端自動登出。
--
-- 執行方式：Supabase Dashboard → SQL Editor 貼上整份執行（需先執行過 005）。
-- 可重複執行。
--
-- ⚠️ 第一位管理員需手動設定（把信箱換成你的帳號）：
--   UPDATE "Users" SET is_admin = true
--    WHERE "Uid" = (SELECT id FROM auth.users WHERE email = 'you@example.com');
-- ============================================================

-- ------------------------------------------------------------
-- 1. Users.is_admin
-- ------------------------------------------------------------
ALTER TABLE "Users" ADD COLUMN IF NOT EXISTS "is_admin" boolean NOT NULL DEFAULT false;

-- 再次確認前端可寫欄位不含 is_admin（與 005 相同）
REVOKE INSERT, UPDATE ON "Users" FROM anon, authenticated;
GRANT INSERT (nickname, is_seller, is_owner, "Uid") ON "Users" TO authenticated;
GRANT UPDATE (nickname, is_seller, is_owner)        ON "Users" TO authenticated;

-- ------------------------------------------------------------
-- 2. is_admin()
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT COALESCE(
    (SELECT is_admin FROM "Users" WHERE "Uid" = auth.uid() LIMIT 1),
    false
  );
$function$;

-- 內部檢查：非管理員直接拋 PT403
CREATE OR REPLACE FUNCTION public._require_admin()
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION '需要管理員權限' USING ERRCODE = 'PT403';
  END IF;
END;
$function$;

-- ------------------------------------------------------------
-- 3. 使用者管理
-- ------------------------------------------------------------
DROP FUNCTION IF EXISTS public.admin_list_users();
CREATE FUNCTION public.admin_list_users()
 RETURNS TABLE (
   id                bigint,
   nickname          text,
   email             text,
   is_owner          boolean,
   is_seller         boolean,
   is_admin          boolean,
   created_at        timestamptz,
   last_sign_in_at   timestamptz,
   recovery_code_at  timestamptz,
   locked_until      timestamptz
 )
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  PERFORM public._require_admin();

  RETURN QUERY
  SELECT u.id,
         u.nickname,
         au.email::text,
         u.is_owner,
         u.is_seller,
         u.is_admin,
         au.created_at,
         au.last_sign_in_at,
         rc.created_at,
         CASE WHEN rc.locked_until > now() THEN rc.locked_until END
    FROM "Users" u
    LEFT JOIN auth.users au            ON au.id = u."Uid"
    LEFT JOIN "User_Recovery_Codes" rc ON rc.user_id = u."Uid"
   ORDER BY u.id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_update_user_roles(
  p_user_id   bigint,
  p_is_owner  boolean,
  p_is_seller boolean,
  p_is_admin  boolean
)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_target_uid uuid;
BEGIN
  PERFORM public._require_admin();

  IF p_is_owner IS NULL OR p_is_seller IS NULL OR p_is_admin IS NULL THEN
    RAISE EXCEPTION '角色欄位不可為空' USING ERRCODE = 'PT422';
  END IF;

  SELECT "Uid" INTO v_target_uid FROM "Users" WHERE id = p_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION '找不到此使用者' USING ERRCODE = 'PT404';
  END IF;

  -- 避免管理員把自己降級後無人能管理
  IF v_target_uid = auth.uid() AND NOT p_is_admin THEN
    RAISE EXCEPTION '不能移除自己的管理員權限' USING ERRCODE = 'PT422';
  END IF;

  UPDATE "Users"
     SET is_owner  = p_is_owner,
         is_seller = p_is_seller,
         is_admin  = p_is_admin
   WHERE id = p_user_id;
END;
$function$;

-- 換發復原碼：舊碼立即失效、解除錯誤鎖定；回傳明碼由管理員轉交本人
CREATE OR REPLACE FUNCTION public.admin_issue_recovery_code(p_user_id bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid;
BEGIN
  PERFORM public._require_admin();

  SELECT "Uid" INTO v_uid FROM "Users" WHERE id = p_user_id;
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '找不到此使用者的登入帳號' USING ERRCODE = 'PT404';
  END IF;

  RETURN public._store_new_recovery_code(v_uid);
END;
$function$;

-- ------------------------------------------------------------
-- 4. 展覽管理
-- ------------------------------------------------------------
-- p_id 為 NULL 時新增，否則修改；回傳展覽 id
CREATE OR REPLACE FUNCTION public.admin_save_exhibition(
  p_id         bigint,
  p_name       text,
  p_start_date timestamptz,
  p_end_date   timestamptz,
  p_location   text,
  p_link       text
)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_id bigint;
BEGIN
  PERFORM public._require_admin();

  IF COALESCE(btrim(p_name), '') = '' THEN
    RAISE EXCEPTION '請輸入展覽名稱' USING ERRCODE = 'PT422';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION '請輸入開始與結束日期' USING ERRCODE = 'PT422';
  END IF;
  IF p_end_date < p_start_date THEN
    RAISE EXCEPTION '結束日期不可早於開始日期' USING ERRCODE = 'PT422';
  END IF;
  IF COALESCE(btrim(p_location), '') = '' THEN
    RAISE EXCEPTION '請輸入地點' USING ERRCODE = 'PT422';
  END IF;

  IF p_id IS NULL THEN
    INSERT INTO "Exhibitions" (name, start_date, end_date, location, link)
    VALUES (btrim(p_name), p_start_date, p_end_date, btrim(p_location), NULLIF(btrim(p_link), ''))
    RETURNING id INTO v_id;
  ELSE
    UPDATE "Exhibitions"
       SET name       = btrim(p_name),
           start_date = p_start_date,
           end_date   = p_end_date,
           location   = btrim(p_location),
           link       = NULLIF(btrim(p_link), '')
     WHERE id = p_id
    RETURNING id INTO v_id;

    IF v_id IS NULL THEN
      RAISE EXCEPTION '找不到此展覽' USING ERRCODE = 'PT404';
    END IF;
  END IF;

  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_delete_exhibition(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  PERFORM public._require_admin();

  IF EXISTS (SELECT 1 FROM "Exhibition_Booths" WHERE exhibition_id = p_id) THEN
    RAISE EXCEPTION '已有攤主登記此展覽的攤位，無法刪除' USING ERRCODE = 'PT422';
  END IF;

  DELETE FROM "Exhibitions" WHERE id = p_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION '找不到此展覽' USING ERRCODE = 'PT404';
  END IF;
END;
$function$;

-- ------------------------------------------------------------
-- 5. 執行權限
-- ------------------------------------------------------------
REVOKE ALL ON FUNCTION public.is_admin()                                         FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._require_admin()                                   FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_list_users()                                 FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_update_user_roles(bigint, boolean, boolean, boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_issue_recovery_code(bigint)                  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_save_exhibition(bigint, text, timestamptz, timestamptz, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_delete_exhibition(bigint)                    FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.is_admin()                                         TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_users()                                 TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_user_roles(bigint, boolean, boolean, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_issue_recovery_code(bigint)                  TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_save_exhibition(bigint, text, timestamptz, timestamptz, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_delete_exhibition(bigint)                    TO authenticated;
