# 展場 POS 系統（Exhibition POS）

為展覽攤位設計的銷售系統：攤主管理攤位與商品、賣家授權商品給攤主販售、現場結帳（斷網也能先結帳）、顧客掃 QR Code 查訂單，以及各種銷售／拆賬報表。

- 線上網址：<https://dent24.github.io/exhibition_pos/>
- 技術：Nuxt 3（純前端 SPA）＋ Vuetify ＋ Supabase（資料庫、登入、RPC）
- 架構細節請看 [ARCHITECTURE.md](ARCHITECTURE.md)

---

## 目錄

1. [使用注意事項](#1-使用注意事項)
2. [從零架設](#2-從零架設)
3. [日常開發](#3-日常開發)
4. [更新 GitHub Pages](#4-更新-github-pages)
5. [資料庫異動流程](#5-資料庫異動流程)
6. [常見問題](#6-常見問題)

---

## 1. 使用注意事項

### 帳號與密碼

- **註冊時會顯示一組「復原碼」（格式 `XXXX-XXXX-XXXX`），只會顯示這一次，請務必保存。**
  忘記密碼時要用「信箱＋復原碼」在「忘記密碼？」頁面重設，系統沒有寄信功能。
- 復原碼用過一次就會失效，重設成功後畫面會給一組新的，請再次保存。
- 遺失復原碼：登入後到「會員資料」頁，輸入目前密碼即可重新產生；舊的會立即失效。
- 2026-12 之前註冊的帳號沒有復原碼，請登入後到「會員資料」頁產生一組。
- 復原碼連續輸錯 5 次會鎖 15 分鐘。
- 重設密碼後，該帳號在所有裝置上都會被登出。
- 帳號已經登不進去、又沒有復原碼時，請管理員到「使用者管理」頁按「換發復原碼」，再把新的復原碼私下交給本人（見 [常見問題](#6-常見問題)）。

### 角色

- 每個帳號可以是「攤主」、「賣家」或兩者都是，可在「會員資料」頁切換。
- **攤主**：設定攤位、上架商品／組合包、POS 結帳、看銷售紀錄與賣家拆賬。
- **賣家**：建立自己的商品、授權給特定攤主販售、看自己商品的銷售統計。
- 賣家要先在「設定可售攤主」頁授權，攤主才能把該商品上架到攤位。
- **管理員**：可管理展覽、調整任何人的角色、幫使用者換發復原碼。管理員身分不能自己勾選，只能由其他管理員設定，第一位管理員要在 SQL Editor 設定（見 2.5）。

### 展覽與攤位

- **展覽本身（名稱、日期、地點）由管理員在「系統管理區 → 展覽管理」新增**，攤主無法自行新增展覽。
- 已經有攤主登記攤位的展覽不能刪除。
- **展覽開始日當天起，攤位商品就會鎖定，不能再新增、修改或刪除。** 請在開展前一天完成上架與定價。
- 「通販」攤位不綁展覽，沒有期限，隨時可以編輯。

### POS 結帳

- 平板／電腦開 `/pos` 會自動進桌面版，手機（寬度 < 600px）會進手機版。
- **斷網也能結帳**：訂單會先存在這台裝置的瀏覽器裡（畫面上方顯示「N 筆交易待同步」），網路恢復後會自動補送；在線時每 10 秒也會自動重試。
- ⚠️ **還有「待同步」訂單時，不要清除瀏覽器資料、不要用無痕視窗、不要換裝置**，否則這些訂單會遺失。收攤前請確認待同步數量歸零。
- 斷網期間顯示的庫存是本機估算值，多台裝置同時賣同一商品時可能超賣，連線後以資料庫為準。
- 如果伺服器拒絕某筆交易（例如換了別的帳號登入、商品已從攤位移除），POS 上方會出現紅色提示列出該筆品項。這筆**沒有寫入資料庫**，請到「攤位銷售紀錄」用「手動新增銷售」補登，再按「已處理」移除提示。
- 訂單編號格式為「攤位ID-日期時間-訂單ID」（2026-12 之前的舊訂單中間還多一段電話後三碼）。
- 顧客沒留電話時，系統會用預設電話 `0900000000`，這類訂單只要有連結就能直接查看明細。
- 顧客可掃結帳後的 QR Code，輸入手機後三碼查看訂單。
- 退貨請到「攤位銷售紀錄」刪除該筆紀錄，庫存會自動補回；漏登的單也可在同一頁用「手動新增銷售」補登。

### POS 結帳連結（給幫忙顧攤的人）

- 「設定參展攤位」每個攤位右側的連結圖示可以產生 **POS 結帳連結**，對方不用登入，用連結或掃 QR Code 就能開啟這個攤位的 POS 結帳。
- **連結只在指定日期當天有效**（台北時間 00:00～23:59），多天的展覽請每天各產生一個。可加上備註（例如收銀人員名字）方便辨識。
- 持有連結的人**只能看商品、結帳**，看不到銷售紀錄、不能退貨，也不能切換到其他攤位。
- 連結外流或人員更換時，到同一個視窗按「撤銷」，連結立即失效。
- ⚠️ 用連結離線結帳時，請在**當天**網路恢復、確認「待同步」歸零。連結過期或被撤銷後，還沒上傳的交易會被拒絕，出現在紅色提示中，需要攤主手動補登。
- 透過連結建立的訂單會記錄是哪個連結（`Orders.pos_share_link_id`），連結清單會顯示每個連結的結帳筆數。

### 拆賬

- 「賣家拆賬」報表以商品的**原價**計算各賣家應得金額，不是用展售價。

### 其他

- 系統偵測到資料庫回應 400 錯誤時會自動登出，重新登入即可。

---

## 2. 從零架設

以下是在一個全新環境（新的 Supabase 專案＋新的 GitHub repo）架起整套系統的步驟。只是要更新現有網站的話，請直接看 [第 4 節](#4-更新-github-pages)。

### 2.1 需要的工具

- Node.js 20 以上（目前開發用 v24）
- Git，以及對 GitHub repo 的推送權限
- 一個 Supabase 專案（免費方案即可）

### 2.2 建立 Supabase 資料庫

1. 到 <https://supabase.com> 建立新專案。
2. 進入 **SQL Editor**，**依序**貼上並執行以下檔案（每個檔案各執行一次）：

   | 順序 | 檔案 | 內容 |
   |---|---|---|
   | 1 | [`supabase/migrations/001_schema.sql`](supabase/migrations/001_schema.sql) | 資料表結構 |
   | 2 | [`supabase/migrations/002_functions.sql`](supabase/migrations/002_functions.sql) | 結帳、退貨、查訂單等函式 |
   | 3 | [`supabase/migrations/003_rls.sql`](supabase/migrations/003_rls.sql) | 資料列權限（RLS） |
   | 4 | [`supabase/migrations/005_account_security.sql`](supabase/migrations/005_account_security.sql) | 復原碼與帳號權限 |
   | 5 | [`supabase/migrations/006_sales_security.sql`](supabase/migrations/006_sales_security.sql) | 結帳／退貨權限、訂單不公開、移除舊函式 |
   | 6 | [`supabase/migrations/007_admin.sql`](supabase/migrations/007_admin.sql) | 管理員角色與管理功能 |
   | 7 | [`supabase/migrations/008_pos_share_links.sql`](supabase/migrations/008_pos_share_links.sql) | POS 一日結帳連結 |

   > `004` 已併入 `001`，全新架設不需要另外執行。
   > `001`～`003` 只適用於**全新空白資料庫**，不要對已有資料的正式庫執行。

3. 進入 **Authentication → Sign In / Providers → Email**：
   - 開啟 **Enable Email provider**。
   - **關閉 Confirm email**。系統沒有寄信服務；若開著，新註冊的帳號會無法建立會員資料。
4. 進入 **Authentication → URL Configuration**，把 **Site URL** 設為網站網址，例如 `https://<GitHub 帳號>.github.io/exhibition_pos/`。
5. 進入 **Project Settings → API**，記下：
   - **Project URL**
   - **anon / public key**（⚠️ 不要用 `service_role` key，前端的 key 會被打包進網頁，任何人都看得到）

### 2.3 下載程式並設定環境變數

```bash
git clone https://github.com/Dent24/exhibition_pos.git
```

```bash
cd exhibition_pos
```

```bash
npm install
```

在專案根目錄建立 `.env`（已列在 `.gitignore`，不會被 commit）：

```env
SUPABASE_URL=https://xxxxxxxx.supabase.co
SUPABASE_KEY=<anon public key>
```

### 2.4 本機啟動確認

```bash
npm run dev
```

打開 <http://localhost:3000/exhibition_pos/>，註冊一個帳號、保存復原碼、登入，確認能正常進入首頁。

### 2.5 設定第一位管理員並新增展覽

1. 用網站註冊你自己的帳號。
2. 到 Supabase **SQL Editor** 執行（信箱換成你的）：

   ```sql
   UPDATE "Users" SET is_admin = true
    WHERE "Uid" = (SELECT id FROM auth.users WHERE email = 'you@example.com');
   ```

3. 重新登入網站，側邊選單會出現「系統管理區」。到「展覽管理」新增展覽，攤主就能在「設定參展攤位」選擇這個展覽。

之後要新增其他管理員，直接在「使用者管理」頁打開對方的「管理員」開關即可。

### 2.6 設定 GitHub Pages

1. 如果 repo 名稱不是 `exhibition_pos`，請修改 [`nuxt.config.ts`](nuxt.config.ts) 的 `app.baseURL` 為 `/<repo 名稱>/`。
2. 第一次部署（見 [第 4 節](#4-更新-github-pages)）會自動建立 `gh-pages` 分支。
3. 到 GitHub repo → **Settings → Pages**：
   - Source 選 **Deploy from a branch**
   - Branch 選 **`gh-pages`**、資料夾選 **`/ (root)`**
4. 等一兩分鐘，網站會出現在 `https://<GitHub 帳號>.github.io/<repo 名稱>/`。

---

## 3. 日常開發

| 指令 | 用途 |
|---|---|
| `npm run dev` | 啟動開發伺服器，網址 <http://localhost:3000/exhibition_pos/> |
| `npm run build` | 建置，可用來檢查有沒有編譯錯誤 |
| `npm run generate` | 產出靜態網站到 `.output/public` |
| `npm run preview` | 本機預覽建置結果 |
| `npm run deploy` | 產出靜態網站並推上 GitHub Pages |
| `npm run db:types` | 從線上資料庫重新產生 [`types/database.ts`](types/database.ts)（需先 `supabase login`） |

注意：本機開發連的是 `.env` 裡的 Supabase，也就是**正式資料庫**。測試時建立的帳號、訂單都會是真的資料。

---

## 4. 更新 GitHub Pages

網站是把 `npm run generate` 產出的靜態檔推到 `gh-pages` 分支來發布的。**推送 `main` 分支不會自動更新網站**，每次都要手動執行部署。

### 每次更新的步驟

1. 確認在 `main` 分支、程式已 commit：

   ```bash
   git status
   ```

2. 確認 `.env` 存在且是正式環境的 URL 與 key。部署時會把這兩個值打包進網頁，`.env` 缺少或填錯會讓網站連不到資料庫。

3. 部署：

   ```bash
   npm run deploy
   ```

   這個指令會：
   1. 執行 `nuxi generate`，把網站產出到 `.output/public`
   2. 用 `gh-pages` 套件把 `.output/public` 推到 GitHub 的 `gh-pages` 分支

4. 把原始碼也推上去，讓 `main` 與線上版本一致：

   ```bash
   git push origin main
   ```

5. 等 1～2 分鐘後打開網站確認。看到的還是舊版的話，用強制重新整理（Mac：`Cmd + Shift + R`，Windows：`Ctrl + F5`）。

### 部署時的注意事項

- **展覽進行中盡量不要部署。** 部署本身不會清掉 POS 裝置裡的待同步訂單，但新版若有問題會直接影響現場結帳。
- **前端改動若需要搭配資料庫異動，先跑資料庫 migration，再部署前端**（見 [第 5 節](#5-資料庫異動流程)）。
- 部署需要對 repo 有推送權限；`gh-pages` 會沿用你本機 git 的登入方式。
- 回到前一版：checkout 舊的 commit 後再執行一次 `npm run deploy`，然後切回 `main`。

---

## 5. 資料庫異動流程

1. 在 `supabase/migrations/` 新增檔案，編號接續最後一號（目前為 `008`），例如 `009_xxx.sql`。
   函式要回報錯誤時，用 `RAISE ... USING ERRCODE = 'PT403'`（權限）／`'PT422'`（資料錯誤）／`'PT404'`（找不到），**不要用一般錯誤碼**：一般錯誤會變成 HTTP 400，觸發前端自動登出。
2. 寫法要能對**已有資料的正式庫**安全執行，並且最好可以重複執行，例如用 `CREATE OR REPLACE`、`DROP POLICY IF EXISTS`、`IF NOT EXISTS`。
3. 到 Supabase **SQL Editor** 貼上執行，確認沒有錯誤或警告訊息。
4. 有新增或修改 RPC 函式時，同步更新 [`types/database.ts`](types/database.ts) 的 `Functions` 區塊（或執行 `npm run db:types`）。
5. 部署前端（第 4 節）。
6. commit migration 檔，讓 repo 記錄目前資料庫的樣子。

---

## 6. 常見問題

**Q：使用者忘記密碼又沒有復原碼怎麼辦？**
管理員到「系統管理區 → 使用者管理」，找到該帳號按「換發復原碼」，把畫面上的復原碼私下交給本人。對方到登入頁的「忘記密碼？」輸入信箱與這組復原碼，就能設定新密碼。復原碼被鎖定（輸錯太多次）時，換發也會一併解鎖。

**Q：管理員自己忘記密碼又沒有復原碼？**
請另一位管理員幫你換發。如果只有你一位管理員，到 Supabase → **Authentication → Users** 找到該帳號，直接設定新密碼。

**Q：新註冊時出現「帳號已建立但尚未登入」？**
Supabase 的 **Confirm email** 沒有關閉，請照 2.2 第 3 步關閉。已經卡住的帳號，到 Authentication → Users 手動確認信箱，請使用者登入後，由管理員到 `Users` 表補上該帳號的資料（`nickname`、`is_owner`、`is_seller`、`Uid`）。

**Q：攤位商品突然不能修改？**
展覽已經開始（開始日當天起鎖定）。這是設計上的保護；真的需要修改時，請管理員在 Supabase 調整。

**Q：網站打開是空白頁或 404？**
- 檢查 `nuxt.config.ts` 的 `app.baseURL` 是否等於 `/<repo 名稱>/`。
- 檢查 GitHub → Settings → Pages 是否指向 `gh-pages` 分支。

**Q：POS 一直顯示「待同步」？**
確認裝置有網路，並且登入狀態還在（被登出時送不出去，重新登入後會繼續補送）。不要清除瀏覽器資料。

---

## 資料表一覽

| 資料表 | 說明 |
|---|---|
| `Users` | 會員（`Uid` 對應 Supabase Auth 帳號、`is_owner` 攤主、`is_seller` 賣家、`nickname`） |
| `User_Recovery_Codes` | 密碼復原碼（只存雜湊，前端無法直接讀取） |
| `Products` | 賣家的商品（原價、總庫存） |
| `Product_Permissions` | 賣家授權哪些攤主可以販售哪些商品 |
| `Exhibitions` | 展覽（由管理員在「展覽管理」頁新增） |
| `Exhibition_Booths` | 攤位（展覽攤位或通販攤位） |
| `Exhibition_Product_Details` | 攤位上架的商品／組合包與展售價 |
| `Product_Bundles`、`Bundle_Items` | 組合包與其內含商品 |
| `Orders` | 訂單（訂單編號、付款方式、電話、查詢用 token） |
| `Sales_Records` | 每筆訂單的品項與數量 |
| `Pos_Share_Links` | POS 一日結帳連結（由攤主在「設定參展攤位」產生） |

完整欄位見 [`supabase/migrations/001_schema.sql`](supabase/migrations/001_schema.sql)。
