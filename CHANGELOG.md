# Changelog

All notable changes to **LocalBridge** are documented in this file.

## [3.1.0-beta.2] - Pre-release

- Sync the visible radar sweep to display frames and preserve its position when scanning starts or stops.
- Keep the desktop transfer dialog compact and remove the theme shortcut next to the clock.
- Enable Defender scanning by default on Windows for new settings. Respect existing preferences and record the successful scanner in History.
- Reject transfers if a configured scanner fails or the Windows file changes during scanning.

- Restore the Beta 1 entry in the in-app release history.

## [3.1.0] - Beta 1 (GitHub tag v3.1.0)

### Linux and security
- Added Linux x64 packages for Ubuntu, Debian, Fedora, Arch and CachyOS.
- Tested TLS file delivery from Windows to a Debian VM.
- Added optional ClamAV scanning, Linux installer filtering and private file permissions.

### Brand Identity & Design System
- Rebuilt visual design system strictly around **Charcoal (`#0B0D14`)**, **Steel Blue (`#6E8BAF`)**, and **Slate (`#A7B6C9`)** across **Charcoal Dark**, **Slate Light**, and **AMOLED** themes.
- Replaced neon/terracotta accents with controlled metallic Steel & Slate tonal scales and functional-only status colors.
- Generated refined supersampled metallic arch-bridge app icons for Windows (`.ico` multi-resolution) and Android (`ic_launcher`, round, adaptive foreground, monochrome, and splash `launch_logo`).
- Updated Windows runner native frame brush, DWM caption/border colors, and dynamic light/dark frame syncing (`setDarkFrame`).

### Desktop & Android Experience
- Built the new **Home** command center featuring quick actions (Send Files, QR Share, Create Link, Add Device), interactive real-device radar with measured RTT signal bars, live QR spotlight, active transfers with real speed & ETA, quick security switches, recent history, and connection status.
- Unified all 9 navigation destinations (**Home**, **Devices**, **Sharing**, **QR Share**, **Global Connect**, **Global Transfer**, **Bridge Chat**, **History**, **Settings**) with shared interactive components supporting explicit hover, pressed, selected, focused, and disabled states.
- Added real-time throughput sparkline in the sidebar and live process RAM / throughput / server / security mode telemetry in the bottom status bar.
- Redesigned mobile/Android navigation around an ergonomic 5-destination bottom bar with a **More** bottom sheet instead of cramping desktop menus.

### Native QR Sharing Engine & Embedded LocalBridge Web
- Built an independent, zero-cloud QR Sharing Engine with **Quick Share**, **Secure Share** (server-verified PIN), and **Private Share** (PIN + real-time sender download approval), plus independent PIN and approval toggles.
- Upgraded session tokens to 128-bit CSPRNG hex values (`Random.secure()`), constant-time PIN verification, per-IP brute-force lockout (`HTTP 429`), live token regeneration (immediately invalidating prior links/cookies), expiry timers, download quotas, live connected receiver tracking, per-receiver access revocation, and live adding/removing of files and folders.
- Added an embedded, zero-CDN **LocalBridge Web** responsive interface supporting all 11 lifecycle states: welcome, PIN gate, file/folder listing & search, file types & sizes, safe allowlisted previews (image, text/code, audio, video, PDF — blocking inline script execution), single resumable downloads (`HTTP Range` / `206 Partial Content`), streaming multi-file `STORE` ZIP downloads, approval waiting, access denied, download completed, connection lost, and share ended/expired.

### File Transfer Engine, Security & Ergonomics
- Added full **Pause / Resume & Interrupted-Transfer Continuation** (`x-lb-resumable` / `x-lb-offset` + `/api/upload-status` + `/api/upload-cancel`) with full-file **SHA-256** re-verification before atomic file replacement.
- Added paired **TLS 1.2/1.3** (`ECDSA P-256`) transport encryption for direct peer transfers and `wss://` Bridge Chat, platform-backed secret storage (Windows DPAPI & Android Keystore AES-256-GCM), and **ZIP64 (>4 GiB)** streaming archives.
- Added collapsible desktop sidebar (`Ctrl+B`), keyboard back navigation (`Esc` / `Alt+Left` / `Ctrl+1..9` / `F5`), live title-bar clock, top-right studio notification toasts, floating live transfer dock, detailed incoming transfer approval dialog (destination path, conflict policy, quick trust toggle), custom `BridgeDropdown`, mobile horizontal swipe navigation, and adaptive maximum native refresh-rate unlock on Android.
- Updated complete 6-language translations (English, Turkish, Russian, German, Spanish, French) including localized accent color names and dark studio tooltips.

## [3.0.6 Beta] - 2026-11-14
- Pre-transfer file staging modal with Windows Explorer drag-and-drop (`WM_DROPFILES`) and Android lost-data recovery.
- Atomic `.lbpart` upload validation with byte-length and optional FNV-1a checksum checks.
- On-device offline QR generation via `qr_flutter`, searchable transfer history, Desk Code consent, and 6-language support.

## [3.0.5]
- Fixed Android scrollbar and restricted radar sweep animation to active scans.
- Enabled highest available display refresh rate at current resolution on supported Android devices.

## [3.0.0]
- Faster parallel startup, known-device-first scanning, scan speed presets, virtual/VPN adapter filtering, two-pane desktop Settings, status bar, and custom app icons.

## [2.0.0]
- Desktop two-column layout, side rail navigation, interactive radar hub, floating mobile nav bar, and transfer history filters.

## [1.0.0 - 1.4.0]
- Initial cross-platform local network discovery, direct HTTP transfers, browser link sharing with optional PIN, trusted devices, history, and multi-language support.
