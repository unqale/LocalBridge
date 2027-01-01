# LocalBridge Linux x86-64

Paketler `releases/linux-x64` altında. Linux üzerinde bu klasörde terminal açıp `sha256sum -c SHA256SUMS` ile dosya bütünlüğünü kontrol edin. Paketler yerel test sürümüdür ve imzasızdır. GTK 3, glibc 2.34 veya üstü ve çalışan bir OpenGL ES sürücüsü gerekir. ARM Linux için derlenmedi.

| Sistem | Kurulum |
| --- | --- |
| Ubuntu 22.04+ veya Debian 12+ | `sudo apt install ./localbridge_3.1.0-1_amd64.deb` |
| Fedora | `sudo dnf install ./localbridge-3.1.0-1.x86_64.rpm` |
| Arch veya CachyOS | `sudo pacman -U ./localbridge-3.1.0-1-x86_64.pkg.tar.zst` |

Uygulamalar menüsünden LocalBridge'i seçin veya normal kullanıcı olarak `localbridge` çalıştırın. Paketler uygulamayı `/opt/localbridge` altına kurar. Kaldırmak için dağıtımınızın paket yöneticisinden `localbridge` paketini kaldırın.

## Windows, Android ve Linux arasında aktarım

1. Uygulamaları aynı yerel ağda açın. Android'de ilk denemede uygulamayı ön planda tutun.
2. İki tarafta da Protect Mode'u açın. Home ekranında Rescan ile cihazı bulun. Görünmüyorsa ağın istemci izolasyonunu ve güvenlik duvarını kontrol edin. Doğrudan bağlantı için erişilebilir bir yerel IP veya VPN gerekir.
3. Send Files ile küçük bir metin dosyası seçin. Alıcı cihazı ve bağlantı bilgilerini kontrol edin. Alıcıda aktarımı onaylayın.
4. History üzerinden sonucu ve hedef klasörde içeriği kontrol edin. Ters yönde de deneyin. Android varsayılan olarak İndirilenler'e aktarır.
5. Protect Mode açıkken boş bir `ornek.desktop` dosyası göndermeyi deneyin. İstek reddedilmeli.

## Linux güvenliği

Settings → Security & Privacy altında ClamAV seçeneği varsayılan olarak kapalıdır. Dağıtımınızın ClamAV paketini ve imza güncelleme aracını kurun. `/usr/bin/clamscan --version` ile kontrol edin. [ClamAV kılavuzuna](https://docs.clamav.net/manual/Usage/Scanning.html) göre imzaları güncel tutun. Tarama açıkken uygulama üzerinden alınan dosya son adına taşınmadan önce taranır. Bulgu, tarama sınırının aşılması uyarısı, hata veya iki dakikalık zaman aşımı aktarımı reddeder. QR üzerinden tarayıcıya yapılan indirmeler kapsam dışındadır. Linux'ta sistem kimliğiyle otomatik kilitleme sunulmuyor.

## Yeniden paketleme

Linux x64 üzerinde Flutter Linux derleme araçları, GTK 3 geliştirme dosyaları, Python 3 ve nFPM 2 kurulu olmalı. Üretilen paketleri daha eski dağıtımlara göndermeden önce derleme makinesindeki glibc sürümünün hedefe uyduğunu kontrol edin.

```sh
flutter pub get
flutter test test/desk_connection_test.dart
flutter build linux --release
python3 tool/package_linux.py
```
