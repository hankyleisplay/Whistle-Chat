# Whistle-Chat

**Whistle-Chat** 是一款以 **Flutter + Supabase** 打造的跨平台端對端加密（E2EE）即時通訊軟體，支援 **Android、iOS、Web 與 Desktop（Linux / macOS / Windows）**。

## 核心架構與開發階段

- **Phase 1（已完成）：** 全平台 Flutter 專案骨架、響應式介面（桌面/網頁雙欄、手機單欄）、登入/註冊/個人檔案與主題切換、本地 Demo 模式與 Supabase PostgreSQL + RLS 初始 Schema。
- **Phase 2（已完成）：** Supabase Realtime（`Postgres Changes` 即時收發、`Presence` 線上狀態、`Broadcast` 正在輸入中）、群組成員管理（搜尋 / 邀請 / 移出）、已讀回執（`mark_conversation_read` RPC）、Drift SQLite 本地離線快取與樂觀訊息更新（失敗可重試）。
- **Phase 3（已完成）：** 端對端加密（`X25519` 金鑰交換 + `Ed25519` 簽章預金鑰 + `HKDF-SHA256` + `XChaCha20-Poly1305 AEAD`、群組 Sender Key 封裝、60 位數安全碼驗證、PBKDF2 密碼加密金鑰備份與還原）與閱後即焚雙端自動清理（前端定時清除 + `pg_cron` 排程）。
- **Phase 4（已完成）：** 客戶端加密多媒體、圖片/影片/檔案與語音訊息（每檔獨立隨機金鑰 `XChaCha20-Poly1305` 加密 + `SHA-256` 完整性驗證、私有 Supabase Storage `encrypted-attachments`、內嵌語音錄製波形列與解密圖片燈箱預覽）。
- **Phase 5（已完成）：** 基於 WebRTC（`flutter_webrtc` + DTLS-SRTP 原生媒體加密 + Supabase Realtime Broadcast SDP/ICE 信令）的即時語音與視訊通話，支援靜音、擴音、鏡頭開關/前後切換與可自訂 STUN / TURN 中繼伺服器。

- **Production Readiness（正式版強化，已完成）：**
  - 真實 Supabase 後端邏輯：群組 Sender Key 封裝/解封與成員異動自動輪換（Forward Secrecy）、`get_my_conversations()` RPC（即時未讀數、成員數與解密最新預覽）、`find_or_create_direct_conversation()` 去重 1:1 聊天、`fetchMessages` 附件與反應聯集還原、配置正式後端或 `--dart-define=ENABLE_DEMO_MODE=false` 自動隱藏 Demo 介面。
  - 日常聊天與商店合規：長按訊息互動（回覆引用、6 種 Emoji 快速反應、複製、刪除自己訊息）、歷史訊息分頁載入、離線/重連提示橫幅、忘記密碼（Email 重設）、永久刪除帳號（`delete_my_account` RPC + 本地金鑰與資料庫徹底清除）與隱私權政策頁（`/privacy`）。
  - 背景推播架構：`device_push_tokens` 資料表 + RLS、`PushNotificationController` 與零明文隱私保護 FCM v1 Supabase Edge Function（`supabase/functions/send-push-notification/index.ts`）。
  - 品牌與發行封裝：全平台品牌圖示（Android Adaptive Icon / iOS / macOS / Web PWA）、深色曜石黑 Android 啟動畫面、R8 程式碼混淆與資源瘦身（`proguard-rules.pro`）、支援 `--split-per-abi` APK 與 Play Store `.aab` 正式簽章打包。

## 目錄結構

```text
lib/
  app/                 # App 入口與 GoRouter 路由守衛（含公開 /privacy）
  core/                # 設定、深邃曜石黑主題、離線 Drift/Memory 快取
  features/
    auth/              # 登入、註冊、忘記密碼與刪除帳號（Mock / Supabase 雙實作）
    chat/              # 對話列表、聊天室、回覆/反應/刪除、閱後即焚與即時連線狀態
    settings/          # 個人設定、推播開關、隱私權政策、加密金鑰備份與刪除帳號
    notifications/     # 跨平台推播權杖註冊與管理
    crypto/            # E2EE（X25519 / Ed25519 / HKDF / XChaCha20-Poly1305 / Sender Keys）
    media/             # 客戶端加密多媒體與語音錄製
    call/              # WebRTC 語音/視訊通話與 Realtime 信令
supabase/
  config.toml
  functions/           # FCM v1 隱私推播 Edge Function
  migrations/          # PostgreSQL Schema、RLS 政策、RPC、Realtime 與私密 Storage Bucket
```

## 線上試用（GitHub Pages）

推送至 `main` 後，GitHub Actions（`.github/workflows/deploy-web.yml`）會自動執行 `flutter analyze`、`flutter test` 並部署 Web 版至：

- https://hankyleisplay.github.io/Whistle-Chat/

未設定 Secrets 時預設以**本地 Demo 模式**啟動（可一鍵預覽所有功能）；若要連線至正式 Supabase 後端，可在 GitHub 儲存庫的 **Settings → Secrets and variables → Actions** 新增 `SUPABASE_URL` 與 `SUPABASE_ANON_KEY`（選填 `TURN_URL`、`TURN_USERNAME`、`TURN_CREDENTIAL`）後重新觸發工作流程（設定 `SUPABASE_URL` 後將自動隱藏所有 Demo 按鈕）。

## 快速開始

### 1. 本地 Demo 模式（免設定後端即可預覽）

```bash
flutter pub get
flutter run -d chrome   # 或 linux / android / ios / macos / windows
```

啟動後點選「**一鍵進入 Demo 預覽**」即可直接體驗響應式聊天室與設定畫面。

### 2. 連線至正式 Supabase 後端與推播

1. 參考 `.env.example` 準備你的 `SUPABASE_URL` 與 `SUPABASE_ANON_KEY`。
2. 推送所有資料庫 migration（含 RPC、訊息反應與推播權杖資料表）至你的 Supabase 專案：
   ```bash
   supabase db push
   ```
3. （選填）部署隱私保護背景推播 Edge Function（僅傳送「你有一則新的加密訊息」，不洩漏明文）：
   ```bash
   supabase secrets set FCM_PROJECT_ID=your-firebase-project \
     FCM_CLIENT_EMAIL=firebase-adminsdk@your-firebase-project.iam.gserviceaccount.com \
     FCM_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
   supabase functions deploy send-push-notification
   ```
4. 使用 `--dart-define` 啟動或打包正式版應用程式：
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=your-supabase-anon-key \
     --dart-define=ENABLE_DEMO_MODE=false
   ```

### 3. Android 正式簽章與瘦身打包（R8 + Split APK / Play Store AAB）

準備本機 `android/key.properties`（已被 `.gitignore` 忽略，請勿提交）後執行：

```bash
# 產生各 CPU 架構精簡 APK（推薦真機安裝 arm64-v8a）
flutter build apk --release --split-per-abi

# 產生 Google Play Console 上架用 App Bundle（.aab）
flutter build appbundle --release
```

## 測試與靜態分析

```bash
flutter analyze
flutter test
```