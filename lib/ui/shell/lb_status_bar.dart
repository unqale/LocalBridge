import 'package:flutter/material.dart';
import '../kit/lb_kit.dart';
import 'lb_backdrop.dart';

/// Span 28px bottom status bar (§5.3):
/// - Left: LED + single-word server status.
/// - Right: CPU, RAM, ↓ ↑ throughput, v3.1.0 (all monoS tabular),
///   plus quiet icon-only toggles with tooltips for Lite Mode & Protected Mode (no pills).
class LbStatusBar extends StatelessWidget {
  final bool online;
  final bool serverUp;
  final String? cpuText;
  final String ramText;
  final VoidCallback? onOpenDiagnostics;
  final String downText;
  final String upText;
  final int port;
  final String version;
  final bool liteMode;
  final bool protectedMode;
  final String? receiveLabel;
  final VoidCallback onToggleLiteMode;
  final VoidCallback onOpenSecuritySettings;
  final String Function(String) tr;

  const LbStatusBar({
    super.key,
    required this.online,
    required this.serverUp,
    this.cpuText,
    required this.ramText,
    this.onOpenDiagnostics,
    required this.downText,
    required this.upText,
    required this.port,
    required this.version,
    required this.liteMode,
    required this.protectedMode,
    this.receiveLabel,
    required this.onToggleLiteMode,
    required this.onOpenSecuritySettings,
    required this.tr,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final ready = online && serverUp;
    final ledColor = ready ? t.success : (!online ? t.inkFaint : t.danger);
    final statusWord = ready
        ? tr('statusOnline')
        : (!online ? tr('statusOffline') : tr('serverOff'));

    Widget sep() => Container(
          width: 1,
          height: 11,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: t.hairlineStrong,
        );

    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: hasWindowWash(context) ? t.transparent : t.sidebar,
        border: Border(
          top: BorderSide(color: t.hairline, width: lbHairlineWidth(context)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: ShapeDecoration(
              color: ledColor,
              shape: lbSquircleShape(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            statusWord,
            style: t.monoS.copyWith(color: ready ? t.inkMuted : ledColor),
          ),
          const Spacer(),
          if (w >= 860) ...[
            if (cpuText != null) ...[
              Text('CPU $cpuText', style: t.monoS.copyWith(color: t.inkFaint)),
              sep(),
            ],
            InkWell(
              key: const ValueKey('status-diagnostics-btn'),
              onTap: onOpenDiagnostics,
              borderRadius: BorderRadius.circular(LbRadius.chip),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text('RAM $ramText', style: t.monoS.copyWith(color: t.inkFaint)),
              ),
            ),
            sep(),
          ],
          if (w >= 640) ...[
            Text('↓ $downText  ↑ $upText', style: t.monoS.copyWith(color: t.inkMuted)),
            sep(),
          ],
          Tooltip(
            message: liteMode ? '${tr('liteMode')}: ON' : '${tr('liteMode')}: OFF',
            child: InkWell(
              key: const ValueKey('status-lite-toggle'),
              onTap: onToggleLiteMode,
              borderRadius: BorderRadius.circular(LbRadius.chip),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  PhosphorIconsRegular.lightning,
                  size: 14,
                  color: liteMode ? t.accent : t.inkFaint,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: receiveLabel ?? (protectedMode ? tr('protectedMode') : tr('autoAcceptActive')),
            child: InkWell(
              key: const ValueKey('status-security-btn'),
              onTap: onOpenSecuritySettings,
              borderRadius: BorderRadius.circular(LbRadius.chip),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  protectedMode
                      ? PhosphorIconsRegular.shieldCheck
                      : PhosphorIconsRegular.shield,
                  size: 14,
                  color: protectedMode ? t.success : t.warn,
                ),
              ),
            ),
          ),
          sep(),
          Text(version, style: t.monoS.copyWith(color: t.inkFaint)),
        ],
      ),
    );
  }
}
