import 'package:flutter/material.dart';
import '../models/file_staging.dart';
import '../models/transfer_models.dart';
import '../ui/kit/lb_kit.dart';
import '../ui/kit/span_progress.dart';

class StagedTargetOption {
  final String key;
  final String alias;
  final String subtitle;
  final bool isTrusted;

  const StagedTargetOption({
    required this.key,
    required this.alias,
    this.subtitle = '',
    this.isTrusted = false,
  });
}

/// Span File Staging Modal (§6.9):
/// - Cut-corner overlay plate (cx=18) with 40px cut-corner header icon.
/// - Clean pluralized file counts (zero raw l10n keys like stageFilePlural!).
/// - Dog-ear LbFileTile manifest with LbMiddleEllipsisText + mono sizes.
/// - Amber guidance banner when no receiver is selected & clearly disabled Send CTA.
class FileStagingModal extends StatelessWidget {
  final FileStagingController controller;
  final List<StagedTargetOption> targetOptions;
  final String Function(String key) tr;
  final String Function(int bytes) formatBytes;
  final Future<void> Function() onAddMoreFiles;
  final Future<void> Function() onStartSend;
  final VoidCallback? onCancelTransfer;
  final VoidCallback? onTogglePause;
  final VoidCallback? onPauseToggle;
  final VoidCallback? onDismiss;
  final bool isDesktopLayout;
  final ActiveTransfer? activeTransfer;
  final double? transferProgress;

  const FileStagingModal({
    super.key,
    required this.controller,
    required this.targetOptions,
    required this.tr,
    required this.formatBytes,
    required this.onAddMoreFiles,
    required this.onStartSend,
    this.onCancelTransfer,
    this.onTogglePause,
    this.onPauseToggle,
    this.onDismiss,
    required this.isDesktopLayout,
    this.activeTransfer,
    this.transferProgress,
  });

  String _safeTr(String key, String fallback) {
    final v = tr(key);
    return (v.isEmpty || v == key) ? fallback : v;
  }

  String _fileCountLabel(int count) {
    final unit = count == 1
        ? _safeTr('stageFileSingular', 'file')
        : _safeTr('stageFilePlural', 'files');
    return '$count $unit';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final t = LbTokens.of(context);
        final items = controller.items;
        final totalBytes = controller.totalBytes;
        final countLabel = _fileCountLabel(items.length);
        final hasTarget = controller.targetKey != null &&
            controller.targetKey!.isNotEmpty &&
            targetOptions.any((o) => o.key == controller.targetKey);
        final canSend = items.isNotEmpty && hasTarget && !controller.isTransferring;

        return Center(
          widthFactor: 1,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isDesktopLayout ? 560 : 520,
              maxHeight: isDesktopLayout
                  ? 640
                  : MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: Padding(
              padding: EdgeInsets.all(isDesktopLayout ? 20 : 0),
              child: Material(
                color: LbTokens.of(context).transparent,
                child: LbPlate(
                  tier: LbSurfaceTier.overlay,
                  cut: LbCutSize.xl,
                  allowNestedOverlay: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 18, 16, 16),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: ShapeDecoration(
                                color: t.accent.withValues(alpha: 0.14),
                                shape: lbSquircleShape(
                                  LbRadius.sm,
                                  side: BorderSide(color: t.accent.withValues(alpha: 0.35)),
                                ),
                              ),
                              child: Icon(PhosphorIconsRegular.paperPlaneTilt, size: 19, color: t.accent),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _safeTr('stageTitle', 'Prepare transfer'),
                                          style: t.title,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      LbChip(
                                        label: '$countLabel · ${formatBytes(totalBytes)}',
                                        color: t.accent,
                                        mono: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _safeTr('stageSubtitle', 'Review selected files before sending'),
                                    style: t.caption,
                                  ),
                                ],
                              ),
                            ),
                            LbIconButton(
                              icon: PhosphorIconsRegular.x,
                              tooltip: _safeTr('close', 'Close'),
                              onTap: controller.isTransferring
                                  ? null
                                  : (onDismiss ?? () => Navigator.maybePop(context)),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: t.hairline),

                      // Target destination selector
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
                        child: Row(
                          children: [
                            Text(
                              _safeTr('stageTargetDevice', 'Destination').toUpperCase(),
                              style: t.labelCaps,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: targetOptions.isEmpty
                                  ? (hasTarget
                                      ? Row(
                                          children: [
                                            Icon(
                                              PhosphorIconsRegular.desktop,
                                              size: 16,
                                              color: t.accent,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                controller.targetAlias!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: t.bodyS.copyWith(
                                                  color: t.ink,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (controller.targetIp != null &&
                                                controller.targetIp!.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                controller.targetIp!,
                                                style: t.monoS,
                                              ),
                                            ],
                                          ],
                                        )
                                      : Text(
                                          _safeTr('stageNoReceiverSelected', 'No receiver selected'),
                                          style: t.bodyS.copyWith(color: t.warn),
                                        ))
                                  : LbDropdown<String>(
                                      compact: true,
                                      value: hasTarget
                                          ? controller.targetKey!
                                          : targetOptions.first.key,
                                      options: [
                                        for (final opt in targetOptions)
                                          LbDropdownOption(
                                            value: opt.key,
                                            label: opt.subtitle.isEmpty
                                                ? opt.alias
                                                : '${opt.alias} (${opt.subtitle})',
                                          ),
                                      ],
                                      onChanged: (k) {
                                        final chosen = targetOptions.firstWhere((o) => o.key == k);
                                        controller.setTarget(
                                          key: chosen.key,
                                          alias: chosen.alias,
                                          ip: chosen.subtitle,
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),

                      if (!hasTarget)
                        Container(
                          margin: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: t.warnBg,
                            borderRadius: BorderRadius.circular(LbRadius.sm),
                            border: Border.all(color: t.warn.withValues(alpha: 0.40)),
                          ),
                          child: Row(
                            children: [
                              Icon(PhosphorIconsRegular.warning, size: 15, color: t.warnInk),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _safeTr('stageNoReceiverSelected', 'Select a destination device to send'),
                                  style: t.caption.copyWith(color: t.warnInk),
                                ),
                              ),
                            ],
                          ),
                        ),

                      if (controller.isTransferring)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      activeTransfer?.fileName ??
                                          _safeTr('transferStateTransferring', 'Transferring'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodyS.copyWith(color: t.ink),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${((transferProgress ?? activeTransfer?.progress ?? 0) * 100).round()}%',
                                    style: t.monoS.copyWith(color: t.accent),
                                  ),
                                  if ((onTogglePause ?? onPauseToggle) != null) ...[
                                    const SizedBox(width: 6),
                                    LbIconButton(
                                      icon: activeTransfer?.paused == true
                                          ? PhosphorIconsRegular.play
                                          : PhosphorIconsRegular.pause,
                                      size: 28,
                                      iconSize: 15,
                                      onTap: onTogglePause ?? onPauseToggle,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              SpanProgress(
                                progress: transferProgress ?? activeTransfer?.progress ?? 0,
                                size: SpanProgressSize.inline,
                                state: activeTransfer?.paused == true
                                    ? SpanProgressState.interrupted
                                    : SpanProgressState.active,
                              ),
                            ],
                          ),
                        ),

                      if (controller.lastError != null && !controller.isTransferring)
                        Container(
                          margin: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: t.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(LbRadius.sm),
                            border: Border.all(color: t.danger.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            controller.lastError!,
                            style: t.caption.copyWith(color: t.danger),
                          ),
                        ),

                      Divider(height: 1, color: t.hairline),

                      // File manifest list
                      Flexible(
                        child: items.isEmpty
                            ? LbEmptyState(
                                title: _safeTr('stageNoFiles', 'No files staged yet'),
                                actions: [
                                  LbButton(
                                    label: _safeTr('stageAddFiles', 'Add files'),
                                    icon: PhosphorIconsRegular.plus,
                                    onTap: onAddMoreFiles,
                                  ),
                                ],
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                                itemCount: items.length,
                                separatorBuilder: (_, __) => Divider(height: 1, color: t.hairline),
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: Row(
                                      children: [
                                        LbFileTile(fileName: item.name, size: 36),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              LbMiddleEllipsisText(
                                                item.name,
                                                style: t.bodyS.copyWith(
                                                  color: t.ink,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(formatBytes(item.size), style: t.monoS),
                                            ],
                                          ),
                                        ),
                                        if (!controller.isTransferring)
                                          LbIconButton(
                                            icon: PhosphorIconsRegular.x,
                                            size: 28,
                                            iconSize: 15,
                                            tooltip: _safeTr('stageRemoveFile', 'Remove'),
                                            onTap: () => controller.removeAt(index),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),

                      Divider(height: 1, color: t.hairline),

                      // Footer actions
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                LbButton(
                                  label: _safeTr('stageAddFiles', 'Add files'),
                                  icon: PhosphorIconsRegular.plus,
                                  variant: LbButtonVariant.secondary,
                                  compact: true,
                                  onTap: controller.isTransferring ? null : onAddMoreFiles,
                                ),
                                if (items.isNotEmpty && !controller.isTransferring)
                                  LbButton(
                                    label: _safeTr('stageClearAll', 'Clear'),
                                    variant: LbButtonVariant.ghost,
                                    compact: true,
                                    onTap: controller.clear,
                                  ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                LbButton(
                                  label: _safeTr('cancel', 'Cancel'),
                                  variant: LbButtonVariant.ghost,
                                  compact: true,
                                  onTap: controller.isTransferring
                                      ? onCancelTransfer
                                      : (onDismiss ?? () => Navigator.maybePop(context)),
                                ),
                                LbButton(
                                  key: const ValueKey('stage-send-now-btn'),
                                  label: items.isEmpty
                                      ? _safeTr('stageSendNow', 'Send now')
                                      : '${_safeTr('stageSendNow', 'Send now')} (${items.length})',
                                  icon: PhosphorIconsRegular.paperPlaneTilt,
                                  loading: controller.isTransferring,
                                  onTap: canSend ? onStartSend : null,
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
        );
      },
    );
  }
}
