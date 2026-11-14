<div align="center">
  <img src="assets/brand/logo.png" width="100" height="100" alt="LocalBridge logo" />  <h1>LocalBridge</h1>  <p><strong>Share files. Connect devices. Stay local.</strong></p>
  <p>Direct file sharing and device-to-device messaging for Windows and Android.</p>  <a href="https://github.com/unqale/LocalBridge/releases"><img alt="Version 3.0.6 Beta" src="https://img.shields.io/badge/Version-3.0.6%20Beta-2563EB?style=flat-square" /></a>
<a href="#download"><img alt="Windows and Android" src="https://img.shields.io/badge/Platforms-Windows%20%7C%20Android-475569?style=flat-square" /></a>
<a href="https://flutter.dev"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" /></a>
<a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/License-MIT-475569?style=flat-square" /></a>
  <br />
  <br />
  <a href="https://github.com/unqale/LocalBridge/releases"><strong>Download LocalBridge</strong></a>
· <a href="#quick-start">Quick start</a>
· <a href="#features">Features</a>
· <a href="#build-from-source">Build from source</a>
· <a href="#security--privacy">Security</a>
</div>Overview
LocalBridge connects devices on the same local network, making it easy to send files, exchange messages and share downloads with a browser. Local transfers do not require an account, cloud storage or an internet connection.

Discover nearby devices, select what to share and send it directly. With Bridge Chat, approved peers can exchange messages. With Share via Link, recipients can download files using their browser without installing LocalBridge.
[!IMPORTANT]
LocalBridge 3.0.6 Beta is a preview for Windows and Android, focused on local-network use. Internet connections remain experimental. A hosted relay, public Desk Code lookup and remote desktop control are not included. Linux desktop support is unverified, and no Linux download is available.

Features
Capability	Description
Device discovery	Discover nearby devices with live scan status and priority probing of known devices.
Direct file sharing	Transfer files between Windows and Android on the local network.
File staging	Review, add or remove files before sending them.
Bridge Chat	Exchange messages with peers after connection approval.
Share via Link	Share browser-accessible download links and locally generated QR codes.
Transfer recovery	Cancel active sends or retry unacknowledged files after a failure.
Transfer history	Search, filter and inspect sent and received transfers.
Localization	English, Turkish, Russian, German, Spanish and French.


A more deliberate transfer experience
LocalBridge gives you a chance to inspect a transfer before it begins.
- Windows: Drag files or folders directly from File Explorer, or use the native file dialog.
- Android: Select files through the native Android picker and review them in a dedicated staging bottom sheet.
- Before sending: Inspect the target device, filenames, file categories and individual sizes. Add more files, remove individual items or clear the queue.
- Image previews: Lightweight thumbnails for eligible images up to 25 MB, using ResizeImage.
- Recovery: Cancel an active send or retry after failure. Files without a delivery acknowledgement remain in the queue.
Share without installing an app
Share via Link creates a browser-accessible download link for recipients on the same network. QR codes are generated entirely on the device using qr_flutter, without sending local URLs to an external QR service.

Optional PIN protection, attempt limits, extension filters and automatic expiry give the sender additional control over a shared link.
A clearer record of your activity
Transfer history supports filename and peer searches, filters for all, sent or received items, and completed, failed or cancelled states. Open the saved file's location directly, with missing-file detection when it is no longer available.
Download
Open GitHub Releases and select LocalBridge 3.0.6 Beta. The Latest release link identifies the stable release rather than necessarily the newest beta.
Platform	Release asset
Windows · x64	LocalBridge-v3.0.6-beta-windows.zip
Android · ARM64	LocalBridge-v3.0.6-beta-android-arm64-v8a.apk
Android · ARMv7	LocalBridge-v3.0.6-beta-android-armeabi-v7a.apk
Android · x86-64	LocalBridge-v3.0.6-beta-android-x86_64.apk
Android · Universal	LocalBridge-v3.0.6-beta-android-universal.apk


Windows
Extract the ZIP archive and launch LocalBridge.exe from the extracted folder. Keep the accompanying DLLs and data directory alongside the executable.
Android
Choose the ARM64 APK if your device supports it, or use the universal APK if you are unsure which architecture you need.
[!NOTE]
Beta APKs use a debug signing certificate. Android requires matching signing certificates for an in-place update.

Quick start
1. Open LocalBridge on both devices and connect them to the same local network.
2. Select the receiving device in Devices.
3. Choose Send to stage files, or open Bridge Chat to start a conversation.
4. Review and approve the incoming transfer or connection on the receiving device, as required by its settings.
To share with a browser, open Share via Link and let the recipient open the generated link or scan its QR code from the same network.
Devices not appearing?
- Confirm that both devices are connected to the same local network.
- Check that both use the same application port (default: 53317).
- Allow LocalBridge through Windows Firewall on trusted private networks.
- Check whether the router has Wi-Fi client isolation enabled.
Platform support
Platform	Status
Windows	Beta · x64 release
Android	Beta · ARM64, ARMv7, x86-64 and universal APKs
Linux	Experimental smoke testing only · no release


The interface supports English, Turkish, Russian, German, Spanish and French. Some diagnostics and browser download text remain in English.
Security & Privacy
LocalBridge is currently designed for trusted local networks. Its connection approval and transfer validation mechanisms should not be confused with end-to-end encryption or cryptographic device authentication.
Mechanism	Current behavior
Connection consent	Incoming connections require approval. Chat also requires an approved connection.
Trusted peers	Automatic acceptance requires an approved connection. Legacy name-only trust entries must be marked again.
Transport	LAN traffic uses plain HTTP. Connection tokens do not establish cryptographic device identity.
Transfer validation	Incoming files are checked against their expected byte length and an optional FNV-1a checksum.
Browser sessions	PINs are submitted in the request body. Approval is per browser session, and active transfers count toward download slots.
Link controls	Optional PINs, attempt limits, extension filters and auto-expiry timers.


Link sharing is restricted to local network interfaces, including private IPv4 ranges (192.168.x.x, 10.x.x.x, 172.16-31.x.x) and Carrier-Grade NAT/VPN addresses (100.64-127.x.x).
[!WARNING]
Plain HTTP does not encrypt your files or messages in transit. FNV-1a is a non-cryptographic checksum, not protection against malicious tampering. Use trusted networks, avoid transferring sensitive information over untrusted connections and do not expose the local service to the public internet.

Incoming file integrity
Incoming uploads are streamed to temporary .lbpart files. LocalBridge verifies the expected byte length and optional checksum before renaming a temporary file to its final destination.

Upload sessions are associated with the sender and prevent concurrent or repeated use of the same file index. Incomplete uploads leave existing files intact and attempt to remove their temporary files.
Architecture
LocalBridge is built with Flutter and Dart, with native Windows integration for desktop window behavior and drag-and-drop.
lib/
├── main.dart                       App shell, HTTP engine, radar, pages and settings
├── localization/
│   └── extra_strings.dart          Additional localization strings
├── models/
│   └── file_staging.dart           Staging controller and file model
└── widgets/
    └── file_staging_view.dart      Desktop dialog and mobile bottom sheet

windows/runner/
└── flutter_window.cpp              Win32 frame, DPI scaling and WM_DROPFILES

android/
├── settings.gradle.kts             AGP 9.1.1 / Kotlin 2.4.10 configuration
└── app/build.gradle.kts            Release and ABI-split configuration

test/
├── widget_test.dart                Layout, radar, localization and navigation
├── desk_connection_test.dart       Connection consent, chat and file transfers
└── overhaul_quality_test.dart      Staging, upload integrity, anti-spoofing and QR
Build from source
Requirements
- Flutter SDK 3.50+ / Dart 3.13+
- A Flutter development environment configured for the target platform
Clone and validate
git clone https://github.com/unqale/LocalBridge.git
cd LocalBridge
flutter pub get
flutter analyze
flutter test
Windows release
flutter build windows --release
Android release
flutter build apk --release --split-per-abi
Local test APKs use a debug signing certificate by default. To configure a release certificate, supply these environment variables:
Environment variable	Purpose
LOCALBRIDGE_KEYSTORE	Keystore path
LOCALBRIDGE_STORE_PASSWORD	Keystore password
LOCALBRIDGE_KEY_ALIAS	Signing key alias
LOCALBRIDGE_KEY_PASSWORD	Signing key password


Use the same signing certificate as the installed app when building an in-place update. Never commit signing credentials or private keys to the repository.
Experimental Linux testing
The repository includes a manual GitHub Actions workflow named Experimental Linux smoke test. It runs Flutter analysis and tests on Ubuntu, generates a Linux desktop runner in the job workspace, builds the application and attempts a short launch under Xvfb. A launch log is published for inspection.

This workflow does not establish Linux desktop compatibility. Real desktop behavior and discovery between physical devices still require testing.
Contributing
Bug reports, feedback and pull requests are welcome through the repository's Issues and Pull Requests pages.

When reporting a problem, include the LocalBridge version, operating system, expected behavior, actual behavior and steps to reproduce it. Remove personal information, network identifiers and credentials from shared logs.

Before submitting changes, run flutter analyze and flutter test.
Credits
Developer	Role
unqale	Creator
eratis-hq	Contributor


License
LocalBridge is distributed under the MIT License. See LICENSE for the full license text.
<div align="center">
  <strong>LocalBridge</strong><br />
  <sub>Built for direct connections.</sub><br /><br />
  <a href="https://github.com/unqale/LocalBridge/releases">Releases</a>
  · <a href="https://github.com/unqale/LocalBridge/issues">Issues</a>
  · <a href="https://github.com/unqale/LocalBridge">Source code</a>
</div>
