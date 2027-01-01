part of '../main.dart';

// ---------------------------------------------------------------------------
// Global Connect (§6.5)
// ---------------------------------------------------------------------------

class GlobalConnectPage extends StatefulWidget {
  final DropService svc;
  final void Function(Device) onSend;
  final void Function(Device) onOpenChat;
  final void Function(Device) onConnect;

  const GlobalConnectPage({
    super.key,
    required this.svc,
    required this.onSend,
    required this.onOpenChat,
    required this.onConnect,
  });

  @override
  State<GlobalConnectPage> createState() => _GlobalConnectPageState();
}

class _GlobalConnectPageState extends State<GlobalConnectPage> {
  final _deskCtrl = TextEditingController();
  final _remoteAddrCtrl = TextEditingController();
  final _remoteKeyCtrl = TextEditingController();
  bool _deskBusy = false;
  bool _remoteBusy = false;
  bool _showDetails = false;
  int _guide = 0;
  bool _launching = false;

  Future<void> _openInternet({bool relay = false}) async {
    if (_launching) return;
    setState(() => _launching = true);
    try {
      final page = await openBridgePage();
      final uri = relay ? page.replace(fragment: 'relay') : page;
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('Browser unavailable');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          widget.svc.cfg.language == AppLang.turkish
            ? 'Tarayıcı açılamadı. Varsayılan tarayıcını kontrol et.'
            : 'Could not open the default browser.')));
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Widget _tutorial(LbTokens t, Settings settings) {
    final turkish = settings.language == AppLang.turkish;
    final modes = [turkish ? 'İnternet' : 'Internet', settings.tr('deskTitle'), 'VPN'];
    final instructions = turkish ? [
      [
        'İki kişi de aşağıdaki düğmeyle tarayıcı sayfasını açsın. İki cihazın aynı ağda olması gerekmez.',
        'Gönderen davet oluştursun. Alıcı davet kodunu girip yanıt kodunu geri göndersin. Kodları özel olarak paylaşın.',
        'Ekranlardaki numarayı sesli olarak karşılaştırın. İkiniz de onaylayınca dosyayı seçin. Alıcı kabul edip kaydetsin.',
      ], [
        'İki cihazda LocalBridge’i açıp aynı yerel ağa bağlanın.',
        'Alıcının sekiz karakterli masa kodunu aşağıya gir ve Bağlan’a bas.',
        'Alıcı isteği onaylayınca cihazı seç ve dosyayı gönder.',
      ], [
        'İki cihazı aynı özel VPN ağına bağla. Alıcıda gerekiyorsa Ayarlar → Uzak erişim seçeneğini aç.',
        'Alıcının VPN IPv4 adresini, uygulama portunu ve gerekiyorsa erişim anahtarını uzak bağlantı alanına gir.',
        'Alıcı isteği onaylasın. TLS bağlantısı için normalde uygulama portunun iki fazlasına da erişim gerekir.',
      ],
    ] : [
      [
        'Both people open the browser page below. Different countries and networks are supported.',
        'The sender creates an invite. The receiver pastes it and sends back the reply code. Exchange both codes privately.',
        'Compare the numbers by voice. Both confirm, then the sender selects a file. The receiver accepts and saves it.',
      ], [
        'Open LocalBridge on both devices on the same local network.',
        'Enter the other device’s eight-character Desk Code below and select Connect.',
        'Have the receiver approve the request, then select the device and send files.',
      ], [
        'Join the same private VPN. Enable Remote access in Settings on the receiver if required.',
        'Enter the receiver’s VPN IPv4 address, app port and access key if required in the remote form.',
        'Accept the request on the receiver. TLS normally needs the app port plus two to be reachable.',
      ],
    ];
    return LbPlate(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(turkish ? 'Nasıl bağlanırım?' : 'How to connect', style: t.section),
        const SizedBox(height: 12),
        LbSegment<int>(value: _guide, onChanged: (v) => setState(() => _guide = v),
          items: [for (var i = 0; i < modes.length; i++) LbSegmentItem(value: i, label: modes[i])]),
        for (final (i, step) in instructions[_guide].indexed)
          Padding(padding: const EdgeInsets.only(top: 10), child: Row(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('0${i+1}   ', style: t.monoS.copyWith(color: t.accent)),
              Expanded(child: Text(step, style: t.bodyS)),
            ])),
        if (_guide == 0) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
          LbButton(key: const ValueKey('open-internet'),
            label: turkish ? 'Tarayıcıda aç' : 'Open in browser',
            icon: Icons.open_in_new, loading: _launching, onTap: _openInternet),
          LbButton(label:'Global Relay', icon: Icons.alt_route, variant: LbButtonVariant.secondary,
            onTap: _launching ? null : () => _openInternet(relay:true)),
          ]),
          const SizedBox(height: 8),
          Text(turkish ? 'Global Relay için iki tarafta da TURN sunucusu ve geçici hesap gerekir.'
          : 'Global Relay requires a TURN server and temporary credentials on both ends.',style:t.bodyS),
          const SizedBox(height: 10),
          Text(turkish
            ? 'WebRTC · Oturum başına 1 dosya, en fazla 64 MiB. Tarayıcı ayrı çalışır. Bazı ağlarda TURN gerekir. Bu sayfa henüz sitede yayımlanmadı.'
            : 'WebRTC · One file per session, up to 64 MiB. The browser runs separately. Some networks require TURN. This page is not yet published on the website.',
            style: t.caption),
        ],
      ]));
  }
  String? _deskError;
  String? _remoteError;

  @override
  void dispose() {
    _deskCtrl.dispose();
    _remoteAddrCtrl.dispose();
    _remoteKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectDesk() async {
    final code = _deskCtrl.text.trim();
    if (_deskBusy) return;
    if (!RegExp(r'^[A-Z2-9]{8}$').hasMatch(code.toUpperCase().replaceAll(RegExp(r'[\s·-]'), ''))) {
      setState(() => _deskError = 'deskHint');
      return;
    }
    setState(() {
      _deskBusy = true;
      _deskError = null;
    });
    final res = await widget.svc.connectDesk(code);
    if (!mounted) return;
    setState(() {
      _deskBusy = false;
      _deskError = res.error;
    });
    if (res.device case final dev?) {
      _deskCtrl.clear();
      widget.onConnect(dev);
    }
  }

  Future<void> _connectRemote({String? address, String? accessKey}) async {
    final addr = (address ?? _remoteAddrCtrl.text).trim();
    final key = (accessKey ?? _remoteKeyCtrl.text).trim();
    if (_remoteBusy) return;
    if (addr.isEmpty) {
      setState(() => _remoteError = 'remoteBadAddr');
      return;
    }
    setState(() {
      _remoteBusy = true;
      _remoteError = null;
    });
    try {
      final res = await widget.svc.connectDesk(addr, key);
      if (!mounted) return;
      setState(() {
        _remoteBusy = false;
        _remoteError = res.error;
      });
      if (res.device case final dev?) {
        if (address == null) {
          _remoteAddrCtrl.clear();
          _remoteKeyCtrl.clear();
        }
        widget.onConnect(dev);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _remoteBusy = false;
          _remoteError = 'remoteUnreach';
        });
      }
    }
  }

  String _formatDesk(String raw) {
    final c = raw.replaceAll('-', '').trim();
    if (c.length == 8) return '${c.substring(0, 4)} · ${c.substring(4)}';
    return raw.isEmpty ? '---- · ----' : raw;
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final s = svc.cfg;
    final tr = s.tr;
    final available = svc.online && svc.serverUp;
    final activeConnected = [
      for (final d in svc.devices.values)
        if (d.connectionToken.isNotEmpty) d,
    ]..sort((a, b) => a.alias.toLowerCase().compareTo(b.alias.toLowerCase()));
    final activeKeys = {for (final d in activeConnected) svc.addressOf(d)};
    final savedOffline = [
      for (final r in s.remotes)
        if (!activeKeys.contains('${r['host']}:${svc._savedPort(r)}')) r,
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 920;

        final leftForms = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Desk Code Connection Plate
            LbPlate(
              tier: LbSurfaceTier.plate,
              cut: LbCutSize.md,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('deskTitle'), style: t.section),
                  const SizedBox(height: 6),
                  Text(tr('deskHint'), style: t.bodyS),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: t.raised,
                      borderRadius: BorderRadius.circular(LbRadius.sm),
                      border: Border.all(color: t.hairlineStrong),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('deskOwnCode'), style: t.caption.copyWith(fontWeight: FontWeight.w500, color: t.inkMuted)),
                            const SizedBox(height: 2),
                            Text(
                              _formatDesk(svc.online ? svc.deskCode : ''),
                              style: t.monoM.copyWith(fontSize: 22, letterSpacing: 1.4),
                            ),
                          ],
                        ))),
                        LbCopyButton(
                          textToCopy: svc.online ? svc.deskCode : '',
                          tooltip: tr('copy'),
                          copiedLabel: tr('copied'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  LbJoinedField(
                    controller: _deskCtrl,
                    hint: 'ABCD-EFGH',
                    actionLabel: tr('remoteConnectBtn'),
                    loading: _deskBusy,
                    enabled: available,
                    onAction: _connectDesk,
                  ),
                  if (_deskError != null) ...[
                    const SizedBox(height: 8),
                    Text(tr(_deskError!), style: t.caption.copyWith(color: t.danger)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: LbSpace.s16),

            // Cross-Network / Remote Peer Plate
            LbPlate(
              tier: LbSurfaceTier.plate,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('globalRemoteMethodTitle'), style: t.section),
                      ),
                      LbChip(
                        label: available ? tr('statusReady') : tr('statusOffline'),
                        color: available ? t.success : null,
                        showLed: true,
                        mono: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(tr('globalRemoteMethodDesc'), style: t.bodyS),
                  const SizedBox(height: 14),
                  LbField(
                    controller: _remoteAddrCtrl,
                    label: tr('remoteAddrHint'),
                    hint: '100.64.x.x:53317',
                    mono: true,
                    enabled: available && !_remoteBusy,
                    prefixIcon: PhosphorIconsRegular.globe,
                    onSubmitted: (_) => _connectRemote(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: LbField(
                          controller: _remoteKeyCtrl,
                          label: tr('remoteKeyHint'),
                          mono: true,
                          obscureText: true,
                          enabled: available && !_remoteBusy,
                          prefixIcon: PhosphorIconsRegular.key,
                          onSubmitted: (_) => _connectRemote(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LbButton(
                        label: tr('remoteConnectBtn'),
                        icon: PhosphorIconsRegular.link,
                        loading: _remoteBusy,
                        onTap: available ? () => _connectRemote() : null,
                      ),
                    ],
                  ),
                  if (_remoteError != null) ...[
                    const SizedBox(height: 8),
                    Text(tr(_remoteError!), style: t.caption.copyWith(color: t.danger)),
                  ],
                  const SizedBox(height: 14),
                  // Persistent danger-toned unencrypted notice (§6.5)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: t.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(LbRadius.sm),
                      border: Border.all(color: t.danger.withValues(alpha: 0.30)),
                    ),
                    child: Row(
                      children: [
                        Icon(PhosphorIconsRegular.warning, size: 15, color: t.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tr('globalNotEncryptedNote'),
                            style: t.caption.copyWith(color: t.danger),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        final rightConnections = LbPlate(
          tier: LbSurfaceTier.plate,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
                child: Row(
                  children: [
                    Expanded(child: Text(tr('globalActiveConns'), style: t.section)),
                    const SizedBox(width: 8),
                    LbChip(
                      label: '${activeConnected.length}',
                      color: activeConnected.isNotEmpty ? t.success : null,
                      showLed: activeConnected.isNotEmpty,
                      mono: true,
                    ),
                    LbIconButton(
                      icon: PhosphorIconsRegular.arrowClockwise,
                      size: 30,
                      iconSize: 15,
                      tooltip: tr('scan'),
                      onTap: svc.online && !svc.scanning ? svc.rescan : null,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: t.hairline),
              if (activeConnected.isEmpty && savedOffline.isEmpty)
                LbEmptyState(title: tr('remoteNone'))
              else ...[
                for (var i = 0; i < activeConnected.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: t.hairline),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                    child: Row(
                      children: [
                        LbDeviceTile(
                          platform: activeConnected[i].platform,
                          online: true,
                          remote: activeConnected[i].remote,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LbMiddleEllipsisText(activeConnected[i].alias, style: t.bodyMedium),
                              Text(
                                '${activeConnected[i].ip}:${activeConnected[i].port == 0 ? s.port : activeConnected[i].port}',
                                style: t.monoS,
                              ),
                            ],
                          ),
                        ),
                        LbIconButton(
                          icon: PhosphorIconsRegular.chatCircle,
                          size: 30,
                          tooltip: tr('bridgeChat'),
                          onTap: () => widget.onOpenChat(activeConnected[i]),
                        ),
                        LbIconButton(
                          icon: PhosphorIconsRegular.paperPlaneTilt,
                          size: 30,
                          tooltip: tr('send'),
                          onTap: () => widget.onSend(activeConnected[i]),
                        ),
                        LbIconButton(
                          icon: PhosphorIconsRegular.linkBreak,
                          color: t.danger,
                          size: 30,
                          tooltip: tr('globalDisconnect'),
                          onTap: () => svc.removeDevice(activeConnected[i]),
                        ),
                      ],
                    ),
                  ),
                ],
                if (savedOffline.isNotEmpty) ...[
                  Divider(height: 1, color: t.hairline),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                    child: Text(tr('globalSavedOffline'), style: t.section),
                  ),
                  for (final r in savedOffline)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${r['alias'] ?? r['host']}', style: t.bodyS.copyWith(color: t.ink)),
                                Text('${r['host']}:${svc._savedPort(r)}', style: t.monoS),
                              ],
                            ),
                          ),
                          LbButton(
                            label: tr('remoteConnectBtn'),
                            variant: LbButtonVariant.secondary,
                            compact: true,
                            onTap: available
                                ? () => _connectRemote(
                                      address: '${r['host']}:${svc._savedPort(r)}',
                                      accessKey: '${r['key'] ?? ''}',
                                    )
                                : null,
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ],
          ),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact Header + Experimental chip + collapsible Technical details
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          tr('navGlobalConnect'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.title,
                        ),
                      ),
                      const SizedBox(width: 10),
                      LbChip(
                        label: tr('experimentalBadge'),
                        color: t.warn,
                        mono: true,
                      ),
                    ],
                  ),
                  LbButton(
                    label: tr('globalTechDetails'),
                    icon: _showDetails
                        ? PhosphorIconsRegular.caretUp
                        : PhosphorIconsRegular.caretDown,
                    variant: LbButtonVariant.ghost,
                    compact: true,
                    onTap: () => setState(() => _showDetails = !_showDetails),
                  ),
                ],
              ),
              const SizedBox(height: LbSpace.s12),

              _tutorial(t, s),
              const SizedBox(height: 12),
              // Slim single-line amber P2P info strip (§6.5)
              LbPlate(
                tier: LbSurfaceTier.plate,
                accentRail: t.warn,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(PhosphorIconsRegular.info, size: 15, color: t.warn),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            tr('globalP2pSummary'),
                            style: t.bodyS.copyWith(color: t.ink),
                          ),
                        ),
                      ],
                    ),
                    if (_showDetails) ...[
                      const SizedBox(height: 8),
                      Divider(height: 1, color: t.hairline),
                      const SizedBox(height: 8),
                      Text(tr('globalTechDetailsBody'), style: t.caption),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: LbSpace.s16),

              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: leftForms),
                    const SizedBox(width: LbSpace.s20),
                    Expanded(flex: 5, child: rightConnections),
                  ],
                )
              else ...[
                leftForms,
                const SizedBox(height: LbSpace.s16),
                rightConnections,
              ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Bridge Chat (§6.6)
// ---------------------------------------------------------------------------

class BridgeChatPage extends StatefulWidget {
  final DropService svc;
  final String? address;
  final void Function(String?) onTargetChanged;
  final void Function(Device) onSendFiles;
  final VoidCallback? onOpenDevices;

  const BridgeChatPage({
    super.key,
    required this.svc,
    required this.address,
    required this.onTargetChanged,
    required this.onSendFiles,
    this.onOpenDevices,
  });

  @override
  State<BridgeChatPage> createState() => _BridgeChatPageState();
}

class _BridgeChatPageState extends State<BridgeChatPage> {
  final _msgCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _composerFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  bool _requestingConnection = false;
  bool _composerFocused = false;
  bool _searchOpen = false;
  bool _codeMode = false;
  String _searchQuery = '';
  ChatMessage? _replyingTo;
  String? _hoveredPeerAddr;
  String? _hoveredMsgId;

  String? get _targetIp => widget.address;
  bool get _isVault => widget.address == DropService.selfNotesChannel;

  @override
  void initState() {
    super.initState();
    _composerFocus.addListener(() {
      if (mounted && _composerFocused != _composerFocus.hasFocus) {
        setState(() => _composerFocused = _composerFocus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    _composerFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _composePayload(String raw) {
    var body = raw.trim();
    if (_codeMode && !body.contains('```')) {
      body = '```\n$body\n```';
    }
    final quote = _replyingTo;
    if (quote != null) {
      final firstLine = quote.text.replaceAll('```', '').trim().split('\n').first;
      final clipped =
          firstLine.length > 72 ? '${firstLine.substring(0, 72)}…' : firstLine;
      body = '> ${quote.sender}: $clipped\n$body';
    }
    return body;
  }

  Future<void> _sendText([String? overrideText]) async {
    if (overrideText == null) _composerFocus.requestFocus();
    final draft = _msgCtrl.text;
    final raw = (overrideText ?? draft).trim();
    if (raw.isEmpty || _sending) return;
    final text = overrideText != null ? raw : _composePayload(raw);
    final svc = widget.svc;

    // Personal Vault saves locally (works offline & with 0 peers!)
    if (_isVault) {
      svc.addSelfNote(text);
      if (mounted) {
        if (overrideText == null) _msgCtrl.clear();
        setState(() {
          _replyingTo = null;
          _codeMode = false;
        });
      }
      return;
    }

    final address = _targetIp;
    var target = address == null ? null : svc.connectedDevice(address);
    if (address != null && target == null) return;
    if (overrideText == null) _msgCtrl.clear();
    var delivered = false;
    setState(() {
      _sending = true;
      _requestingConnection = target != null && target.connectionToken.isEmpty;
    });
    try {
      if (target != null && target.connectionToken.isEmpty) {
        final connection = await svc.connectChat(target);
        if (!mounted) return;
        target = connection.device;
        if (target == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(svc.cfg.tr(connection.error ?? 'chatSendFailed'))),
          );
          return;
        }
        setState(() => _requestingConnection = false);
      }
      if (await svc.sendChatMessage(target, text)) {
        delivered = true;
        if (mounted) {
          setState(() {
            _replyingTo = null;
            _codeMode = false;
          });
        }
      } else if (mounted) {
        svc.recordFailedChatMessage(peerAddress: address, text: text);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(svc.cfg.tr('chatSendFailed'))),
        );
      }
    } finally {
      if (mounted) {
        if (!delivered && overrideText == null && _msgCtrl.text.isEmpty && address == _targetIp) {
          _msgCtrl.value = TextEditingValue(text: draft, selection: TextSelection.collapsed(offset: draft.length));
        }
        setState(() {
          _requestingConnection = false;
          _sending = false;
        });
      }
    }
  }

  Future<void> _sendClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) await _sendText(text);
  }

  void _insertIntoComposer(String snippet) {
    final cur = _msgCtrl.text;
    final next = cur.isEmpty ? snippet : '$cur $snippet';
    _msgCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _composerFocus.requestFocus();
    setState(() {});
  }

  Future<void> _forwardMessage(ChatMessage msg, List<Device> onlineDevs) async {
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    if (onlineDevs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('noDevices'))),
      );
      return;
    }

    Future<void> doForward(Device target) async {
      var dev = target;
      if (dev.connectionToken.isEmpty) {
        final conn = await svc.connectChat(dev);
        if (!mounted || conn.device == null) return;
        dev = conn.device!;
      }
      final ok = await svc.sendChatMessage(dev, msg.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? '${tr('chatForwarded')} → ${dev.alias}' : tr('chatSendFailed')),
        ),
      );
    }

    if (onlineDevs.length == 1) {
      await doForward(onlineDevs.first);
      return;
    }

    final t = LbTokens.of(context);
    await showLbDialog<void>(
      context: context,
      builder: (ctx) => LbDialog(
        icon: PhosphorIconsRegular.shareNetwork,
        title: tr('chatForward'),
        maxWidth: 400,
        actions: [
          LbButton(
            label: tr('cancel'),
            variant: LbButtonVariant.ghost,
            compact: true,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final d in onlineDevs) ...[
              InkWell(
                borderRadius: BorderRadius.circular(LbRadius.sm),
                onTap: () {
                  Navigator.pop(ctx);
                  doForward(d);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Row(
                    children: [
                      LbDeviceTile(
                        platform: d.platform,
                        online: true,
                        remote: d.remote,
                        size: 32,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.alias, style: t.bodyMedium),
                            Text('${d.ip}:${d.port}', style: t.monoS),
                          ],
                        ),
                      ),
                      Icon(PhosphorIconsRegular.paperPlaneTilt, size: 16, color: t.accent),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: t.hairline),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _exportChat(List<ChatMessage> msgs, String title) async {
    final tr = widget.svc.cfg.tr;
    final buf = StringBuffer('# LocalBridge · $title\n\n');
    for (final m in msgs) {
      final ts =
          '${m.time.day.toString().padLeft(2, '0')}.${m.time.month.toString().padLeft(2, '0')} ${fmtTime(m.time, widget.svc.cfg.use24h)}';
      buf.writeln('[$ts] ${m.sender}: ${m.text}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${tr('copied')} (${msgs.length})')),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.svc.cfg.tr('copied'))),
    );
  }

  bool _looksLikeCode(String text) =>
      text.contains('```') || (text.contains('\n') && (text.contains('{') || text.contains(';')));

  List<String> _extractUrls(String text) {
    final re = RegExp(r'https?://[^\s<>"]+');
    return re.allMatches(text).map((m) => m.group(0)!).toSet().toList();
  }

  ({String? quote, String body}) _splitQuote(String text) {
    if (!text.startsWith('> ')) return (quote: null, body: text);
    final idx = text.indexOf('\n');
    if (idx <= 2) return (quote: null, body: text);
    return (
      quote: text.substring(2, idx).trim(),
      body: text.substring(idx + 1).trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final reachable = svc.online ? svc.sortedDevices() : <Device>[];
    final approvedCount = reachable.where((d) => d.connectionToken.isNotEmpty).length;
    final peers = <String, Device>{
      ...svc._chatPeers,
      for (final d in reachable) svc.addressOf(d): d,
    };
    final devs = peers.values.toList()
      ..sort((a, b) => a.alias.toLowerCase().compareTo(b.alias.toLowerCase()));

    final address = _targetIp;
    final isVault = _isVault;
    final liveTarget = (!isVault && svc.online && address != null)
        ? svc.connectedDevice(address)
        : null;
    final headerDevice = liveTarget ?? (!isVault && address != null ? peers[address] : null);

    final vaultCount = svc.messages
        .where((m) => m.peerIp == DropService.selfNotesChannel)
        .length;

    // Unambiguous header title & presence
    final headerTitle = isVault
        ? tr('chatPersonalVault')
        : (address == null
            ? tr('allPeersChannel')
            : (headerDevice?.alias ?? address));
    final headerOnline = isVault
        ? true
        : (address == null ? approvedCount > 0 : liveTarget != null);
    final headerPresence = isVault
        ? '${tr('chatVaultSub')} · $vaultCount'
        : (address == null
            ? '$approvedCount ${tr('statusConnected').toLowerCase()}'
            : (liveTarget != null ? tr('chatOnline') : tr('statusOffline')));

    final rawMsgs = isVault
        ? svc.messages
            .where((m) => m.peerIp == DropService.selfNotesChannel)
            .toList()
        : (address == null
            ? svc.messages
                .where((m) => m.peerIp != DropService.selfNotesChannel)
                .toList()
            : svc.messages.where((m) => m.peerIp == address).toList());

    final capped = rawMsgs.length > 300 ? rawMsgs.sublist(0, 300) : rawMsgs;
    final orderedMsgs = capped.reversed.toList();
    final q = _searchQuery.trim().toLowerCase();
    final msgs = q.isEmpty
        ? orderedMsgs
        : orderedMsgs
            .where((m) =>
                m.text.toLowerCase().contains(q) ||
                m.sender.toLowerCase().contains(q))
            .toList();
    final pinnedMsgs = orderedMsgs
        .where((m) => svc.pinnedChatMessageIds.contains(m.id))
        .toList();

    final canSend = isVault ||
        (svc.online && (address == null ? approvedCount > 0 : liveTarget != null));
    final composerEnabled = isVault ||
        (svc.online && (address != null || approvedCount > 0));

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);
        final isWide = box.maxWidth >= 820;

        Widget channelTile({
          Key? key,
          required bool selected,
          required IconData icon,
          required String title,
          required String subtitle,
          int badge = 0,
          Color? iconColor,
          required VoidCallback onTap,
        }) {
          return InkWell(
            key: key,
            onTap: onTap,
            child: Stack(
              children: [
                ColoredBox(
                  color: selected
                      ? t.accent.withValues(alpha: t.isLight ? 0.10 : 0.12)
                      : t.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: ShapeDecoration(
                            color: selected
                                ? t.accent.withValues(
                                    alpha: t.isLight ? 0.14 : 0.18,
                                  )
                                : t.raised,
                            shape: lbSquircleShape(
                              LbRadius.chip + 2,
                              side: BorderSide(
                                color: selected
                                    ? t.accent.withValues(alpha: 0.36)
                                    : t.hairline,
                                width: lbHairlineWidth(context),
                              ),
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              icon,
                              size: 15.5,
                              color: selected
                                  ? (iconColor ?? t.accent)
                                  : t.inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodyS.copyWith(
                                  color: selected ? t.ink : t.inkMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption,
                              ),
                            ],
                          ),
                        ),
                        if (badge > 0) ...[
                          const SizedBox(width: 6),
                          LbChip(label: '$badge', mono: true),
                        ],
                      ],
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    left: 0,
                    top: 8,
                    bottom: 8,
                    width: 2.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        final channelRail = LbPlate(
          tier: LbSurfaceTier.plate,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
                child: Row(
                  children: [
                    Text(tr('chatChannels'), style: t.caption.copyWith(fontWeight: FontWeight.w600, color: t.inkFaint)),
                    const Spacer(),
                    LbChip(label: '${devs.length}', mono: true),
                  ],
                ),
              ),
              Divider(height: 1, color: t.hairline),
              channelTile(
                key: const ValueKey('chat-channel-broadcast'),
                selected: address == null,
                icon: PhosphorIconsRegular.megaphone,
                title: tr('allPeersChannel'),
                subtitle: '$approvedCount ${tr('statusConnected').toLowerCase()}',
                onTap: () => widget.onTargetChanged(null),
              ),
              Divider(height: 1, color: t.hairline),
              channelTile(
                key: const ValueKey('chat-channel-vault'),
                selected: isVault,
                icon: PhosphorIconsRegular.note,
                title: tr('chatPersonalVault'),
                subtitle: tr('chatVaultSub'),
                badge: vaultCount,
                onTap: () => widget.onTargetChanged(DropService.selfNotesChannel),
              ),
              Divider(height: 1, color: t.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Text(
                  tr('nearbyDevices'),
                  style: t.labelCaps.copyWith(fontSize: 9.5),
                ),
              ),
              Expanded(
                child: devs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              PhosphorIconsRegular.broadcast,
                              size: 20,
                              color: t.inkFaint,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr('noDevices'),
                              textAlign: TextAlign.center,
                              style: t.caption.copyWith(color: t.inkMuted),
                            ),
                            if (widget.onOpenDevices != null) ...[
                              const SizedBox(height: 10),
                              LbButton(
                                label: tr('navDevices'),
                                icon: PhosphorIconsRegular.devices,
                                variant: LbButtonVariant.ghost,
                                compact: true,
                                onTap: widget.onOpenDevices,
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: devs.length,
                        separatorBuilder: (_, __) => Divider(height: 1, color: t.hairline),
                        itemBuilder: (_, idx) {
                          final d = devs[idx];
                          final addr = svc.addressOf(d);
                          final sel = address == addr;
                          final live = svc.online ? svc.connectedDevice(addr) : null;
                          final lastMsg = svc.messages
                              .where((m) => m.peerIp == addr)
                              .firstOrNull;
                          final hovered = _hoveredPeerAddr == addr;

                          return MouseRegion(
                            onEnter: (_) => setState(() => _hoveredPeerAddr = addr),
                            onExit: (_) => setState(() => _hoveredPeerAddr = null),
                            child: InkWell(
                              onTap: () => widget.onTargetChanged(addr),
                              child: ColoredBox(
                                color: sel
                                    ? t.accent.withValues(alpha: 0.10)
                                    : (hovered ? t.raised : t.transparent),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(
                                    children: [
                                      LbDeviceTile(
                                        platform: d.platform,
                                        online: live != null,
                                        remote: d.remote,
                                        selected: sel,
                                        size: 34,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            LbMiddleEllipsisText(
                                              d.alias,
                                              style: t.bodyS.copyWith(
                                                color: sel ? t.ink : t.inkMuted,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              lastMsg?.text ??
                                                  (live != null
                                                      ? tr('chatOnline')
                                                      : tr('statusOffline')),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: t.caption,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (hovered && live != null)
                                        LbIconButton(
                                          icon: PhosphorIconsRegular.paperclip,
                                          size: 28,
                                          iconSize: 15,
                                          tooltip: tr('send'),
                                          onTap: () => widget.onSendFiles(live),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (svc.deskCode.isNotEmpty) ...[
                Divider(height: 1, color: t.hairline),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: svc.deskCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${tr('copied')}: ${svc.deskCode}')),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 12, 11),
                    child: Row(
                      children: [
                        Icon(PhosphorIconsRegular.key, size: 14, color: t.inkFaint),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tr('deskOwnCode'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.labelCaps.copyWith(fontSize: 9.0),
                              ),
                              Text(
                                svc.deskCode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.monoS.copyWith(
                                  fontSize: 12.2,
                                  color: t.ink,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(PhosphorIconsRegular.copy, size: 14, color: t.inkMuted),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

        final mobileChannelStrip = !isWide
            ? Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      LbChip(
                        label: tr('allPeersChannel'),
                        icon: PhosphorIconsRegular.megaphone,
                        color: address == null ? t.accent : null,
                        onTap: () => widget.onTargetChanged(null),
                      ),
                      const SizedBox(width: 6),
                      LbChip(
                        label: tr('chatPersonalVault'),
                        icon: PhosphorIconsRegular.note,
                        color: isVault ? t.accent : null,
                        onTap: () =>
                            widget.onTargetChanged(DropService.selfNotesChannel),
                      ),
                      for (final d in devs) ...[
                        const SizedBox(width: 6),
                        LbChip(
                          label: d.alias,
                          color: address == svc.addressOf(d) ? t.accent : null,
                          showLed: true,
                          onTap: () => widget.onTargetChanged(svc.addressOf(d)),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            : const SizedBox.shrink();

        final chatFeed = LbPlate(
          tier: LbSurfaceTier.plate,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Feed Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: ShapeDecoration(
                        color: (isVault
                                ? t.accent
                                : (headerOnline ? t.success : t.inkFaint))
                            .withValues(alpha: t.isLight ? 0.12 : 0.15),
                        shape: lbSquircleShape(
                          LbRadius.chip + 2,
                          side: BorderSide(
                            color: (isVault
                                    ? t.accent
                                    : (headerOnline ? t.success : t.inkFaint))
                                .withValues(alpha: 0.30),
                            width: lbHairlineWidth(context),
                          ),
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          isVault
                              ? PhosphorIconsRegular.note
                              : (address == null
                                  ? PhosphorIconsRegular.megaphone
                                  : lbPlatformIcon(
                                      headerDevice?.platform ?? 'desktop',
                                      remote: headerDevice?.remote ?? false,
                                    )),
                          size: 15,
                          color: isVault
                              ? t.accent
                              : (headerOnline ? t.success : t.inkFaint),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headerTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.section,
                          ),
                          Text(
                            headerPresence,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(
                              color: isVault
                                  ? t.inkMuted
                                  : (headerOnline ? t.success : t.inkFaint),
                            ),
                          ),
                        ],
                      ),
                    ),
                    LbIconButton(
                      key: const ValueKey('chat-search-toggle'),
                      icon: _searchOpen
                          ? PhosphorIconsRegular.x
                          : PhosphorIconsRegular.magnifyingGlass,
                      color: _searchOpen ? t.accent : null,
                      tooltip: tr('chatSearchHint'),
                      size: 30,
                      iconSize: 15,
                      onTap: () {
                        setState(() {
                          _searchOpen = !_searchOpen;
                          if (!_searchOpen) {
                            _searchCtrl.clear();
                            _searchQuery = '';
                          }
                        });
                      },
                    ),
                    if (orderedMsgs.isNotEmpty) ...[
                      const SizedBox(width: 2),
                      LbIconButton(
                        icon: PhosphorIconsRegular.export,
                        tooltip: tr('chatExport'),
                        size: 30,
                        iconSize: 15,
                        onTap: () => _exportChat(orderedMsgs, headerTitle),
                      ),
                    ],
                    if (liveTarget != null) ...[
                      const SizedBox(width: 2),
                      LbIconButton(
                        icon: PhosphorIconsRegular.paperclip,
                        tooltip: tr('send'),
                        size: 30,
                        iconSize: 15,
                        onTap: () => widget.onSendFiles(liveTarget),
                      ),
                    ],
                    if (orderedMsgs.isNotEmpty) ...[
                      const SizedBox(width: 2),
                      LbIconButton(
                        icon: PhosphorIconsRegular.trash,
                        color: t.danger,
                        tooltip: tr('clearChat'),
                        size: 30,
                        iconSize: 15,
                        onTap: () => svc.clearChat(peerAddress: address),
                      ),
                    ],
                  ],
                ),
              ),
              if (_searchOpen) ...[
                Divider(height: 1, color: t.hairline),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: LbField(
                          controller: _searchCtrl,
                          hint: tr('chatSearchHint'),
                          prefixIcon: PhosphorIconsRegular.magnifyingGlass,
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LbChip(
                        label: '${msgs.length}/${orderedMsgs.length}',
                        mono: true,
                      ),
                    ],
                  ),
                ),
              ],
              if (pinnedMsgs.isNotEmpty) ...[
                Divider(height: 1, color: t.hairline),
                Container(
                  color: t.accent.withValues(alpha: t.isLight ? 0.06 : 0.08),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  child: Row(
                    children: [
                      Icon(PhosphorIconsFill.pushPin, size: 13, color: t.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _splitQuote(pinnedMsgs.last.text)
                              .body
                              .replaceAll('```', '')
                              .replaceAll('\n', ' ')
                              .trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption.copyWith(
                            color: t.ink,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => svc.togglePinChatMessage(pinnedMsgs.last.id),
                        child: Icon(PhosphorIconsRegular.x, size: 13, color: t.inkFaint),
                      ),
                    ],
                  ),
                ),
              ],
              Divider(height: 1, color: t.hairline),

              // Message Feed
              Expanded(
                child: msgs.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: isVault
                              ? LbEmptyState(
                                  icon: PhosphorIconsRegular.note,
                                  title: tr('chatVaultEmptyTitle'),
                                  subtitle: tr('chatVaultEmptySub'),
                                  actions: [
                                    LbButton(
                                      label: tr('chatClipboardLabel'),
                                      icon: PhosphorIconsRegular.clipboardText,
                                      compact: true,
                                      onTap: _sendClipboard,
                                    ),
                                    LbButton(
                                      label: tr('chatCodeMode'),
                                      icon: PhosphorIconsRegular.code,
                                      variant: LbButtonVariant.secondary,
                                      compact: true,
                                      onTap: () {
                                        setState(() => _codeMode = true);
                                        _composerFocus.requestFocus();
                                      },
                                    ),
                                  ],
                                )
                              : LbEmptyState(
                                  icon: PhosphorIconsRegular.chatCircleText,
                                  title: q.isNotEmpty
                                      ? tr('noResults')
                                      : (devs.isEmpty
                                          ? tr('chatNoPeersTitle')
                                          : tr('chatEmpty')),
                                  subtitle: q.isNotEmpty
                                      ? _searchQuery
                                      : (devs.isEmpty
                                          ? tr('chatNoPeersSub')
                                          : tr('chatEmptySub')),
                                  actions: [
                                    if (q.isEmpty) ...[
                                      LbButton(
                                        label: tr('chatOpenVault'),
                                        icon: PhosphorIconsRegular.note,
                                        compact: true,
                                        onTap: () => widget.onTargetChanged(
                                          DropService.selfNotesChannel,
                                        ),
                                      ),
                                      if (widget.onOpenDevices != null)
                                        LbButton(
                                          label: tr('navDevices'),
                                          icon: PhosphorIconsRegular.devices,
                                          variant: LbButtonVariant.secondary,
                                          compact: true,
                                          onTap: widget.onOpenDevices,
                                        ),
                                    ],
                                  ],
                                ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        reverse: false,
                        padding: const EdgeInsets.all(18),
                        itemCount: msgs.length,
                        itemBuilder: (_, i) {
                          final m = msgs[i];
                          final prevOlder = i > 0 ? msgs[i - 1] : null;
                          final showDay = prevOlder == null ||
                              prevOlder.time.day != m.time.day ||
                              prevOlder.time.month != m.time.month;
                          final dayLabel =
                              '${m.time.day.toString().padLeft(2, '0')}.${m.time.month.toString().padLeft(2, '0')}';
                          final parts = _splitQuote(m.text);
                          final bodyText = parts.body;
                          final isCode = _looksLikeCode(bodyText);
                          final urls = _extractUrls(bodyText);
                          final pinned = svc.pinnedChatMessageIds.contains(m.id);
                          final hovered = _hoveredMsgId == m.id;

                          return MouseRegion(
                            onEnter: (_) => setState(() => _hoveredMsgId = m.id),
                            onExit: (_) => setState(() => _hoveredMsgId = null),
                            child: Column(
                              crossAxisAlignment:
                                  m.outgoing ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                              children: [
                                if (showDay)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    child: Row(
                                      children: [
                                        Expanded(child: Divider(height: 1, color: t.hairline)),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 10),
                                          child: Text(dayLabel, style: t.monoS),
                                        ),
                                        Expanded(child: Divider(height: 1, color: t.hairline)),
                                      ],
                                    ),
                                  ),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 540),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                                    decoration: BoxDecoration(
                                      color: m.outgoing
                                          ? t.accent.withValues(alpha: t.isLight ? 0.11 : 0.14)
                                          : t.raised,
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(13),
                                        topRight: const Radius.circular(13),
                                        bottomLeft: Radius.circular(m.outgoing ? 13 : 4),
                                        bottomRight: Radius.circular(m.outgoing ? 4 : 13),
                                      ),
                                      border: Border.all(
                                        color: pinned
                                            ? t.accent.withValues(alpha: 0.60)
                                            : (m.outgoing
                                                ? t.accent.withValues(alpha: 0.34)
                                                : t.hairlineStrong),
                                        width: lbHairlineWidth(context),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (parts.quote != null)
                                          Container(
                                            width: double.infinity,
                                            margin: const EdgeInsets.only(bottom: 7),
                                            padding: const EdgeInsets.fromLTRB(9, 5, 8, 5),
                                            decoration: BoxDecoration(
                                              color: t.canvas.withValues(alpha: 0.45),
                                              borderRadius: BorderRadius.circular(LbRadius.chip),
                                              border: Border(
                                                left: BorderSide(
                                                  color: t.accent,
                                                  width: 2.5,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              parts.quote!,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: t.caption.copyWith(color: t.inkMuted),
                                            ),
                                          ),
                                        if (isCode)
                                          Container(
                                            width: double.infinity,
                                            margin: const EdgeInsets.only(bottom: 6),
                                            decoration: BoxDecoration(
                                              color: t.canvas,
                                              borderRadius: BorderRadius.circular(LbRadius.sm),
                                              border: Border.all(color: t.hairline),
                                            ),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                Padding(
                                                  padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        PhosphorIconsRegular.code,
                                                        size: 12,
                                                        color: t.accent,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        tr('chatCodeBadge'),
                                                        style: t.labelCaps.copyWith(fontSize: 9.0),
                                                      ),
                                                      const Spacer(),
                                                      InkWell(
                                                        onTap: () {
                                                          Clipboard.setData(
                                                            ClipboardData(
                                                              text: bodyText.replaceAll('```', '').trim(),
                                                            ),
                                                          );
                                                          ScaffoldMessenger.of(context).showSnackBar(
                                                            SnackBar(content: Text(tr('copied'))),
                                                          );
                                                        },
                                                        child: Padding(
                                                          padding: const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 2,
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              Icon(
                                                                PhosphorIconsRegular.copy,
                                                                size: 11.5,
                                                                color: t.inkMuted,
                                                              ),
                                                              const SizedBox(width: 4),
                                                              Text(
                                                                tr('copy'),
                                                                style: t.caption.copyWith(fontSize: 10.2),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Divider(height: 1, color: t.hairline),
                                                Padding(
                                                  padding: const EdgeInsets.all(10),
                                                  child: SelectableText(
                                                    bodyText.replaceAll('```', '').trim(),
                                                    style: t.monoS.copyWith(color: t.ink, height: 1.45),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        else
                                          SelectableText(bodyText, style: t.body),
                                        if (urls.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              for (final u in urls)
                                                LbChip(
                                                  label: u,
                                                  color: t.accent,
                                                  icon: PhosphorIconsRegular.arrowUpRight,
                                                  onTap: () => _openUrl(u),
                                                ),
                                            ],
                                          ),
                                        ],
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (pinned) ...[
                                              Icon(
                                                PhosphorIconsFill.pushPin,
                                                size: 11,
                                                color: t.accent,
                                              ),
                                              const SizedBox(width: 5),
                                            ],
                                            Text(
                                              fmtTime(m.time, svc.cfg.use24h),
                                              style: t.monoS.copyWith(fontSize: 10, color: t.inkFaint),
                                            ),
                                            if (m.outgoing && !isVault) ...[
                                              const SizedBox(width: 6),
                                              if (m.failed)
                                                GestureDetector(
                                                  onTap: _sending
                                                      ? null
                                                      : () {
                                                          svc.removeChatMessage(m.id);
                                                          _sendText(m.text);
                                                        },
                                                  child: Text(
                                                    tr('stageRetry'),
                                                    style: t.monoS.copyWith(
                                                      fontSize: 10,
                                                      color: t.danger,
                                                    ),
                                                  ),
                                                )
                                              else
                                                Icon(
                                                  PhosphorIconsRegular.check,
                                                  size: 12,
                                                  color: t.success,
                                                ),
                                            ],
                                            const SizedBox(width: 10),
                                            Tooltip(
                                              message: tr('chatReply'),
                                              child: InkWell(
                                                onTap: () {
                                                  setState(() => _replyingTo = m);
                                                  _composerFocus.requestFocus();
                                                },
                                                child: Padding(
                                                  padding: const EdgeInsets.all(2),
                                                  child: Icon(
                                                    PhosphorIconsRegular.chatCircleText,
                                                    size: 12.5,
                                                    color: hovered ? t.inkMuted : t.inkFaint,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Tooltip(
                                              message: pinned ? tr('chatUnpin') : tr('chatPin'),
                                              child: InkWell(
                                                onTap: () => svc.togglePinChatMessage(m.id),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(2),
                                                  child: Icon(
                                                    pinned
                                                        ? PhosphorIconsFill.pushPin
                                                        : PhosphorIconsRegular.pushPin,
                                                    size: 12.5,
                                                    color: pinned
                                                        ? t.accent
                                                        : (hovered ? t.inkMuted : t.inkFaint),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (reachable.isNotEmpty) ...[
                                              const SizedBox(width: 6),
                                              Tooltip(
                                                message: tr('chatForward'),
                                                child: InkWell(
                                                  onTap: () => _forwardMessage(m, reachable),
                                                  child: Padding(
                                                    padding: const EdgeInsets.all(2),
                                                    child: Icon(
                                                      PhosphorIconsRegular.shareNetwork,
                                                      size: 12.5,
                                                      color: hovered ? t.accent : t.inkFaint,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                            const SizedBox(width: 6),
                                            Tooltip(
                                              message: tr('copy'),
                                              child: InkWell(
                                                onTap: () {
                                                  Clipboard.setData(ClipboardData(text: m.text));
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(content: Text(tr('copied'))),
                                                  );
                                                },
                                                child: Padding(
                                                  padding: const EdgeInsets.all(2),
                                                  child: Icon(
                                                    PhosphorIconsRegular.copy,
                                                    size: 12.5,
                                                    color: hovered ? t.inkMuted : t.inkFaint,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (isVault || m.failed) ...[
                                              const SizedBox(width: 6),
                                              Tooltip(
                                                message: tr('delete'),
                                                child: InkWell(
                                                  onTap: () => svc.removeChatMessage(m.id),
                                                  child: Padding(
                                                    padding: const EdgeInsets.all(2),
                                                    child: Icon(
                                                      PhosphorIconsRegular.trash,
                                                      size: 12.5,
                                                      color: hovered ? t.danger : t.inkFaint,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),

              // Unified Pro Composer Plate
              Divider(height: 1, color: t.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_requestingConnection)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          tr('chatApprovalPending'),
                          style: t.caption.copyWith(color: t.warn),
                        ),
                      ),
                    if (_replyingTo != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: ShapeDecoration(
                          color: t.raised,
                          shape: lbSquircleShape(
                            LbRadius.chip,
                            side: BorderSide(
                              color: t.accent.withValues(alpha: 0.35),
                              width: lbHairlineWidth(context),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(PhosphorIconsRegular.chatCircleText, size: 13, color: t.accent),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                '${_replyingTo!.sender}: ${_replyingTo!.text.replaceAll('\n', ' ')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption.copyWith(color: t.inkMuted),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() => _replyingTo = null),
                              child: Icon(PhosphorIconsRegular.x, size: 13, color: t.inkFaint),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // Code Block Mode Toggle
                        LbIconButton(
                          key: const ValueKey('chat-code-toggle'),
                          icon: PhosphorIconsRegular.code,
                          color: _codeMode ? t.accent : null,
                          tooltip: tr('chatCodeMode'),
                          size: 36,
                          iconSize: 16,
                          onTap: composerEnabled
                              ? () => setState(() => _codeMode = !_codeMode)
                              : null,
                        ),
                        const SizedBox(width: 4),
                        // Quick Insert Menu (IP:Port, Desk Code, Quick Emojis)
                        PopupMenuButton<String>(
                          tooltip: tr('chatQuickTools'),
                          enabled: composerEnabled,
                          color: t.overlay,
                          elevation: 0,
                          shape: lbSquircleShape(
                            LbRadius.md,
                            side: BorderSide(color: t.rim),
                          ),
                          onSelected: _insertIntoComposer,
                          itemBuilder: (_) {
                            final ipStr = svc.myIps.isNotEmpty
                                ? '${svc.myIps.first}:${svc.cfg.port}'
                                : ':${svc.cfg.port}';
                            return [
                              PopupMenuItem(
                                value: ipStr,
                                child: Row(
                                  children: [
                                    Icon(PhosphorIconsRegular.globe, size: 15, color: t.accent),
                                    const SizedBox(width: 8),
                                    Text('${tr('chatInsertIp')} ($ipStr)', style: t.bodyS.copyWith(color: t.ink)),
                                  ],
                                ),
                              ),
                              if (svc.deskCode.isNotEmpty)
                                PopupMenuItem(
                                  value: svc.deskCode,
                                  child: Row(
                                    children: [
                                      Icon(PhosphorIconsRegular.key, size: 15, color: t.accent),
                                      const SizedBox(width: 8),
                                      Text('${tr('chatInsertDesk')} (${svc.deskCode})', style: t.bodyS.copyWith(color: t.ink)),
                                    ],
                                  ),
                                ),
                              const PopupMenuDivider(),
                              for (final emoji in const ['👍', '✅', '🔥', '🚀', '👀', '⏳'])
                                PopupMenuItem(
                                  value: emoji,
                                  height: 32,
                                  child: Text(emoji, style: const TextStyle(fontSize: 16)),
                                ),
                            ];
                          },
                          child: SizedBox(
                            width: 34,
                            height: 36,
                            child: Center(
                              child: Icon(
                                PhosphorIconsRegular.lightning,
                                size: 16,
                                color: composerEnabled ? t.inkMuted : t.inkFaint,
                              ),
                            ),
                          ),
                        ),
                        if (liveTarget != null) ...[
                          const SizedBox(width: 2),
                          LbIconButton(
                            icon: PhosphorIconsRegular.paperclip,
                            tooltip: tr('send'),
                            size: 36,
                            iconSize: 16,
                            onTap: () => widget.onSendFiles(liveTarget),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Expanded(
                          child: LbField(
                            controller: _msgCtrl,
                            focusNode: _composerFocus,
                            hint: _codeMode
                                ? '${tr('chatCodeMode')}…'
                                : tr('chatInputHint'),
                            enabled: composerEnabled,
                            mono: _codeMode,
                            minLines: 1,
                            maxLines: 6,
                            textInputAction: TextInputAction.send,
                            onEditingComplete: () {},
                            onSubmitted: (_) => _sendText(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        LbButton(
                          label: isWide ? tr('chatClipboardLabel') : '',
                          icon: PhosphorIconsRegular.clipboardText,
                          variant: LbButtonVariant.secondary,
                          compact: true,
                          onTap: canSend && !_sending ? _sendClipboard : null,
                        ),
                        const SizedBox(width: 6),
                        LbButton(
                          key: const ValueKey('chat-send-btn'),
                          label: '',
                          icon: PhosphorIconsRegular.paperPlaneTilt,
                          loading: _sending,
                          onTap: canSend && !_sending ? () => _sendText() : null,
                        ),
                      ],
                    ),
                    if ((_composerFocused && isWide) || _codeMode)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, left: 4),
                        child: Row(
                          children: [
                            if (_codeMode) ...[
                              LbChip(
                                label: tr('chatCodeMode'),
                                color: t.accent,
                                mono: true,
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (_composerFocused && isWide)
                              Flexible(
                                child: Text(
                                  tr('chatMultilineHint'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.monoS.copyWith(fontSize: 10),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

        return Padding(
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
                  Text(tr('bridgeChat'), style: t.title),
                  LbButton(
                    label: tr('globalChatConnect'),
                    icon: PhosphorIconsRegular.link,
                    variant: LbButtonVariant.secondary,
                    compact: true,
                    onTap: () => showRemoteDialog(
                      context,
                      svc,
                      forChat: true,
                      onConnect: (d) => widget.onTargetChanged(svc.addressOf(d)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LbSpace.s16),
              mobileChannelStrip,
              Expanded(
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 260, child: channelRail),
                          const SizedBox(width: LbSpace.s16),
                          Expanded(child: chatFeed),
                        ],
                      )
                    : chatFeed,
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// History — "Ledger" (§6.7)
// ---------------------------------------------------------------------------

class HistoryPage extends StatefulWidget {
  final DropService svc;
  final Future<void> Function(HistoryItem)? onRetry;

  const HistoryPage({super.key, required this.svc, this.onRetry});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  int _filter = 0; // 0: All, 1: Sent, 2: Received, 3: Failed, 4: Cancelled
  int _dateFilter = 0; // 0: All, 1: Today, 2: 7d, 3: 30d
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  int? _hoveredIndex;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesDate(DateTime t) {
    final now = DateTime.now();
    if (_dateFilter == 1) {
      return t.year == now.year && t.month == now.month && t.day == now.day;
    }
    if (_dateFilter == 2) return now.difference(t).inDays < 7;
    if (_dateFilter == 3) return now.difference(t).inDays < 30;
    return true;
  }

  List<double> _last14DaysActivity(List<HistoryItem> items) {
    final now = DateTime.now();
    final buckets = List<double>.filled(14, 0.0);
    for (final h in items) {
      final diff = now.difference(h.time).inDays;
      if (diff >= 0 && diff < 14) {
        buckets[13 - diff] += 1.0;
      }
    }
    return buckets;
  }

  String _relativeTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final items = svc.history;

    var sentN = 0, recvN = 0, sentB = 0, recvB = 0, failN = 0, cancelN = 0;
    for (final h in items) {
      if (h.status == 'failed') failN++;
      if (h.status == 'cancelled') cancelN++;
      if (h.status != 'completed') continue;
      if (h.sent) {
        sentN++;
        sentB += h.size;
      } else {
        recvN++;
        recvB += h.size;
      }
    }
    final totalB = sentB + recvB;
    final sentRatio = totalB > 0 ? sentB / totalB : 0.5;
    final activity14d = _last14DaysActivity(items);

    final q = _searchQuery.trim().toLowerCase();
    final shown = items.where((h) {
      if (_filter == 1 && !h.sent) return false;
      if (_filter == 2 && h.sent) return false;
      if (_filter == 3 && h.status != 'failed') return false;
      if (_filter == 4 && h.status != 'cancelled') return false;
      if (!_matchesDate(h.time)) return false;
      if (q.isNotEmpty) {
        final match = h.name.toLowerCase().contains(q) ||
            h.peer.toLowerCase().contains(q) ||
            (h.errorDetail ?? '').toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, box) {
        final pad = LbSpace.pagePad(box.maxWidth);

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Text(tr('history'), style: t.title),
                  const SizedBox(width: 10),
                  if (items.isNotEmpty) LbChip(label: '${items.length}', mono: true),
                  const Spacer(),
                  if (items.isNotEmpty)
                    LbButton(
                      label: tr('clearHistory'),
                      icon: PhosphorIconsRegular.trash,
                      variant: LbButtonVariant.secondary,
                      compact: true,
                      onTap: () async {
                        if (!svc.cfg.confirmClear) {
                          svc.clearHistory();
                          return;
                        }
                        final ok = await showLbDialog<bool>(
                          context: context,
                          builder: (ctx) => LbDialog(
                            icon: PhosphorIconsRegular.trash,
                            iconColor: t.danger,
                            title: tr('clearHistory'),
                            actions: [
                              LbButton(
                                label: tr('cancel'),
                                variant: LbButtonVariant.ghost,
                                onTap: () => Navigator.pop(ctx, false),
                              ),
                              LbButton(
                                label: tr('clear'),
                                variant: LbButtonVariant.danger,
                                onTap: () => Navigator.pop(ctx, true),
                              ),
                            ],
                            child: Text(tr('historyRemoveRecordNote'), style: t.bodyS),
                          ),
                        );
                        if (ok == true) svc.clearHistory();
                      },
                    ),
                ],
              ),
              const SizedBox(height: LbSpace.s16),

              // Unified Totals Strip with ratio bar + 14-day sparkline (§6.7)
              if (items.isNotEmpty) ...[
                LbPlate(
                  tier: LbSurfaceTier.plate,
                  cut: LbCutSize.sm,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 24,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 24,
                            runSpacing: 8,
                            children: [
                              LbReadout(
                                label: tr('filterSent'),
                                value: '↑ ${fmtSize(sentB)} · $sentN',
                                valueColor: t.accent,
                              ),
                              LbReadout(
                                label: tr('filterReceived'),
                                value: '↓ ${fmtSize(recvB)} · $recvN',
                                valueColor: t.success,
                              ),
                            ],
                          ),
                          SizedBox(
                            width: 112,
                            height: 26,
                            child: CustomPaint(
                              painter: _History14dBarsPainter(
                                values: activity14d,
                                color: t.accent,
                                emptyColor: t.hairlineStrong,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: SizedBox(
                          height: 4,
                          child: Row(
                            children: [
                              Expanded(
                                flex: (sentRatio * 100).round().clamp(1, 99),
                                child: ColoredBox(color: t.accent),
                              ),
                              const SizedBox(width: 2),
                              Expanded(
                                flex: ((1 - sentRatio) * 100).round().clamp(1, 99),
                                child: ColoredBox(color: t.success),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: LbSpace.s16),

                // Search + Date Dropdown
                Row(
                  children: [
                    Expanded(
                      child: LbField(
                        controller: _searchCtrl,
                        hint: tr('historySearchHint'),
                        prefixIcon: PhosphorIconsRegular.magnifyingGlass,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        suffix: _searchQuery.isEmpty
                            ? null
                            : LbIconButton(
                                icon: PhosphorIconsRegular.x,
                                size: 26,
                                iconSize: 14,
                                onTap: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    LbDropdown<int>(
                      key: const ValueKey('history-date-filter'),
                      leadingIcon: PhosphorIconsRegular.calendarBlank,
                      compact: true,
                      value: _dateFilter,
                      options: [
                        LbDropdownOption(value: 0, label: tr('historyDateAll')),
                        LbDropdownOption(value: 1, label: tr('historyDateToday')),
                        LbDropdownOption(value: 2, label: tr('historyDate7d')),
                        LbDropdownOption(value: 3, label: tr('historyDate30d')),
                      ],
                      onChanged: (v) => setState(() => _dateFilter = v),
                    ),
                  ],
                ),
                const SizedBox(height: LbSpace.s12),

                // Segmented Filters
                LbSegment<int>(
                  value: _filter,
                  onChanged: (v) => setState(() => _filter = v),
                  items: [
                    LbSegmentItem(value: 0, label: tr('filterAll'), count: items.length),
                    LbSegmentItem(value: 1, label: tr('filterSent'), count: sentN),
                    LbSegmentItem(value: 2, label: tr('filterReceived'), count: recvN),
                    LbSegmentItem(value: 3, label: tr('filterFailed'), count: failN),
                    LbSegmentItem(value: 4, label: tr('filterCancelled'), count: cancelN),
                  ],
                ),
                const SizedBox(height: LbSpace.s16),
              ],

              // Ledger Table or Empty State
              if (shown.isEmpty)
                LbPlate(
                  tier: LbSurfaceTier.plate,
                  child: LbEmptyState(
                    title: items.isEmpty
                        ? tr('noTransfers')
                        : tr('noResults'),
                    subtitle: items.isEmpty ? tr('noHistory') : null,
                  ),
                )
              else
                LbPlate(
                  tier: LbSurfaceTier.plate,
                  padding: EdgeInsets.zero,
                  child: ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final isNewDay = i == 0 ||
                          shown[i].time.day != shown[i - 1].time.day ||
                          shown[i].time.month != shown[i - 1].time.month;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isNewDay) ...[
                            if (i > 0) Divider(height: 1, color: t.hairline),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                              color: t.raised,
                              child: Text(
                                '${shown[i].time.day.toString().padLeft(2, '0')}.${shown[i].time.month.toString().padLeft(2, '0')}.${shown[i].time.year}',
                                style: t.monoS.copyWith(fontSize: 10.5, color: t.inkFaint),
                              ),
                            ),
                            Divider(height: 1, color: t.hairline),
                          ] else
                            Divider(height: 1, color: t.hairline),
                          _buildHistoryLedgerRow(t, svc, tr, shown[i], i),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _revealFile(HistoryItem h) async {
    final path = h.path;
    final tr = widget.svc.cfg.tr;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('historyFileMissing'))),
      );
      return;
    }
    await PlatformBridge.revealFile(path);
  }

  Widget _buildHistoryLedgerRow(
    LbTokens t,
    DropService svc,
    String Function(String) tr,
    HistoryItem h,
    int index,
  ) {
    final isFailed = h.status == 'failed';
    final isCancelled = h.status == 'cancelled';
    final tone = isFailed ? t.danger : (isCancelled ? t.warn : t.success);
    final statusIcon = isFailed
        ? PhosphorIconsRegular.xCircle
        : (isCancelled ? PhosphorIconsRegular.prohibit : PhosphorIconsRegular.checkCircle);
    final statusText = isFailed
        ? tr('statusFailed')
        : (isCancelled ? tr('statusCancelled') : tr('statusCompleted'));
    final hovered = _hoveredIndex == index;
    final absTime =
        '${h.time.day.toString().padLeft(2, '0')}.${h.time.month.toString().padLeft(2, '0')} ${fmtTime(h.time, svc.cfg.use24h)}';

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) => setState(() => _hoveredIndex = null),
      child: InkWell(
        onTap: () => _revealFile(h),
        child: Container(
          decoration: BoxDecoration(
            color: hovered
                ? t.raised
                : (isFailed ? t.danger.withValues(alpha: 0.05) : t.transparent),
          ),
          padding: const EdgeInsets.fromLTRB(20, 11, 16, 11),
        child: Row(
          children: [
            LbFileTile(fileName: h.name, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LbMiddleEllipsisText(h.name, style: t.bodyMedium),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      LbChip(
                        label: h.sent ? tr('filterSent') : tr('filterReceived'),
                        color: h.sent ? t.accent : t.success,
                        mono: true,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          h.peer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption,
                        ),
                      ),
                    ],
                  ),
                  if (!h.sent && h.scannedBy != null)
                    Text('✓ ${h.scannedBy}', style: t.caption.copyWith(color: t.success),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (isFailed && (h.errorDetail ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      h.errorDetail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoS.copyWith(color: t.danger),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            LayoutBuilder(
              builder: (_, __) {
                final narrow = MediaQuery.sizeOf(context).width < 560;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: narrow ? 62 : 76,
                      child: Text(
                        fmtSize(h.size),
                        textAlign: TextAlign.right,
                        style: t.monoS.copyWith(color: t.ink),
                      ),
                    ),
                    if (!narrow) ...[
                      const SizedBox(width: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 14, color: tone),
                          const SizedBox(width: 5),
                          Text(statusText, style: t.caption.copyWith(color: tone)),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Tooltip(
                        message: absTime,
                        child: SizedBox(
                          width: 52,
                          child: Text(
                            _relativeTime(h.time),
                            textAlign: TextAlign.right,
                            style: t.monoS,
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(width: 8),
                      Icon(statusIcon, size: 14, color: tone),
                    ],
                    const SizedBox(width: 6),
                    if (isFailed && widget.onRetry != null && (h.path ?? '').isNotEmpty)
                      LbIconButton(
                        icon: PhosphorIconsRegular.arrowCounterClockwise,
                        size: 28,
                        iconSize: 15,
                        tooltip: tr('stageRetry'),
                        onTap: () => widget.onRetry!(h),
                      ),
                    LbIconButton(
                      icon: PhosphorIconsRegular.trash,
                      color: t.danger.withValues(alpha: hovered || isFailed ? 1.0 : 0.50),
                      size: 28,
                      iconSize: 15,
                      tooltip: tr('historyRemoveRecordNote'),
                      onTap: () => svc.deleteHistoryItem(h),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _History14dBarsPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final Color emptyColor;

  const _History14dBarsPainter({
    required this.values,
    required this.color,
    required this.emptyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = values.fold<double>(1.0, (a, b) => a > b ? a : b);
    final gap = 3.0;
    final barW = (size.width - gap * (values.length - 1)) / values.length;
    for (var i = 0; i < values.length; i++) {
      final h = values[i] > 0 ? ((values[i] / maxV) * (size.height - 4) + 4) : 2.0;
      canvas.drawRect(
        Rect.fromLTWH(i * (barW + gap), size.height - h, barW, h),
        Paint()..color = values[i] > 0 ? color : emptyColor,
      );
    }
  }

  @override
  bool shouldRepaint(_History14dBarsPainter old) => true;
}
