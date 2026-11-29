# Whistle-Chat

**Whistle-Chat** 是一款以 **Flutter + Supabase** 打造的跨平台端對端加密（E2EE）即時通訊軟體，支援 **Android、iOS、Web 與 Desktop（Linux / macOS / Windows）**。

## 核心架構與開發階段

- **Phase 1（已完成）：** 全平台 Flutter 專案骨架、響應式介面（桌面/網頁雙欄、手機單欄）、登入/註冊/個人檔案與主題切換、本地 Demo 模式與 Supabase PostgreSQL + RLS 初始 Schema。
- **Phase 2（已完成）：** Supabase Realtime（`Postgres Changes` 即時收發、`Presence` 線上狀態、`Broadcast` 正在輸入中）、群組成員管理（搜尋 / 邀請 / 移出）、已讀回執（`mark_conversation_read` RPC）、Drift SQLite 本地離線快取與樂觀訊息更新（失敗可重試）。
- **Phase 3（已完成）：** 端對端加密（`X25519` 金鑰交換 + `Ed25519` 簽章預金鑰 + `HKDF-SHA256` + `XChaCha20-Poly1305 AEAD`、群組 Sender Key 封裝、60 位數安全碼驗證、PBKDF2 密碼加密金鑰備份與還原）與閱後即焚雙端自動清理（前端定時清除 + `pg_cron` 排程）。
- **Phase 4（已完成）：** 客戶端加密多媒體、圖片/影片/檔案與語音訊息（每檔獨立隨機金鑰 `XChaCha20-Poly1305` 加密 + `SHA-256` 完整性驗證、私有 Supabase Storage `encrypted-attachments`、內嵌語音錄製波形列與解密圖片燈箱預覽）。
- **Phase 5（已完成）：** 基於 WebRTC（`flutter_webrtc` + DTLS-SRTP 原生媒體加密 + Supabase Realtime Broadcast SDP/ICE 信令）的即時語音與視訊通話，支援靜音、擴音、鏡頭開關/前後切換與可自訂 STUN / TURN 中繼伺服器。

## 目錄結構

```text
lib/
  app/                 # App 入口與 GoRouter 路由守衛
  core/                # 設定、Material 3 主題、響應式斷點
  features/
    auth/              # 登入、註冊與個人檔案（Mock / Supabase 雙實作）
    chat/              # 對話列表、聊天室、閱後即焚計時器與狀態管理
    settings/          # 個人設定、深淺主題與加密狀態
    crypto/            # Phase 3 E2EE 介面契約
    media/             # Phase 4 加密媒體介面契約
    call/              # Phase 5 WebRTC 通話信令介面契約
supabase/
  config.toml
  migrations/          # PostgreSQL Schema、RLS 政策、Realtime 與私密 Storage Bucket
```

## 線上試用（GitHub Pages）

推送至 `main` 後，GitHub Actions（`.github/workflows/deploy-web.yml`）會自動執行 `flutter analyze`、`flutter test` 並部署 Web 版至：

- https://hankyleisplay.github.io/Whistle-Chat/

未設定 Secrets 時預設以**本地 Demo 模式**啟動（可一鍵預覽所有功能）；若要連線至正式 Supabase 後端，可在 GitHub 儲存庫的 **Settings → Secrets and variables → Actions** 新增 `SUPABASE_URL` 與 `SUPABASE_ANON_KEY`（選填 `TURN_URL`、`TURN_USERNAME`、`TURN_CREDENTIAL`）後重新觸發工作流程。

## 快速開始

### 1. 本地 Demo 模式（免設定後端即可預覽）

```bash
flutter pub get
flutter run -d chrome   # 或 linux / android / ios / macos / windows
```

啟動後點選「**一鍵進入 Demo 預覽**」即可直接體驗響應式聊天室與設定畫面。

### 2. 連線至 Supabase 後端

1. 參考 `.env.example` 準備你的 `SUPABASE_URL` 與 `SUPABASE_ANON_KEY`。
2. 推送資料庫 migration 至你的 Supabase 專案（或以 `supabase start` 啟動本地 Supabase）：
   ```bash
   supabase db push
   ```
3. 使用 `--dart-define` 啟動應用程式：
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=your-supabase-anon-key
   ```

## 測試與靜態分析

```bash
flutter analyze
flutter test
```