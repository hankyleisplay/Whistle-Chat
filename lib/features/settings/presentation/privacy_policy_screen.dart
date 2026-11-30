import 'package:material_ui/material_ui.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';

/// Built-in Privacy Policy & Terms of Service page required for Google Play
/// and Apple App Store compliance.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('隱私權政策與服務條款')),
      body: AmbientBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const WhistleBrandMark(size: 40),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Whistle-Chat 隱私承諾',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '生效日期：2026-11-30',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const _PolicySection(
                          title: '1. 端對端加密（零知識儲存）',
                          body:
                              '你在 Whistle-Chat 傳送的文字、圖片、檔案與語音訊息，皆在裝置本地以 X25519 + XChaCha20-Poly1305 AEAD 加密後才上傳。伺服器僅保存密文與必要路由中繼資料，無法讀取你的對話內容；WebRTC 語音與視訊通話則由 DTLS-SRTP 全程加密。',
                        ),
                        const _PolicySection(
                          title: '2. 裝置私鑰與備份',
                          body:
                              '你的裝置私鑰只存放在作業系統安全區（Android Keystore / iOS Keychain / 桌面系統金鑰環）。若你主動使用金鑰備份功能，私鑰會先以你設定的密碼經過 PBKDF2-HMAC-SHA256 衍生金鑰加密。',
                        ),
                        const _PolicySection(
                          title: '3. 閱後即焚與資料刪除權',
                          body:
                              '開啟閱後即焚的訊息到期後會由客戶端與伺服器排程自動永久刪除。你隨時可在「設定與隱私 → 永久刪除帳號」一鍵移除伺服器上的個人檔案、公鑰、推播 Token、反應紀錄與本機快取。',
                        ),
                        const _PolicySection(
                          title: '4. 推播通知隱私',
                          body:
                              '背景推播僅傳送「收到新加密訊息」與發送者名稱，絕不在推播通道（FCM / APNs）中傳輸明文對話內容。',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppTheme.brandSeed,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
          ),
        ],
      ),
    );
  }
}
