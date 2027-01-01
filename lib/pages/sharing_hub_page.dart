import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../main.dart';
import '../ui/kit/lb_kit.dart';
import '../ui/kit/span_progress.dart';

/// LocalBridge v3.1.0 Sharing — "Staging Bay" (§6.3).
///
/// - Dashed cut-corner drop bay with 4 corner measurement brackets.
/// - Single unified action bar (Select Files Keystone, Add Folder secondary,
///   QR Share & Create Link ghosts — zero duplicate button trios).
/// - File manifest with dog-ear LbFileTile, middle-ellipsis names, mono sizes.
/// - Destination selector chips + Broadcast all segment.
/// - Sticky bottom dock with clear Launch Transfer (N) Keystone CTA.
/// - Right column: slim Idle strip or live compact SpanProgress transfer cards.
class SharingHubPage extends StatefulWidget {
  final DropService svc;
  final FileStagingController? staging;
  final VoidCallback onStageAndSend;
  final VoidCallback? onAddFiles;
  final VoidCallback? onAddFolder;
  final VoidCallback? onExecuteStagedSend;
  final void Function(Device) onSendToDevice;
  final VoidCallback onOpenQrShare;
  final VoidCallback onQuickLinkShare;

  const SharingHubPage({
    super.key,
    required this.svc,
    this.staging,
    required this.onStageAndSend,
    this.onAddFiles,
    this.onAddFolder,
    this.onExecuteStagedSend,
    required this.onSendToDevice,
    required this.onOpenQrShare,
    required this.onQuickLinkShare,
  });

  @override
  State<SharingHubPage> createState() => _SharingHubPageState();
}

class _SharingHubPageState extends State<SharingHubPage> {
  bool _dropHover = false;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.staging;
    if (ctrl == null) return _buildBody(context, null);
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) => _buildBody(context, ctrl),
    );
  }

  Widget _buildBody(BuildContext context, FileStagingController? ctrl) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final devices = svc.online ? svc.sortedDevices() : <Device>[];
    final staged = ctrl?.items ?? const <StagedFileItem>[];
    final totalBytes = ctrl?.totalBytes ?? 0;
    final active = svc.activeTransfers;
    final isTransferring = ctrl?.isTransferring ?? false;
    final targetKey = ctrl?.targetKey;
    final hasTarget = targetKey != null &&
        targetKey.isNotEmpty &&
        (targetKey == '__broadcast__' || devices.any((d) => svc.addressOf(d) == targetKey));
    final canLaunch = svc.online && staged.isNotEmpty && hasTarget && !isTransferring;

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 960;

        final stagingBay = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cut-corner dashed Drop Bay with corner measurement brackets
            MouseRegion(
              cursor: svc.online ? SystemMouseCursors.click : SystemMouseCursors.basic,
              onEnter: (_) => setState(() => _dropHover = true),
              onExit: (_) => setState(() => _dropHover = false),
              child: GestureDetector(
                onTap: svc.online && !isTransferring
                    ? (widget.onAddFiles ?? widget.onStageAndSend)
                    : null,
                child: LbPlate(
                  tier: LbSurfaceTier.plate,
                  cut: LbCutSize.lg,
                  heroSpotlight: true,
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: box.maxHeight >= 560 ? 360 : 250,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _StagingBayBracketsPainter(
                              color: _dropHover && svc.online ? t.accent : t.rim,
                              inset: _dropHover && svc.online ? 6 : 0,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: t.dur(LbMotion.quick),
                                curve: LbMotion.ease,
                                width: 68,
                                height: 68,
                                decoration: ShapeDecoration(
                                  color: t.raised,
                                  shape: lbSquircleShape(
                                    LbRadius.md,
                                    side: BorderSide(
                                      color: _dropHover && svc.online
                                          ? t.accent
                                          : t.hairline,
                                    ),
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    _dropHover && svc.online
                                        ? PhosphorIconsFill.folderOpen
                                        : PhosphorIconsRegular.folderOpen,
                                    size: 30,
                                    color: t.accent,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _dropHover && svc.online
                                  ? tr('stageReleaseDrop')
                                  : tr('stageDropTitle'),
                              textAlign: TextAlign.center,
                              style: t.section,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('stageDropSubtitle'),
                              textAlign: TextAlign.center,
                              style: t.bodyS,
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                LbButton(
                                  key: const ValueKey('sharing-select-files'),
                                  label: tr('selectFiles'),
                                  icon: PhosphorIconsRegular.file,
                                  onTap: svc.online && !isTransferring
                                      ? (widget.onAddFiles ?? widget.onStageAndSend)
                                      : null,
                                ),
                                if (widget.onAddFolder != null)
                                  LbButton(
                                    key: const ValueKey('sharing-add-folder'),
                                    label: tr('addFolder'),
                                    icon: PhosphorIconsRegular.folderPlus,
                                    variant: LbButtonVariant.secondary,
                                    onTap: svc.online && !isTransferring
                                        ? widget.onAddFolder
                                        : null,
                                  ),
                                LbButton(
                                  label: tr('actionQrShare'),
                                  icon: PhosphorIconsRegular.qrCode,
                                  variant: LbButtonVariant.ghost,
                                  onTap: widget.onOpenQrShare,
                                ),
                                LbButton(
                                  label: tr('actionCreateLink'),
                                  icon: PhosphorIconsRegular.link,
                                  variant: LbButtonVariant.ghost,
                                  onTap: svc.online ? widget.onQuickLinkShare : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),

            // Staged Manifest
            if (staged.isNotEmpty) ...[
              const SizedBox(height: LbSpace.s16),
              LbPlate(
                tier: LbSurfaceTier.plate,
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
                      child: Row(
                        children: [
                          Text(tr('labelManifest'), style: t.labelCaps),
                          const SizedBox(width: 10),
                          LbChip(
                            label: '${staged.length} · ${fmtSize(totalBytes)}',
                            color: t.accent,
                            mono: true,
                          ),
                          const Spacer(),
                          LbButton(
                            label: tr('clear'),
                            variant: LbButtonVariant.ghost,
                            compact: true,
                            onTap: isTransferring ? null : ctrl?.clear,
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: t.hairline),
                    for (var i = 0; i < staged.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: t.hairline),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        child: Row(
                          children: [
                            LbFileTile(fileName: staged[i].name, size: 36),
                            const SizedBox(width: 12),
                            Expanded(
                              child: LbMiddleEllipsisText(
                                staged[i].name,
                                style: t.bodyS.copyWith(color: t.ink, fontWeight: FontWeight.w500),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(fmtSize(staged[i].size), style: t.monoS),
                            const SizedBox(width: 8),
                            LbIconButton(
                              icon: PhosphorIconsRegular.x,
                              size: 28,
                              iconSize: 15,
                              tooltip: tr('remove'),
                              onTap: isTransferring ? null : () => ctrl?.removeAt(i),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // Target Destination Picker
            const SizedBox(height: LbSpace.s16),
            LbPlate(
              tier: LbSurfaceTier.plate,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(tr('stageTargetDevice'), style: t.section),
                      const Spacer(),
                      if (devices.length > 1 && ctrl != null)
                        LbChip(
                          label: tr('broadcastAllCount').replaceAll('{n}', '${devices.length}'),
                          color: targetKey == '__broadcast__' ? t.accent : null,
                          showLed: targetKey == '__broadcast__',
                          mono: true,
                          onTap: () => ctrl.setTarget(
                            key: '__broadcast__',
                            alias: tr('allDevicesCount').replaceAll('{n}', '${devices.length}'),
                            ip: '',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (devices.isEmpty)
                    Text(
                      svc.online ? tr('noDevices') : tr('statusOffline'),
                      style: t.bodyS,
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in devices)
                          LbChip(
                            label: d.latencyMs != null
                                ? '${d.alias} · ${d.latencyMs} ms'
                                : d.alias,
                            color: targetKey == svc.addressOf(d) ? t.accent : null,
                            showLed: true,
                            mono: false,
                            onTap: ctrl != null
                                ? () => ctrl.setTarget(
                                      key: svc.addressOf(d),
                                      alias: d.alias,
                                      ip: svc.cfg.showIps ? d.ip : '',
                                    )
                                : () => widget.onSendToDevice(d),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );

        final rightRail = active.isEmpty
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: ShapeDecoration(
                  color: t.plate,
                  shape: lbSquircleShape(
                    LbRadius.sm,
                    side: BorderSide(color: t.rim),
                  ),
                ),
                child: Row(
                  children: [
                    Text(tr('activeTransfersTitle'), style: t.section),
                    const Spacer(),
                    Text(tr('labelIdle'), style: t.monoS.copyWith(fontSize: 10.5, color: t.inkFaint)),
                  ],
                ),
              )
            : LbPlate(
                tier: LbSurfaceTier.plate,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr('activeTransfersTitle'), style: t.section),
                    const SizedBox(height: 12),
                    for (var i = 0; i < active.length; i++) ...[
                      if (i > 0) ...[
                        const SizedBox(height: 12),
                        Divider(height: 1, color: t.hairline),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: LbMiddleEllipsisText(
                              active[i].fileName,
                              style: t.bodyS.copyWith(color: t.ink, fontWeight: FontWeight.w500),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${active[i].percent}%', style: t.monoS.copyWith(color: t.accent)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SpanProgress(
                        progress: active[i].progress,
                        size: SpanProgressSize.compact,
                        state: active[i].paused
                            ? SpanProgressState.interrupted
                            : SpanProgressState.active,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${active[i].peerName} · ${fmtSpeed(active[i].speedBytesPerSec)}',
                        style: t.monoS,
                      ),
                    ],
                  ],
                ),
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(tr('navSharing'), style: t.title),
                        const SizedBox(width: 10),
                        if (staged.isNotEmpty)
                          LbChip(
                            label: '${staged.length} · ${fmtSize(totalBytes)}',
                            color: t.accent,
                            mono: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: LbSpace.s16),
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 8, child: stagingBay),
                          const SizedBox(width: LbSpace.s20),
                          Expanded(flex: 4, child: rightRail),
                        ],
                      )
                    else ...[
                      stagingBay,
                      const SizedBox(height: LbSpace.s16),
                      rightRail,
                    ],
                  ],
                ),
              ),
            ),

            // Sticky bottom launch dock
            Container(
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
              decoration: BoxDecoration(
                color: t.sidebar,
                border: Border(top: BorderSide(color: t.hairline, width: lbHairlineWidth(context))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      staged.isEmpty
                          ? tr('stageNoFiles')
                          : '${staged.length} · ${fmtSize(totalBytes)} → ${ctrl?.targetAlias ?? tr('stageNoReceiverSelected')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoS.copyWith(color: hasTarget ? t.inkMuted : t.warn),
                    ),
                  ),
                  const SizedBox(width: 12),
                  LbButton(
                    key: const ValueKey('sharing-launch-btn'),
                    label: staged.isEmpty
                        ? tr('transferLaunchBtn')
                        : '${tr('transferLaunchBtn')} (${staged.length})',
                    icon: PhosphorIconsRegular.paperPlaneTilt,
                    loading: isTransferring,
                    onTap: canLaunch ? widget.onExecuteStagedSend : null,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StagingBayBracketsPainter extends CustomPainter {
  final Color color;
  final double inset;
  const _StagingBayBracketsPainter({required this.color, this.inset = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.square;
    const len = 14.0;
    final l = inset;
    final t = inset;
    final r = size.width - inset;
    final b = size.height - inset;
    // 4 measurement brackets
    canvas.drawLine(Offset(l, t + len), Offset(l, t), p);
    canvas.drawLine(Offset(l, t), Offset(l + len, t), p);
    canvas.drawLine(Offset(r - len, t), Offset(r, t), p);
    canvas.drawLine(Offset(r, t), Offset(r, t + len), p);
    canvas.drawLine(Offset(l, b - len), Offset(l, b), p);
    canvas.drawLine(Offset(l, b), Offset(l + len, b), p);
    canvas.drawLine(Offset(r - len, b), Offset(r, b), p);
    canvas.drawLine(Offset(r, b), Offset(r, b - len), p);

    // Subtle dashed perimeter
    final dash = Paint()
      ..color = color.withValues(alpha: 0.40)
      ..strokeWidth = 1.0;
    for (double x = l + len + 6; x < r - len - 6; x += 10) {
      canvas.drawLine(Offset(x, t), Offset(math.min(x + 4, r - len - 6), t), dash);
      canvas.drawLine(Offset(x, b), Offset(math.min(x + 4, r - len - 6), b), dash);
    }
  }

  @override
  bool shouldRepaint(_StagingBayBracketsPainter old) =>
      old.color != color || old.inset != inset;
}
