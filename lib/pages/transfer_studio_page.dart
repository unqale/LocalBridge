import 'dart:async';
import 'package:flutter/material.dart';
import '../main.dart';
import '../ui/kit/lb_kit.dart';
import '../ui/kit/span_progress.dart';

enum _TransferScope { all, lan, remote }

/// LocalBridge v3.1.0 Transfers — "Transfer Deck" (§6.3).
///
/// - Top Conduit Band: Source ⌒ Target arch link + 4 mono engineering readouts
///   (Upload, Download, Bandwidth Limit, Active).
/// - Slim amber Attention Strip for interrupted jobs with single Recover button
///   (no duplicate Recover on rows).
/// - Left 7: Staging Runway + Transfer Queue (SpanProgress per row, mono byte counters,
///   status chip, hover reorder/remove).
/// - Right 5: Dossier Inspector (distinct deep telemetry: Destination, Connection TLS,
///   Integrity SHA-256, Speed, per-file inline SpanProgress, chronological Event Timeline).
/// - When queue is empty, Staging Runway takes full prominence cleanly.
class GlobalTransferPage extends StatefulWidget {
  final DropService svc;
  final FileStagingController? staging;
  final void Function(Device) onSend;
  final VoidCallback? onExecuteStagedSend;
  final VoidCallback? onAddFiles;
  final VoidCallback? onAddFolder;
  final VoidCallback? onStageClipboard;
  final VoidCallback onShare;
  final VoidCallback? onOpenGlobalConnect;
  final VoidCallback? onOpenQrShare;
  final List<Widget> Function(BuildContext)? buildAdvancedRules;

  const GlobalTransferPage({
    super.key,
    required this.svc,
    this.staging,
    required this.onSend,
    this.onExecuteStagedSend,
    this.onAddFiles,
    this.onAddFolder,
    this.onStageClipboard,
    required this.onShare,
    this.onOpenGlobalConnect,
    this.onOpenQrShare,
    this.buildAdvancedRules,
  });

  @override
  State<GlobalTransferPage> createState() => _GlobalTransferPageState();
}

class _GlobalTransferPageState extends State<GlobalTransferPage> {
  String? _inspectedJobId;
  _TransferScope _scope = _TransferScope.all;
  bool _showRules = false;

  String _stateLabel(TransferLifecycleState state, String Function(String) tr) {
    return switch (state) {
      TransferLifecycleState.preparing => tr('transferStatePreparing'),
      TransferLifecycleState.waitingForReceiver => tr('transferStateWaitingReceiver'),
      TransferLifecycleState.waitingForApproval => tr('transferStateWaitingApproval'),
      TransferLifecycleState.queued => tr('transferStateQueued'),
      TransferLifecycleState.transferring => tr('transferStateTransferring'),
      TransferLifecycleState.paused => tr('transferPaused'),
      TransferLifecycleState.interrupted => tr('transferStateInterrupted'),
      TransferLifecycleState.reconnecting => tr('transferStateReconnecting'),
      TransferLifecycleState.recovering => tr('transferStateRecovering'),
      TransferLifecycleState.verifying => tr('transferStateVerifying'),
      TransferLifecycleState.completed => tr('statusCompleted'),
      TransferLifecycleState.failed => tr('statusFailed'),
      TransferLifecycleState.cancelled => tr('statusCancelled'),
    };
  }

  SpanProgressState _spanState(TransferLifecycleState state) {
    return switch (state) {
      TransferLifecycleState.preparing ||
      TransferLifecycleState.waitingForReceiver ||
      TransferLifecycleState.waitingForApproval ||
      TransferLifecycleState.reconnecting ||
      TransferLifecycleState.verifying =>
        SpanProgressState.preparing,
      TransferLifecycleState.paused || TransferLifecycleState.interrupted =>
        SpanProgressState.interrupted,
      TransferLifecycleState.completed => SpanProgressState.completed,
      TransferLifecycleState.failed || TransferLifecycleState.cancelled =>
        SpanProgressState.failed,
      _ => SpanProgressState.active,
    };
  }

  Color _stateTone(TransferLifecycleState state, LbTokens t) {
    return switch (state) {
      TransferLifecycleState.completed => t.success,
      TransferLifecycleState.paused ||
      TransferLifecycleState.interrupted ||
      TransferLifecycleState.waitingForApproval ||
      TransferLifecycleState.reconnecting =>
        t.warn,
      TransferLifecycleState.failed || TransferLifecycleState.cancelled => t.danger,
      _ => t.accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      widget.svc,
      widget.svc.transferQueue,
      if (widget.staging != null) widget.staging!,
    ];
    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final ctrl = widget.staging;
    final devices = svc.online ? svc.sortedDevices() : <Device>[];
    final filteredDevices = devices.where((d) {
      if (_scope == _TransferScope.lan) return !d.remote;
      if (_scope == _TransferScope.remote) return d.remote;
      return true;
    }).toList();

    final jobs = svc.transferQueue.jobs;
    final interrupted = svc.transferQueue.interruptedJobs;
    final inspected = (_inspectedJobId != null
            ? svc.transferQueue.byId(_inspectedJobId!)
            : null) ??
        (jobs.isNotEmpty ? jobs.first : null);

    final targetAlias = inspected?.peerAlias ??
        ctrl?.targetAlias ??
        (devices.isNotEmpty ? devices.first.alias : tr('noPeer'));

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 1020;

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Expanded(
                    child: Text(tr('navTransferCenter'), style: t.title),
                  ),
                  if (widget.onOpenQrShare != null)
                    LbButton(
                      label: tr('actionQrShare'),
                      icon: PhosphorIconsRegular.qrCode,
                      variant: LbButtonVariant.secondary,
                      compact: true,
                      onTap: widget.onOpenQrShare,
                    ),
                ],
              ),
              const SizedBox(height: LbSpace.s16),

              // Top Conduit Band (Source ⌒ Target + 4 mono readouts)
              _buildConduitBand(t, svc, tr, targetAlias, inspected),

              // Slim Interrupted Attention Strip (SINGLE Recover CTA)
              if (interrupted.isNotEmpty) ...[
                const SizedBox(height: LbSpace.s12),
                LbPlate(
                  tier: LbSurfaceTier.plate,
                  accentRail: t.warn,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  child: Row(
                    children: [
                      Icon(PhosphorIconsRegular.warning, size: 17, color: t.warn),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('interruptedBanner')
                              .replaceAll('{n}', '${interrupted.length}')
                              .replaceAll('{peer}', interrupted.first.peerAlias)
                              .replaceAll('{size}', fmtSize(interrupted.first.transferredBytes)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodyS.copyWith(color: t.ink, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 12),
                      LbButton(
                        key: const ValueKey('transfer-recover-banner-btn'),
                        label: tr('transferRecoverBtn'),
                        icon: PhosphorIconsRegular.arrowCounterClockwise,
                        compact: true,
                        onTap: svc.online
                            ? () => unawaited(svc.recoverTransferJob(interrupted.first))
                            : null,
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: LbSpace.s16),

              // Empty queue: full-prominence Staging Runway; Populated queue: 7/5 Queue + Dossier Inspector
              if (jobs.isEmpty)
                _buildStagingRunway(t, svc, tr, ctrl, filteredDevices)
              else if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildStagingRunway(t, svc, tr, ctrl, filteredDevices),
                          const SizedBox(height: LbSpace.s16),
                          _buildQueuePlate(t, svc, tr, jobs, inspected),
                        ],
                      ),
                    ),
                    const SizedBox(width: LbSpace.s20),
                    Expanded(
                      flex: 5,
                      child: _buildDossierInspector(t, svc, tr, inspected!),
                    ),
                  ],
                )
              else ...[
                _buildStagingRunway(t, svc, tr, ctrl, filteredDevices),
                const SizedBox(height: LbSpace.s16),
                _buildQueuePlate(t, svc, tr, jobs, inspected),
                const SizedBox(height: LbSpace.s16),
                _buildDossierInspector(t, svc, tr, inspected!),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildConduitBand(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    String targetAlias,
    TransferJob? inspected,
  ) {
    final tx = fmtSpeed(svc.throughput.currentTxBytesPerSec);
    final rx = fmtSpeed(svc.throughput.currentRxBytesPerSec);
    final cap = svc.cfg.bandwidthLimitKBps > 0
        ? '${(svc.cfg.bandwidthLimitKBps / 1024).toStringAsFixed(0)} MB/s'
        : tr('unlimited');
    final activeCount = svc.activeTransfers.length;

    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.md,
      heroSpotlight: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 740;
          final bridgeNodes = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  svc.alias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 1.5,
                      color: activeCount > 0 ? t.accent : t.rim,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      inspected?.encrypted == true
                          ? PhosphorIconsFill.shieldCheck
                          : PhosphorIconsRegular.arrowRight,
                      size: 16,
                      color: activeCount > 0 ? t.accent : t.inkMuted,
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 22,
                      height: 1.5,
                      color: activeCount > 0 ? t.accent : t.rim,
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Text(
                  targetAlias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium.copyWith(color: t.accent),
                ),
              ),
            ],
          );

          final subtitle = Text(
            inspected?.encrypted == true
                ? '${tr('directLanBridge')} · TLS 1.3'
                : '${tr('directLanBridge')} · :${svc.cfg.port}',
            style: t.monoS,
          );

          final readouts = Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              LbReadout(label: tr('labelUpload'), value: tx, valueColor: t.accent, rolling: true),
              LbReadout(label: tr('labelDownload'), value: rx, valueColor: t.success, rolling: true),
              LbReadout(label: tr('labelLimit'), value: cap),
              LbReadout(label: tr('labelActive'), value: '$activeCount', rolling: true),
            ],
          );

          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bridgeNodes,
                const SizedBox(height: 4),
                subtitle,
                const SizedBox(height: 14),
                readouts,
              ],
            );
          }

          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bridgeNodes,
                    const SizedBox(height: 4),
                    subtitle,
                  ],
                ),
              ),
              readouts,
            ],
          );
        },
      ),
    );
  }

  Widget _buildStagingRunway(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    FileStagingController? ctrl,
    List<Device> devices,
  ) {
    final staged = ctrl?.items ?? const <StagedFileItem>[];
    final totalBytes = ctrl?.totalBytes ?? 0;
    final isTransferring = ctrl?.isTransferring ?? false;
    final targetKey = ctrl?.targetKey;
    final hasTarget = targetKey != null &&
        targetKey.isNotEmpty &&
        devices.any((d) => svc.addressOf(d) == targetKey);
    final canLaunch = svc.online && staged.isNotEmpty && hasTarget && !isTransferring;

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(tr('stageTitle'), style: t.section),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  LbButton(
                    key: const ValueKey('transfer-select-files'),
                    label: tr('selectFiles'),
                    icon: PhosphorIconsRegular.file,
                    variant: LbButtonVariant.secondary,
                    compact: true,
                    onTap: svc.online && !isTransferring ? widget.onAddFiles : null,
                  ),
                  if (widget.onAddFolder != null)
                    LbButton(
                      label: tr('addFolder'),
                      icon: PhosphorIconsRegular.folderPlus,
                      variant: LbButtonVariant.secondary,
                      compact: true,
                      onTap: svc.online && !isTransferring ? widget.onAddFolder : null,
                    ),
                  if (widget.onStageClipboard != null)
                    LbButton(
                      label: tr('transferClipboardBtn'),
                      icon: PhosphorIconsRegular.clipboardText,
                      variant: LbButtonVariant.ghost,
                      compact: true,
                      onTap: svc.online && !isTransferring ? widget.onStageClipboard : null,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Destination Scope + Peer Chips
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LbSegment<_TransferScope>(
                value: _scope,
                onChanged: (v) => setState(() => _scope = v),
                items: [
                  LbSegmentItem(value: _TransferScope.all, label: tr('filterAll')),
                  const LbSegmentItem(value: _TransferScope.lan, label: 'LAN'),
                  LbSegmentItem(value: _TransferScope.remote, label: tr('filterRemote')),
                ],
              ),
              if (devices.isEmpty)
                Text(
                  svc.online ? tr('noDevices') : tr('statusOffline'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption,
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final d in devices) ...[
                        LbChip(
                          label: d.alias,
                          color: targetKey == svc.addressOf(d) ? t.accent : null,
                          showLed: true,
                          onTap: () {
                            if (ctrl != null) {
                              ctrl.setTarget(
                                key: svc.addressOf(d),
                                alias: d.alias,
                                ip: svc.cfg.showIps ? d.ip : '',
                              );
                            } else {
                              widget.onSend(d);
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (staged.isEmpty)
            InkWell(
              onTap: svc.online && !isTransferring ? widget.onAddFiles : null,
              borderRadius: BorderRadius.circular(LbRadius.sm),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                decoration: BoxDecoration(
                  color: t.raised,
                  borderRadius: BorderRadius.circular(LbRadius.sm),
                  border: Border.all(color: t.hairlineStrong),
                ),
                child: Row(
                  children: [
                    Icon(PhosphorIconsRegular.uploadSimple, size: 18, color: t.inkFaint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('stageDropTitle'), style: t.bodyMedium),
                          const SizedBox(height: 2),
                          Text(tr('stageDropSubtitle'), style: t.caption),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < staged.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.hairline),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        LbFileTile(fileName: staged[i].name, size: 32),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LbMiddleEllipsisText(
                            staged[i].name,
                            style: t.bodyS.copyWith(color: t.ink),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(fmtSize(staged[i].size), style: t.monoS),
                        const SizedBox(width: 6),
                        LbIconButton(
                          icon: PhosphorIconsRegular.x,
                          size: 26,
                          iconSize: 14,
                          onTap: isTransferring ? null : () => ctrl?.removeAt(i),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),

          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LbButton(
                label: tr('transferAdvancedRules'),
                icon: PhosphorIconsRegular.slidersHorizontal,
                variant: LbButtonVariant.ghost,
                compact: true,
                onTap: () => setState(() => _showRules = !_showRules),
              ),
              LbButton(
                key: const ValueKey('transfer-launch-btn'),
                label: staged.isEmpty
                    ? tr('transferLaunchBtn')
                    : '${tr('transferLaunchBtn')} (${staged.length} · ${fmtSize(totalBytes)})',
                icon: PhosphorIconsRegular.paperPlaneTilt,
                loading: isTransferring,
                onTap: canLaunch ? widget.onExecuteStagedSend : null,
              ),
            ],
          ),

          if (_showRules) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: t.hairline),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LbDropdown<int>(
                  label: tr('transferBandwidthLimit'),
                  leadingIcon: PhosphorIconsRegular.gauge,
                  compact: true,
                  value: const [0, 5120, 10240, 25600, 51200, 102400]
                          .contains(svc.cfg.bandwidthLimitKBps)
                      ? svc.cfg.bandwidthLimitKBps
                      : 0,
                  options: [
                    LbDropdownOption(value: 0, label: tr('unlimited')),
                    const LbDropdownOption(value: 5120, label: '5 MB/s'),
                    const LbDropdownOption(value: 10240, label: '10 MB/s'),
                    const LbDropdownOption(value: 25600, label: '25 MB/s'),
                    const LbDropdownOption(value: 51200, label: '50 MB/s'),
                    const LbDropdownOption(value: 102400, label: '100 MB/s'),
                  ],
                  onChanged: (v) {
                    svc.cfg.update(() => svc.cfg.bandwidthLimitKBps = v);
                    svc.transferQueue.setLimits(bandwidthKBps: v);
                  },
                ),
                LbDropdown<TransferConflictPolicy>(
                  label: tr('transferConflictPolicy'),
                  compact: true,
                  value: svc.cfg.conflictPolicy,
                  options: [
                    LbDropdownOption(value: TransferConflictPolicy.rename, label: tr('conflictRename')),
                    LbDropdownOption(value: TransferConflictPolicy.overwrite, label: tr('conflictOverwrite')),
                    LbDropdownOption(value: TransferConflictPolicy.skip, label: tr('conflictSkip')),
                  ],
                  onChanged: (v) => svc.cfg.update(() {
                    svc.cfg.conflictPolicy = v;
                    svc.cfg.overwrite = v == TransferConflictPolicy.overwrite;
                  }),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQueuePlate(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    List<TransferJob> jobs,
    TransferJob? inspected,
  ) {
    final hasDone = svc.transferQueue.completedJobs.isNotEmpty;
    final dense = jobs.length >= 30;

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
                Text(tr('transferQueueTitle'), style: t.section),
                const SizedBox(width: 8),
                LbChip(label: '${jobs.length}', mono: true),
                const Spacer(),
                if (hasDone)
                  LbButton(
                    label: tr('clear'),
                    variant: LbButtonVariant.ghost,
                    compact: true,
                    onTap: svc.transferQueue.clearCompleted,
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: t.hairline),
          for (var i = 0; i < jobs.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.hairline),
            _QueueJobRow(
              job: jobs[i],
              selected: inspected?.id == jobs[i].id,
              stateLabel: _stateLabel(jobs[i].state, tr),
              stateTone: _stateTone(jobs[i].state, t),
              spanState: _spanState(jobs[i].state),
              denseList: dense,
              onSelect: () => setState(() => _inspectedJobId = jobs[i].id),
              onRemove: () => svc.transferQueue.removeJob(jobs[i].id),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDossierInspector(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    TransferJob job,
  ) {
    final tone = _stateTone(job.state, t);
    final pct = (job.progress * 100).round();
    final verifiedAll = job.files.isNotEmpty && job.files.every((f) => f.digestConfirmed);

    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.md,
      accentRail: tone,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(tr('labelDossier'), style: t.labelCaps),
              const Spacer(),
              LbChip(
                label: _stateLabel(job.state, tr),
                color: tone,
                showLed: true,
                mono: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SpanProgress(
            progress: job.progress,
            size: SpanProgressSize.large,
            state: _spanState(job.state),
            verifiedMarker: job.state == TransferLifecycleState.interrupted
                ? fmtSize(job.transferredBytes)
                : null,
          ),
          const SizedBox(height: 16),

          // Readout Grid (only detail not duplicated in queue row)
          Row(
            children: [
              Expanded(
                child: LbReadout(
                  label: tr('stageTargetDevice'),
                  value: job.peerAlias,
                ),
              ),
              Expanded(
                child: LbReadout(
                  label: tr('labelConnection'),
                  value: job.encrypted ? '✓ TLS 1.3' : 'LAN HTTP',
                  valueColor: job.encrypted ? t.success : t.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LbReadout(
                  label: tr('labelIntegrity'),
                  value: verifiedAll ? '✓ SHA-256' : 'SHA-256',
                  valueColor: verifiedAll ? t.success : t.inkMuted,
                ),
              ),
              Expanded(
                child: LbReadout(
                  label: tr('labelProgress'),
                  value: '$pct% · ${fmtSize(job.transferredBytes)}',
                ),
              ),
            ],
          ),
          if (job.errorMessage != null && job.errorMessage!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(LbRadius.sm),
                border: Border.all(color: tone.withValues(alpha: 0.32)),
              ),
              child: Text(job.errorMessage!, style: t.monoS.copyWith(color: tone)),
            ),
          ],

          // Per-file manifest
          if (job.files.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: t.hairline),
            const SizedBox(height: 12),
            Text(
              tr('labelFilesCount').replaceAll('{n}', '${job.files.length}'),
              style: t.labelCaps,
            ),
            const SizedBox(height: 8),
            for (final f in job.files.take(6)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: LbMiddleEllipsisText(
                            f.name,
                            style: t.bodyS.copyWith(color: t.ink),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${fmtSize(f.transferredBytes)} / ${fmtSize(f.totalBytes)}',
                          style: t.monoS,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SpanProgress(
                      progress: f.totalBytes > 0 ? f.transferredBytes / f.totalBytes : 0,
                      size: SpanProgressSize.compact,
                      state: _spanState(f.status),
                    ),
                  ],
                ),
              ),
            ],
          ],

          // Chronological Event Timeline
          if (job.events.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: t.hairline),
            const SizedBox(height: 12),
            Text(tr('labelEventTimeline'), style: t.labelCaps),
            const SizedBox(height: 8),
            for (final ev in job.events.reversed.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(top: 5, right: 8),
                      decoration: BoxDecoration(
                        color: ev.level == 'error'
                            ? t.danger
                            : (ev.level == 'warning'
                                ? t.warn
                                : (ev.level == 'success' ? t.success : t.accent)),
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                    Expanded(
                      child: Text(ev.message, style: t.monoS.copyWith(color: t.inkMuted)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _QueueJobRow extends StatefulWidget {
  final TransferJob job;
  final bool selected;
  final String stateLabel;
  final Color stateTone;
  final SpanProgressState spanState;
  final bool denseList;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  const _QueueJobRow({
    required this.job,
    required this.selected,
    required this.stateLabel,
    required this.stateTone,
    required this.spanState,
    required this.denseList,
    required this.onSelect,
    required this.onRemove,
  });

  @override
  State<_QueueJobRow> createState() => _QueueJobRowState();
}

class _QueueJobRowState extends State<_QueueJobRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final job = widget.job;
    final firstName = job.files.isNotEmpty ? job.files.first.name : job.peerAlias;
    final pct = (job.progress * 100).round();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelect,
        child: ColoredBox(
          color: widget.selected
              ? t.accent.withValues(alpha: 0.08)
              : (_hovered ? t.raised : t.transparent),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    LbFileTile(fileName: firstName, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LbMiddleEllipsisText(
                            job.files.length > 1
                                ? '$firstName (+${job.files.length - 1})'
                                : firstName,
                            style: t.bodyMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${job.peerAlias} · ${fmtSize(job.transferredBytes)} / ${fmtSize(job.totalBytes)} ($pct%)',
                            style: t.monoS,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    LbChip(
                      label: widget.stateLabel,
                      color: widget.stateTone,
                      showLed: true,
                      mono: true,
                    ),
                    if (_hovered) ...[
                      const SizedBox(width: 6),
                      LbIconButton(
                        icon: PhosphorIconsRegular.trash,
                        color: t.danger,
                        size: 28,
                        iconSize: 15,
                        onTap: widget.onRemove,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                SpanProgress(
                  progress: job.progress,
                  size: SpanProgressSize.inline,
                  state: widget.spanState,
                  verifiedMarker: job.state == TransferLifecycleState.interrupted
                      ? fmtSize(job.transferredBytes)
                      : null,
                  denseList: widget.denseList,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
