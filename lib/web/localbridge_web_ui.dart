import '../models/transfer_models.dart';
import 'localbridge_web_logo.dart';

/// Self-contained offline LocalBridge Web Receiver (v3.1.0 — "Glass Shield", §17).
///
/// Embedded directly in the binary with ZERO external CDN, font server,
/// or third-party JS dependencies.
/// - Matches desktop/mobile Dark & Light Glass Shield tokens (`prefers-color-scheme`)
///   with server-injected accent color (default Steel Blue `#5592D9`).
/// - Simulated RAM-friendly glass via `linear-gradient` + `background-clip` gradient
///   borders over a soft 3-blob accent Aurora — ZERO expensive blur filters.
/// - Authentic logo ONLY in header (28px), desktop left hero (88px with 700ms spring+sheen),
///   and favicon/apple-touch-icon. Shield-check security visuals everywhere else (ZERO viaduct!).
/// - Mathematically overflow-free (`scrollWidth <= innerWidth`) from 360px mobile to 1920px desktop.
class LocalBridgeWebUi {
  static String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static const String _faviconLinks =
      '<link rel="icon" type="image/png" href="$kLocalBridgeWebLogoDataUri">'
      '<link rel="apple-touch-icon" href="$kLocalBridgeWebLogoDataUri">';

  /// Real LocalBridge logo (`assets/logo.png`) embedded directly as an offline PNG data URI.
  static String _logoImg({int size = 28, String cls = ''}) {
    final radius = (size * 0.23).round();
    final extra = cls.isEmpty ? '' : ' $cls';
    return '<img class="lb-logo$extra" src="$kLocalBridgeWebLogoDataUri" '
        'width="$size" height="$size" alt="LocalBridge" draggable="false" '
        'style="width:${size}px;height:${size}px;border-radius:${radius}px;'
        'display:block;flex:0 0 auto;object-fit:contain;">';
  }

  /// Glass Shield security conduit widget (replaces viaduct bridge SVG, §17).
  static const String _shieldStatusHtml = '''
<div id="shieldCard" class="shield-card" aria-hidden="true">
  <div class="shield-row">
    <div class="shield-badge">
      <svg class="shield-svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
        <path d="M12 2.5L4.5 5.6V11.4C4.5 16.5 7.7 20.9 12 22.3C16.3 20.9 19.5 16.5 19.5 11.4V5.6L12 2.5Z"/>
        <path class="shield-tick" d="M8.6 12.2L11 14.6L15.8 9.6"/>
      </svg>
    </div>
    <div class="shield-meta">
      <div id="shieldTitle" class="shield-title">Direct Local Transfer</div>
      <div id="shieldSub" class="shield-sub">Direct LAN stream · Zero cloud relays</div>
    </div>
  </div>
  <div class="shield-track"><div class="shield-fill" id="shieldFill"></div><div class="shield-band"></div></div>
</div>''';

  static ({String darkHex, String lightHex, String rgb, String onDark, String onLight})
      _accentVars(String? rawHex) {
    final clean = (rawHex ?? '').trim().replaceAll('#', '');
    int rgbVal = 0x3370E0; // Default Bridge Cobalt
    if (clean.length == 6) {
      final p = int.tryParse(clean, radix: 16);
      if (p != null) rgbVal = p;
    }
    final r = (rgbVal >> 16) & 0xFF;
    final g = (rgbVal >> 8) & 0xFF;
    final b = rgbVal & 0xFF;

    String toHex(int rr, int gg, int bb) =>
        '#${rr.clamp(0, 255).toRadixString(16).padLeft(2, '0')}'
        '${gg.clamp(0, 255).toRadixString(16).padLeft(2, '0')}'
        '${bb.clamp(0, 255).toRadixString(16).padLeft(2, '0')}'.toUpperCase();

    // Dark accent: slightly lifted if very dark; Light accent: deepened for WCAG AA on white
    final lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
    final dr = lum < 0.35 ? (r + ((255 - r) * 0.35)).round() : r;
    final dg = lum < 0.35 ? (g + ((255 - g) * 0.35)).round() : g;
    final db = lum < 0.35 ? (b + ((255 - b) * 0.35)).round() : b;

    final lr = lum > 0.42 ? (r * 0.62).round() : r;
    final lg = lum > 0.42 ? (g * 0.62).round() : g;
    final lb = lum > 0.42 ? (b * 0.62).round() : b;

    final darkLum = (0.2126 * dr + 0.7152 * dg + 0.0722 * db) / 255.0;
    final lightLum = (0.2126 * lr + 0.7152 * lg + 0.0722 * lb) / 255.0;

    return (
      darkHex: toHex(dr, dg, db),
      lightHex: toHex(lr, lg, lb),
      rgb: '$dr, $dg, $db',
      onDark: darkLum > 0.45 ? '#0B1220' : '#FFFFFF',
      onLight: lightLum > 0.55 ? '#0B1220' : '#FFFFFF',
    );
  }

  static String _styles({String? accentHex}) {
    final a = _accentVars(accentHex);
    return '''
:root {
  --canvas: #141416;
  --plate: #1B1B1F;
  --glass-top: #1B1B1F;
  --glass-bot: #1B1B1F;
  --glass-strong: #202025;
  --raised: #242429;
  --rim: rgba(255,255,255,.125);
  --hairline: rgba(255,255,255,.075);
  --lit-edge: transparent;
  --ink: #F3F3F5;
  --ink-muted: #A3A3AE;
  --ink-faint: #767682;
  --accent: ${a.darkHex};
  --accent-rgb: ${a.rgb};
  --on-accent: ${a.onDark};
  --success: #34C78A;
  --warn: #E8A838;
  --warn-bg: #261E10;
  --danger: #F06A72;
  --shadow-plate: none;
  --shadow-overlay: 0 14px 36px -10px rgba(0,0,0,.45);
  --font-ui: "Onest", "Segoe UI Variable", system-ui, -apple-system, Roboto, sans-serif;
  --font-mono: "JetBrains Mono", Consolas, ui-monospace, monospace;
}
@media (prefers-color-scheme: light) {
  :root {
    --canvas: #F3F3F0;
    --plate: #FFFFFF;
    --glass-top: #FFFFFF;
    --glass-bot: #FFFFFF;
    --glass-strong: #FFFFFF;
    --raised: #F6F6F3;
    --rim: rgba(20,20,23,.13);
    --hairline: rgba(20,20,23,.085);
    --lit-edge: transparent;
    --ink: #141417;
    --ink-muted: #52525B;
    --ink-faint: #71717A;
    --accent: ${a.lightHex};
    --on-accent: ${a.onLight};
    --success: #158055;
    --warn: #A16207;
    --warn-bg: #FEF7E6;
    --danger: #C82838;
    --shadow-plate: 0 1px 3px rgba(20,20,23,.04), 0 6px 16px -6px rgba(20,20,23,.05);
    --shadow-overlay: 0 14px 36px -10px rgba(20,20,23,.14);
  }
}
*, *::before, *::after { box-sizing: border-box; min-width: 0; }
html, body {
  margin: 0; padding: 0; width: 100%; max-width: 100%;
  min-height: 100dvh; overflow-x: clip;
  background-color: var(--canvas);
  color: var(--ink);
  font-family: var(--font-ui); font-size: 14px; line-height: 1.48;
  overflow-wrap: anywhere;
  -webkit-font-smoothing: antialiased;
}
body {
  display: flex; flex-direction: column; justify-content: center;
  padding: max(16px, env(safe-area-inset-top, 16px)) max(14px, env(safe-area-inset-right, 14px)) max(24px, env(safe-area-inset-bottom, 24px)) max(14px, env(safe-area-inset-left, 14px));
}
.shell { width: 100%; max-width: 1120px; margin: 0 auto; }
.split {
  display: grid; grid-template-columns: minmax(0, 1fr); gap: 16px; align-items: stretch;
}
@media (min-width: 900px) {
  body { padding: 28px 24px 32px; }
  .split { grid-template-columns: minmax(0, 42fr) minmax(0, 58fr); gap: 24px; }
}

/* Solid matte architectural plate with crisp 1px neutral hairline */
.plate {
  position: relative; width: 100%; max-width: 100%;
  border: 1px solid var(--hairline);
  border-radius: 14px;
  background: var(--plate);
  box-shadow: var(--shadow-plate);
  padding: 24px;
  overflow: hidden;
}
.plate > * { position: relative; z-index: 1; }
.context-pane {
  display: flex; flex-direction: column; justify-content: space-between; gap: 18px;
}
.brand-top { display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; }
.brand-row { display: flex; align-items: center; gap: 10px; }
.brand-title { font-weight: 700; font-size: 15.5px; letter-spacing: -0.02em; }
.ver-mono { font-family: var(--font-mono); font-size: 11px; color: var(--ink-faint); }

/* 88px Desktop Hero Logo + 700ms Spring & Diagonal Sheen Entrance (§17) */
.hero-logo-wrap { display: none; margin: 18px 0 12px; }
@media (min-width: 900px) { .hero-logo-wrap { display: block; } }
.hero-logo-box {
  position: relative; display: inline-flex; width: 72px; height: 72px;
  border-radius: 16px; overflow: hidden;
}

.caps {
  font-size: 10.5px; font-weight: 600; letter-spacing: 0.10em;
  text-transform: uppercase; color: var(--ink-faint); margin: 0 0 6px;
}
.hero-title { margin: 0 0 8px; font-size: 22px; font-weight: 600; letter-spacing: -0.025em; line-height: 1.24; }
.hero-sub { margin: 0; font-size: 13.5px; color: var(--ink-muted); line-height: 1.5; }

/* Glass Shield Security Card (replaces viaduct bridge art, §17) */
.shield-card {
  margin: 18px 0 4px; padding: 14px; border-radius: 14px;
  background: var(--raised); border: 1px solid var(--rim);
  transition: border-color .24s ease;
}
.shield-card.approved { border-color: color-mix(in srgb, var(--success) 55%, transparent); }
.shield-row { display: flex; align-items: center; gap: 11px; }
.shield-badge {
  width: 38px; height: 38px; flex: 0 0 38px; border-radius: 10px;
  display: flex; align-items: center; justify-content: center;
  background: color-mix(in srgb, var(--accent) 14%, transparent);
  border: 1px solid color-mix(in srgb, var(--accent) 34%, transparent);
  color: var(--accent);
  transition: transform .28s cubic-bezier(.22,1.04,.36,1), color .24s ease, border-color .24s ease, background .24s ease;
}
.shield-card.approved .shield-badge {
  color: var(--success);
  background: color-mix(in srgb, var(--success) 16%, transparent);
  border-color: color-mix(in srgb, var(--success) 48%, transparent);
  transform: scale(1.04);
}
.shield-tick { opacity: .45; transition: opacity .24s ease; }
.shield-card.approved .shield-tick { opacity: 1; }
.shield-meta { flex: 1; min-width: 0; }
.shield-title { font-size: 13px; font-weight: 600; color: var(--ink); }
.shield-sub { font-family: var(--font-mono); font-size: 11px; color: var(--ink-faint); margin-top: 2px; }
.shield-track {
  position: relative; height: 6px; margin-top: 12px; border-radius: 4px;
  background: var(--hairline); overflow: hidden;
}
.shield-fill {
  height: 100%; width: 12%; border-radius: 4px;
  background: linear-gradient(90deg, var(--accent), color-mix(in srgb, var(--accent) 72%, #fff));
  transition: width .24s cubic-bezier(.22,1,.36,1), background .24s ease;
}
.shield-card.approved .shield-fill {
  width: 100%; background: var(--success);
}
.shield-band {
  position: absolute; top: 0; left: -40%; width: 40%; height: 100%;
  background: linear-gradient(90deg, transparent, var(--accent), transparent);
  opacity: 0; pointer-events: none;
}
.shield-card.waiting .shield-fill { width: 0%; }
.shield-card.waiting .shield-band {
  opacity: .95; animation: lbBandFlow 1.35s ease-in-out infinite;
}
@keyframes lbBandFlow {
  0% { transform: translateX(0); }
  100% { transform: translateX(350%); }
}

.chip {
  display: inline-flex; align-items: center; gap: 6px; max-width: 100%;
  padding: 4px 9px; border-radius: 8px;
  border: 1px solid var(--rim); background: var(--raised);
  font-family: var(--font-mono); font-size: 11px; color: var(--ink-muted);
  white-space: nowrap;
}
.chip.ok { border-color: color-mix(in srgb, var(--success) 40%, transparent); color: var(--success); }
.chip.warn { border-color: color-mix(in srgb, var(--warn) 44%, transparent); color: var(--warn); background: var(--warn-bg); }
.chip.err { border-color: color-mix(in srgb, var(--danger) 44%, transparent); color: var(--danger); }
.led { width: 6px; height: 6px; border-radius: 2px; background: currentColor; flex: 0 0 auto; }

/* Journey Step Bar */
.journey {
  display: flex; align-items: center; gap: 8px;
  padding-bottom: 14px; margin-bottom: 16px; border-bottom: 1px solid var(--hairline);
  font-family: var(--font-mono); font-size: 11px; color: var(--ink-faint);
}
.jstep { display: inline-flex; align-items: center; gap: 5px; white-space: nowrap; }
.jstep.active { color: var(--accent); font-weight: 600; }
.jstep.done { color: var(--success); }
.jline { flex: 1; height: 1.5px; background: var(--rim); min-width: 10px; border-radius: 1px; }
.jline.lit { background: var(--accent); }

/* Accent Glass Primary & Glass Secondary Buttons (§10, §17) */
.btn {
  position: relative; overflow: hidden;
  display: inline-flex; align-items: center; justify-content: center; gap: 7px;
  min-height: 44px; padding: 0 16px; border-radius: 12px;
  font-family: var(--font-ui); font-size: 13.5px; font-weight: 600;
  text-decoration: none; cursor: pointer; border: 1px solid transparent;
  transition: transform .09s cubic-bezier(.22,1,.36,1), background .14s ease, border-color .14s ease;
  max-width: 100%;
}
.btn:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
.btn-primary {
  background: var(--accent);
  color: var(--on-accent);
  border-color: transparent;
}
.btn-primary:hover:not(:disabled) { filter: brightness(1.06); }
.btn-primary:active:not(:disabled) { transform: scale(.985); filter: brightness(0.95); }
.btn-secondary {
  background: var(--raised); color: var(--ink); border-color: var(--rim);
}
.btn-secondary:hover:not(:disabled) {
  transform: translateY(-1px);
  border-color: color-mix(in srgb, var(--accent) 55%, transparent);
  background: color-mix(in srgb, var(--accent) 10%, var(--raised));
}
.btn:disabled { opacity: .42; cursor: not-allowed; }
.btn-sm { min-height: 38px; padding: 0 12px; font-size: 12.5px; border-radius: 10px; }

/* 6-cell Mono PIN Input (glows with --accent when filled, fits cleanly down to 320px!) */
.pin-cells {
  display: grid; grid-template-columns: repeat(6, minmax(0, 1fr));
  gap: 8px; max-width: 344px; margin: 16px 0 14px;
}
.pin-cell {
  height: 52px; width: 100%; padding: 0; text-align: center;
  font-family: var(--font-mono); font-size: 20px; font-weight: 600;
  background: var(--raised); color: var(--ink);
  border: 1px solid var(--rim); border-radius: 12px;
  transition: border-color .14s ease, box-shadow .14s ease, background .14s ease;
}
.pin-cell.filled {
  border-color: color-mix(in srgb, var(--accent) 72%, transparent);
  background: color-mix(in srgb, var(--accent) 10%, var(--raised));
}
.pin-cell:focus { outline: none; border-color: var(--accent); box-shadow: inset 0 -2px 0 var(--accent); }
.pin-cells.shake { animation: lbShake 240ms ease; }
@keyframes lbShake {
  0%, 100% { transform: translateX(0); }
  25% { transform: translateX(-6px); }
  75% { transform: translateX(6px); }
}
.notches { display: flex; gap: 5px; margin-top: 8px; }
.notch { width: 18px; height: 4px; border-radius: 2px; background: var(--rim); }
.notch.lit { background: var(--accent); }
.notch.warn { background: var(--warn); }
.pin-fallback { position: absolute; opacity: 0; pointer-events: none; width: 1px; height: 1px; }

/* File List & Squircle Checkbox */
.files-head { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px; }
.toolbar { display: flex; flex-wrap: wrap; gap: 8px; margin: 14px 0 12px; }
.search {
  flex: 1 1 160px; width: 100%; min-height: 42px; padding: 0 12px;
  background: var(--raised); color: var(--ink);
  border: 1px solid var(--rim); border-radius: 12px;
  font-family: var(--font-ui); font-size: 13.5px;
}
.search:focus { outline: none; border-color: var(--accent); box-shadow: inset 0 -2px 0 var(--accent); }
.file-list { border-top: 1px solid var(--hairline); }
.file-row {
  display: flex; align-items: center; gap: 11px; padding: 11px 6px;
  border-bottom: 1px solid var(--hairline); border-radius: 10px;
  transition: background .12s ease, transform .12s ease;
}
.file-row:hover { background: color-mix(in srgb, var(--accent) 6%, var(--raised)); }
.file-row.fade-in { animation: lbRowIn .22s cubic-bezier(.22,1,.36,1) both; }
@keyframes lbRowIn {
  from { opacity: 0; transform: translateY(8px); }
  to { opacity: 1; transform: translateY(0); }
}
.file-top { display: flex; align-items: center; gap: 10px; flex: 1; min-width: 0; }
.chk {
  appearance: none; -webkit-appearance: none;
  width: 20px; height: 20px; flex: 0 0 20px; cursor: pointer;
  background: var(--raised); border: 1.5px solid var(--rim);
  border-radius: 6px; position: relative;
}
.chk:checked { background: var(--accent); border-color: var(--accent); }
.chk:checked::after {
  content: ''; position: absolute; left: 6px; top: 2.5px;
  width: 5px; height: 10px; border: solid var(--on-accent); border-width: 0 2px 2px 0;
  transform: rotate(45deg);
}
.ftile {
  position: relative; overflow: hidden;
  width: 38px; height: 38px; flex: 0 0 38px;
  display: flex; align-items: center; justify-content: center;
  background: var(--raised); border: 1px solid var(--rim); border-radius: 10px;
  font-family: var(--font-mono); font-size: 10px; font-weight: 600;
  color: var(--accent); text-transform: uppercase;
}
.ftile::before {
  content: ''; position: absolute; left: 0; right: 0; top: 0; height: 2.5px;
  background: currentColor; opacity: .85;
}
.ftile.img { color: #42C4B6; } .ftile.vid { color: #9B8BF4; }
.ftile.aud { color: #E57FA3; } .ftile.arc { color: #F0B24A; }
.ftile.cod { color: #3DD6A0; }
.finfo { flex: 1; min-width: 0; }
.fname { font-weight: 500; font-size: 13.5px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.fmeta { font-family: var(--font-mono); font-size: 11.5px; color: var(--ink-faint); margin-top: 2px; display: flex; flex-wrap: wrap; gap: 6px 10px; }
.factions { display: flex; gap: 6px; flex: 0 0 auto; }

/* Sticky Bottom Bars */
.sel-bar {
  position: sticky; bottom: 0; margin-top: 14px; padding: 11px 14px;
  background: var(--glass-strong); border: 1px solid color-mix(in srgb, var(--accent) 42%, var(--rim));
  border-radius: 14px;
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px;
  box-shadow: var(--shadow-overlay);
}
.mobile-sticky-dl { display: none; }
.note-banner {
  padding: 10px 12px; margin: 12px 0; border-left: 3px solid var(--accent);
  border-radius: 8px; background: var(--raised); font-size: 13px; color: var(--ink);
}
.sec-note {
  padding: 10px 12px; border-radius: 12px; background: var(--raised);
  border: 1px solid var(--hairline); font-size: 12px; color: var(--ink-muted);
}
.offline-bar {
  display: none; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 10px;
  padding: 10px 14px; margin-bottom: 14px; border-left: 3px solid var(--danger);
  background: var(--glass-strong); border-radius: 12px; font-size: 12.5px;
}
.offline-bar.show { display: flex; }

.web-footer {
  margin-top: 18px; text-align: center;
  font-family: var(--font-mono); font-size: 11px; color: var(--ink-faint);
}

/* Mobile <= 899px: zero overflow, compact left panel, 2-tier file rows, sticky Download All */
@media (max-width: 899px) {
  body { justify-content: flex-start; padding-bottom: calc(28px + env(safe-area-inset-bottom, 0px)); }
  .plate { padding: 16px; border-radius: 18px; }
  .context-pane { gap: 12px; }
  .hero-title { font-size: 19px; }
  .journey { font-size: 10px; gap: 5px; }
  .pin-cells { gap: 6px; }
  .pin-cell { height: 48px; font-size: 18px; border-radius: 10px; }
  .file-row { flex-direction: column; align-items: stretch; gap: 9px; padding: 12px 2px; }
  .factions { width: 100%; justify-content: flex-end; }
  .factions .btn { flex: 1 1 auto; min-height: 44px; }
  .desktop-zip-btn { display: none; }
  .mobile-sticky-dl {
    display: flex; position: sticky; bottom: calc(8px + env(safe-area-inset-bottom, 0px));
    margin-top: 14px; padding: 10px 12px;
    background: var(--glass-strong); border: 1px solid color-mix(in srgb, var(--accent) 42%, var(--rim));
    border-radius: 14px; box-shadow: var(--shadow-overlay);
  }
  .mobile-sticky-dl .btn { width: 100%; }
}

/* Modal Preview — flat scrim (zero expensive blur filters) */
.modal-bg {
  position: fixed; inset: 0; background: rgba(0,0,0,.62);
  display: none; align-items: center; justify-content: center; padding: 16px; z-index: 50;
}
.modal-bg.open { display: flex; }
.modal {
  width: 100%; max-width: 820px; max-height: 88dvh; display: flex; flex-direction: column;
  background: var(--glass-strong); border: 1px solid var(--rim); border-radius: 24px;
  box-shadow: var(--shadow-overlay); overflow: hidden;
}
.modal-head {
  display: flex; align-items: center; justify-content: space-between; gap: 10px;
  padding: 14px 18px; border-bottom: 1px solid var(--hairline);
}
.modal-body { padding: 16px; overflow: auto; flex: 1; text-align: center; }
.modal-body img, .modal-body video { max-width: 100%; max-height: 66dvh; border-radius: 10px; }
.modal-body iframe { width: 100%; height: 66dvh; border: 0; background: #fff; border-radius: 8px; }
.modal-body pre { text-align: left; font-family: var(--font-mono); font-size: 12px; white-space: pre-wrap; margin: 0; }

/* 2.4s Auto-dismissing Toast */
.toast {
  position: fixed; right: 20px; bottom: 20px; z-index: 60; max-width: calc(100vw - 32px);
  padding: 10px 14px; border-radius: 12px; border: 1px solid var(--rim);
  border-left: 3px solid var(--success); background: var(--glass-strong);
  color: var(--ink); font-size: 13px; box-shadow: var(--shadow-overlay);
  opacity: 0; transform: translateY(8px); pointer-events: none;
  transition: opacity .18s ease, transform .18s ease;
}
.toast.show { opacity: 1; transform: translateY(0); }
@media (max-width: 899px) {
  .toast { left: 50%; right: auto; transform: translate(-50%, 8px); bottom: calc(16px + env(safe-area-inset-bottom, 0px)); }
  .toast.show { transform: translate(-50%, 0); }
}
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; }
}
''';
  }

  /// Renders a static terminal status page (ended, expired, blocked, declined, not found).
  static String renderStatusPage({
    required String version,
    required String title,
    required String message,
    String badgeText = 'Session',
    String badgeClass = '',
    String? retryHref,
    String? pinFormAction,
    bool wrongPin = false,
    String? accentHex,
  }) {
    final pinForm = pinFormAction == null
        ? ''
        : '''
<form method="post" action="${esc(pinFormAction)}" style="display:flex;flex-wrap:wrap;gap:8px;margin-top:16px;">
  <input class="search" name="pin" type="password" inputmode="numeric" autocomplete="one-time-code" placeholder="Enter PIN" autofocus required>
  <button class="btn btn-primary" type="submit">Unlock</button>
</form>
${wrongPin ? '<p style="color:var(--danger);font-size:13px;margin:10px 0 0;">Incorrect PIN. Check the code on the sender device.</p>' : ''}
''';
    final retry = retryHref == null
        ? ''
        : '<div style="margin-top:16px;"><a class="btn btn-secondary" href="${esc(retryHref)}">Try again</a></div>';

    return '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
$_faviconLinks
<title>LocalBridge Web</title>
<style>${_styles(accentHex: accentHex)}</style>
</head>
<body>
<div class="shell">
  <div class="split">
    <aside class="plate plate-hero context-pane">
      <div>
        <div class="brand-row">${_logoImg(size: 28)}<span class="brand-title">LocalBridge</span><span class="ver-mono">v${esc(version)}</span></div>
        <div class="hero-logo-wrap"><span class="hero-logo-box">${_logoImg(size: 88)}</span></div>
        $_shieldStatusHtml
      </div>
      <div class="sec-note">Direct local-network transfer. No cloud servers, accounts, or external CDNs.</div>
    </aside>
    <main class="plate">
      <span class="chip ${esc(badgeClass)}"><span class="led"></span>${esc(badgeText)}</span>
      <h1 class="hero-title" style="margin-top:12px;">${esc(title)}</h1>
      <p class="hero-sub">${esc(message)}</p>
      $pinForm
      $retry
    </main>
  </div>
  <footer class="web-footer">LocalBridge · 5ratis &amp; unqale</footer>
</div>
</body>
</html>''';
  }

  /// Renders a static non-JavaScript fallback page listing authorized shared files.
  static String renderNoScriptFilesPage({
    required String token,
    required String version,
    required String ownerAlias,
    required List<QrShareItem> items,
    String message = '',
    String? accentHex,
  }) {
    final safeToken = esc(token);
    final safeOwner = esc(ownerAlias);
    final msgBlock = message.trim().isEmpty
        ? ''
        : '<div class="note-banner">${esc(message.trim())}</div>';
    final rows = StringBuffer();
    for (final item in items) {
      final sizeKb = (item.size / 1024).toStringAsFixed(1);
      final dot = item.name.lastIndexOf('.');
      final ext = dot > 0 ? item.name.substring(dot + 1).toUpperCase() : 'BIN';
      rows.writeln(
        '<div class="file-row">'
        '<div class="file-top">'
        '<div class="ftile">${esc(ext.length > 3 ? ext.substring(0, 3) : ext)}</div>'
        '<div class="finfo"><div class="fname">${esc(item.name)}</div>'
        '<div class="fmeta"><span>$sizeKb KB</span></div></div>'
        '</div>'
        '<div class="factions"><a class="btn btn-primary btn-sm" href="/s/$safeToken/f/${esc(item.id)}">Download</a></div>'
        '</div>',
      );
    }
    return '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
$_faviconLinks
<title>LocalBridge • $safeOwner</title>
<style>${_styles(accentHex: accentHex)}</style>
</head>
<body>
<div class="shell">
  <div class="split">
    <aside class="plate plate-hero context-pane">
      <div>
        <div class="brand-row">${_logoImg(size: 28)}<span class="brand-title">LocalBridge</span><span class="ver-mono">v${esc(version)}</span></div>
        <div class="hero-logo-wrap"><span class="hero-logo-box">${_logoImg(size: 88)}</span></div>
        <h1 class="hero-title" style="margin-top:14px;">$safeOwner shared files with you</h1>
        <p class="hero-sub">${items.length} file${items.length == 1 ? '' : 's'} ready on your local network.</p>
        $_shieldStatusHtml
      </div>
      <div class="sec-note">Basic HTML mode — enable JavaScript for previews and multi-file selection.</div>
    </aside>
    <main class="plate">
      <div style="display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:8px;margin-bottom:12px;">
        <span class="chip ok"><span class="led"></span>Basic Mode</span>
        <a class="btn btn-primary btn-sm" href="/s/$safeToken/bundle.zip">Download All (ZIP)</a>
      </div>
      $msgBlock
      <div class="file-list">$rows</div>
    </main>
  </div>
  <footer class="web-footer">LocalBridge · 5ratis &amp; unqale</footer>
</div>
</body>
</html>''';
  }

  /// Renders the full interactive LocalBridge Web SPA for an active QR share session.
  /// Never leaks protected file names or sizes into HTML before authorization.
  static String renderInteractiveApp({
    required String token,
    required String version,
    required String ownerAlias,
    required bool requiresPin,
    required bool requiresApproval,
    String langCode = 'en',
    String? accentHex,
  }) {
    final safeToken = esc(token);
    final safeOwner = esc(ownerAlias);
    final safeLang = esc(langCode.isEmpty ? 'en' : langCode);

    return '''<!doctype html>
<html lang="$safeLang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
$_faviconLinks
<title>LocalBridge • $safeOwner</title>
<style>${_styles(accentHex: accentHex)}</style>
</head>
<body>
<div class="shell">
  <div id="offlineBar" class="offline-bar" role="alert">
    <span>Connection lost. Keep both devices on the same network with LocalBridge open.</span>
    <button class="btn btn-secondary btn-sm" id="reconnectBtn" type="button">Reconnect</button>
  </div>

  <div class="split">
    <aside class="plate plate-hero context-pane">
      <div>
        <div class="brand-top">
          <div class="brand-row">
            ${_logoImg(size: 28)}
            <span class="brand-title">LocalBridge</span>
            <span class="ver-mono">v${esc(version)}</span>
          </div>
          <span id="connPill" class="chip ok"><span class="led"></span><span id="connText">Connected</span></span>
        </div>
        <div class="hero-logo-wrap"><span class="hero-logo-box">${_logoImg(size: 88)}</span></div>
        <div style="margin-top:16px;">
          <p class="caps">LOCAL BRIDGE SESSION</p>
          <h1 class="hero-title">$safeOwner shared files with you</h1>
          <p class="hero-sub">Direct peer-to-peer stream on your local network. Files stay on $safeOwner until downloaded.</p>
        </div>
        $_shieldStatusHtml
      </div>
      <div class="sec-note" id="contextSecNote">Resumable HTTP Range downloads supported. No cloud uploads, tracking, or accounts.</div>
    </aside>

    <main id="app" class="plate" aria-live="polite">
      <p class="caps">CONNECTING</p>
      <h2 class="hero-title">Connecting to $safeOwner</h2>
      <p class="hero-sub">Preparing your local share session…</p>
    </main>
  </div>

  <noscript>
    <div class="plate" style="margin-top:16px;">
      <h2 class="hero-title">JavaScript is disabled</h2>
      <p class="hero-sub">Enter the PIN below if required, or open the basic file list.</p>
      ${requiresPin ? '<form method="post" action="/s/$safeToken" style="display:flex;flex-wrap:wrap;gap:8px;margin-top:12px;"><input class="search" name="pin" type="password" inputmode="numeric" placeholder="Enter PIN" required><button class="btn btn-primary" type="submit">Open Share</button></form>' : '<a class="btn btn-primary" href="/s/$safeToken/noscript">Open Basic File List</a>'}
    </div>
  </noscript>

  <footer class="web-footer">LocalBridge · 5ratis &amp; unqale</footer>
</div>

<div id="previewModal" class="modal-bg" role="dialog" aria-modal="true">
  <div class="modal">
    <div class="modal-head">
      <strong id="previewTitle" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">Preview</strong>
      <div style="display:flex;gap:8px;align-items:center;flex:0 0 auto;">
        <a id="previewDownload" class="btn btn-primary btn-sm" href="#">Download</a>
        <button id="previewClose" class="btn btn-secondary btn-sm" type="button">Close</button>
      </div>
    </div>
    <div id="previewBody" class="modal-body"></div>
  </div>
</div>

<div id="toast" class="toast" role="status"></div>

<script>
(function(){
  const TOKEN = ${jsonEscapeJs(token)};
  const BASE = '/s/' + encodeURIComponent(TOKEN);
  const REQ_PIN = ${requiresPin ? 'true' : 'false'};
  const REQ_APPROVAL = ${requiresApproval ? 'true' : 'false'};
  const app = document.getElementById('app');
  const shieldCard = document.getElementById('shieldCard');
  const shieldTitle = document.getElementById('shieldTitle');
  const shieldSub = document.getElementById('shieldSub');
  const shieldFill = document.getElementById('shieldFill');
  const connPill = document.getElementById('connPill');
  const connText = document.getElementById('connText');
  const offlineBar = document.getElementById('offlineBar');
  const reconnectBtn = document.getElementById('reconnectBtn');
  const previewModal = document.getElementById('previewModal');
  const previewTitle = document.getElementById('previewTitle');
  const previewBody = document.getElementById('previewBody');
  const previewDownload = document.getElementById('previewDownload');
  const previewClose = document.getElementById('previewClose');
  const toastEl = document.getElementById('toast');

  let state = null;
  let files = [];
  let selected = new Set();
  let downloaded = new Set();
  let searchQuery = '';
  let pollTimer = null;
  let waitTimer = null;
  let waitStartMs = 0;
  let lastView = '';
  let pinError = '';
  let shakePin = false;

  function setShieldState(mode, pct, title, sub) {
    if (!shieldCard) return;
    shieldCard.classList.toggle('waiting', mode === 'waiting');
    shieldCard.classList.toggle('approved', mode === 'approved');
    if (shieldFill && pct != null) {
      shieldFill.style.width = Math.max(8, Math.min(100, pct)) + '%';
    }
    if (shieldTitle && title) shieldTitle.textContent = title;
    if (shieldSub && sub) shieldSub.textContent = sub;
  }

  function esc(s) {
    return String(s || '').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
  }
  function fmtSize(b) {
    b = Number(b || 0);
    if (b < 1024) return b + ' B';
    if (b < 1048576) return (b/1024).toFixed(1) + ' KB';
    if (b < 1073741824) return (b/1048576).toFixed(1) + ' MB';
    return (b/1073741824).toFixed(2) + ' GB';
  }
  function midEllipsis(name, maxLen) {
    if (!name || name.length <= maxLen) return name || '';
    const dot = name.lastIndexOf('.');
    if (dot > 0 && name.length - dot <= 7) {
      const ext = name.slice(dot);
      const stem = name.slice(0, dot);
      const bud = maxLen - ext.length - 1;
      if (bud >= 6) {
        const h = Math.floor(bud * 0.72);
        return stem.slice(0, h) + '…' + stem.slice(stem.length - (bud - h)) + ext;
      }
    }
    const h = Math.floor((maxLen - 1) * 0.65);
    return name.slice(0, h) + '…' + name.slice(name.length - (maxLen - 1 - h));
  }
  function fileCat(ext) {
    const e = String(ext || '').toLowerCase();
    if (['png','jpg','jpeg','webp','gif','svg','heic'].includes(e)) return 'img';
    if (['mp4','mov','mkv','webm','avi'].includes(e)) return 'vid';
    if (['mp3','wav','flac','aac','ogg'].includes(e)) return 'aud';
    if (['zip','tar','gz','7z','rar'].includes(e)) return 'arc';
    if (['dart','js','ts','py','json','html','css','md'].includes(e)) return 'cod';
    return '';
  }
  function showToast(msg) {
    toastEl.textContent = msg;
    toastEl.classList.add('show');
    clearTimeout(toastEl._t);
    toastEl._t = setTimeout(() => toastEl.classList.remove('show'), 2400);
  }
  function setOnline(ok, label) {
    offlineBar.classList.toggle('show', !ok);
    connPill.className = 'chip ' + (ok ? 'ok' : 'err');
    connText.textContent = label || (ok ? 'Connected' : 'Disconnected');
  }
  function transportLabel() {
    return location.protocol === 'https:' ? 'HTTPS · encrypted' : 'HTTP · local LAN';
  }
  function journeyHtml(step) {
    const s1 = step === 1 ? 'active' : (step > 1 ? 'done' : '');
    const s2 = step === 2 ? 'active' : (step > 2 ? 'done' : '');
    const s3 = step === 3 ? 'active' : '';
    return '<div class="journey">' +
      (REQ_PIN ? '<span class="jstep ' + s1 + '">01 PIN</span><span class="jline ' + (step > 1 ? 'lit' : '') + '"></span>' : '') +
      (REQ_APPROVAL ? '<span class="jstep ' + s2 + '">02 APPROVAL</span><span class="jline ' + (step > 2 ? 'lit' : '') + '"></span>' : '') +
      '<span class="jstep ' + s3 + '">03 FILES</span>' +
    '</div>';
  }

  async function api(path, opts) {
    const res = await fetch(BASE + path, Object.assign({ credentials: 'same-origin', cache: 'no-store' }, opts || {}));
    const ct = res.headers.get('content-type') || '';
    const data = ct.includes('application/json') ? await res.json() : {};
    return { status: res.status, ok: res.ok, data };
  }

  function stopWaitClock() {
    if (waitTimer) { clearInterval(waitTimer); waitTimer = null; }
  }

  async function pollState(forceRender) {
    try {
      const r = await api('/api/state');
      setOnline(true, r.data.status === 'active' ? transportLabel() : 'Ended');
      state = r.data;
      if (r.status === 410 || state.status === 'ended' || state.status === 'expired' || state.status === 'limit_reached') {
        clearInterval(pollTimer); stopWaitClock();
        setShieldState('idle', 0, 'Session Closed', 'Link is no longer active');
        renderEnded(state.status); return;
      }
      if (state.lockedOut) {
        stopWaitClock();
        setShieldState('idle', 0, 'Access Locked', 'Too many failed PIN attempts');
        renderLockedOut(); return;
      }
      if (state.revoked || state.approvalState === 'revoked') {
        clearInterval(pollTimer); stopWaitClock();
        setShieldState('idle', 0, 'Access Revoked', 'Sender ended this device session');
        renderDenied('Your access was revoked by the sender.'); return;
      }
      if (state.approvalState === 'denied') {
        clearInterval(pollTimer); stopWaitClock();
        setShieldState('idle', 0, 'Request Declined', 'Sender declined download access');
        renderDenied('The sender declined your download request.'); return;
      }
      if (state.needsPin) {
        stopWaitClock();
        if (lastView !== 'pin' || forceRender) renderPin();
        return;
      }
      if (state.needsApproval) {
        if (state.approvalState === 'pending') {
          setShieldState('waiting', 55, 'Awaiting Sender Approval', 'Check ' + (state.ownerAlias || 'sender') + ' to allow');
          if (lastView !== 'waiting' || forceRender) renderWaiting();
        } else {
          stopWaitClock();
          setShieldState('idle', 50, 'Approval Required', 'Request download access to unlock');
          if (lastView !== 'welcome_approval' || forceRender) renderApprovalPrompt();
        }
        return;
      }
      if (state.authorized) {
        stopWaitClock();
        setShieldState('approved', 100, 'Shield Verified', 'Authorized for direct LAN download');
        const listRes = await api('/api/files');
        if (listRes.ok && Array.isArray(listRes.data.files)) {
          const prevSig = JSON.stringify(files);
          const nextSig = JSON.stringify(listRes.data.files);
          const animateEntrance = lastView !== 'files';
          files = listRes.data.files;
          if (animateEntrance || prevSig !== nextSig || forceRender) {
            renderFiles(animateEntrance);
          }
        }
      }
    } catch (_) {
      setOnline(false, 'Disconnected');
    }
  }

  function renderEnded(reason) {
    closePreview(); lastView = 'ended';
    const map = {
      expired: ['Share Expired', 'This QR session reached its time limit.'],
      limit_reached: ['Download Limit Reached', 'This session reached its maximum allowed downloads.'],
      ended: ['Share Ended', 'The sender closed this share session.']
    };
    const pair = map[reason] || map.ended;
    app.innerHTML = '<span class="chip warn"><span class="led"></span>Session Closed</span>' +
      '<h2 class="hero-title" style="margin-top:12px;">' + esc(pair[0]) + '</h2>' +
      '<p class="hero-sub">' + esc(pair[1]) + '</p>';
  }

  function renderLockedOut() {
    closePreview(); lastView = 'locked';
    app.innerHTML = '<span class="chip err"><span class="led"></span>Locked</span>' +
      '<h2 class="hero-title" style="margin-top:12px;">Too Many Wrong PIN Attempts</h2>' +
      '<p class="hero-sub">This browser has been blocked for this share session.</p>';
  }

  function renderDenied(msg) {
    closePreview(); lastView = 'denied';
    app.innerHTML = '<span class="chip err"><span class="led"></span>Access Denied</span>' +
      '<h2 class="hero-title" style="margin-top:12px;">Access Denied</h2>' +
      '<p class="hero-sub">' + esc(msg) + '</p>' +
      '<div style="margin-top:16px;"><button class="btn btn-secondary" id="retryAccessBtn" type="button">Request Again</button></div>';
    const b = document.getElementById('retryAccessBtn');
    if (b) b.onclick = async () => {
      await api('/api/request-access', { method: 'POST' });
      pollState(true); startPolling();
    };
  }

  function renderPin() {
    closePreview(); lastView = 'pin';
    setShieldState('idle', 14, 'PIN Protected', 'Enter 6-digit PIN from sender');
    const rem = state && state.remainingAttempts != null ? Number(state.remainingAttempts) : 5;
    let notches = '<div class="notches" aria-label="Remaining attempts">';
    for (let i = 0; i < 5; i++) {
      notches += '<span class="notch ' + (i < rem ? (rem <= 2 ? 'warn' : 'lit') : '') + '"></span>';
    }
    notches += '</div>';

    let cells = '<div class="pin-cells ' + (shakePin ? 'shake' : '') + '" id="pinCells">';
    for (let i = 0; i < 6; i++) {
      cells += '<input class="pin-cell" type="text" inputmode="numeric" maxlength="1" autocomplete="one-time-code" aria-label="PIN digit ' + (i + 1) + '" data-pin-idx="' + i + '">';
    }
    cells += '</div>';
    shakePin = false;

    app.innerHTML = journeyHtml(1) +
      '<p class="caps">PIN VERIFICATION</p>' +
      '<h2 class="hero-title">Enter 6-digit session PIN</h2>' +
      '<p class="hero-sub">Check ' + esc(state.ownerAlias) + ' for the PIN. File names stay hidden until unlocked.</p>' +
      '<form id="pinForm">' +
      '  <input class="pin-fallback" id="pinInput" name="pin" type="password" tabindex="-1">' +
      cells +
      '  <div style="display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;">' +
      '    <div>' +
      (pinError ? '<div style="color:var(--danger);font-size:12.5px;">' + esc(pinError) + '</div>' : '<div style="color:var(--ink-faint);font-size:12px;">' + rem + ' attempts remaining</div>') +
      notches +
      '    </div>' +
      '    <button class="btn btn-primary" id="pinSubmit" type="submit">Verify PIN</button>' +
      '  </div>' +
      '</form>';

    const hiddenInput = document.getElementById('pinInput');
    const cellEls = Array.from(app.querySelectorAll('.pin-cell'));
    const form = document.getElementById('pinForm');

    async function submitPin(pinVal) {
      const btn = document.getElementById('pinSubmit');
      if (!pinVal) return;
      btn.disabled = true;
      pinError = '';
      try {
        const res = await api('/api/verify-pin', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ pin: pinVal })
        });
        if (res.ok && res.data.ok) {
          showToast('PIN verified');
          await pollState(true);
        } else if (res.status === 429) {
          renderLockedOut();
        } else {
          pinError = res.data.error || 'Incorrect PIN. Try again.';
          state.remainingAttempts = res.data.remainingAttempts;
          shakePin = true;
          renderPin();
        }
      } catch (_) {
        setOnline(false, 'Disconnected');
      } finally {
        if (btn) btn.disabled = false;
      }
    }

    function syncHidden() {
      const val = cellEls.map(c => {
        const v = c.value.trim();
        c.classList.toggle('filled', v.length > 0);
        return v;
      }).join('');
      hiddenInput.value = val;
      setShieldState('idle', 14 + Math.round((val.length / 6) * 40), null, null);
      return val;
    }

    cellEls.forEach((el, idx) => {
      el.addEventListener('input', () => {
        el.value = el.value.replace(/[^0-9]/g, '').slice(-1);
        const val = syncHidden();
        if (el.value && idx < cellEls.length - 1) cellEls[idx + 1].focus();
        if (val.length === 6) submitPin(val);
      });
      el.addEventListener('keydown', (e) => {
        if (e.key === 'Backspace' && !el.value && idx > 0) cellEls[idx - 1].focus();
      });
      el.addEventListener('paste', (e) => {
        const text = (e.clipboardData || window.clipboardData).getData('text').replace(/[^0-9]/g, '');
        if (!text) return;
        e.preventDefault();
        for (let i = 0; i < cellEls.length; i++) cellEls[i].value = text[i] || '';
        const val = syncHidden();
        if (val.length === 6) submitPin(val);
      });
    });
    if (cellEls[0]) cellEls[0].focus();

    form.onsubmit = (e) => {
      e.preventDefault();
      const val = syncHidden() || hiddenInput.value.trim();
      submitPin(val);
    };
  }

  function renderApprovalPrompt() {
    lastView = 'welcome_approval';
    app.innerHTML = journeyHtml(2) +
      '<span class="chip warn"><span class="led"></span>Approval Required</span>' +
      '<h2 class="hero-title" style="margin-top:12px;">Request Access from ' + esc(state.ownerAlias) + '</h2>' +
      '<p class="hero-sub">This Private Share requires approval on ' + esc(state.ownerAlias) + ' before files unlock.</p>' +
      '<div style="margin-top:18px;"><button class="btn btn-primary" id="askApprovalBtn" type="button">Request Download Access</button></div>';
    document.getElementById('askApprovalBtn').onclick = async () => {
      await api('/api/request-access', { method: 'POST' });
      await pollState(true);
    };
  }

  function renderWaiting() {
    closePreview(); lastView = 'waiting';
    waitStartMs = Date.now();
    setShieldState('waiting', 55, 'Awaiting Sender Approval', 'Accept on ' + (state.ownerAlias || 'sender'));
    app.innerHTML = journeyHtml(2) +
      '<div style="text-align:center;padding:18px 0;">' +
      '<span class="chip warn"><span class="led"></span>Waiting for Approval</span>' +
      '<h2 class="hero-title" style="margin-top:14px;">Waiting for ' + esc(state.ownerAlias) + ' to approve</h2>' +
      '<p class="hero-sub">Accept the request on the sender device. Elapsed: <span id="waitClock" style="font-family:var(--font-mono);">00:00</span></p>' +
      '</div>';
    stopWaitClock();
    waitTimer = setInterval(() => {
      const el = document.getElementById('waitClock');
      if (!el) return;
      const sec = Math.floor((Date.now() - waitStartMs) / 1000);
      el.textContent = String(Math.floor(sec / 60)).padStart(2, '0') + ':' + String(sec % 60).padStart(2, '0');
    }, 1000);
  }

  function renderFiles(animateEntrance) {
    lastView = 'files';
    setShieldState('approved', 100, 'Shield Verified', 'Authorized for direct LAN download');
    const q = searchQuery.trim().toLowerCase();
    const visible = files.filter(f => !q || f.name.toLowerCase().includes(q) || (f.folder || '').toLowerCase().includes(q));
    const totalSize = files.reduce((a, f) => a + (f.size || 0), 0);
    const selList = files.filter(f => selected.has(f.id));
    const selBytes = selList.reduce((a, f) => a + (f.size || 0), 0);

    const rowsHtml = visible.length === 0
      ? '<p class="hero-sub" style="padding:20px 0;text-align:center;">No matching files found.</p>'
      : visible.map((f, idx) => {
          const isChecked = selected.has(f.id);
          const isDone = downloaded.has(f.id);
          const dotIdx = (f.name || '').lastIndexOf('.');
          const rawExt = (f.ext && String(f.ext).trim()) || (dotIdx > 0 ? f.name.slice(dotIdx + 1) : 'bin');
          const cleanExt = rawExt.startsWith('.') ? rawExt.slice(1) : rawExt;
          const ext = cleanExt.slice(0, 3);
          const dlUrl = BASE + '/f/' + encodeURIComponent(f.id);
          const delay = animateEntrance ? ' style="animation-delay:' + Math.min(idx * 40, 320) + 'ms"' : '';
          return '<div class="file-row ' + (animateEntrance ? 'fade-in' : '') + '"' + delay + '>' +
            '<div class="file-top">' +
              '<input class="chk" type="checkbox" data-sel="' + esc(f.id) + '" aria-label="Select ' + esc(f.name) + '" ' + (isChecked ? 'checked' : '') + '>' +
              '<div class="ftile ' + fileCat(ext) + '">' + esc(ext) + '</div>' +
              '<div class="finfo">' +
                '<div class="fname" title="' + esc(f.relativePath || f.name) + '">' + esc(midEllipsis(f.name, 34)) + '</div>' +
                '<div class="fmeta">' +
                  '<span>' + fmtSize(f.size) + '</span>' +
                  (f.folder ? '<span>' + esc(f.folder) + '</span>' : '') +
                  (isDone ? '<span style="color:var(--success);">✓ Downloaded</span>' : '') +
                '</div>' +
              '</div>' +
            '</div>' +
            '<div class="factions">' +
              (f.previewKind && f.previewKind !== 'none'
                ? '<button class="btn btn-secondary btn-sm" type="button" data-prev="' + esc(f.id) + '">Preview</button>'
                : '') +
              '<a class="btn btn-primary btn-sm" href="' + dlUrl + '" data-dl="' + esc(f.id) + '">Download</a>' +
            '</div>' +
          '</div>';
        }).join('');

    const msgHtml = state.message ? '<div class="note-banner">' + esc(state.message) + '</div>' : '';

    app.innerHTML = journeyHtml(3) +
      '<div class="files-head">' +
        '<div>' +
          '<p class="caps">READY FOR DOWNLOAD</p>' +
          '<div style="font-family:var(--font-mono);font-size:13px;color:var(--ink);">' + files.length + ' file' + (files.length === 1 ? '' : 's') + ' · ' + fmtSize(totalSize) + '</div>' +
        '</div>' +
        (files.length > 1
          ? '<button class="btn btn-primary btn-sm desktop-zip-btn" id="zipBtn" type="button">Download All (' + files.length + ' · ZIP)</button>'
          : '') +
      '</div>' +
      msgHtml +
      '<div class="toolbar">' +
        '<input class="search" aria-label="Search files or folders" id="searchBox" type="search" placeholder="Search files or folders…" value="' + esc(searchQuery) + '">' +
        (files.length > 1
          ? '<button class="btn btn-secondary btn-sm" id="toggleAllBtn" type="button">' + (selList.length === files.length ? 'Clear' : 'Select all') + '</button>'
          : '') +
      '</div>' +
      '<div class="file-list">' + rowsHtml + '</div>' +
      (selList.length > 0
        ? '<div class="sel-bar"><span style="font-family:var(--font-mono);font-size:12px;">' + selList.length + ' selected · ' + fmtSize(selBytes) + '</span><button class="btn btn-primary btn-sm" id="zipSelBtn" type="button">Download selected (ZIP)</button></div>'
        : (files.length > 1
            ? '<div class="mobile-sticky-dl"><button class="btn btn-primary" id="mobileZipBtn" type="button">Download All (' + files.length + ' · ZIP)</button></div>'
            : ''));

    const sBox = document.getElementById('searchBox');
    if (sBox) {
      sBox.oninput = (e) => {
        searchQuery = e.target.value;
        renderFiles(false);
        const nb = document.getElementById('searchBox');
        if (nb) { nb.focus(); nb.setSelectionRange(searchQuery.length, searchQuery.length); }
      };
    }
    const tBtn = document.getElementById('toggleAllBtn');
    if (tBtn) {
      tBtn.onclick = () => {
        if (selected.size === files.length) selected.clear();
        else files.forEach(f => selected.add(f.id));
        renderFiles(false);
      };
    }
    function downloadZip(ids) {
      window.location.href = BASE + '/bundle.zip?ids=' + encodeURIComponent(ids.join(','));
      ids.forEach(id => downloaded.add(id));
      showToast('Download started (' + ids.length + ' files)');
      setTimeout(() => renderFiles(false), 350);
    }
    const zBtn = document.getElementById('zipBtn');
    if (zBtn) zBtn.onclick = () => downloadZip(files.map(f => f.id));
    const mzBtn = document.getElementById('mobileZipBtn');
    if (mzBtn) mzBtn.onclick = () => downloadZip(files.map(f => f.id));
    const zsBtn = document.getElementById('zipSelBtn');
    if (zsBtn) zsBtn.onclick = () => downloadZip(selList.map(f => f.id));

    app.querySelectorAll('[data-sel]').forEach(el => {
      el.onchange = () => {
        const id = el.getAttribute('data-sel');
        if (el.checked) selected.add(id); else selected.delete(id);
        renderFiles(false);
      };
    });
    app.querySelectorAll('[data-dl]').forEach(el => {
      el.onclick = () => {
        downloaded.add(el.getAttribute('data-dl'));
        showToast('Download started');
        setTimeout(() => renderFiles(false), 350);
      };
    });
    app.querySelectorAll('[data-prev]').forEach(el => {
      el.onclick = () => {
        const f = files.find(x => x.id === el.getAttribute('data-prev'));
        if (f) openPreview(f);
      };
    });
  }

  async function openPreview(f) {
    previewTitle.textContent = f.name;
    previewDownload.href = BASE + '/f/' + encodeURIComponent(f.id);
    previewBody.innerHTML = '<p class="hero-sub">Loading preview…</p>';
    previewModal.classList.add('open');
    const url = BASE + '/preview/' + encodeURIComponent(f.id);
    if (f.previewKind === 'image') {
      previewBody.innerHTML = '<img src="' + url + '" alt="' + esc(f.name) + '">';
    } else if (f.previewKind === 'video') {
      previewBody.innerHTML = '<video controls preload="metadata" src="' + url + '"></video>';
    } else if (f.previewKind === 'audio') {
      previewBody.innerHTML = '<audio controls preload="metadata" src="' + url + '"></audio>';
    } else if (f.previewKind === 'pdf') {
      previewBody.innerHTML = '<iframe src="' + url + '" title="' + esc(f.name) + '"></iframe>';
    } else if (f.previewKind === 'text') {
      try {
        const res = await fetch(url, { credentials: 'same-origin' });
        previewBody.innerHTML = '<pre>' + esc((await res.text()).slice(0, 120000)) + '</pre>';
      } catch (_) {
        previewBody.innerHTML = '<p class="hero-sub">Unable to load text preview.</p>';
      }
    }
  }

  function closePreview() {
    previewModal.classList.remove('open');
    previewBody.innerHTML = '';
  }

  previewClose.onclick = closePreview;
  previewModal.onclick = (e) => { if (e.target === previewModal) closePreview(); };
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closePreview(); });
  reconnectBtn.onclick = () => pollState(true);

  let sse = null;
  function startPolling() {
    clearInterval(pollTimer);
    if (typeof EventSource !== 'undefined' && !sse) {
      try {
        sse = new EventSource(BASE + '/api/events');
        sse.addEventListener('state', () => pollState(true));
        sse.addEventListener('files', () => {
          showToast('Shared files updated');
          pollState(true);
        });
        sse.addEventListener('ended', () => {
          pollState(true);
          if (sse) { sse.close(); sse = null; }
        });
        sse.onerror = () => {
          if (sse && sse.readyState === EventSource.CLOSED) sse = null;
        };
      } catch (_) { sse = null; }
    }
    pollTimer = setInterval(() => pollState(false), sse ? 6000 : 2500);
  }

  pollState(true);
  startPolling();
})();
</script>
</body>
</html>''';
  }

  static String jsonEscapeJs(String s) {
    final clean = s
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('<', '\\u003c');
    return '"$clean"';
  }
}
