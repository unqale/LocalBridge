import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../ui/kit/lb_kit.dart';
import '../ui/kit/span_dial.dart';
import '../ui/kit/span_progress.dart';

class ProtectModeTile extends StatelessWidget {
  const ProtectModeTile({super.key, required this.settings});
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Material(type: MaterialType.transparency, child: ListenableBuilder(
      listenable: settings, builder: (_, _) => SwitchListTile(
        key: const ValueKey('protect-mode'),
        secondary: Icon(Icons.verified_user_outlined, color: settings.protectMode ? t.success : t.inkMuted),
        title: Text('Protect Mode', style: t.bodyMedium),
        subtitle: Text(settings.language == AppLang.turkish
            ? 'Uygulamalar arası bağlantıda TLS zorunlu. Gelen dosyalarda onay iste ve riskli uzantıları engelle. QR paylaşımları ayrı yönetilir.'
            : 'Require TLS for incoming app connections, ask before receiving files and block risky extensions. QR sharing is separate.', style: t.caption),
        value: settings.protectMode,
        onChanged: (v) => settings.update(() => settings.protectMode = v),
      )));
  }
}

/// LocalBridge v3.1.0 Home — "Bridge Console" (§6.1).
///
/// Three architectural layers:
/// 1. Hero Plate (cut-corner cl): Left 38% greeting, FittedBox displayXl alias,
///    status readout & primary Keystone + Scan; Right 62% interactive SpanDial.
/// 2. Unified Action Rail: single hairline-divided plate (Send Files 2× Keystone,
///    QR Share, Create Link, Add Device).
/// 3. Bottom 8/4 Grid: Nearby Ledger + Recent Activity timeline (left 8),
///    Bridge Health 2×2 engineering readouts + 3 Quick Settings Mandals (right 4).
///    Active transfers expand smoothly into a live Transfer Deck right below Hero.
class HomeDashboardPage extends StatefulWidget {
  final DropService svc;
  final int unreadChats;
  final VoidCallback onSendFiles;
  final void Function(Device) onSendToDevice;
  final VoidCallback onOpenQrShare;
  final VoidCallback onCreateLink;
  final VoidCallback onAddDevice;
  final void Function(Device) onOpenChat;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenDevices;

  const HomeDashboardPage({
    super.key,
    required this.svc,
    required this.unreadChats,
    required this.onSendFiles,
    required this.onSendToDevice,
    required this.onOpenQrShare,
    required this.onCreateLink,
    required this.onAddDevice,
    required this.onOpenChat,
    required this.onOpenHistory,
    required this.onOpenSettings,
    required this.onOpenDevices,
  });

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  int _deviceFilter = 0;
  String? _selectedAddress;
  String? _hoveredAddress;
  int _historyFilter = 0; // 0: All, 1: Sent, 2: Received

  Future<void> _revealFile(HistoryItem h) async {
    final path = h.path;
    if (path == null || path.isEmpty) return;
    final tr = widget.svc.cfg.tr;
    var exists = false;
    try {
      exists = File(path).existsSync();
    } catch (_) {}
    if (!mounted) return;
    if (!exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('historyFileMissing'))),
      );
      return;
    }
    await PlatformBridge.revealFile(path);
  }

  void _showNotificationsDialog() {
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final share = svc.share;
    final pending = share?.pendingApprovals ?? const <QrPendingApproval>[];
    final t = LbTokens.of(context);

    showLbDialog<void>(
      context: context,
      builder: (ctx) => LbDialog(
        icon: PhosphorIconsRegular.bell,
        title: tr('qrPendingApprovals'),
        subtitle: pending.isEmpty ? tr('noRecentActivity') : null,
        maxWidth: 460,
        actions: [
          LbButton(
            label: tr('close'),
            variant: LbButtonVariant.secondary,
            compact: true,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
        child: pending.isEmpty
            ? Text(tr('activeTransfersEmpty'), style: t.bodyS)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final req in pending) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: t.raised,
                        borderRadius: BorderRadius.circular(LbRadius.sm),
                        border: Border.all(color: t.warn.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(req.receiverDevice, style: t.bodyMedium),
                                const SizedBox(height: 2),
                                Text('${req.receiverIp} · ${req.summary}', style: t.monoS),
                              ],
                            ),
                          ),
                          LbButton(
                            label: tr('deny'),
                            variant: LbButtonVariant.ghost,
                            compact: true,
                            onTap: () {
                              svc.resolveQrApproval(req.id, false);
                              Navigator.pop(ctx);
                            },
                          ),
                          const SizedBox(width: 6),
                          LbButton(
                            label: tr('approve'),
                            compact: true,
                            onTap: () {
                              svc.resolveQrApproval(req.id, true);
                              Navigator.pop(ctx);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
      ),
    );
  }

  String _livePulseLabel(DropService svc, String Function(String) tr) {
    if (!svc.online) return tr('statusOffline');
    if (svc.scanning) return tr('scanning');
    final sweep = svc.lastSweep;
    if (sweep != null) {
      final sec = DateTime.now().difference(sweep).inSeconds;
      if (sec >= 0 && sec < 8) return tr('telemetryJustNow');
      if (sec >= 8 && sec < 60) {
        return tr('telemetryAgoSec').replaceAll('{s}', '$sec');
      }
    }
    return tr('telemetryListening');
  }

  void _showLiveTelemetryDialog() {
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final t = LbTokens.of(context);
    final ready = svc.online && svc.serverUp;
    final ips = svc.cfg.showIps && svc.myIps.isNotEmpty
        ? svc.myIps.join(', ')
        : (svc.online ? tr('statusReady') : tr('statusOffline'));
    final tlsStr = ready && svc.tlsPort > 0
        ? 'TLS 1.3 (:${svc.tlsPort})'
        : (ready ? 'LAN (:${svc.cfg.port})' : tr('statusOffline'));
    final fp = svc.shortFingerprint;

    Widget row(String label, String value, {Color? valueColor, bool mono = true}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: t.caption.copyWith(color: t.inkMuted),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: (mono ? t.monoS : t.bodyS).copyWith(
                  color: valueColor ?? t.ink,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    showLbDialog<void>(
      context: context,
      builder: (ctx) => LbDialog(
        icon: PhosphorIconsRegular.broadcast,
        title: tr('telemetryTitle'),
        subtitle: '${svc.alias} · ${_livePulseLabel(svc, tr)}',
        maxWidth: 460,
        actions: [
          LbButton(
            label: tr('navSettings'),
            icon: PhosphorIconsRegular.gearSix,
            variant: LbButtonVariant.ghost,
            compact: true,
            onTap: () {
              Navigator.pop(ctx);
              widget.onOpenSettings();
            },
          ),
          LbButton(
            label: tr('scan'),
            icon: PhosphorIconsRegular.arrowClockwise,
            variant: LbButtonVariant.secondary,
            compact: true,
            onTap: svc.online && !svc.scanning
                ? () {
                    Navigator.pop(ctx);
                    svc.rescan();
                  }
                : null,
          ),
          LbButton(
            label: tr('close'),
            compact: true,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(
              tr('statusLocalServer'),
              ready ? ':${svc.cfg.port}' : tr('statusOffline'),
              valueColor: ready ? t.success : t.inkFaint,
            ),
            Divider(height: 1, color: t.hairline),
            row(tr('labelLocalNetwork'), ips),
            Divider(height: 1, color: t.hairline),
            row(
              tr('security'),
              '${svc.receiveLabel} · $tlsStr',
              valueColor: svc.isProtectedMode && ready ? t.success : t.warn,
              mono: false,
            ),
            if (fp.isNotEmpty) ...[
              Divider(height: 1, color: t.hairline),
              row(tr('telemetryCertFp'), fp),
            ],
            if (svc.deskCode.isNotEmpty) ...[
              Divider(height: 1, color: t.hairline),
              row(tr('deskOwnCode'), svc.deskCode),
            ],
            Divider(height: 1, color: t.hairline),
            row(
              tr('statusPeersOnline'),
              '${svc.devices.length}  (${tr('telemetryKnownOffline')}: ${svc.knownOfflineDevices.length})',
            ),
            Divider(height: 1, color: t.hairline),
            row(tr('labelActiveSessions'), '${svc.activeSessionCount}'),
          ],
        ),
      ),
    );
  }

  List<SpanDialPeer> _dialPeers(DropService svc, List<Device> devices) {
    final activeMap = <String, ActiveTransfer>{
      for (final at in svc.activeTransfers) at.peerName: at,
    };
    final interruptedPeers = <String>{
      for (final j in svc.transferQueue.interruptedJobs) j.peerAlias,
    };
    return [
      for (final d in devices)
        SpanDialPeer(
          id: svc.addressOf(d),
          alias: d.alias,
          ip: d.ip,
          platform: d.platform,
          latencyMs: d.latencyMs,
          remote: d.remote,
          trusted: svc.cfg.isDeviceTrusted(d),
          hasTls: d.hasTls,
          transferProgress: activeMap[d.alias]?.progress,
          transferInterrupted: interruptedPeers.contains(d.alias),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final devices = svc.online ? svc.sortedDevices() : <Device>[];
    final dialPeers = _dialPeers(svc, devices);
    final activeTransfers = svc.activeTransfers;

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 900;
        final heroSideBySide = box.maxWidth >= 680;
        final sidebarIsRail = MediaQuery.sizeOf(context).width < 960;

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Layer 1: Bridge Console Hero Plate
              _buildHeroPlate(
                t,
                svc,
                tr,
                dialPeers,
                devices,
                heroSideBySide,
                sidebarIsRail,
                box.maxWidth,
              ),

              // Expanding Transfer Deck (hidden cleanly with zero wasted space when idle)
              AnimatedSize(
                duration: t.dur(const Duration(milliseconds: 320)),
                curve: LbMotion.ease,
                alignment: Alignment.topCenter,
                child: activeTransfers.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: LbSpace.s16),
                        child: _buildActiveTransferDeck(t, svc, tr, activeTransfers),
                      ),
              ),

              // Layer 2: Unified Action Rail
              const SizedBox(height: LbSpace.s16),
              _buildActionRail(t, svc, tr, box.maxWidth),

              // Layer 3: Bottom 8/4 Split Grid
              const SizedBox(height: LbSpace.s20),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 8,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (svc.online) ...[
                            _buildNearbyLedger(t, svc, tr, devices),
                            const SizedBox(height: LbSpace.s16),
                          ],
                          _buildRecentActivity(
                            t,
                            svc,
                            tr,
                            expandEmpty: devices.isEmpty,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: LbSpace.s20),
                    Expanded(
                      flex: 4,
                      child: _buildHealthAndControlsPlate(t, svc, tr),
                    ),
                  ],
                )
              else ...[
                if (svc.online) ...[
                  _buildNearbyLedger(t, svc, tr, devices),
                  const SizedBox(height: LbSpace.s16),
                ],
                _buildHealthAndControlsPlate(t, svc, tr),
                const SizedBox(height: LbSpace.s16),
                _buildRecentActivity(t, svc, tr),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroPlate(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    List<SpanDialPeer> dialPeers,
    List<Device> devices,
    bool isWide,
    bool sidebarIsRail,
    double width,
  ) {
    final badgeCount = svc.pendingQrApprovalCount + widget.unreadChats;
    final ready = svc.online && svc.serverUp;
    final ipText = svc.cfg.showIps && svc.myIps.isNotEmpty
        ? '${svc.myIps.first}:${svc.cfg.port}'
        : ':${svc.cfg.port}';

    Device? findDevice(String id) {
      for (final d in devices) {
        if (svc.addressOf(d) == id) return d;
      }
      return null;
    }

    final isMobileCompact = width < 720;

    final leftIdentity = isMobileCompact
        ? Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: ShapeDecoration(
                          color: t.raised.withValues(
                            alpha: t.isLight ? 0.85 : 0.65,
                          ),
                          shape: lbSquircleShape(
                            LbRadius.chip,
                            side: BorderSide(
                              color: ready
                                  ? t.accent.withValues(alpha: 0.28)
                                  : t.hairline,
                              width: lbHairlineWidth(context),
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: ShapeDecoration(
                                color: ready
                                    ? t.success
                                    : (!svc.online ? t.inkFaint : t.danger),
                                shape: lbSquircleShape(2),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(child: Text(
                              '${devices.length} ${tr('statusPeersOnline').toLowerCase()}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: t.monoS.copyWith(
                                fontSize: 11,
                                color: t.ink,
                              ),
                            )),
                          ],
                        ),
                      ),
                      if (svc.activeSessionCount > 0)
                        LbChip(
                          label: '${svc.activeSessionCount} QR',
                          color: t.accent,
                          mono: true,
                        ),
                    ],
                  ),
                ),
                LbIconButton(
                  key: const ValueKey('home-hero-scan'),
                  icon: PhosphorIconsRegular.arrowClockwise,
                  tooltip: tr('scan'),
                  size: 32,
                  onTap: svc.online && !svc.scanning ? svc.rescan : null,
                ),
                const SizedBox(width: 2),
                LbIconButton(
                  icon: PhosphorIconsRegular.bell,
                  badgeCount: badgeCount,
                  tooltip: tr('qrPendingApprovals'),
                  size: 32,
                  onTap: _showNotificationsDialog,
                ),
                const SizedBox(width: 2),
                _heroOverflowMenu(t, svc, tr),
              ],
            ),
          )
        : Padding(
            padding: EdgeInsets.fromLTRB(
              width < 820 ? 18 : 24,
              width < 820 ? 18 : 22,
              isWide ? (width < 820 ? 14 : 20) : 24,
              width < 820 ? 18 : 22,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: ShapeDecoration(
                            color: ready
                                ? t.success
                                : (!svc.online ? t.inkFaint : t.danger),
                            shape: lbSquircleShape(2),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          ready
                              ? tr('statusReady')
                              : (!svc.online
                                  ? tr('statusOffline')
                                  : tr('serverOff')),
                          style: t.caption.copyWith(
                            fontWeight: FontWeight.w500,
                            color: ready ? t.inkMuted : t.inkFaint,
                          ),
                        ),
                        if (ready && svc.tlsPort > 0) ...[
                          const SizedBox(width: 8),
                          LbChip(
                            label: 'TLS 1.3',
                            color: t.success,
                            mono: true,
                          ),
                        ],
                        const Spacer(),
                        if (!isWide) ...[
                          LbIconButton(
                            icon: PhosphorIconsRegular.bell,
                            badgeCount: badgeCount,
                            tooltip: tr('qrPendingApprovals'),
                            size: 32,
                            onTap: _showNotificationsDialog,
                          ),
                          const SizedBox(width: 4),
                          _heroOverflowMenu(t, svc, tr),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(svc.alias, style: t.displayXl),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      !ready
                          ? (!svc.online ? tr('statusOffline') : tr('serverOff'))
                          : (devices.isNotEmpty
                              ? '${devices.length} ${tr('statusPeersOnline').toLowerCase()}${sidebarIsRail ? ' · $ipText' : ''}'
                              : (sidebarIsRail
                                  ? ipText
                                  : tr('labelLocalNetwork'))),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyS.copyWith(
                        fontSize: 12.5,
                        color: ready ? t.inkMuted : t.inkFaint,
                      ),
                    ),
                  ],
                ),
                if (svc.deskCode.isNotEmpty) ...[
                  SizedBox(height: width < 820 ? 12 : 16),
                  _DeskCodeStrip(
                    label: tr('deskOwnCode'),
                    code: svc.deskCode,
                    copiedLabel: tr('copied'),
                  ),
                ],
                SizedBox(height: width < 820 ? 12 : 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LbButton(
                      key: const ValueKey('home-hero-scan'),
                      label: svc.scanning ? '${tr('scan')}…' : tr('scan'),
                      icon: PhosphorIconsRegular.arrowClockwise,
                      variant: LbButtonVariant.secondary,
                      compact: true,
                      loading: svc.scanning,
                      onTap: svc.online && !svc.scanning ? svc.rescan : null,
                    ),
                    _LivePulseChip(
                      key: const ValueKey('home-live-pulse'),
                      label: _livePulseLabel(svc, tr),
                      online: ready,
                      scanning: svc.scanning,
                      tooltip: tr('telemetryTitle'),
                      onTap: _showLiveTelemetryDialog,
                    ),
                    if (svc.activeSessionCount > 0)
                      LbChip(
                        label: '${svc.activeSessionCount} QR',
                        color: t.accent,
                        mono: true,
                      ),
                  ],
                ),
              ],
            ),
          );

    final dial = Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 14, 6),
          child: SpanDial(
            key: const ValueKey('home-span-dial'),
            peers: dialPeers,
            online: svc.online,
            scanning: svc.scanning,
            selectedPeerId: _selectedAddress,
            hoveredPeerId: _hoveredAddress,
            height: isWide
                ? (width < 860 ? 238 : 272)
                : (isMobileCompact ? 200 : 216),
            hostLabel: svc.alias,
            localPlatform:
                (Platform.isAndroid || Platform.isIOS || width < 720)
                    ? 'mobile'
                    : 'desktop',
            hostTelemetryLabel: ready
                ? (svc.tlsPort > 0
                    ? 'TLS 1.3 · :${svc.cfg.port}'
                    : 'LAN · :${svc.cfg.port}')
                : null,
            hubTooltip:
                '${svc.alias} · ${svc.online ? tr('radarHubTooltip') : tr('turnOn')}',
            reserveTopRight: isWide,
            onHubTap: svc.online
                ? () {
                    if (!svc.scanning) svc.rescan();
                  }
                : () => svc.setOnline(true),
            listeningHint: svc.online && dialPeers.isEmpty
                ? (width >= 960
                    ? tr('noDevicesHint')
                    : (svc.scanning ? tr('scanning') : tr('noDevices')))
                : null,
            turnOnLabel: tr('turnOn'),
            sendLabel: tr('send'),
            chatLabel: tr('bridgeChat'),
            deskCodeLabel: tr('deskTitle'),
            qrShareLabel: tr('actionQrShare'),
            onTurnOn: () => svc.setOnline(true),
            onOpenDeskCode: null,
            onOpenQrShare: null,
            onSelectPeer: (peer) => setState(() => _selectedAddress = peer.id),
            onHoverPeer: (peer) => setState(() => _hoveredAddress = peer?.id),
            onSendPeer: (peer) {
              final d = findDevice(peer.id);
              if (d != null) widget.onSendToDevice(d);
            },
            onChatPeer: (peer) {
              final d = findDevice(peer.id);
              if (d != null) widget.onOpenChat(d);
            },
          ),
        ),
        if (isWide)
          Positioned(
            top: 12,
            right: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LbIconButton(
                  icon: PhosphorIconsRegular.bell,
                  badgeCount: badgeCount,
                  tooltip: tr('qrPendingApprovals'),
                  size: 32,
                  onTap: _showNotificationsDialog,
                ),
                const SizedBox(width: 4),
                _heroOverflowMenu(t, svc, tr),
              ],
            ),
          ),
      ],
    );

    final showDial = svc.cfg.showRadar && !svc.cfg.compactHeader;

    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.lg,
      heroSpotlight: false,
      child: !showDial
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: leftIdentity),
                if (isWide)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 16, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LbIconButton(
                          icon: PhosphorIconsRegular.bell,
                          badgeCount: badgeCount,
                          tooltip: tr('qrPendingApprovals'),
                          size: 32,
                          onTap: _showNotificationsDialog,
                        ),
                        const SizedBox(width: 4),
                        _heroOverflowMenu(t, svc, tr),
                      ],
                    ),
                  ),
              ],
            )
          : isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 40, child: leftIdentity),
                    Expanded(
                      flex: 60,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: t.hairline,
                              width: lbHairlineWidth(context),
                            ),
                          ),
                        ),
                        child: dial,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    leftIdentity,
                    Divider(height: 1, color: t.hairline),
                    dial,
                  ],
                ),
    );
  }

  Widget _heroOverflowMenu(LbTokens t, DropService svc, String Function(String) tr) {
    return PopupMenuButton<String>(
      tooltip: tr('more'),
      color: t.overlay,
      elevation: 0,
      shape: lbSquircleShape(
        LbRadius.md,
        side: BorderSide(color: t.rim),
      ),
      onSelected: (v) {
        if (v == 'power') {
          svc.setOnline(!svc.online);
        } else if (v == 'scan') {
          svc.rescan();
        } else if (v == 'desk' && svc.deskCode.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: svc.deskCode));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('copied'))));
        } else if (v == 'settings') {
          widget.onOpenSettings();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'power',
          child: Row(
            children: [
              Icon(PhosphorIconsRegular.power, size: 16, color: svc.online ? t.danger : t.success),
              const SizedBox(width: 8),
              Text(svc.online ? tr('turnOff') : tr('turnOn'), style: t.bodyS.copyWith(color: t.ink)),
            ],
          ),
        ),
        if (svc.online)
          PopupMenuItem(
            value: 'scan',
            child: Row(
              children: [
                Icon(PhosphorIconsRegular.arrowClockwise, size: 16, color: t.inkMuted),
                const SizedBox(width: 8),
                Text(tr('scan'), style: t.bodyS.copyWith(color: t.ink)),
              ],
            ),
          ),
        if (svc.deskCode.isNotEmpty)
          PopupMenuItem(
            value: 'desk',
            child: Row(
              children: [
                Icon(PhosphorIconsRegular.copy, size: 16, color: t.inkMuted),
                const SizedBox(width: 8),
                Text('${tr('deskOwnCode')}: ${svc.deskCode}', style: t.monoS.copyWith(color: t.ink)),
              ],
            ),
          ),
        PopupMenuItem(
          value: 'settings',
          child: Row(
            children: [
              Icon(PhosphorIconsRegular.gearSix, size: 16, color: t.inkMuted),
              const SizedBox(width: 8),
              Text(tr('navSettings'), style: t.bodyS.copyWith(color: t.ink)),
            ],
          ),
        ),
      ],
      child: SizedBox(
        width: 32,
        height: 32,
        child: Center(
          child: Icon(PhosphorIconsRegular.dotsThree, size: 18, color: t.inkMuted),
        ),
      ),
    );
  }

  Widget _buildActiveTransferDeck(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    List<ActiveTransfer> active,
  ) {
    final primary = active.first;
    final eta = primary.eta;
    final etaStr = eta == null ? '—' : '${eta.inSeconds}s';
    final rx = svc.throughput.rxHistory;
    final tx = svc.throughput.txHistory;
    final samples = [
      for (var i = 0; i < math.min(rx.length, tx.length); i++) rx[i] + tx[i],
    ];

    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.md,
      accentRail: primary.paused ? t.warn : t.accent,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: LayoutBuilder(
        builder: (context, deckBox) {
          final wideDeck = deckBox.maxWidth >= 560;
          final fileMeta = Row(
            children: [
              LbFileTile(fileName: primary.fileName, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LbMiddleEllipsisText(
                      primary.fileName,
                      style: t.section,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${primary.peerName} · ${fmtSize(primary.transferredBytes)} / ${fmtSize(primary.totalBytes)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoS,
                    ),
                  ],
                ),
              ),
            ],
          );

          final controls = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (primary.canPause)
                LbIconButton(
                  icon: primary.paused ? PhosphorIconsRegular.play : PhosphorIconsRegular.pause,
                  tooltip: primary.paused ? tr('transferResume') : tr('transferPause'),
                  onTap: () => svc.togglePauseTransferById(primary.id),
                ),
              if (primary.onCancel != null)
                LbIconButton(
                  icon: PhosphorIconsRegular.x,
                  color: t.danger,
                  tooltip: tr('cancel'),
                  onTap: () => svc.cancelTransferById(primary.id),
                ),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wideDeck)
                Row(
                  children: [
                    Expanded(child: fileMeta),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tr('labelSpeed'), style: t.labelCaps),
                        const SizedBox(height: 2),
                        LbSpeedReadout(
                          text: primary.paused
                              ? tr('transferPaused')
                              : fmtSpeed(primary.speedBytesPerSec),
                          color: primary.paused ? t.warn : t.accent,
                          numberSize: 22,
                        ),
                      ],
                    ),
                    const SizedBox(width: 18),
                    LbReadout(label: tr('labelEta'), value: etaStr, rolling: true),
                    if (svc.cfg.showSpeedGraph &&
                        samples.length >= 2 &&
                        samples.any((s) => s > 0)) ...[
                      const SizedBox(width: 18),
                      SizedBox(
                        width: 96,
                        height: 30,
                        child: CustomPaint(
                          painter: _AreaSparklinePainter(samples: samples, color: t.accent),
                        ),
                      ),
                    ],
                    if (primary.canPause || primary.onCancel != null) ...[
                      const SizedBox(width: 12),
                      controls,
                    ],
                  ],
                )
              else ...[
                Row(
                  children: [
                    Expanded(child: fileMeta),
                    if (primary.canPause || primary.onCancel != null) controls,
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    LbReadout(
                      label: tr('labelSpeed'),
                      value: primary.paused ? tr('transferPaused') : fmtSpeed(primary.speedBytesPerSec),
                      valueColor: primary.paused ? t.warn : t.accent,
                      rolling: true,
                    ),
                    LbReadout(label: tr('labelEta'), value: etaStr, rolling: true),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SpanProgress(
                progress: primary.progress,
                size: SpanProgressSize.large,
                state: primary.paused ? SpanProgressState.interrupted : SpanProgressState.active,
                semanticsLabel: primary.fileName,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActionRail(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    double width,
  ) {
    final items = [
      (
        key: const ValueKey('home-action-send'),
        icon: PhosphorIconsRegular.paperPlaneTilt,
        label: tr('actionSendFiles'),
        sub: tr('actionSendSub'),
        onTap: svc.online ? widget.onSendFiles : null,
        primary: true,
      ),
      (
        key: const ValueKey('home-action-qr'),
        icon: PhosphorIconsRegular.qrCode,
        label: tr('actionQrShare'),
        sub: tr('actionQrSub'),
        onTap: widget.onOpenQrShare,
        primary: false,
      ),
      (
        key: const ValueKey('home-action-link'),
        icon: PhosphorIconsRegular.link,
        label: tr('actionCreateLink'),
        sub: tr('actionLinkSub'),
        onTap: svc.online ? widget.onCreateLink : null,
        primary: false,
      ),
      (
        key: const ValueKey('home-action-desk'),
        icon: PhosphorIconsRegular.key,
        label: tr('actionAddDevice'),
        sub: tr('actionDeskSub'),
        onTap: widget.onAddDevice,
        primary: false,
      ),
    ];

    // On mobile (<720px), bottom Dock already hosts Home, Devices, and centered Send.
    // Show a crisp 4-tile Glass Quick-Action Strip: QR Share, Create Link, Desk Code, Chat.
    if (width < 720) {
      final quickTiles = [
        (
          key: const ValueKey('home-action-qr'),
          icon: PhosphorIconsRegular.qrCode,
          label: tr('actionQrShare'),
          accent: true,
          onTap: widget.onOpenQrShare,
        ),
        (
          key: const ValueKey('home-action-link'),
          icon: PhosphorIconsRegular.link,
          label: tr('actionCreateLink'),
          accent: false,
          onTap: svc.online ? widget.onCreateLink : null,
        ),
        (
          key: const ValueKey('home-action-desk'),
          icon: PhosphorIconsRegular.key,
          label: tr('actionAddDevice'),
          accent: false,
          onTap: widget.onAddDevice,
        ),
        (
          key: const ValueKey('home-action-chat'),
          icon: PhosphorIconsRegular.chatCircle,
          label: tr('navMessages'),
          accent: false,
          onTap: () => widget.onOpenChat(
            svc.sortedDevices().isNotEmpty
                ? svc.sortedDevices().first
                : Device(
                    svc.alias,
                    svc.myIps.isNotEmpty ? svc.myIps.first : '127.0.0.1',
                    'mobile',
                    port: svc.cfg.port,
                  ),
          ),
        ),
      ];
      return Row(
        children: [
          for (var i = 0; i < quickTiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _MobileQuickTile(
                key: quickTiles[i].key,
                icon: quickTiles[i].icon,
                label: quickTiles[i].label,
                accent: quickTiles[i].accent,
                badge: i == 3 ? widget.unreadChats : 0,
                onTap: quickTiles[i].onTap,
              ),
            ),
          ],
        ],
      );
    }

    // Narrow desktop (720..899px): clean 2x2 architectural grid so subtitles NEVER clip.
    if (width < 900) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _ActionRailSegment(
                  key: items[0].key,
                  icon: items[0].icon,
                  label: items[0].label,
                  subtitle: items[0].sub,
                  isPrimary: items[0].primary,
                  onTap: items[0].onTap,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionRailSegment(
                  key: items[1].key,
                  icon: items[1].icon,
                  label: items[1].label,
                  subtitle: items[1].sub,
                  isPrimary: items[1].primary,
                  onTap: items[1].onTap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ActionRailSegment(
                  key: items[2].key,
                  icon: items[2].icon,
                  label: items[2].label,
                  subtitle: items[2].sub,
                  isPrimary: items[2].primary,
                  onTap: items[2].onTap,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionRailSegment(
                  key: items[3].key,
                  icon: items[3].icon,
                  label: items[3].label,
                  subtitle: items[3].sub,
                  isPrimary: items[3].primary,
                  onTap: items[3].onTap,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            flex: items[i].primary ? 12 : 10,
            child: _ActionRailSegment(
              key: items[i].key,
              icon: items[i].icon,
              label: items[i].label,
              subtitle: items[i].sub,
              isPrimary: items[i].primary,
              onTap: items[i].onTap,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNearbyLedger(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    List<Device> devices,
  ) {
    final groups = [
      devices,
      devices.where(svc.cfg.isDeviceTrusted).toList(),
      devices.where((d) => !d.isPhone).toList(),
      devices.where((d) => d.isPhone).toList(),
      devices.where((d) => d.remote).toList(),
    ];
    final shown = groups[_deviceFilter];
    final filters = ['filterAll','trusted','filterDesktop','filterMobile','filterRemote'];
    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          tr('nearbyDevices'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.section,
                        ),
                      ),
                      const SizedBox(width: 8),
                      LbChip(label: '${devices.length}', mono: true),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                LbIconButton(icon: Icons.add_rounded, tooltip: tr('actionAddDevice'), onTap: widget.onAddDevice),
              ],
            ),
          ),
          if (devices.isNotEmpty) LbSegment<int>(value: _deviceFilter, onChanged: (v) => setState(() => _deviceFilter = v),
            items: [for (var i=0; i<groups.length;i++)
              LbSegmentItem(value:i, label:tr(filters[i]), count:groups[i].length)]),
          if (shown.isEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(tr('noDevices'), style: t.bodyS)),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.hairline),
            DeviceLedgerRow(
              device: shown[i],
              addr: svc.addressOf(shown[i]),
              showIp: svc.cfg.showIps,
              port: shown[i].port == 0 ? svc.cfg.port : shown[i].port,
              trusted: svc.cfg.isDeviceTrusted(shown[i]),
              hovered: _hoveredAddress == svc.addressOf(shown[i]),
              selected: _selectedAddress == svc.addressOf(shown[i]),
              tr: tr,
              transfer: svc.activeTransfers.where((a) => a.peerName == shown[i].alias).firstOrNull,
              onToggleTrust: () => svc.cfg.toggleTrustedDevice(shown[i]),
              onRemove: () => svc.removeDevice(shown[i]),
              onHover: (v) => setState(() => _hoveredAddress = v ? svc.addressOf(shown[i]) : null),
              onTap: () => setState(() => _selectedAddress = svc.addressOf(shown[i])),
              onSend: () => widget.onSendToDevice(shown[i]),
              onChat: () => widget.onOpenChat(shown[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentActivity(
    LbTokens t,
    DropService svc,
    String Function(String) tr, {
    bool expandEmpty = false,
  }) {
    final all = svc.history;
    final filtered = all.where((h) {
      if (_historyFilter == 1) return h.sent;
      if (_historyFilter == 2) return !h.sent;
      return true;
    }).take(5).toList();

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(tr('history'), style: t.section),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LbSegment<int>(
                        value: _historyFilter,
                        onChanged: (v) => setState(() => _historyFilter = v),
                        items: [
                          LbSegmentItem(value: 0, label: tr('filterAll')),
                          LbSegmentItem(value: 1, label: tr('filterSent')),
                          LbSegmentItem(value: 2, label: tr('filterReceived')),
                        ],
                      ),
                      const SizedBox(width: 4),
                      LbIconButton(
                        icon: PhosphorIconsRegular.arrowUpRight,
                        tooltip: tr('history'),
                        size: 30,
                        iconSize: 15,
                        onTap: widget.onOpenHistory,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: t.hairline),
          if (filtered.isEmpty)
            all.isEmpty
                ? _HomeDropWell(
                    key: const ValueKey('home-drop-well'),
                    expanded: expandEmpty,
                    enabled: svc.online,
                    title: tr('homeDropPrompt'),
                    subtitle: tr('noHistory'),
                    browseLabel: tr('homeDropBrowse'),
                    qrLabel: tr('actionQrShare'),
                    onBrowse: svc.online ? widget.onSendFiles : null,
                    onQrShare: widget.onOpenQrShare,
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 22,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: ShapeDecoration(
                            color: t.raised,
                            shape: lbSquircleShape(
                              LbRadius.sm,
                              side: BorderSide(
                                color: t.hairline,
                                width: lbHairlineWidth(context),
                              ),
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              PhosphorIconsRegular.clockCounterClockwise,
                              size: 16,
                              color: t.inkFaint,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tr('noRecentActivity'),
                                style: t.bodyS.copyWith(
                                  color: t.inkMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(tr('noHistory'), style: t.caption),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) Divider(height: 1, color: t.hairline),
              InkWell(
                onTap: () => _revealFile(filtered[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Row(
                    children: [
                      LbFileTile(fileName: filtered[i].name, size: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LbMiddleEllipsisText(
                              filtered[i].name,
                              style: t.bodyS.copyWith(color: t.ink, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${filtered[i].sent ? '↑' : '↓'} ${filtered[i].peer}',
                              style: t.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(fmtSize(filtered[i].size), style: t.monoS.copyWith(color: t.ink)),
                      const SizedBox(width: 10),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: filtered[i].status == 'completed'
                              ? t.success
                              : (filtered[i].status == 'failed' ? t.danger : t.warn),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildHealthAndControlsPlate(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
  ) {
    final s = svc.cfg;
    final ready = svc.online && svc.serverUp;
    final isProtected = svc.isProtectedMode;
    final modeColor = !ready
        ? t.inkFaint
        : (isProtected ? t.success : t.warn);
    final transportLabel = !ready
        ? (!svc.online ? tr('statusOffline') : tr('serverOff'))
        : (svc.tlsPort > 0 ? 'TLS 1.3 · :${s.port}' : 'LAN · :${s.port}');

    Widget toggleRow({
      required String title,
      required String sub,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.bodyS.copyWith(
                        color: t.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.caption.copyWith(height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              LbSwitch(value: value, onChanged: onChanged, semanticsLabel: title),
            ],
          ),
        ),
      );
    }

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tooltip(
            message: svc.securityPolicyDetails(),
            waitDuration: const Duration(milliseconds: 350),
            child: InkWell(
              onTap: _showLiveTelemetryDialog,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 14, 14),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: ShapeDecoration(
                        color: modeColor.withValues(alpha: t.isLight ? 0.12 : 0.14),
                        shape: lbSquircleShape(
                          LbRadius.sm,
                          side: BorderSide(
                            color: modeColor.withValues(alpha: 0.30),
                            width: lbHairlineWidth(context),
                          ),
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          isProtected
                              ? PhosphorIconsRegular.shieldCheck
                              : PhosphorIconsRegular.shield,
                          size: 17,
                          color: modeColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            svc.receiveLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyS.copyWith(
                              color: t.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            transportLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.monoS.copyWith(
                              fontSize: 11,
                              color: t.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    LbIconButton(
                      icon: PhosphorIconsRegular.gearSix,
                      tooltip: tr('navSettings'),
                      size: 30,
                      iconSize: 15,
                      onTap: widget.onOpenSettings,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(height: 1, color: t.hairline),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
            child: Text(
              tr('quickSettingsTitle'),
              style: t.section,
            ),
          ),
          ProtectModeTile(settings: s),
          if (!s.protectMode) toggleRow(
            title: tr('quickAutoAccept'),
            sub: tr('quickAutoAcceptSub'),
            value: s.autoAccept,
            onChanged: (v) => s.update(() => s.autoAccept = v),
          ),
          Divider(height: 1, color: t.hairline),
          toggleRow(
            title: tr('quickTrustedOnly'),
            sub: tr('quickTrustedOnlySub'),
            value: s.trustedOnly,
            onChanged: (v) => s.update(() => s.trustedOnly = v),
          ),
          Divider(height: 1, color: t.hairline),
          toggleRow(
            title: tr('quickDownloadApproval'),
            sub: tr('quickDownloadApprovalSub'),
            value: s.askShare,
            onChanged: (v) => s.update(() => s.askShare = v),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _ActionRailSegment extends StatefulWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool isPrimary;
  final VoidCallback? onTap;

  const _ActionRailSegment({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.isPrimary,
    required this.onTap,
  });

  @override
  State<_ActionRailSegment> createState() => _ActionRailSegmentState();
}

class _ActionRailSegmentState extends State<_ActionRailSegment>
    with TickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);

  late final AnimationController _sheenCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _pointer.dispose();
    _sheenCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _onHoverChange(bool hovered, LbTokens t) {
    if (_hovered == hovered) return;
    setState(() => _hovered = hovered);
    if (hovered && !t.disableEffects && widget.onTap != null) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  void _onPressDown(LbTokens t) {
    setState(() => _pressed = true);
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.975,
        duration: const Duration(milliseconds: 80),
        curve: LbMotion.ease,
      );
    }
  }

  void _onPressUp(LbTokens t) {
    setState(() => _pressed = false);
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = widget.onTap != null;
    final isPrimary = widget.isPrimary;

    final Color bg = isPrimary
        ? (enabled
            ? (_pressed
                ? Color.lerp(t.accent, t.pureBlack, 0.10)!
                : (_hovered
                    ? Color.lerp(t.accent, t.isLight ? t.pureBlack : t.pureWhite, 0.06)!
                    : t.accent))
            : t.raised)
        : (_hovered && enabled
            ? Color.lerp(t.plate, t.ink, 0.035)!
            : t.plate);

    final Color fg = isPrimary
        ? (enabled ? t.onAccent : t.inkFaint)
        : (enabled ? t.ink : t.inkFaint);

    final Color subColor = isPrimary
        ? (enabled ? t.onAccent.withValues(alpha: 0.80) : t.inkFaint)
        : (enabled ? t.inkMuted : t.inkFaint);

    final Color borderColor = isPrimary
        ? (enabled ? t.transparent : t.hairline)
        : (_hovered && enabled ? t.hairlineStrong : t.hairline);

    final shape = lbSquircleShape(
      LbRadius.md,
      side: borderColor == t.transparent
          ? BorderSide.none
          : BorderSide(
              color: borderColor,
              width: lbHairlineWidth(context),
            ),
    );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => _onHoverChange(true, t),
      onExit: (_) {
        _pointer.value = null;
        _onHoverChange(false, t);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _onPressDown(t) : null,
        onTapUp: enabled ? (_) => _onPressUp(t) : null,
        onTapCancel: enabled ? () => _onPressUp(t) : null,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.97, 1.0),
            child: child,
          ),
          child: AnimatedContainer(
            duration: t.dur(const Duration(milliseconds: 140)),
            curve: LbMotion.ease,
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: ShapeDecoration(
              color: bg,
              shape: shape,
              shadows: isPrimary ? const [] : t.plateShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: ShapeDecoration(
                    color: isPrimary
                        ? (enabled
                            ? t.onAccent.withValues(alpha: 0.16)
                            : t.canvas)
                        : t.raised,
                    shape: lbSquircleShape(
                      LbRadius.sm,
                      side: isPrimary
                          ? BorderSide.none
                          : BorderSide(
                              color: t.hairline,
                              width: lbHairlineWidth(context),
                            ),
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      isPrimary ? PhosphorIconsFill.paperPlaneTilt : widget.icon,
                      size: 17.5,
                      color: isPrimary
                          ? (enabled ? t.onAccent : t.inkFaint)
                          : (enabled ? t.ink : t.inkFaint),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyS.copyWith(
                          fontSize: 13.5,
                          color: fg,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.caption.copyWith(
                          fontSize: 11.5,
                          color: subColor,
                        ),
                      ),
                    ],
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

/// Signature LocalBridge inline Desk Code strip for the Hero identity column.
class _DeskCodeStrip extends StatefulWidget {
  final String label;
  final String code;
  final String copiedLabel;

  const _DeskCodeStrip({
    required this.label,
    required this.code,
    required this.copiedLabel,
  });

  @override
  State<_DeskCodeStrip> createState() => _DeskCodeStripState();
}

class _DeskCodeStripState extends State<_DeskCodeStrip> {
  bool _hovered = false;
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${widget.copiedLabel}: ${widget.code}'),
          duration: const Duration(milliseconds: 1600),
        ),
      );
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _copy,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: ShapeDecoration(
            color: _hovered
                ? Color.lerp(t.raised, t.accent, t.isLight ? 0.06 : 0.08)!
                : t.raised.withValues(alpha: t.isDark ? 0.72 : 0.94),
            shape: lbSquircleShape(
              LbRadius.sm,
              side: BorderSide(
                color: _copied
                    ? t.success.withValues(alpha: 0.55)
                    : (_hovered
                        ? t.accent.withValues(alpha: 0.42)
                        : t.hairline),
                width: lbHairlineWidth(context),
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                PhosphorIconsRegular.key,
                size: 14,
                color: _copied ? t.success : (_hovered ? t.accent : t.inkFaint),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelCaps.copyWith(fontSize: 9.2),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.code,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoS.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                        color: t.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: t.dur(const Duration(milliseconds: 160)),
                child: Icon(
                  _copied
                      ? PhosphorIconsRegular.check
                      : PhosphorIconsRegular.copy,
                  key: ValueKey(_copied),
                  size: 15,
                  color: _copied
                      ? t.success
                      : (_hovered ? t.accent : t.inkMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileQuickTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool accent;
  final int badge;
  final VoidCallback? onTap;

  const _MobileQuickTile({
    super.key,
    required this.icon,
    required this.label,
    required this.accent,
    this.badge = 0,
    required this.onTap,
  });

  @override
  State<_MobileQuickTile> createState() => _MobileQuickTileState();
}

class _MobileQuickTileState extends State<_MobileQuickTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = widget.onTap != null;
    final tint = widget.accent ? t.accent : t.ink;

    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed && !t.disableEffects ? 0.94 : 1.0,
        duration: t.dur(const Duration(milliseconds: 110)),
        curve: LbMotion.ease,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            decoration: ShapeDecoration(
              gradient: widget.accent
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        t.accent.withValues(alpha: t.isLight ? 0.16 : 0.22),
                        t.accent.withValues(alpha: t.isLight ? 0.06 : 0.09),
                      ],
                    )
                  : t.glassGradient,
              shape: lbSquircleShape(
                LbRadius.sm + 2,
                side: BorderSide(
                  color: widget.accent
                      ? t.accent.withValues(alpha: 0.42)
                      : t.hairline,
                  width: lbHairlineWidth(context),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: ShapeDecoration(
                        color: widget.accent
                            ? t.accent.withValues(alpha: 0.18)
                            : t.raised.withValues(alpha: 0.8),
                        shape: lbSquircleShape(LbRadius.chip + 2),
                      ),
                      child: Center(
                        child: Icon(
                          widget.icon,
                          size: 18,
                          color: tint,
                        ),
                      ),
                    ),
                    if (widget.badge > 0)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: ShapeDecoration(
                            color: t.warn,
                            shape: lbSquircleShape(6),
                          ),
                          child: Text(
                            '${widget.badge}',
                            style: t.monoS.copyWith(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: t.pureBlack,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: t.caption.copyWith(
                      fontSize: 10.6,
                      fontWeight: FontWeight.w600,
                      color: widget.accent ? t.accent : t.ink,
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

class _AreaSparklinePainter extends CustomPainter {
  final List<double> samples;
  final Color color;
  const _AreaSparklinePainter({required this.samples, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    final maxV = samples.fold<double>(1.0, math.max);
    final line = Path();
    final fill = Path()..moveTo(0, size.height);
    for (var i = 0; i < samples.length; i++) {
      final x = size.width * (i / (samples.length - 1));
      final y = size.height - (samples[i] / maxV) * (size.height - 3) - 1.5;
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
      fill.lineTo(x, y);
    }
    fill
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_AreaSparklinePainter old) => true;
}

/// Interactive live operational pulse indicator beside Rescan.
/// Shows real scanning / last-sweep / listening state; opens Live Telemetry dialog.
class _LivePulseChip extends StatefulWidget {
  final String label;
  final bool online;
  final bool scanning;
  final String tooltip;
  final VoidCallback onTap;

  const _LivePulseChip({
    super.key,
    required this.label,
    required this.online,
    required this.scanning,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_LivePulseChip> createState() => _LivePulseChipState();
}

class _LivePulseChipState extends State<_LivePulseChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final dotColor = widget.scanning
        ? t.accent
        : (widget.online ? t.success : t.inkFaint);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: ShapeDecoration(
              color: _hovered
                  ? Color.lerp(t.raised, t.accent, t.isLight ? 0.08 : 0.12)!
                  : t.raised.withValues(alpha: t.isDark ? 0.60 : 0.85),
              shape: lbSquircleShape(
                LbRadius.sm,
                side: BorderSide(
                  color: _hovered
                      ? t.accent.withValues(alpha: 0.45)
                      : t.hairline,
                  width: lbHairlineWidth(context),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption.copyWith(
                    fontSize: 11.4,
                    color: _hovered ? t.ink : t.inkMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  PhosphorIconsRegular.caretRight,
                  size: 11,
                  color: _hovered ? t.accent : t.inkFaint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive Home Drop-Well inside the History card when no transfers exist yet.
/// Visually invites OS drag-and-drop (WM_DROPFILES) and offers instant file/QR launch.
class _HomeDropWell extends StatefulWidget {
  final bool expanded;
  final bool enabled;
  final String title;
  final String subtitle;
  final String browseLabel;
  final String qrLabel;
  final VoidCallback? onBrowse;
  final VoidCallback onQrShare;

  const _HomeDropWell({
    super.key,
    required this.expanded,
    required this.enabled,
    required this.title,
    required this.subtitle,
    required this.browseLabel,
    required this.qrLabel,
    required this.onBrowse,
    required this.onQrShare,
  });

  @override
  State<_HomeDropWell> createState() => _HomeDropWellState();
}

class _HomeDropWellState extends State<_HomeDropWell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final activeHover = _hovered && widget.enabled;

    return Padding(
      padding: EdgeInsets.all(widget.expanded ? 16 : 14),
      child: MouseRegion(
        cursor: widget.onBrowse != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onBrowse,
          child: CustomPaint(
            painter: _DashedSquirclePainter(
              radius: LbRadius.sm + 2,
              color: activeHover
                  ? t.accent.withValues(alpha: 0.62)
                  : t.hairlineStrong.withValues(alpha: t.isLight ? 0.55 : 0.45),
              strokeWidth: activeHover ? 1.3 : 1.05,
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: 20,
                vertical: widget.expanded ? 30 : 18,
              ),
              decoration: ShapeDecoration(
                color: activeHover
                    ? t.accent.withValues(alpha: t.isLight ? 0.05 : 0.065)
                    : t.raised.withValues(alpha: t.isDark ? 0.34 : 0.48),
                shape: lbSquircleShape(LbRadius.sm + 2),
              ),
              child: widget.expanded
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: ShapeDecoration(
                            color: activeHover
                                ? t.accent.withValues(
                                    alpha: t.isLight ? 0.14 : 0.20,
                                  )
                                : t.raised,
                            shape: lbSquircleShape(
                              LbRadius.sm,
                              side: BorderSide(
                                color: activeHover
                                    ? t.accent.withValues(alpha: 0.45)
                                    : t.hairline,
                                width: lbHairlineWidth(context),
                              ),
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              PhosphorIconsRegular.uploadSimple,
                              size: 18,
                              color: activeHover ? t.accent : t.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: t.bodyS.copyWith(
                            color: t.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle,
                          textAlign: TextAlign.center,
                          style: t.caption,
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            LbButton(
                              label: widget.browseLabel,
                              icon: PhosphorIconsRegular.paperPlaneTilt,
                              variant: LbButtonVariant.secondary,
                              compact: true,
                              onTap: widget.onBrowse,
                            ),
                            LbButton(
                              label: widget.qrLabel,
                              icon: PhosphorIconsRegular.qrCode,
                              variant: LbButtonVariant.ghost,
                              compact: true,
                              onTap: widget.onQrShare,
                            ),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: ShapeDecoration(
                            color: activeHover
                                ? t.accent.withValues(
                                    alpha: t.isLight ? 0.14 : 0.20,
                                  )
                                : t.raised,
                            shape: lbSquircleShape(
                              LbRadius.sm,
                              side: BorderSide(
                                color: activeHover
                                    ? t.accent.withValues(alpha: 0.45)
                                    : t.hairline,
                                width: lbHairlineWidth(context),
                              ),
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              PhosphorIconsRegular.uploadSimple,
                              size: 16,
                              color: activeHover ? t.accent : t.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodyS.copyWith(
                                  color: t.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        LbButton(
                          label: widget.browseLabel,
                          variant: LbButtonVariant.secondary,
                          compact: true,
                          onTap: widget.onBrowse,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedSquirclePainter extends CustomPainter {
  final double radius;
  final Color color;
  final double strokeWidth;

  const _DashedSquirclePainter({
    required this.radius,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth * 0.5),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;

    const dash = 6.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final next = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, next), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedSquirclePainter old) =>
      old.radius != radius ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}
