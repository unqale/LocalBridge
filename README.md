<div align="center">

<img src="assets/brand/logo.png" width="100" height="100" alt="LocalBridge Logo" />

# LocalBridge

**Share files. Connect devices. Stay local.**

Direct file sharing and device-to-device messaging for Windows and Android.

[![Version](https://img.shields.io/badge/Version-3.0.6%20Beta-2563EB?style=flat-square)](https://github.com/unqale/LocalBridge/releases)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%20%7C%20Android-475569?style=flat-square)](#download)
[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-475569?style=flat-square)](LICENSE)

[**Download LocalBridge**](https://github.com/unqale/LocalBridge/releases) · [Features](#features) · [Quick Start](#quick-start) · [Build](#build-from-source) · [Security](#security--privacy)

</div>

---

## Overview

**LocalBridge** is an open-source application that connects devices directly over a local network.

Transfer files, discover nearby devices, exchange messages and share downloads through a browser — without requiring an account, cloud storage or an internet connection for local operations.

Built with Flutter and native platform integrations, LocalBridge aims to deliver a consistent experience across Windows and Android.

> [!IMPORTANT]
> **LocalBridge 3.0.6 Beta** is a preview release focused on local-network connectivity. Internet connections remain experimental. Hosted relay services, public Desk Code lookup and remote desktop control are not currently included.

## Features

| Capability | Description |
| :--- | :--- |
| Device Discovery | Discover nearby devices with live network scanning. |
| Direct File Sharing | Transfer files directly between Windows and Android. |
| File Staging | Review and manage files before sending. |
| Bridge Chat | Exchange messages with approved peers. |
| Share via Link | Share files through browser-accessible links. |
| Offline QR Codes | Generate QR codes locally without external services. |
| Transfer Recovery | Cancel active transfers or retry failed files. |
| Transfer History | Search, filter and inspect previous transfers. |
| Trusted Devices | Manage approved connections and trusted peers. |
| Localization | Available in six languages. |

### Device Discovery

Discover compatible devices connected to the same local network.

- Live network scan status.
- Priority probing of known devices.
- Compact network controls.
- Device-specific actions.
- Windows and Android interoperability.

### File Transfer

LocalBridge provides a dedicated file staging experience before a transfer begins.

**Windows**

- Native file selection.
- Drag and drop directly from File Explorer.
- File and folder staging.
- Native Windows integration through `WM_DROPFILES`.

**Android**

- Native Android system file picker.
- Dedicated file staging bottom sheet.
- Responsive mobile interface.

**Transfer controls**

- Review the destination device.
- Inspect filenames and individual file sizes.
- Add or remove files from the queue.
- Preview supported images up to 25 MB.
- Cancel active transfers.
- Retry files that have not been acknowledged.

### Bridge Chat

Exchange messages directly with approved devices on your local network.

Chat requires an approved connection. Messages are transmitted over the existing local-network transport.

### Share via Link

Share files with someone who does not have LocalBridge installed.

Recipients can access shared files using their browser while connected to the same network.

Supported controls:

- Optional PIN protection.
- Download approval.
- Download limits.
- File extension filters.
- Automatic link expiration.
- Offline QR code generation.

QR codes are generated locally using `qr_flutter`. Local network URLs are not sent to external QR services.

### Transfer History

Keep track of previous transfers through a searchable history interface.

| Filter | Description |
| :--- | :--- |
| All | Display all recorded transfers. |
| Sent | Display outgoing transfers. |
| Received | Display incoming transfers. |
| Completed | Inspect successful transfers. |
| Failed | Inspect unsuccessful transfers. |
| Cancelled | Inspect cancelled transfers. |

Search by filename or device name and open the saved file location directly.

## Download

Download LocalBridge from the official [GitHub Releases](https://github.com/unqale/LocalBridge/releases) page.

### Version 3.0.6 Beta

| Platform | Architecture | Package |
| :--- | :--- | :--- |
| Windows | x64 | `LocalBridge-v3.0.6-beta-windows.zip` |
| Android | ARM64 | `LocalBridge-v3.0.6-beta-android-arm64-v8a.apk` |
| Android | ARMv7 | `LocalBridge-v3.0.6-beta-android-armeabi-v7a.apk` |
| Android | x86-64 | `LocalBridge-v3.0.6-beta-android-x86_64.apk` |
| Android | Universal | `LocalBridge-v3.0.6-beta-android-universal.apk` |

### Windows Installation

1. Download the Windows ZIP package.
2. Extract the archive.
3. Open the extracted directory.
4. Launch `LocalBridge.exe`.

Keep the accompanying DLL files and `data` directory alongside the executable.

### Android Installation

Download the APK matching your device architecture.

For compatible modern Android devices, select ARM64. If you are unsure, use the universal APK.

> [!NOTE]
> Beta APKs use a debug signing certificate. Android requires matching signing certificates for in-place application updates.

## Quick Start

1. Launch LocalBridge on both devices.
2. Connect both devices to the same local network.
3. Open the **Devices** section.
4. Select the destination device.
5. Choose **Send** or **Bridge Chat**.
6. Review and approve the incoming request on the receiving device.

For browser-based sharing, open **Share via Link** and provide the generated link or QR code to the recipient.

### Troubleshooting

If nearby devices are not appearing:

- Verify that both devices use the same local network.
- Confirm that both applications use the same port.
- The default LocalBridge port is `53317`.
- Allow LocalBridge through Windows Firewall on trusted private networks.
- Check whether your router uses Wi-Fi client isolation.

## Platform Support

| Platform | Status |
| :--- | :--- |
| Windows | Beta |
| Android | Beta |
| Linux | Experimental smoke testing |

Linux desktop compatibility has not been verified. No official Linux download is currently available.

## Localization

LocalBridge currently supports six languages.

| Language | Availability |
| :--- | :--- |
| English | Supported |
| Turkish | Supported |
| Russian | Supported |
| German | Supported |
| Spanish | Supported |
| French | Supported |

Some diagnostic messages and browser download text remain in English.

## Architecture

LocalBridge uses Flutter and Dart alongside native Windows and Android platform integrations.

```text
LocalBridge/
│
├── assets/
│   └── brand/
│       └── logo.png
│
├── lib/
│   ├── main.dart
│   │
│   ├── localization/
│   │   └── extra_strings.dart
│   │
│   ├── models/
│   │   └── file_staging.dart
│   │
│   └── widgets/
│       └── file_staging_view.dart
│
├── windows/
│   └── runner/
│       └── flutter_window.cpp
│
├── android/
│   ├── settings.gradle.kts
│   └── app/
│       └── build.gradle.kts
│
└── test/
    ├── widget_test.dart
    ├── desk_connection_test.dart
    └── overhaul_quality_test.dart
```

### Technology Stack

| Technology | Purpose |
| :--- | :--- |
| Flutter | Cross-platform application framework. |
| Dart | Application logic and transfer engine. |
| C++ / Win32 | Native Windows integration. |
| Gradle | Android build configuration. |
| GitHub Actions | Automated build and test workflows. |
| qr_flutter | Offline QR code generation. |

## Security & Privacy

LocalBridge is designed for trusted local networks.

| Mechanism | Implementation |
| :--- | :--- |
| Connection Approval | Explicit approval for incoming connections. |
| Trusted Devices | Automatic acceptance requires an approved connection. |
| Transfer Validation | Expected byte length and optional checksum verification. |
| Browser Sessions | Session-based approval and download controls. |
| Link Protection | Optional PIN protection and attempt limits. |
| Link Expiration | Configurable automatic expiration. |
| Transport | Plain HTTP over the local network. |

> [!WARNING]
> LocalBridge currently uses plain HTTP for LAN communication. Files and messages are not end-to-end encrypted. Connection tokens do not provide cryptographic device identity. Use trusted networks and do not expose LocalBridge directly to the public internet.

### Incoming File Integrity

Incoming uploads are initially written to temporary `.lbpart` files.

Before completing a transfer, LocalBridge:

1. Verifies the expected file size.
2. Validates the optional FNV-1a checksum.
3. Renames the temporary file to its final destination.

Upload sessions are associated with the sender and prevent concurrent or repeated use of the same file index.

Incomplete transfers leave existing files intact and attempt to remove their temporary files.

FNV-1a is a non-cryptographic checksum and does not provide protection against malicious tampering.

## Build from Source

### Requirements

- Flutter SDK 3.50+
- Dart SDK 3.13+
- A configured Flutter development environment.
- Platform-specific Windows or Android build tools.

### Clone Repository

```bash
git clone https://github.com/unqale/LocalBridge.git
cd LocalBridge
```

### Install Dependencies

```bash
flutter pub get
```

### Analyze and Test

```bash
flutter analyze
flutter test
```

### Build for Windows

```bash
flutter build windows --release
```

### Build for Android

```bash
flutter build apk --release --split-per-abi
```

### Android Signing

To configure a release signing certificate, provide the following environment variables.

| Variable | Description |
| :--- | :--- |
| `LOCALBRIDGE_KEYSTORE` | Keystore path |
| `LOCALBRIDGE_STORE_PASSWORD` | Keystore password |
| `LOCALBRIDGE_KEY_ALIAS` | Signing key alias |
| `LOCALBRIDGE_KEY_PASSWORD` | Signing key password |

Never commit signing credentials or private keys to the repository.

## Experimental Linux Testing

The repository includes a manual GitHub Actions workflow named **Experimental Linux smoke test**.

The workflow:

- Runs Flutter static analysis.
- Executes automated tests.
- Generates a Linux desktop runner.
- Builds the application on Ubuntu.
- Attempts a short application launch using Xvfb.
- Publishes diagnostic launch logs.

This workflow does not establish full Linux compatibility. Additional testing on physical devices is required.

## Contributing

Contributions, bug reports and suggestions are welcome.

Before submitting changes, run:

```bash
flutter analyze
flutter test
```

When reporting an issue, include:

- LocalBridge version.
- Operating system.
- Expected behavior.
- Actual behavior.
- Steps to reproduce.

Remove personal information and credentials from diagnostic logs before sharing.

[Report an Issue](https://github.com/unqale/LocalBridge/issues) · [Submit a Pull Request](https://github.com/unqale/LocalBridge/pulls)

## Development Team

<table>
  <tr>
    <td align="center" width="180">
      <a href="https://github.com/unqale">
        <img src="https://github.com/unqale.png" width="80" alt="unqale" />
        <br />
        <strong>unqale</strong>
      </a>
      <br />
      <sub>Creator</sub>
    </td>
    <td align="center" width="180">
      <a href="https://github.com/eratis-hq">
        <img src="https://github.com/eratis-hq.png" width="80" alt="eratis-hq" />
        <br />
        <strong>eratis-hq</strong>
      </a>
      <br />
      <sub>Contributor</sub>
    </td>
  </tr>
</table>

## License

LocalBridge is open-source software distributed under the **MIT License**.

See [LICENSE](LICENSE) for the complete license terms.

---

<div align="center">

<img src="assets/brand/logo.png" width="40" alt="LocalBridge" />

**LocalBridge**

*Built for direct connections.*

[Releases](https://github.com/unqale/LocalBridge/releases) · [Issues](https://github.com/unqale/LocalBridge/issues) · [Source Code](https://github.com/unqale/LocalBridge)

</div>
