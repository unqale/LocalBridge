import 'dart:io';
import 'package:flutter/material.dart';
import '../main.dart';
import '../ui/kit/lb_kit.dart';
import '../ui/kit/span_dial.dart';
import '../ui/kit/span_progress.dart';

enum _DevicesFilter { all, trusted, desktop, mobile, remote }

/// LocalBridge v3.1.0 Devices — Discovery Radar & Ledger (§6.2).
///
/// - Top: full-width SpanDial (height 320) inside cut-corner plate + LbSegment filter.
/// - Left 8: Device Ledger table rows (platform tile, alias + trust star, mono IP:port,
///   real 4-bar RTT glyph when available, TLS/LAN chip, Send / Chat / overflow actions,
///   inline compact SpanProgress during active transfer).
/// - Right 4: Desk Code Pairing Plate (26px mono own code + LbCopyButton + LbJoinedField)
///   + collapsible Receive Rules drawer (collapsed by default).
class DevicesStudioPage extends StatefulWidget {
  final DropService svc;
  final void Function(Device) onSend;
  final VoidCallback onShare;
  final void Function(Device) onChat;
  final void Function(Device) onConnect;

  const DevicesStudioPage({
    super.key,
    required this.svc,
    required this.onSend,
    required this.onShare,
    required this.onChat,
    required this.onConnect,
  });

  @override
  State<DevicesStudioPage> createState() => _DevicesStudioPageState();
}

class _DevicesStudioPageState extends State<DevicesStudioPage> {
  _DevicesFilter _filter = _DevicesFilter.all;
  String? _selectedAddress;
  String? _hoveredAddress;
  bool _rulesExpanded = false;
  final TextEditingController _codeCtrl = TextEditingController();
  bool _connectingDesk = false;
  String? _deskError;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectDeskCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty || _connectingDesk) return;
    setState(() {
      _connectingDesk = true;
      _deskError = null;
    });
    final result = await widget.svc.connectDesk(code);
    if (!mounted) return;
    setState(() {
      _connectingDesk = false;
      _deskError = result.error;
    });
    if (result.device case final dev?) {
      _codeCtrl.clear();
      setState(() => _selectedAddress = widget.svc.addressOf(dev));
      widget.onConnect(dev);
    }
  }

  String _formatDeskCode(String raw) {
    final clean = raw.replaceAll('-', '').trim();
    if (clean.length == 8) {
      return '${clean.substring(0, 4)} · ${clean.substring(4)}';
    }
    return raw.isEmpty ? '---- · ----' : raw;
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final s = svc.cfg;
    final tr = s.tr;

    final allDevices = svc.online ? svc.sortedDevices() : <Device>[];
    bool isTrusted(Device d) => s.isDeviceTrusted(d);

    final trustedCount = allDevices.where(isTrusted).length;
    final desktopCount = allDevices.where((d) => !d.isPhone).length;
    final mobileCount = allDevices.where((d) => d.isPhone).length;
    final remoteCount = allDevices.where((d) => d.remote).length;

    final filtered = allDevices.where((d) {
      return switch (_filter) {
        _DevicesFilter.all => true,
        _DevicesFilter.trusted => isTrusted(d),
        _DevicesFilter.desktop => !d.isPhone,
        _DevicesFilter.mobile => d.isPhone,
        _DevicesFilter.remote => d.remote,
      };
    }).toList();

    final activeMap = <String, ActiveTransfer>{
      for (final at in svc.activeTransfers) at.peerName: at,
    };
    final interruptedPeers = <String>{
      for (final j in svc.transferQueue.interruptedJobs) j.peerAlias,
    };

    final dialPeers = [
      for (final d in filtered)
        SpanDialPeer(
          id: svc.addressOf(d),
          alias: d.alias,
          ip: d.ip,
          platform: d.platform,
          latencyMs: d.latencyMs,
          remote: d.remote,
          trusted: isTrusted(d),
          hasTls: d.hasTls,
          transferProgress: activeMap[d.alias]?.progress,
          transferInterrupted: interruptedPeers.contains(d.alias),
        ),
    ];

    Device? findDevice(String id) {
      for (final d in allDevices) {
        if (svc.addressOf(d) == id) return d;
      }
      return null;
    }

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 960;

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Page Header
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('navDevices'), style: t.title),
                      const SizedBox(width: 10),
                      LbChip(
                        label: '${allDevices.length} ${tr('statusConnected').toLowerCase()}',
                        color: allDevices.isNotEmpty ? t.success : null,
                        showLed: true,
                        mono: true,
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      LbButton(
                        key: const ValueKey('devices-rescan-btn'),
                        label: svc.scanning ? '${tr('scan')}…' : tr('scan'),
                        icon: PhosphorIconsRegular.arrowClockwise,
                        variant: LbButtonVariant.secondary,
                        loading: svc.scanning,
                        compact: true,
                        onTap: svc.online && !svc.scanning ? svc.rescan : null,
                      ),
                      LbButton(
                        label: tr('actionQrShare'),
                        icon: PhosphorIconsRegular.qrCode,
                        variant: LbButtonVariant.secondary,
                        compact: true,
                        onTap: widget.onShare,
                      ),
                      LbButton(
                        label: svc.online ? tr('turnOff') : tr('turnOn'),
                        icon: PhosphorIconsRegular.power,
                        variant: svc.online
                            ? LbButtonVariant.secondary
                            : LbButtonVariant.primary,
                        compact: true,
                        onTap: () => svc.setOnline(!svc.online),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: LbSpace.s16),

              // Full-width SpanDial Plate
              LbPlate(
                tier: LbSurfaceTier.plate,
                cut: LbCutSize.lg,
                heroSpotlight: false,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: SpanDial(
                  key: const ValueKey('devices-span-dial'),
                  peers: dialPeers,
                  online: svc.online,
                  scanning: svc.scanning,
                  selectedPeerId: _selectedAddress,
                  hoveredPeerId: _hoveredAddress,
                  height: isWide ? 310 : 204,
                  hostLabel: svc.alias,
                  localPlatform:
                      (Platform.isAndroid || Platform.isIOS || !isWide)
                          ? 'mobile'
                          : 'desktop',
                  hostTelemetryLabel: svc.online && svc.serverUp
                      ? (svc.tlsPort > 0
                          ? 'TLS 1.3 · :${svc.cfg.port}'
                          : 'LAN · :${svc.cfg.port}')
                      : null,
                  hubTooltip:
                      '${svc.alias} · ${svc.online ? tr('radarHubTooltip') : tr('turnOn')}',
                  onHubTap: svc.online
                      ? () {
                          if (!svc.scanning) svc.rescan();
                        }
                      : () => svc.setOnline(true),
                  listeningHint: svc.online && allDevices.isEmpty
                      ? tr('noDevicesHint')
                      : null,
                  turnOnLabel: tr('turnOn'),
                  sendLabel: tr('send'),
                  chatLabel: tr('bridgeChat'),
                  deskCodeLabel: tr('deskTitle'),
                  qrShareLabel: tr('actionQrShare'),
                  onTurnOn: () => svc.setOnline(true),
                  onOpenQrShare: null,
                  onSelectPeer: (peer) => setState(() => _selectedAddress = peer.id),
                  onHoverPeer: (peer) => setState(() => _hoveredAddress = peer?.id),
                  onSendPeer: (peer) {
                    final d = findDevice(peer.id);
                    if (d != null) widget.onSend(d);
                  },
                  onChatPeer: (peer) {
                    final d = findDevice(peer.id);
                    if (d != null) widget.onChat(d);
                  },
                ),
              ),
              const SizedBox(height: LbSpace.s16),

              // Filter Segment Bar
              LbSegment<_DevicesFilter>(
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
                items: [
                  LbSegmentItem(value: _DevicesFilter.all, label: tr('filterAll'), count: allDevices.length),
                  LbSegmentItem(value: _DevicesFilter.trusted, label: tr('trusted'), count: trustedCount),
                  LbSegmentItem(value: _DevicesFilter.desktop, label: tr('filterDesktop'), count: desktopCount),
                  LbSegmentItem(value: _DevicesFilter.mobile, label: tr('filterMobile'), count: mobileCount),
                  LbSegmentItem(value: _DevicesFilter.remote, label: tr('filterRemote'), count: remoteCount),
                ],
              ),
              const SizedBox(height: LbSpace.s16),

              // Bottom 8 / 4 Split: Ledger + Pairing Plate
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 8,
                      child: _buildLedgerSection(t, svc, tr, filtered, activeMap, isTrusted),
                    ),
                    const SizedBox(width: LbSpace.s20),
                    Expanded(
                      flex: 4,
                      child: _buildRightPairingColumn(t, svc, tr),
                    ),
                  ],
                )
              else ...[
                _buildLedgerSection(t, svc, tr, filtered, activeMap, isTrusted),
                const SizedBox(height: LbSpace.s16),
                _buildRightPairingColumn(t, svc, tr),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLedgerSection(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    List<Device> devices,
    Map<String, ActiveTransfer> activeMap,
    bool Function(Device) isTrusted,
  ) {
    if (devices.isEmpty) {
      return LbPlate(
        tier: LbSurfaceTier.plate,
        child: LbEmptyState(
          icon: svc.online
              ? PhosphorIconsRegular.broadcast
              : PhosphorIconsRegular.power,
          title: svc.online ? tr('noDevices') : tr('statusOffline'),
          subtitle: svc.online
              ? tr('devicesManualPairHint')
              : tr('offlineHint'),
          actions: [
            if (!svc.online)
              LbButton(
                label: tr('turnOn'),
                icon: PhosphorIconsRegular.power,
                onTap: () => svc.setOnline(true),
              )
            else
              LbButton(
                label: tr('globalChatConnect'),
                icon: PhosphorIconsRegular.link,
                variant: LbButtonVariant.secondary,
                compact: true,
                onTap: () => showRemoteDialog(context, svc),
              ),
          ],
        ),
      );
    }

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < devices.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.hairline),
            DeviceLedgerRow(
              device: devices[i],
              addr: svc.addressOf(devices[i]),
              showIp: svc.cfg.showIps,
              port: devices[i].port == 0 ? svc.cfg.port : devices[i].port,
              trusted: isTrusted(devices[i]),
              selected: _selectedAddress == svc.addressOf(devices[i]),
              hovered: _hoveredAddress == svc.addressOf(devices[i]),
              transfer: activeMap[devices[i].alias],
              tr: tr,
              onHover: (v) => setState(
                () => _hoveredAddress = v ? svc.addressOf(devices[i]) : null,
              ),
              onTap: () => setState(() => _selectedAddress = svc.addressOf(devices[i])),
              onSend: () => widget.onSend(devices[i]),
              onChat: () => widget.onChat(devices[i]),
              onToggleTrust: () => svc.cfg.toggleTrustedDevice(devices[i]),
              onRemove: () => svc.removeDevice(devices[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightPairingColumn(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
  ) {
    final s = svc.cfg;
    final available = svc.online && svc.serverUp;
    final ownCode = svc.online ? svc.deskCode : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pairing Plate (Desk Code)
        LbPlate(
          tier: LbSurfaceTier.plate,
          cut: LbCutSize.md,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('deskOwnCode'), style: t.caption.copyWith(fontWeight: FontWeight.w500, color: t.inkMuted)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: ShapeDecoration(
                  color: t.raised,
                  shape: lbSquircleShape(
                    LbRadius.sm,
                    side: BorderSide(color: t.rim),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _formatDeskCode(ownCode),
                          style: t.monoM.copyWith(
                            fontSize: 24,
                            letterSpacing: 1.6,
                            color: ownCode.isEmpty ? t.inkFaint : t.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    LbCopyButton(
                      textToCopy: ownCode,
                      tooltip: tr('copy'),
                      copiedLabel: tr('copied'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                svc.online ? tr('deskHint') : tr('deskOffline'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.caption,
              ),
              const SizedBox(height: 16),
              LbJoinedField(
                controller: _codeCtrl,
                label: tr('deskTitle'),
                hint: 'XXXX-XXXX',
                actionLabel: tr('remoteConnectBtn'),
                loading: _connectingDesk,
                enabled: available,
                onAction: _connectDeskCode,
              ),
              if (_deskError != null) ...[
                const SizedBox(height: 8),
                Text(tr(_deskError!), style: t.caption.copyWith(color: t.danger)),
              ],
            ],
          ),
        ),
        const SizedBox(height: LbSpace.s12),

        // Collapsible Receive Rules (collapsed by default §6.2)
        LbPlate(
          tier: LbSurfaceTier.plate,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _rulesExpanded = !_rulesExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  child: Row(
                    children: [
                      Icon(PhosphorIconsRegular.slidersHorizontal, size: 16, color: t.inkFaint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(tr('quickSettingsTitle'), style: t.bodyMedium),
                      ),
                      Icon(
                        _rulesExpanded
                            ? PhosphorIconsRegular.caretUp
                            : PhosphorIconsRegular.caretDown,
                        size: 14,
                        color: t.inkFaint,
                      ),
                    ],
                  ),
                ),
              ),
              if (_rulesExpanded) ...[
                Divider(height: 1, color: t.hairline),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  child: Column(
                    children: [
                      if (!s.protectMode) _ruleRow(t, tr('quickAutoAccept'), s.autoAccept, (v) => s.update(() => s.autoAccept = v)),
                      Divider(height: 1, color: t.hairline),
                      _ruleRow(t, tr('quickTrustedOnly'), s.trustedOnly, (v) => s.update(() => s.trustedOnly = v)),
                      Divider(height: 1, color: t.hairline),
                      _ruleRow(
                        t,
                        tr('quickDownloadApproval'),
                        s.askShare,
                        (v) => s.update(() => s.askShare = v),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _ruleRow(LbTokens t, String label, bool value, ValueChanged<bool> onChanged) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(child: Text(label, style: t.bodyS.copyWith(color: t.ink))),
            LbSwitch(value: value, onChanged: onChanged, semanticsLabel: label),
          ],
        ),
      ),
    );
  }
}

class DeviceLedgerRow extends StatelessWidget {
  final Device device;
  final String addr;
  final bool showIp;
  final int port;
  final bool trusted;
  final bool selected;
  final bool hovered;
  final ActiveTransfer? transfer;
  final String Function(String) tr;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;
  final VoidCallback onSend;
  final VoidCallback onChat;
  final VoidCallback onToggleTrust;
  final VoidCallback onRemove;

  const DeviceLedgerRow({
    super.key,
    required this.device,
    required this.addr,
    required this.showIp,
    required this.port,
    required this.trusted,
    required this.selected,
    required this.hovered,
    required this.transfer,
    required this.tr,
    required this.onHover,
    required this.onTap,
    required this.onSend,
    required this.onChat,
    required this.onToggleTrust,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = selected || hovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ColoredBox(
          color: selected
              ? t.accent.withValues(alpha: 0.08)
              : (hovered ? t.raised : t.transparent),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, rowBox) {
                    final narrow = rowBox.maxWidth < 540;
                    final meta = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (device.latencyMs != null) ...[
                          _RttSignalBars(latencyMs: device.latencyMs!),
                          const SizedBox(width: 6),
                          Text(
                            '${device.latencyMs} ms',
                            style: t.monoS.copyWith(color: t.inkMuted),
                          ),
                          const SizedBox(width: 10),
                        ],
                        LbChip(
                          label: device.hasTls ? 'TLS 1.3' : (device.remote ? 'REMOTE' : 'LAN'),
                          color: device.hasTls ? t.success : null,
                          mono: true,
                        ),
                      ],
                    );

                    final actions = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (narrow) ...[
                          LbIconButton(icon: PhosphorIconsRegular.paperPlaneTilt, tooltip: tr('send'), size: 44, onTap: onSend),
                          LbIconButton(icon: PhosphorIconsRegular.chatCircle, tooltip: tr('bridgeChat'), size: 44, onTap: onChat),
                        ] else ...[
                        LbButton(
                          label: tr('send'),
                          icon: PhosphorIconsRegular.paperPlaneTilt,
                          variant: LbButtonVariant.secondary,
                          compact: true,
                          onTap: onSend,
                        ),
                        const SizedBox(width: 6),
                        LbButton(
                          label: tr('bridgeChat'),
                          icon: PhosphorIconsRegular.chatCircle,
                          variant: LbButtonVariant.secondary,
                          compact: true,
                          onTap: onChat,
                        ),
                        const SizedBox(width: 4),
                        ],
                        PopupMenuButton<String>(
                          tooltip: tr('more'),
                          color: t.overlay,
                          elevation: 0,
                          shape: lbSquircleShape(
                            LbRadius.md,
                            side: BorderSide(color: t.rim),
                          ),
                          onSelected: (v) {
                            if (v == 'trust') onToggleTrust();
                            if (v == 'remove') onRemove();
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'trust',
                              child: Row(
                                children: [
                                  Icon(
                                    trusted ? PhosphorIconsDuotone.star : PhosphorIconsRegular.star,
                                    size: 16,
                                    color: trusted ? t.warn : t.inkMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    trusted ? tr('trusted') : tr('trustDevice'),
                                    style: t.bodyS.copyWith(color: t.ink),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'remove',
                              child: Row(
                                children: [
                                  Icon(PhosphorIconsRegular.trash, size: 16, color: t.danger),
                                  const SizedBox(width: 8),
                                  Text(tr('remove'), style: t.bodyS.copyWith(color: t.danger)),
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
                        ),
                      ],
                    );

                    final identity = Row(
                      children: [
                        LbDeviceTile(
                          platform: device.platform,
                          online: true,
                          remote: device.remote,
                          selected: active,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: LbMiddleEllipsisText(
                                      device.alias,
                                      style: t.bodyMedium,
                                    ),
                                  ),
                                  if (trusted) ...[
                                    const SizedBox(width: 6),
                                    Icon(PhosphorIconsDuotone.star, size: 13.5, color: t.warn),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                showIp ? '${device.ip}:$port' : device.platform,
                                style: t.monoS,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          identity,
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [meta, actions],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: identity),
                        const SizedBox(width: 12),
                        meta,
                        const SizedBox(width: 14),
                        actions,
                      ],
                    );
                  },
                ),
                if (transfer != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SpanProgress(
                          progress: transfer!.progress,
                          size: SpanProgressSize.compact,
                          state: transfer!.paused
                              ? SpanProgressState.interrupted
                              : SpanProgressState.active,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${transfer!.percent}% · ${fmtSpeed(transfer!.speedBytesPerSec)}',
                        style: t.monoS.copyWith(color: t.accent),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 4-bar signal quality glyph calibrated from real measured RTT.
class _RttSignalBars extends StatelessWidget {
  final int latencyMs;
  const _RttSignalBars({required this.latencyMs});

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final bars = latencyMs <= 5
        ? 4
        : (latencyMs <= 15 ? 3 : (latencyMs <= 40 ? 2 : 1));
    final color = bars >= 3 ? t.success : (bars == 2 ? t.warn : t.danger);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 1; i <= 4; i++)
          Container(
            width: 2.5,
            height: 4.0 + i * 2.5,
            margin: const EdgeInsets.only(right: 1.5),
            decoration: BoxDecoration(
              color: i <= bars ? color : t.hairlineStrong,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
      ],
    );
  }
}
