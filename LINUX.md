# LocalBridge for Linux (x86-64)

## Install LocalBridge

Download the package for your distribution and `SHA256SUMS.txt` from the [v3.1.0-beta.2 pre-release](https://github.com/unqale/LocalBridge/releases/tag/v3.1.0-beta.2). Linux package revision 2 corresponds to Beta 2. These unsigned preview builds require GTK 3, glibc 2.34 or later, and a working OpenGL ES driver. There is no ARM Linux build for this release.

Open a terminal in the download directory and run `sha256sum --check --ignore-missing SHA256SUMS.txt`. Confirm that your package is listed as `OK` before running the matching installation command.

| Distribution | Installation command |
| --- | --- |
| Ubuntu 22.04+ or Debian 12+ | `sudo apt install ./localbridge_3.1.0-2_amd64.deb` |
| Fedora | `sudo dnf install ./localbridge-3.1.0-2.x86_64.rpm` |
| Arch Linux or CachyOS | `sudo pacman -U ./localbridge-3.1.0-2-x86_64.pkg.tar.zst` |

Open **LocalBridge** from the applications menu or run `localbridge` as your regular user. The application is installed in `/opt/localbridge`. To uninstall it, remove the `localbridge` package with your distribution's package manager.

## Transfer files between Windows, Android and Linux

1. Connect both devices to the same local network and open LocalBridge. On Android, keep the app in the foreground during your first transfer.
2. Enable **Protect Mode** on both devices. On **Home**, select **Rescan**. If the other device does not appear, check your firewall and your router's client isolation settings. A direct connection requires a reachable local IP address or VPN route.
3. Select **Send Files** and choose a small text file. Verify the destination device and connection details, then approve the transfer on the receiving device.
4. Check **History** and open the received file to verify its contents. Android saves received files to Downloads by default. Try sending a file in the opposite direction as well.
5. To test filename filtering, try sending an empty file named `example.desktop`. With Protect Mode enabled, the receiver should reject the request.

## Linux security

ClamAV scanning is off by default. Install your distribution's ClamAV package and signature updater. Run `/usr/bin/clamscan --version` to check the installation and follow the [ClamAV documentation](https://docs.clamav.net/manual/Usage/Scanning.html) to keep signatures up to date.

Enable **ClamAV** under **Settings → Security & Privacy**. LocalBridge scans incoming app transfers before renaming the temporary file to its final name. It rejects the transfer if ClamAV detects a threat, reports a scan limit violation, encounters an error or times out after two minutes.

Browser downloads through QR links are outside the scope of this scan. Auto Lock with system authentication is unavailable on Linux.

## Build and package from source

On Linux x86-64, install the Flutter Linux build tools, GTK 3 development files, Python 3 and nFPM 2. Before distributing packages to older systems, check that the build's glibc requirements are compatible with the target distribution.

```sh
flutter pub get
flutter test test/desk_connection_test.dart
flutter build linux --release
python3 tool/package_linux.py
```

The packaging script writes the packages and a local checksum file to `releases/linux-x64/`. To verify these local builds, run `sha256sum -c SHA256SUMS` in that directory.
