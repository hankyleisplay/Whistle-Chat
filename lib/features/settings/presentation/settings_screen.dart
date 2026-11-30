import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/theme/theme_controller.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';
import 'package:whistle_chat/features/crypto/presentation/crypto_controller.dart';
import 'package:whistle_chat/features/notifications/data/push_notification_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _displayNameController;
  late final TextEditingController _statusController;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    _displayNameController = TextEditingController(text: user?.displayName ?? '');
    _statusController = TextEditingController(text: user?.statusMessage ?? '');
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _statusController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final ok = await ref.read(authControllerProvider.notifier).updateProfile(
          displayName: _displayNameController.text,
          statusMessage: _statusController.text,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? '已更新個人檔案' : '更新失敗，請稍後再試'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showExportBackupDialog() async {
    final passphraseController = TextEditingController();
    String? exportedPayload;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('匯出加密金鑰備份'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '備份會使用 PBKDF2-HMAC-SHA256（100,000 次迭代）與 XChaCha20-Poly1305 加密你的裝置私鑰。請妥善保管密碼與備份字串。',
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('backup_passphrase_input'),
                      controller: passphraseController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: '設定備份密碼（至少 8 個字元）',
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (exportedPayload != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SelectableText(
                          exportedPayload!,
                          key: const Key('exported_backup_text'),
                          maxLines: 4,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (exportedPayload != null)
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: exportedPayload!),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已複製加密金鑰備份字串'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('複製'),
                  ),
                FilledButton(
                  key: const Key('generate_backup_button'),
                  onPressed: () async {
                    try {
                      final payload = await ref
                          .read(cryptoControllerProvider.notifier)
                          .exportKeyBackup(passphraseController.text);
                      setDialogState(() {
                        exportedPayload = payload;
                        errorText = null;
                      });
                    } on E2eeException catch (e) {
                      setDialogState(() => errorText = e.message);
                    }
                  },
                  child: const Text('產生備份'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('關閉'),
                ),
              ],
            );
          },
        );
      },
    );
    passphraseController.dispose();
  }

  Future<void> _showRestoreBackupDialog() async {
    final payloadController = TextEditingController();
    final passphraseController = TextEditingController();
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('從備份還原裝置金鑰'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: payloadController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '貼上備份字串（whistle-backup-v1:...）',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passphraseController,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: '備份密碼'),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(cryptoControllerProvider.notifier)
                          .importKeyBackup(
                            backupPayload: payloadController.text,
                            passphrase: passphraseController.text,
                          );
                      if (!dialogContext.mounted) return;
                      Navigator.of(dialogContext).pop();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已成功還原裝置加密金鑰！'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    } on E2eeException catch (e) {
                      setDialogState(() => errorText = e.message);
                    }
                  },
                  child: const Text('還原'),
                ),
              ],
            );
          },
        );
      },
    );
    payloadController.dispose();
    passphraseController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final cryptoState = ref.watch(cryptoControllerProvider);
    final user = authState.user;
    final themeMode = ref.watch(themeModeProvider);
    final config = ref.watch(appConfigProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('設定與隱私')),
      body: AmbientBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            GradientAvatar(
                              seed: user?.id ?? 'self',
                              initials: user?.initials ?? 'W',
                              radius: 28,
                              isOnline: true,
                            ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.displayName ?? '未登入',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '@${user?.username ?? 'guest'} • ${user?.email ?? ''}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _displayNameController,
                        decoration: const InputDecoration(labelText: '顯示名稱'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _statusController,
                        decoration: const InputDecoration(labelText: '個人狀態'),
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: authState.isLoading ? null : _saveProfile,
                          child: const Text('儲存變更'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '外觀主題',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('系統'),
                            icon: Icon(Icons.brightness_auto_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('淺色'),
                            icon: Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('深色'),
                            icon: Icon(Icons.dark_mode_outlined),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(selection.first);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.verified_user_outlined,
                            color: AppTheme.e2eeBadgeColor,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '端對端加密與金鑰管理',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('後端連線模式'),
                        subtitle: Text(config.backendLabel),
                        trailing: Icon(
                          config.isSupabaseConfigured
                              ? Icons.cloud_done_outlined
                              : Icons.science_outlined,
                        ),
                      ),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('加密演算法（已啟用）'),
                        subtitle: Text('X25519 + Ed25519 + XChaCha20-Poly1305 AEAD'),
                        trailing: Icon(
                          Icons.lock_rounded,
                          color: AppTheme.e2eeBadgeColor,
                        ),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('本機金鑰指紋（Ed25519）'),
                        subtitle: SelectableText(
                          cryptoState.localFingerprint ?? '正在初始化裝置金鑰…',
                          key: const Key('local_key_fingerprint'),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(Icons.fingerprint_rounded),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            key: const Key('open_export_backup_button'),
                            onPressed: _showExportBackupDialog,
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('匯出加密金鑰備份'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _showRestoreBackupDialog,
                            icon: const Icon(Icons.restore_rounded, size: 18),
                            label: const Text('從備份還原金鑰'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _PushNotificationsCard(),
              const SizedBox(height: 16),
              _WebRtcIceCard(),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      key: const Key('open_privacy_policy_button'),
                      leading: const Icon(Icons.policy_outlined),
                      title: const Text('隱私權政策與服務條款'),
                      subtitle: const Text('檢視零知識加密承諾與資料刪除權利'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/privacy'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('delete_account_button'),
                      leading: Icon(
                        Icons.delete_forever_outlined,
                        color: colorScheme.error,
                      ),
                      title: Text(
                        '永久刪除帳號',
                        style: TextStyle(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text('立即清除個人檔案、裝置金鑰、推播 Token 與本機快取'),
                      onTap: () => _confirmDeleteAccount(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  side: BorderSide(
                    color: colorScheme.error.withValues(alpha: 0.5),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('登出帳號'),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('確定要永久刪除帳號？'),
        content: const Text(
          '此操作無法復原。系統會永久刪除你的個人檔案、公開金鑰、群組成員關聯、推播 Token 以及此裝置上的本地快取與私鑰。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('確認永久刪除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final err = await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(this.context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
  }
}

class _PushNotificationsCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pushState = ref.watch(pushNotificationControllerProvider);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active_outlined),
                const SizedBox(width: 8),
                Text(
                  '背景加密推播通知（FCM）',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('啟用背景訊息與來電提醒'),
              subtitle: Text(pushState.statusLabel),
              value: pushState.enabled,
              onChanged: (value) => ref
                  .read(pushNotificationControllerProvider.notifier)
                  .setEnabled(value),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebRtcIceCard extends ConsumerStatefulWidget {
  @override
  ConsumerState<_WebRtcIceCard> createState() => _WebRtcIceCardState();
}

class _WebRtcIceCardState extends ConsumerState<_WebRtcIceCard> {
  late final TextEditingController _turnUrlController;
  late final TextEditingController _turnUserController;
  late final TextEditingController _turnCredController;

  @override
  void initState() {
    super.initState();
    final ice = ref.read(iceServerSettingsProvider);
    _turnUrlController = TextEditingController(text: ice.turnUrl);
    _turnUserController = TextEditingController(text: ice.turnUsername);
    _turnCredController = TextEditingController(text: ice.turnCredential);
  }

  @override
  void dispose() {
    _turnUrlController.dispose();
    _turnUserController.dispose();
    _turnCredController.dispose();
    super.dispose();
  }

  void _save() {
    ref.read(iceServerSettingsProvider.notifier).updateTurn(
          turnUrl: _turnUrlController.text,
          turnUsername: _turnUserController.text,
          turnCredential: _turnCredController.text,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已更新 WebRTC STUN / TURN 中繼伺服器設定'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ice = ref.watch(iceServerSettingsProvider);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.settings_input_antenna_rounded),
                const SizedBox(width: 8),
                Text(
                  'WebRTC 通話網路（STUN / TURN）',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '預設 STUN：${ice.stunUrls.join(', ')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _turnUrlController,
              decoration: const InputDecoration(
                labelText: '自訂 TURN 伺服器（選填，例如 turn:turn.example.com:3478）',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _turnUserController,
                    decoration: const InputDecoration(labelText: 'TURN 帳號'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _turnCredController,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'TURN 密碼'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: _save,
                child: const Text('儲存 TURN 設定'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

