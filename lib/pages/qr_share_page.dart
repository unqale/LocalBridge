import 'dart:async';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../main.dart';
import '../ui/kit/lb_kit.dart';

/// LocalBridge v3.1.0 QR Share — "Share Console" (§6.4).
///
/// - Left: Numbered step rail 01 CONTENT -> 02 ACCESS (Security Latch 1/2/3 bars)
///   -> 03 LIMITS (expiry, download cap, message, honest LAN HTTP notice).
/// - Right:
///   * Incoming Approval Tray (amber rail, pulsing LED, Deny ghost / Approve Keystone).
///   * QR Plate (white cut-corner plate + accent corner brackets, expiry countdown ring,
///     download notches, mono URL + LbCopyButton; Ghost QR scan preview when idle).
///   * Connected Receivers ledger rows.
class QrSharePage extends StatefulWidget {
  final DropService svc;

  const QrSharePage({super.key, required this.svc});

  @override
  State<QrSharePage> createState() => _QrSharePageState();
}

class _QrSharePageState extends State<QrSharePage> {
  List<QrShareItem> get _draftItems => widget.svc.qrDraftItems;
  QrShareMode _mode = QrShareMode.secure;
  bool _pinEnabled = true;
  bool _approvalEnabled = false;
  bool _obscurePin = false;
  bool _userCustomizedSession = false;
  late final TextEditingController _pinCtrl =
      TextEditingController(text: generateSecurePin());
  late final TextEditingController _msgCtrl =
      TextEditingController(text: widget.svc.cfg.shareMessage);
  int _expireMinutes = 30;
  int _maxDownloads = 0;
  final _clock = ValueNotifier(DateTime.now());
  Timer? _countdownTicker;
  bool _ambientSubscribed = false;

  void _syncCountdownTimer() {
    final needsTicker = widget.svc.share?.expiresAt != null;
    if (needsTicker && _countdownTicker == null) {
      _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (widget.svc.share?.expiresAt == null) {
          _countdownTicker?.cancel();
          _countdownTicker = null;
          return;
        }
        _clock.value = DateTime.now();
      });
    } else if (!needsTicker && _countdownTicker != null) {
      _countdownTicker?.cancel();
      _countdownTicker = null;
    }
  }

  void _syncDefaultsFromSettings() {
    if (widget.svc.share != null || _userCustomizedSession) return;
    final s = widget.svc.cfg;
    final defaultPin = s.sharePin.trim();
    if (defaultPin.isNotEmpty) {
      _pinCtrl.text = defaultPin;
      _pinEnabled = true;
    } else {
      _pinEnabled = true;
      if (_pinCtrl.text.trim().isEmpty) _pinCtrl.text = generateSecurePin();
    }
    _expireMinutes = s.shareMinutes;
    _maxDownloads = s.oneTimeDownload ? 1 : s.maxDownloads;
    _approvalEnabled = s.askShare;
    if (_msgCtrl.text != s.shareMessage) _msgCtrl.text = s.shareMessage;
    _syncModeFromToggles();
  }

  void _syncFromActiveSession() {
    final active = widget.svc.share;
    if (active == null) return;
    final livePin = (active.pin ?? '').trim();
    _pinEnabled = livePin.isNotEmpty;
    if (livePin.isNotEmpty && _pinCtrl.text.trim() != livePin) {
      _pinCtrl.text = livePin;
    }
    _approvalEnabled = active.requireApproval;
    _maxDownloads = active.maxDownloads;
    _syncModeFromToggles();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    if (widget.svc.share != null) _syncFromActiveSession();
    _syncCountdownTimer();
    setState(() {});
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    if (widget.svc.share == null && !_userCustomizedSession) {
      setState(_syncDefaultsFromSettings);
    }
  }

  void _syncAmbientClock(bool want) {
    if (want && !_ambientSubscribed) {
      LbClock.instance.ambient.addListener(_onAmbientTick);
      _ambientSubscribed = true;
    } else if (!want && _ambientSubscribed) {
      LbClock.instance.ambient.removeListener(_onAmbientTick);
      _ambientSubscribed = false;
    }
  }

  void _onAmbientTick() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (widget.svc.share != null) {
      _syncFromActiveSession();
    } else {
      _syncDefaultsFromSettings();
    }
    widget.svc.addListener(_onServiceChanged);
    widget.svc.cfg.addListener(_onSettingsChanged);
    _syncCountdownTimer();
  }

  @override
  void didUpdateWidget(covariant QrSharePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.svc != widget.svc) {
      oldWidget.svc.removeListener(_onServiceChanged);
      widget.svc.addListener(_onServiceChanged);
    }
    if (oldWidget.svc.cfg != widget.svc.cfg) {
      oldWidget.svc.cfg.removeListener(_onSettingsChanged);
      widget.svc.cfg.addListener(_onSettingsChanged);
    }
    if (widget.svc.share != null) _syncFromActiveSession();
    _syncCountdownTimer();
  }

  @override
  void dispose() {
    widget.svc.removeListener(_onServiceChanged);
    widget.svc.cfg.removeListener(_onSettingsChanged);
    _countdownTicker?.cancel();
    _clock.dispose();
    if (_ambientSubscribed) {
      LbClock.instance.ambient.removeListener(_onAmbientTick);
    }
    _pinCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  void _syncModeFromToggles() {
    if (!_pinEnabled && !_approvalEnabled) {
      _mode = QrShareMode.quick;
    } else if (_pinEnabled && !_approvalEnabled) {
      _mode = QrShareMode.secure;
    } else {
      _mode = QrShareMode.private;
    }
  }

  void _applyPreset(QrShareMode mode) {
    setState(() {
      _userCustomizedSession = true;
      _mode = mode;
      switch (mode) {
        case QrShareMode.quick:
          _pinEnabled = false;
          _approvalEnabled = false;
        case QrShareMode.secure:
          _pinEnabled = true;
          _approvalEnabled = false;
          if (_pinCtrl.text.trim().length < 4) _pinCtrl.text = generateSecurePin();
        case QrShareMode.private:
          _pinEnabled = true;
          _approvalEnabled = true;
          if (_pinCtrl.text.trim().length < 4) _pinCtrl.text = generateSecurePin();
      }
    });
    _pushLiveSecurityUpdate();
  }

  void _pushLiveSecurityUpdate() {
    final active = widget.svc.share;
    if (active == null) return;
    final cleanPin = _pinCtrl.text.trim();
    if (_pinEnabled && cleanPin.length < 4) return;
    widget.svc.updateActiveShareSecurity(
      pin: _pinEnabled ? cleanPin : null,
      clearPin: !_pinEnabled,
      requireApproval: _approvalEnabled,
      maxDownloads: _maxDownloads,
      expireMinutes: _expireMinutes,
    );
  }

  Future<void> _pickFiles() async {
    try {
      final picked = await FilePicker.pickFiles();
      if (picked.isEmpty || !mounted) return;
      final built = <QrShareItem>[];
      for (final pf in picked) {
        final item = await QrShareItem.fromPlatformFile(pf);
        if (item != null) built.add(item);
      }
      if (built.isEmpty || !mounted) return;
      if (widget.svc.share != null) {
        await widget.svc.addItemsToActiveShare(built);
      } else {
        setState(() {
          for (final item in built) {
            final dup = _draftItems.any(
              (e) => e.localPath != null && e.localPath == item.localPath,
            );
            if (!dup) _draftItems.add(item);
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.svc.cfg.tr('stageProviderError'))),
      );
    }
  }

  Future<void> _pickFolder() async {
    try {
      final dirPath = await FilePicker.getDirectoryPath();
      if (dirPath == null || dirPath.isEmpty || !mounted) return;
      final collected = <QrShareItem>[];
      await widget.svc.collectFolderItems(dirPath, collected);
      if (collected.isEmpty || !mounted) return;
      if (widget.svc.share != null) {
        await widget.svc.addItemsToActiveShare(collected);
      } else {
        setState(() {
          for (final item in collected) {
            if (!_draftItems.any((e) => e.localPath == item.localPath)) {
              _draftItems.add(item);
            }
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.svc.cfg.tr('stageProviderError'))),
      );
    }
  }

  bool get _pinIsValid => !_pinEnabled || _pinCtrl.text.trim().length >= 4;

  Future<void> _startSession() async {
    if (!widget.svc.online || _draftItems.isEmpty) return;
    if (_pinEnabled && _pinCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.svc.cfg.tr('qrPinMinHint'))),
      );
      return;
    }
    widget.svc.cfg.update(() => widget.svc.cfg.shareMessage = _msgCtrl.text.trim());
    await widget.svc.startQrShare(
      items: List<QrShareItem>.of(_draftItems),
      mode: _mode,
      pin: _pinEnabled ? _pinCtrl.text.trim() : null,
      requireApproval: _approvalEnabled,
      expireMinutes: _expireMinutes,
      maxDownloads: _maxDownloads,
    );
    if (mounted && widget.svc.share != null) {
      setState(() => _draftItems.clear());
      _syncCountdownTimer();
      if (widget.svc.cfg.autoCopyLink && widget.svc.primaryShareUrl != null) {
        await Clipboard.setData(ClipboardData(text: widget.svc.primaryShareUrl!));
      }
    }
  }

  String _formatCountdown(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    if (m >= 60) return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final active = svc.share;
    final items = active?.items ?? _draftItems;

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 900;

        final leftSteps = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStep01Content(t, svc, tr, active, items),
            const SizedBox(height: LbSpace.s16),
            _buildStep02Access(t, svc, tr, active),
            const SizedBox(height: LbSpace.s16),
            _buildStep03Limits(t, svc, tr),
          ],
        );

        final rightConsole = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (active != null && active.pendingApprovals.isNotEmpty) ...[
              _buildApprovalTray(t, svc, tr, active),
              const SizedBox(height: LbSpace.s16),
            ],
            _buildQrPlate(t, svc, tr, active, items),
            if (active != null && active.receivers.isNotEmpty) ...[
              const SizedBox(height: LbSpace.s16),
              _buildReceiversPlate(t, svc, tr, active),
            ],
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('navQrShare'), style: t.title),
                      const SizedBox(width: 10),
                      if (active != null)
                        LbChip(
                          label: tr('sharingNow'),
                          color: t.success,
                          showLed: true,
                          mono: true,
                        ),
                    ],
                  ),
                  if (active != null)
                    Wrap(
                      spacing: 8,
                      children: [
                        LbButton(
                          label: tr('qrRegenerateSession'),
                          icon: PhosphorIconsRegular.arrowClockwise,
                          variant: LbButtonVariant.secondary,
                          compact: true,
                          onTap: () {
                            svc.regenerateShareToken();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('qrInvalidatedNotice'))),
                            );
                          },
                        ),
                        LbButton(
                          label: tr('qrRevokeSession'),
                          icon: PhosphorIconsRegular.stopCircle,
                          variant: LbButtonVariant.danger,
                          compact: true,
                          onTap: () => svc.stopShare(reason: 'ended'),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: LbSpace.s16),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: leftSteps),
                    const SizedBox(width: LbSpace.s20),
                    Expanded(flex: 9, child: rightConsole),
                  ],
                )
              else ...[
                if (active != null) ...[
                  rightConsole,
                  const SizedBox(height: LbSpace.s16),
                  leftSteps,
                ] else ...[
                  leftSteps,
                  const SizedBox(height: LbSpace.s16),
                  rightConsole,
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _stepHeader(LbTokens t, IconData icon, String title, {Widget? trailing}) {
    return Row(
      children: [
        Icon(icon, size: 16, color: t.inkMuted),
        const SizedBox(width: 8),
        Text(title, style: t.section),
        const Spacer(),
        ?trailing,
      ],
    );
  }

  Widget _buildStep01Content(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    ShareSession? active,
    List<QrShareItem> items,
  ) {
    final totalBytes = items.fold<int>(0, (s, e) => s + e.size);

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepHeader(
            t,
            PhosphorIconsRegular.folderSimple,
            tr('qrSharedContent'),
            trailing: items.isNotEmpty
                ? LbChip(label: '${items.length} · ${fmtSize(totalBytes)}', mono: true)
                : null,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              LbButton(
                key: const ValueKey('qr-select-files-btn'),
                label: tr('selectFiles'),
                icon: PhosphorIconsRegular.file,
                variant: LbButtonVariant.secondary,
                compact: true,
                onTap: _pickFiles,
              ),
              LbButton(
                label: tr('addFolder'),
                icon: PhosphorIconsRegular.folderPlus,
                variant: LbButtonVariant.secondary,
                compact: true,
                onTap: _pickFolder,
              ),
            ],
          ),
          if (items.isEmpty) ...[
            const SizedBox(height: 12),
            Text(tr('qrEmptyPrompt'), style: t.bodyS),
          ] else ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: t.hairline),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: t.hairline),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    LbFileTile(fileName: items[i].name, size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LbMiddleEllipsisText(
                        items[i].name,
                        style: t.bodyS.copyWith(color: t.ink),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(fmtSize(items[i].size), style: t.monoS),
                    const SizedBox(width: 6),
                    LbIconButton(
                      icon: PhosphorIconsRegular.x,
                      size: 26,
                      iconSize: 14,
                      onTap: () {
                        if (active != null) {
                          svc.removeItemFromActiveShare(items[i].id);
                        } else {
                          setState(() => _draftItems.removeAt(i));
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildStep02Access(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    ShareSession? active,
  ) {
    final pinOn = active != null ? (active.pin ?? '').isNotEmpty : _pinEnabled;
    final approvalOn = active != null ? active.requireApproval : _approvalEnabled;

    Widget latchRow({
      required QrShareMode mode,
      required int bars,
      required String title,
      required String desc,
    }) {
      final selected = _mode == mode;
      return InkWell(
        onTap: () => _applyPreset(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? t.accent.withValues(alpha: 0.08) : t.transparent,
            borderRadius: BorderRadius.circular(LbRadius.sm),
            border: Border.all(
              color: selected ? t.accent.withValues(alpha: 0.45) : t.hairline,
            ),
          ),
          child: Row(
            children: [
              // 1 / 2 / 3 bar security level latch
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var b = 1; b <= 3; b++)
                    Container(
                      width: 3,
                      height: 6.0 + b * 3.5,
                      margin: const EdgeInsets.only(right: 2),
                      color: b <= bars
                          ? (selected ? t.accent : t.inkMuted)
                          : t.hairlineStrong,
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.bodyS.copyWith(
                        color: selected ? t.ink : t.inkMuted,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    Text(desc, style: t.caption),
                  ],
                ),
              ),
              if (selected)
                Icon(PhosphorIconsRegular.check, size: 15, color: t.accent),
            ],
          ),
        ),
      );
    }

    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepHeader(t, PhosphorIconsRegular.shieldCheck, tr('qrModeTitle')),
          const SizedBox(height: 12),
          latchRow(
            mode: QrShareMode.quick,
            bars: 1,
            title: tr('qrModeQuick'),
            desc: tr('qrModeQuickDesc'),
          ),
          const SizedBox(height: 8),
          latchRow(
            mode: QrShareMode.secure,
            bars: 2,
            title: tr('qrModeSecure'),
            desc: tr('qrModeSecureDesc'),
          ),
          const SizedBox(height: 8),
          latchRow(
            mode: QrShareMode.private,
            bars: 3,
            title: tr('qrModePrivate'),
            desc: tr('qrModePrivateDesc'),
          ),

          // Contextual PIN + Approval controls
          AnimatedSize(
            duration: t.dur(LbMotion.base),
            curve: LbMotion.ease,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pinOn) ...[
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: LbField(
                          controller: _pinCtrl,
                          label: tr('pin'),
                          mono: true,
                          obscureText: _obscurePin,
                          maxLength: 12,
                          keyboardType: TextInputType.number,
                          prefixIcon: PhosphorIconsRegular.lock,
                          errorText: _pinCtrl.text.trim().length < 4
                              ? tr('qrPinMinHint')
                              : null,
                          suffix: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LbIconButton(
                                icon: _obscurePin
                                    ? PhosphorIconsRegular.eye
                                    : PhosphorIconsRegular.eyeSlash,
                                size: 28,
                                iconSize: 15,
                                tooltip: tr(_obscurePin ? 'qrShowPin' : 'qrHidePin'),
                                onTap: () => setState(() => _obscurePin = !_obscurePin),
                              ),
                              LbCopyButton(
                                textToCopy: _pinCtrl.text.trim(),
                                tooltip: tr('qrCopyPin'),
                                copiedLabel: tr('copied'),
                                size: 28,
                              ),
                            ],
                          ),
                          onChanged: (_) {
                            setState(() => _userCustomizedSession = true);
                            _pushLiveSecurityUpdate();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      LbButton(
                        label: tr('qrGeneratePin'),
                        icon: PhosphorIconsRegular.arrowClockwise,
                        variant: LbButtonVariant.secondary,
                        compact: true,
                        onTap: () {
                          setState(() {
                            _userCustomizedSession = true;
                            _pinCtrl.text = generateSecurePin();
                          });
                          _pushLiveSecurityUpdate();
                        },
                      ),
                    ],
                  ),
                ],
                if (pinOn || approvalOn) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('qrApprovalToggle'), style: t.bodyS.copyWith(color: t.ink)),
                      ),
                      LbSwitch(
                        value: approvalOn,
                        semanticsLabel: tr('qrApprovalToggle'),
                        onChanged: (v) {
                          setState(() {
                            _userCustomizedSession = true;
                            _approvalEnabled = v;
                            _syncModeFromToggles();
                          });
                          _pushLiveSecurityUpdate();
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep03Limits(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
  ) {
    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepHeader(t, PhosphorIconsRegular.slidersHorizontal, tr('qrLimitsTitle')),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              LbDropdown<int>(
                key: const ValueKey('qr-expiry-dropdown'),
                label: tr('autoStopSharing'),
                leadingIcon: PhosphorIconsRegular.clock,
                compact: true,
                value: _expireMinutes,
                options: [
                  LbDropdownOption(value: 0, label: tr('qrNoExpiry')),
                  for (final m in const [5, 15, 30, 60, 180])
                    LbDropdownOption(
                      value: m,
                      label: tr('minutesShort').replaceAll('{m}', '$m'),
                    ),
                ],
                onChanged: (v) {
                  setState(() {
                    _userCustomizedSession = true;
                    _expireMinutes = v;
                  });
                  _pushLiveSecurityUpdate();
                },
              ),
              LbDropdown<int>(
                key: const ValueKey('qr-limit-dropdown'),
                label: tr('maxDownloads'),
                leadingIcon: PhosphorIconsRegular.downloadSimple,
                compact: true,
                value: _maxDownloads,
                options: [
                  LbDropdownOption(value: 0, label: tr('unlimited')),
                  for (final n in const [1, 3, 5, 10, 25, 50])
                    LbDropdownOption(value: n, label: '$n'),
                ],
                onChanged: (v) {
                  setState(() {
                    _userCustomizedSession = true;
                    _maxDownloads = v;
                  });
                  _pushLiveSecurityUpdate();
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          LbField(
            controller: _msgCtrl,
            label: tr('shareMessage'),
            hint: tr('shareMessageHint'),
            maxLength: 140,
            prefixIcon: PhosphorIconsRegular.note,
            onChanged: (v) => svc.cfg.update(() => svc.cfg.shareMessage = v.trim()),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(PhosphorIconsRegular.info, size: 15, color: t.inkFaint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('qrLanNotice'), style: t.caption),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalTray(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    ShareSession active,
  ) {
    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.md,
      accentRail: t.warn,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: t.warn,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('qrPendingApprovals'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.section.copyWith(color: t.warn),
                ),
              ),
              const SizedBox(width: 8),
              LbChip(label: '${active.pendingApprovals.length}', color: t.warn, mono: true),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < active.pendingApprovals.length; i++) ...[
            if (i > 0) Divider(height: 16, color: t.hairline),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        active.pendingApprovals[i].receiverDevice,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${active.pendingApprovals[i].receiverIp} · ${active.pendingApprovals[i].summary}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.monoS,
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LbButton(
                      label: tr('deny'),
                      variant: LbButtonVariant.ghost,
                      compact: true,
                      onTap: () => svc.resolveQrApproval(active.pendingApprovals[i].id, false),
                    ),
                    const SizedBox(width: 6),
                    LbButton(
                      label: tr('approve'),
                      compact: true,
                      onTap: () => svc.resolveQrApproval(active.pendingApprovals[i].id, true),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQrPlate(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    ShareSession? active,
    List<QrShareItem> items,
  ) {
    final url = svc.primaryShareUrl ?? '';
    final canStart = svc.online && svc.serverUp && items.isNotEmpty && _pinIsValid;

    return LbPlate(
      tier: LbSurfaceTier.plate,
      cut: LbCutSize.lg,
      padding: const EdgeInsets.all(20),
      child: active == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Ghost QR preview with slow scan line
                Center(
                  child: Builder(
                    builder: (_) {
                      final animateGhost = !t.disableEffects && !t.isAmoled && svc.online;
                      _syncAmbientClock(animateGhost);
                      final sec = LbClock.instance.seconds;
                      final raw = (sec % 2.8) / 2.8;
                      final scanY = animateGhost
                          ? (raw < 0.5 ? raw * 2.0 : (1.0 - raw) * 2.0)
                          : 0.5;
                      return SizedBox(
                        width: 196,
                        height: 196,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _GhostQrPlatePainter(
                              color: t.rim,
                              accent: t.accent,
                              scanY: scanY,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  !svc.online ? tr('offlineHint') : tr('qrEmptyPrompt'),
                  textAlign: TextAlign.center,
                  style: t.bodyS,
                ),
                const SizedBox(height: 16),
                LbButton(
                  key: const ValueKey('qr-start-session-btn'),
                  label: tr('qrStartSession'),
                  icon: PhosphorIconsRegular.qrCode,
                  fullWidth: true,
                  onTap: canStart ? _startSession : null,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Live telemetry header: expiry countdown + download notches
                Row(
                  children: [
                    ValueListenableBuilder<DateTime>(
                      valueListenable: _clock,
                      builder: (_, now, __) {
                        final rem = active.expiresAt?.difference(now);
                        final text = rem == null
                            ? tr('qrNoExpiry')
                            : _formatCountdown(rem.isNegative ? Duration.zero : rem);
                        return LbReadout(label: tr('labelExpiry'), value: text);
                      },
                    ),
                    const Spacer(),
                    if ((active.pin ?? '').isNotEmpty) ...[
                      LbReadout(
                        label: 'PIN',
                        value: _obscurePin ? '••••••' : active.pin!,
                        valueColor: t.warn,
                      ),
                      const SizedBox(width: 16),
                    ],
                    LbReadout(
                      label: tr('labelDownloads'),
                      value: active.maxDownloads > 0
                          ? '${active.downloads}/${active.maxDownloads}'
                          : '${active.downloads}',
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Clean matte QR sheet with neutral architectural frame (zero neon halo)
                Builder(
                  builder: (_) {
                    _syncAmbientClock(false);
                    return Center(
                      child: Container(
                        width: 204,
                        height: 204,
                        padding: const EdgeInsets.all(12),
                        decoration: ShapeDecoration(
                          color: t.qrSurface,
                          shape: lbSquircleShape(
                            LbRadius.md,
                            side: BorderSide(color: t.rim, width: 1.0),
                          ),
                        ),
                        child: RepaintBoundary(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              QrImageView(
                                data: url,
                                version: QrVersions.auto,
                                errorCorrectionLevel:
                                    QrErrorCorrectLevel.H,
                                backgroundColor: t.qrSurface,
                                eyeStyle: QrEyeStyle(
                                  eyeShape: QrEyeShape.square,
                                  color: t.qrInk,
                                ),
                                dataModuleStyle: QrDataModuleStyle(
                                  dataModuleShape:
                                      QrDataModuleShape.square,
                                  color: t.qrInk,
                                ),
                              ),
                              Container(
                                width: 38,
                                height: 38,
                                padding: const EdgeInsets.all(3),
                                decoration: ShapeDecoration(
                                  color: t.qrSurface,
                                  shape: lbSquircleShape(10),
                                ),
                                child: LbBridgeMark.app(size: 32),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

                // Download notches bar when capped
                if (active.maxDownloads > 0 && active.maxDownloads <= 10) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < active.maxDownloads; i++)
                        Container(
                          width: 14,
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: i < active.downloads ? t.success : t.hairlineStrong,
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: t.raised,
                    borderRadius: BorderRadius.circular(LbRadius.sm),
                    border: Border.all(color: t.hairlineStrong),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.monoS.copyWith(color: t.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LbCopyButton(
                        textToCopy: url,
                        tooltip: tr('copy'),
                        copiedLabel: tr('linkCopied'),
                        size: 30,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildReceiversPlate(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    ShareSession active,
  ) {
    final list = active.receivers.values.toList();
    return LbPlate(
      tier: LbSurfaceTier.plate,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 11),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('qrConnectedReceivers'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelCaps,
                  ),
                ),
                const SizedBox(width: 8),
                LbChip(label: '${list.length}', mono: true),
              ],
            ),
          ),
          Divider(height: 1, color: t.hairline),
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                children: [
                  Icon(PhosphorIconsRegular.globe, size: 17, color: t.inkFaint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(list[i].deviceLabel, style: t.bodyS.copyWith(color: t.ink)),
                        Text(
                          '${list[i].ip} · ${tr('downloadsCountShort').replaceAll('{n}', '${list[i].downloadsCount}')}',
                          style: t.monoS,
                        ),
                      ],
                    ),
                  ),
                  LbChip(
                    label: switch (list[i].approvalState) {
                      ReceiverApprovalState.none => tr('activeLabel'),
                      ReceiverApprovalState.approved => tr('approvalApproved'),
                      ReceiverApprovalState.pending => tr('approvalPending'),
                      ReceiverApprovalState.denied => tr('approvalDenied'),
                      ReceiverApprovalState.revoked => tr('approvalRevoked'),
                    },
                    color: list[i].approvalState == ReceiverApprovalState.revoked
                        ? t.danger
                        : t.success,
                    mono: true,
                  ),
                  const SizedBox(width: 6),
                  LbIconButton(
                    icon: PhosphorIconsRegular.prohibit,
                    color: t.danger,
                    size: 28,
                    iconSize: 15,
                    tooltip: tr('qrRevokeReceiver'),
                    onTap: () => svc.revokeQrReceiver(list[i].sessionId),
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

class _GhostQrPlatePainter extends CustomPainter {
  final Color color;
  final Color accent;
  final double scanY;
  const _GhostQrPlatePainter({
    required this.color,
    required this.accent,
    required this.scanY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // Dashed square
    const step = 10.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 5, size.width), 0), border);
      canvas.drawLine(
        Offset(x, size.height),
        Offset(math.min(x + 5, size.width), size.height),
        border,
      );
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(0, math.min(y + 5, size.height)), border);
      canvas.drawLine(
        Offset(size.width, y),
        Offset(size.width, math.min(y + 5, size.height)),
        border,
      );
    }

    // Subtle finder patterns (top-left, top-right, bottom-left)
    final finder = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    for (final pt in [
      const Offset(24, 24),
      Offset(size.width - 54, 24),
      Offset(24, size.height - 54),
    ]) {
      canvas.drawRect(Rect.fromLTWH(pt.dx, pt.dy, 30, 30), finder);
      canvas.drawRect(
        Rect.fromLTWH(pt.dx + 9, pt.dy + 9, 12, 12),
        Paint()..color = color.withValues(alpha: 0.45),
      );
    }

    // Subtle ghost matrix dots
    final dot = Paint()..color = color.withValues(alpha: 0.30);
    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 6; c++) {
        if ((r * 7 + c * 3) % 2 == 0) {
          canvas.drawRect(Rect.fromLTWH(68 + c * 14, 68 + r * 14, 7, 7), dot);
        }
      }
    }

    // Slow accent scan line
    final sy = 16 + (size.height - 32) * scanY;
    canvas.drawLine(
      Offset(12, sy),
      Offset(size.width - 12, sy),
      Paint()
        ..color = accent.withValues(alpha: 0.72)
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_GhostQrPlatePainter old) =>
      old.scanY != scanY || old.color != color || old.accent != accent;
}
