-- ============================================================
-- 展場 POS 系統 — 005 帳號安全修正（增量 migration，可對正式庫執行）
--
-- 修正內容：
--   1. 移除「只憑信箱即可重設密碼」的 reset_password_by_email、
--      以及可列舉信箱的 auth_email_exists（所有重載版本）。
--   2. 改用「復原碼」重設密碼（無需寄信服務）：
--        * 復原碼只在產生當下顯示一次，資料庫只存 bcrypt 雜湊。
--        * 重設需「信箱 + 復原碼」，連續錯 5 次鎖 15 分鐘。
--        * 重設成功會撤銷該帳號所有登入 session，並換發新復原碼。
--        * 產生 / 換發復原碼需輸入目前密碼。
--   3. Users 表：
--        * 不再允許未登入者 INSERT；只能新增 Uid = 自己的那筆。
--        * UPDATE 只開放 nickname / is_owner / is_seller 三欄（Uid、id 不可改）。
--        * Uid 加上 UNIQUE（若既有資料有重複會跳過並發出 WARNING）。
--
-- 執行方式：Supabase Dashboard → SQL Editor 貼上整份執行（以 postgres 身分）。
-- 可重複執行。
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ------------------------------------------------------------
-- 1. 移除不安全的函式（所有重載）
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
       AND p.proname IN ('reset_password_by_email', 'auth_email_exists')
  LOOP
    EXECUTE format('DROP FUNCTION %s', r.sig);
    RAISE NOTICE 'dropped %', r.sig;
  END LOOP;
END $$;

-- ------------------------------------------------------------
-- 2. Users 表權限
-- ------------------------------------------------------------
DROP POLICY IF EXISTS "Enable insert for all users" ON "Users";
DROP POLICY IF EXISTS "Users can insert their own profile" ON "Users";
CREATE POLICY "Users can insert their own profile" ON "Users"
  FOR INSERT TO authenticated
  WITH CHECK ("Uid" = auth.uid());

-- 欄位層級權限：未登入者不可寫；登入者只能寫入/修改指定欄位
REVOKE INSERT, UPDATE, DELETE ON "Users" FROM anon;
REVOKE INSERT, UPDATE, DELETE ON "Users" FROM authenticated;
GRANT INSERT (nickname, is_seller, is_owner, "Uid") ON "Users" TO authenticated;
GRANT UPDATE (nickname, is_seller, is_owner)        ON "Users" TO authenticated;

-- Uid 唯一（一個 Auth 帳號只能對應一筆 Users）
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM "Users"
     WHERE "Uid" IS NOT NULL
     GROUP BY "Uid" HAVING count(*) > 1
  ) THEN
    RAISE WARNING 'Users.Uid 有重複資料，略過建立 UNIQUE 索引。請先清理重複後再執行本檔。';
  ELSE
    CREATE UNIQUE INDEX IF NOT EXISTS "Users_Uid_key" ON "Users" ("Uid");
  END IF;
END $$;

-- ------------------------------------------------------------
-- 3. 復原碼
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "User_Recovery_Codes" (
  "user_id"         uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  "code_hash"       text        NOT NULL,
  "created_at"      timestamptz NOT NULL DEFAULT now(),
  "failed_attempts" integer     NOT NULL DEFAULT 0,
  "locked_until"    timestamptz
);

-- 只能透過下方 SECURITY DEFINER 函式存取，前端不可直接讀寫
ALTER TABLE "User_Recovery_Codes" ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON "User_Recovery_Codes" FROM anon, authenticated;

-- 正規化：去掉分隔符號、轉大寫（使用者輸入時可含或不含 "-"）
CREATE OR REPLACE FUNCTION public._normalize_recovery_code(p_code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
$function$;

-- 產生 12 碼復原碼（格式 XXXX-XXXX-XXXX，排除易混淆的 I/O/0/1，約 60 bits 熵）
CREATE OR REPLACE FUNCTION public._generate_recovery_code_text()
 RETURNS text
 LANGUAGE plpgsql
 VOLATILE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- 32 字元
  v_bytes  bytea := gen_random_bytes(12);
  v_result text  := '';
  i int;
BEGIN
  FOR i IN 0..11 LOOP
    -- 256 可被 32 整除，取餘數不會有偏差
    v_result := v_result || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    IF i IN (3, 7) THEN
      v_result := v_result || '-';
    END IF;
  END LOOP;
  RETURN v_result;
END;
$function$;

-- 寫入（或覆蓋）某使用者的復原碼，回傳明碼
CREATE OR REPLACE FUNCTION public._store_new_recovery_code(p_user_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_code text := public._generate_recovery_code_text();
BEGIN
  INSERT INTO "User_Recovery_Codes" (user_id, code_hash, created_at, failed_attempts, locked_until)
  VALUES (p_user_id, crypt(public._normalize_recovery_code(v_code), gen_salt('bf', 10)), now(), 0, NULL)
  ON CONFLICT (user_id) DO UPDATE
    SET code_hash       = EXCLUDED.code_hash,
        created_at      = now(),
        failed_attempts = 0,
        locked_until    = NULL;
  RETURN v_code;
END;
$function$;

-- 內部函式不對外開放
REVOKE ALL ON FUNCTION public._normalize_recovery_code(text)     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._generate_recovery_code_text()     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._store_new_recovery_code(uuid)     FROM PUBLIC, anon, authenticated;

-- ------------------------------------------------------------
-- [前端] generate_recovery_code — 登入者以「目前密碼」確認後產生／換發復原碼
--   回傳 json：{ ok: true, recovery_code } 或 { ok: false, reason: 'wrong_password' }
--   （以 json 回傳而非 RAISE，避免 400 觸發前端的自動登出守衛）
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.generate_recovery_code(p_current_password text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_uid  uuid := auth.uid();
  v_hash text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN json_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT encrypted_password INTO v_hash FROM auth.users WHERE id = v_uid;

  IF v_hash IS NULL OR v_hash = '' OR crypt(coalesce(p_current_password, ''), v_hash) <> v_hash THEN
    RETURN json_build_object('ok', false, 'reason', 'wrong_password');
  END IF;

  RETURN json_build_object('ok', true, 'recovery_code', public._store_new_recovery_code(v_uid));
END;
$function$;

-- ------------------------------------------------------------
-- [前端] get_recovery_code_status — 目前登入者是否已設定復原碼（回傳建立時間或 NULL）
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_recovery_code_status()
 RETURNS timestamptz
 LANGUAGE sql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT created_at FROM "User_Recovery_Codes" WHERE user_id = auth.uid();
$function$;

-- ------------------------------------------------------------
-- [前端，未登入可用] reset_password_with_recovery_code
--   以「信箱 + 復原碼」重設密碼。
--   回傳 json：
--     { ok: true, recovery_code }            成功；附上新的復原碼（舊碼失效）
--     { ok: false, reason: 'invalid' }       信箱或復原碼錯誤（不區分，避免列舉信箱）
--     { ok: false, reason: 'locked' }        錯誤次數過多，暫時鎖定
--     { ok: false, reason: 'weak_password' } 新密碼少於 6 碼
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.reset_password_with_recovery_code(
  p_email text,
  p_recovery_code text,
  p_new_password text
)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  c_max_attempts constant int      := 5;
  c_lock_period  constant interval := interval '15 minutes';
  v_uid uuid;
  v_row "User_Recovery_Codes"%ROWTYPE;
BEGIN
  IF p_new_password IS NULL OR length(p_new_password) < 6 THEN
    RETURN json_build_object('ok', false, 'reason', 'weak_password');
  END IF;

  SELECT id INTO v_uid
    FROM auth.users
   WHERE lower(email) = lower(trim(coalesce(p_email, '')))
   LIMIT 1;

  IF v_uid IS NOT NULL THEN
    SELECT * INTO v_row FROM "User_Recovery_Codes" WHERE user_id = v_uid FOR UPDATE;
  END IF;

  IF v_row.user_id IS NULL THEN
    -- 信箱不存在或未設定復原碼：做一次等價的 bcrypt 運算，讓回應時間一致
    PERFORM crypt('dummy', gen_salt('bf', 10));
    RETURN json_build_object('ok', false, 'reason', 'invalid');
  END IF;

  IF v_row.locked_until IS NOT NULL AND v_row.locked_until > now() THEN
    RETURN json_build_object('ok', false, 'reason', 'locked');
  END IF;

  IF crypt(public._normalize_recovery_code(p_recovery_code), v_row.code_hash) <> v_row.code_hash THEN
    UPDATE "User_Recovery_Codes"
       SET failed_attempts = CASE WHEN failed_attempts + 1 >= c_max_attempts THEN 0
                                  ELSE failed_attempts + 1 END,
           locked_until    = CASE WHEN failed_attempts + 1 >= c_max_attempts THEN now() + c_lock_period
                                  ELSE NULL END
     WHERE user_id = v_uid;
    RETURN json_build_object('ok', false, 'reason', 'invalid');
  END IF;

  -- 驗證通過：更新密碼
  UPDATE auth.users
     SET encrypted_password = crypt(p_new_password, gen_salt('bf', 10)),
         updated_at         = now()
   WHERE id = v_uid;

  -- 撤銷該帳號所有既有登入（refresh token 會隨 session 一併刪除）
  BEGIN
    DELETE FROM auth.sessions WHERE user_id = v_uid;
  EXCEPTION WHEN undefined_table THEN
    NULL;
  END;

  -- 復原碼用過即作廢，換發新碼
  RETURN json_build_object('ok', true, 'recovery_code', public._store_new_recovery_code(v_uid));
END;
$function$;

-- 函式執行權限（Supabase 預設會把新函式開給 anon/authenticated，先全部收回再開）
REVOKE ALL ON FUNCTION public.generate_recovery_code(text)                         FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_recovery_code_status()                           FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reset_password_with_recovery_code(text, text, text)  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.generate_recovery_code(text)                        TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_recovery_code_status()                          TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_password_with_recovery_code(text, text, text) TO anon, authenticated;
