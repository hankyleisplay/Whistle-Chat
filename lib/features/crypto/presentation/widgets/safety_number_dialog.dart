import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/crypto/presentation/crypto_controller.dart';

/// Signal-style 60-digit Safety Number verification dialog for confirming peer
/// identity keys out-of-band.
class SafetyNumberDialog extends ConsumerStatefulWidget {
  const SafetyNumberDialog({
    super.key,
    required this.peerUserId,
    required this.peerDisplayName,
  });

  final String peerUserId;
  final String peerDisplayName;

  @override
  ConsumerState<SafetyNumberDialog> createState() => _SafetyNumberDialogState();
}

class _SafetyNumberDialogState extends ConsumerState<SafetyNumberDialog> {
  SafetyNumberInfo? _info;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await ref
        .read(cryptoControllerProvider.notifier)
        .computePeerSafetyNumber(
          peerUserId: widget.peerUserId,
          peerDisplayName: widget.peerDisplayName,
        );
    if (!mounted) return;
    setState(() {
      _info = info;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cryptoState = ref.watch(cryptoControllerProvider);
    final isVerified = cryptoState.isPeerVerified(widget.peerUserId);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            isVerified
                ? Icons.verified_user_rounded
                : Icons.fingerprint_rounded,
            color: AppTheme.e2eeBadgeColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('驗證與 ${widget.peerDisplayName} 的安全碼'),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : _info == null
                ? const Text('尚未取得對方的裝置公鑰。')
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '請與對方透過語音或當面核對以下 60 位數安全碼。若雙方完全一致，即代表連線未遭中間人攻擊。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: SelectableText(
                            _info!.safetyNumber,
                            key: const Key('safety_number_digits'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              height: 1.7,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              _info!.prekeySignatureValid
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.warning_amber_rounded,
                              size: 16,
                              color: _info!.prekeySignatureValid
                                  ? AppTheme.e2eeBadgeColor
                                  : AppTheme.disappearingAmber,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _info!.prekeySignatureValid
                                    ? 'Ed25519 預金鑰簽章驗證通過'
                                    : '無法驗證預金鑰簽章',
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '你的金鑰指紋：${_info!.localFingerprint}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '對方金鑰指紋：${_info!.peerFingerprint}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
      actions: [
        if (_info != null)
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: _info!.safetyNumber.replaceAll('\n', ' ')),
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('已複製安全碼'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('複製'),
          ),
        if (_info != null)
          FilledButton.tonalIcon(
            key: const Key('toggle_verified_button'),
            onPressed: () => ref
                .read(cryptoControllerProvider.notifier)
                .togglePeerVerified(widget.peerUserId),
            icon: Icon(
              isVerified ? Icons.verified_rounded : Icons.check_rounded,
              size: 18,
            ),
            label: Text(isVerified ? '已驗證（點擊取消）' : '標記為已驗證'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('關閉'),
        ),
      ],
    );
  }
}
