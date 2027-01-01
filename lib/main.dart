import 'core/defender.dart';
import 'ui/shell/auto_lock.dart';
import 'theme/studio.dart';
import 'theme/designer.dart';
import 'ui/shell/wheel.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;

import 'package:android_file_picker/android_file_picker.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/platform_bridge.dart';
import 'core/security.dart';
import 'core/transfer_queue.dart';
import 'localization/extra_strings.dart';
import 'localization/v310_strings.dart';
import 'models/file_staging.dart';
import 'models/transfer_models.dart';
import 'pages/devices_studio_page.dart';
import 'pages/home_dashboard_page.dart';
import 'pages/qr_share_page.dart';
import 'pages/sharing_hub_page.dart';
import 'pages/transfer_studio_page.dart';
import 'theme/editorial_theme.dart';
import 'ui/dialogs/lb_dialogs.dart';
import 'ui/kit/lb_kit.dart';
import 'ui/shell/lb_backdrop.dart';
import 'ui/shell/lb_sidebar.dart';
import 'ui/shell/lb_status_bar.dart';
import 'ui/shell/lb_title_bar.dart';
import 'web/localbridge_web_ui.dart';
import 'web/streaming_zip.dart';
import 'widgets/bridge_components.dart';
import 'widgets/file_staging_view.dart';

export 'core/platform_bridge.dart';
export 'core/security.dart';
export 'core/transfer_queue.dart';
export 'localization/v310_strings.dart';
export 'models/file_staging.dart';
export 'models/transfer_models.dart';
export 'pages/devices_studio_page.dart';
export 'pages/home_dashboard_page.dart';
export 'pages/qr_share_page.dart';
export 'pages/sharing_hub_page.dart';
export 'pages/transfer_studio_page.dart';
export 'theme/editorial_theme.dart';
export 'ui/foundation/lb_glyphs.dart';
export 'web/localbridge_web_ui.dart';
export 'web/streaming_zip.dart';
export 'widgets/bridge_components.dart';
export 'widgets/file_staging_view.dart';

part 'pages/span_secondary_pages.dart';

const int kDefaultPort = 53317;
const String kAppId = 'localbridge';
const String kAppName = 'LocalBridge';
const String kVersion = '3.1.0-beta.2';
const String kVersionBadge = '3.1.0-beta.2';

/// Compile-time Demo Mode flag (`--dart-define=LB_DEMO=true`, debug/profile ONLY, §19).
/// Excluded from release builds via `if (!kReleaseMode && kLbDemoMode)`.
const bool kLbDemoMode = bool.fromEnvironment('LB_DEMO', defaultValue: false);

Future<void> _writeJsonAtomically(File target, String json) async {
  final temporary = File(
    '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    await temporary.writeAsString(json, flush: true);
    try {
      await temporary.rename(target.path);
    } on FileSystemException {
      if (Platform.isWindows) {
        if (await target.exists()) {
          await target.delete();
        }
        await temporary.rename(target.path);
      } else {
        rethrow;
      }
    }
  } finally {
    try {
      if (await temporary.exists()) await temporary.delete();
    } catch (_) {}
  }
}

/// Brand colors anchored strictly to Charcoal (#0B0D14), Steel Blue (#6E8BAF), and Slate (#A7B6C9).
const Color kBrand1 = BridgeBrandColors.steelBlue;
const Color kBrand2 = BridgeBrandColors.slate;
const Color kBrand3 = BridgeBrandColors.steelBlueDeep;

/// Phone / small-window layout: one column that never gets wider than this.
const double kMaxContentWidth = 600;

/// From this window width on, the bottom bar is replaced by a side menu.
const double kWideBreakpoint = 900;

/// Widest the content area gets on huge monitors.
const double kMaxWideWidth = 2200;

/// Pages switch to two columns when their own area is at least this wide.
const double kTwoColWidth = 700;

class ChangelogItem {
  final String version;
  final Map<AppLang, String> titles;
  final Map<AppLang, List<String>> details;
  const ChangelogItem(this.version, this.titles, this.details);

  String title(AppLang l) => titles[l] ?? titles[AppLang.english] ?? '';
  List<String> lines(AppLang l) =>
      details[l] ?? details[AppLang.english] ?? const <String>[];
}

const List<ChangelogItem> kChangelog = [
  ChangelogItem(
    kVersion,
    {
      AppLang.english: 'Radar, transfers and Defender',
      AppLang.turkish: 'Radar, aktarım ve Defender',
      AppLang.russian: 'Радар, передача и Defender',
      AppLang.german: 'Radar, Übertragung und Defender',
      AppLang.spanish: 'Radar, transferencias y Defender',
      AppLang.french: 'Radar, transferts et Defender',
    },
    {
      AppLang.english: [
        'The radar moves smoothly between scans. The transfer window stays compact. Theme controls are in Settings.',
        'Windows enables Defender for new installations. History shows successful scans. Failed scans block the transfer.',
      ],
      AppLang.turkish: [
        'Radar taramalar arasında da akıcı. Aktarım penceresi küçültüldü. Temayı Ayarlar bölümünden değiştirebilirsin.',
        'Yeni Windows kurulumlarında Defender açık. Başarılı taramalar geçmişte görünür. Tarama başarısız olursa aktarım engellenir.',
      ],
      AppLang.russian: [
        'Радар движется плавно между поисками. Окно передачи стало компактнее. Выбор темы доступен в настройках.',
        'В новых установках Windows включён Defender. Успешные проверки видны в истории. Ошибка проверки блокирует передачу.',
      ],
      AppLang.german: [
        'Das Radar läuft zwischen Suchvorgängen flüssig. Der Transferdialog ist kompakter. Designs sind in den Einstellungen verfügbar.',
        'Bei Neuinstallationen unter Windows ist Defender aktiv. Erfolgreiche Prüfungen erscheinen im Verlauf. Fehler blockieren die Übertragung.',
      ],
      AppLang.spanish: [
        'El radar fluye entre búsquedas. La ventana de transferencia es más compacta. Los temas están en Ajustes.',
        'Defender está activo en instalaciones nuevas de Windows. El historial muestra análisis correctos. Si el análisis falla, se bloquea la transferencia.',
      ],
      AppLang.french: [
        'Le radar reste fluide entre les recherches. La fenêtre de transfert est plus compacte. Les thèmes restent dans les paramètres.',
        'Defender est actif sur les nouvelles installations Windows. Les analyses réussies figurent dans l’historique. Un échec bloque le transfert.',
      ],
    },
  ),
  ChangelogItem(
    '3.1.0-beta.1',
    {
      AppLang.english: 'v3.1.0-beta.1 — Brand Refresh, Native QR Engine & LocalBridge Web',
      AppLang.turkish: 'v3.1.0-beta.1 — Yeni Tasarım Sistemi, Bağımsız QR Motoru ve LocalBridge Web',
      AppLang.russian: 'v3.1.0-beta.1 — Обновлённый дизайн, QR-движок и LocalBridge Web',
      AppLang.german: 'v3.1.0-beta.1 — Neues Designsystem, Native QR-Engine & LocalBridge Web',
      AppLang.spanish: 'v3.1.0-beta.1 — Nuevo diseño, motor QR nativo y LocalBridge Web',
      AppLang.french: 'v3.1.0-beta.1 — Nouvelle identité, moteur QR natif et LocalBridge Web',
    },
    {
      AppLang.english: [
        'Linux packages with optional ClamAV scanning.',
        'Unified Charcoal (#0B0D14), Steel Blue (#6E8BAF), and Slate (#A7B6C9) design system across Dark, Light, and AMOLED themes with refined metallic bridge icons.',
        'New Home dashboard with quick actions, interactive real-device radar, live transfer throughput graph, active transfers with real speed & ETA, quick security controls, and connection status.',
        'Native QR Sharing Engine with Quick Share, Secure Share (server-verified PIN), and Private Share (PIN + real-time download approval), expiry timers, live receiver management, and token regeneration.',
        'Self-contained offline LocalBridge Web interface with safe media/text previews, resumable HTTP Range downloads, and streaming multi-file ZIP downloads with zero external CDN dependencies.',
        'Improved transfer engine with concurrent transfer tracking, disk-full detection, recursive folder staging, device deduplication, and measured RTT signal indicators.',
      ],
      AppLang.turkish: [
        'Linux paketleri ve isteğe bağlı ClamAV taraması eklendi.',
        'Charcoal (#0B0D14), Steel Blue (#6E8BAF) ve Slate (#A7B6C9) paletiyle Koyu, Açık ve AMOLED temalarında ortak tasarım sistemi ve yenilenen metalik köprü ikonları.',
        'Hızlı eylemler, gerçek cihaz radarı, canlı aktarım hızı grafiği, hız ve kalan süreli aktif aktarımlar, hızlı güvenlik ayarları ve bağlantı durumu içeren yeni Ana Ekran.',
        'Hızlı, Güvenli (sunucu taraflı PIN) ve Özel (PIN + anlık indirme onayı) modları, süre sınırı, bağlı alıcı yönetimi ve oturum yenileme destekli bağımsız QR Paylaşım motoru.',
        'Harici CDN gerektirmeyen gömülü LocalBridge Web arayüzü: güvenli önizleme, HTTP Range ile devam ettirilebilir indirme ve çoklu dosyalar için akışlı ZIP indirme.',
        'Eş zamanlı aktarım takibi, yetersiz depolama algılama, klasör paylaşımı, tekrarlanan cihazları önleme ve gerçek gecikme ölçümüyle sinyal göstergeleri.',
      ],
      AppLang.russian: [
        'Пакеты Linux с поддержкой проверки ClamAV.',
        'Единая система дизайна Charcoal (#0B0D14), Steel Blue (#6E8BAF) и Slate (#A7B6C9) для тёмной, светлой и AMOLED тем с обновлёнными иконками моста.',
        'Новый главный экран с быстрыми действиями, интерактивным радаром реальных устройств, графиком скорости передачи и активными передачами с расчётом ETA.',
        'Независимый QR-движок: Quick, Secure (PIN) и Private (PIN + одобрение загрузок), таймер, список подключённых браузеров и обновление QR-токена.',
        'Встроенный офлайн-интерфейс LocalBridge Web с безопасным предпросмотром, поддержкой HTTP Range и потоковой ZIP-выгрузкой нескольких файлов.',
      ],
      AppLang.german: [
        'Linux-Pakete mit optionaler ClamAV-Prüfung.',
        'Einheitliches Designsystem in Charcoal (#0B0D14), Steel Blue (#6E8BAF) und Slate (#A7B6C9) für Dunkel-, Hell- und AMOLED-Modus mit neuen App-Icons.',
        'Neues Start-Dashboard mit Schnellaktionen, interaktivem Echtgeräte-Radar, Live-Durchsatzgrafik und aktiven Übertragungen inkl. Geschwindigkeit & ETA.',
        'Native QR-Freigabe-Engine mit Quick, Secure (PIN) und Private (PIN + Freigabe), Ablaufzeit, Empfängerliste und QR-Erneuerung.',
        'Autarke LocalBridge Web-Oberfläche ohne CDN mit sicherer Vorschau, fortsetzbaren HTTP-Range-Downloads und gestreamtem ZIP-Download.',
      ],
      AppLang.spanish: [
        'Paquetes para Linux con análisis opcional de ClamAV.',
        'Sistema de diseño unificado Charcoal (#0B0D14), Steel Blue (#6E8BAF) y Slate (#A7B6C9) en temas Oscuro, Claro y AMOLED con nuevos iconos.',
        'Nueva pantalla de Inicio con acciones rápidas, radar interactivo real, gráfico de velocidad en vivo y transferencias activas con velocidad y tiempo restante.',
        'Motor nativo de Compartir QR con modos Quick, Secure (PIN) y Private (PIN + aprobación en tiempo real), temporizador y gestión de receptores.',
        'Interfaz web local sin dependencias externas con vista previa segura, descargas reanudables HTTP Range y descarga múltiple ZIP en flujo.',
      ],
      AppLang.french: [
        'Paquets Linux avec analyse ClamAV facultative.',
        'Système de design unifié Charcoal (#0B0D14), Steel Blue (#6E8BAF) et Slate (#A7B6C9) pour les thèmes Sombre, Clair et AMOLED avec de nouvelles icônes.',
        'Nouvel écran Accueil avec actions rapides, radar interactif d’appareils réels, graphique de débit réel et transferts actifs avec vitesse et temps restant.',
        'Moteur QR natif avec modes Quick, Secure (PIN) et Private (PIN + approbation en temps réel), expiration, suivi des récepteurs et renouvellement QR.',
        'Interface LocalBridge Web hors ligne sans CDN avec aperçu sécurisé, reprises HTTP Range et téléchargement ZIP multi-fichiers en streaming.',
      ],
    },
  ),
  ChangelogItem(
    '3.0.6 Beta',
    {
      AppLang.english: 'Better file transfers and local sharing',
      AppLang.turkish: 'Dosya aktarımı ve yerel paylaşım iyileştirmeleri',
      AppLang.russian: 'Улучшения передачи файлов и локального обмена',
      AppLang.german: 'Dateiübertragung und lokales Teilen verbessert',
      AppLang.spanish: 'Mejoras en la transferencia y el uso compartido local',
      AppLang.french: 'Transferts de fichiers et partage local améliorés',
    },
    {
      AppLang.english: [
        'Choose a nearby device from the radar, or right-click its card to open chat, send files or remove it.',
        'Connect on the same network using Desk Code. The other device accepts the request before a chat can start.',
        'Review the recipient, file names, sizes and image previews before sending. Add or remove individual files.',
        'Drag files and folders in from Windows Explorer. On Android, review files in a bottom sheet and recover a selection if Android interrupts the picker.',
        'Cancel an active send. If a batch is interrupted, retry the files whose delivery has not been acknowledged.',
        'Incoming files are written to a temporary file first. The receiver checks the byte count before saving them under their final name.',
        'Share with a browser using a QR code generated on the device. PIN approval is per browser and active downloads count towards the limit.',
        'Search transfer history by file or device name and open the folder of a saved file.',
        'The Windows sidebar shows nearby devices, sent and received files, and downloads during an active link share.',
        'Unopened tabs are loaded on demand, and hidden tabs pause their animations. German, Spanish and French are available alongside English, Turkish and Russian.',
      ],
      AppLang.turkish: [
        'Radardan yakındaki cihazı seç. Cihaz kartına sağ tıklayarak sohbet aç, dosya gönder veya cihazı kaldır.',
        'Aynı ağda Desk Code ile bağlan. Sohbet başlamadan önce karşı cihaz bağlantı isteğini onaylar.',
        'Göndermeden önce alıcıyı, dosya adlarını, boyutları ve görsel önizlemelerini kontrol et. Listeye tek tek dosya ekleyebilir veya çıkarabilirsin.',
        'Windows’ta Explorer’dan dosya ve klasör sürükle. Android’de dosyaları alt panelde incele ve sistem dosya seçicisini kesintiye uğratırsa seçimi geri al.',
        'Süren gönderimi iptal et. Toplu gönderim yarıda kalırsa teslimi onaylanmamış dosyaları yeniden gönder.',
        'Gelen dosyalar önce geçici bir dosyaya yazılır. Alıcı, dosyayı son adıyla kaydetmeden önce bayt sayısını doğrular.',
        'Tarayıcı paylaşımı için QR kodu cihazda üretilir. PIN onayı tarayıcı oturumuna aittir ve devam eden indirmeler kotaya dahil edilir.',
        'Geçmişte dosya veya cihaz adıyla ara ve kaydedilmiş dosyanın klasörünü aç.',
        'Windows sol menüsünde yakındaki cihazları, gönderilen ve alınan dosya sayılarını ve paylaşım sırasında indirme sayısını gör.',
        'Sekmeler ilk açıldığında yüklenir ve görünmeyen sekmelerin animasyonları durur. İngilizce, Türkçe ve Rusçaya Almanca, İspanyolca ve Fransızca eklendi.',
      ],
      AppLang.russian: [
        'Выберите ближайшее устройство на радаре или откройте контекстное меню карточки для чата, отправки файлов или удаления.',
        'Подключайтесь по Desk Code в одной сети. Другое устройство должно принять запрос перед началом чата.',
        'Проверьте получателя, имена и размеры файлов и миниатюры изображений. Добавляйте и удаляйте файлы перед отправкой.',
        'Перетаскивайте файлы и папки из Проводника Windows. На Android используйте нижнюю панель и восстанавливайте выбор после прерывания системного диалога.',
        'Отменяйте отправку и повторяйте передачу файлов, доставка которых не была подтверждена.',
        'Полученные данные сначала сохраняются во временный файл. Перед сохранением под итоговым именем проверяется размер.',
        'QR-код создаётся на устройстве. Допуск по PIN действует в рамках сеанса браузера, а текущие загрузки учитываются в лимите.',
        'Ищите в истории по имени файла или устройства и открывайте папку сохранённого файла.',
        'В боковом меню Windows видны ближайшие устройства, счётчики отправленных и полученных файлов и число загрузок по активной ссылке.',
        'Вкладки загружаются при первом открытии. Анимации скрытых вкладок приостанавливаются. Добавлены немецкий, испанский и французский языки.',
      ],
      AppLang.german: [
        'Wähle ein Gerät im Radar oder öffne per Rechtsklick Chat, Dateiübertragung oder Entfernen.',
        'Verbinde Geräte im selben Netz per Desk Code. Das andere Gerät muss die Anfrage annehmen.',
        'Prüfe Empfänger, Dateinamen, Größen und Bildvorschauen. Dateien lassen sich vor dem Senden hinzufügen oder entfernen.',
        'Ziehe Dateien und Ordner aus dem Windows-Explorer in die App. Android zeigt die Auswahl unten an und kann eine unterbrochene Auswahl wiederherstellen.',
        'Brich eine Übertragung ab und sende Dateien ohne Zustellbestätigung bei Bedarf erneut.',
        'Empfangene Dateien werden zunächst temporär gespeichert. Vor dem Umbenennen wird die Bytezahl geprüft.',
        'Der QR-Code wird lokal erzeugt. Die PIN-Freigabe gilt pro Browsersitzung, laufende Downloads zählen zum Limit.',
        'Durchsuche den Verlauf nach Datei oder Gerät und öffne den Speicherordner.',
        'Die Windows-Seitenleiste zeigt Geräte, gesendete und empfangene Dateien sowie Downloads einer aktiven Freigabe.',
        'Ansichten laden beim ersten Öffnen. Verborgene Ansichten pausieren ihre Animationen. Deutsch, Spanisch und Französisch wurden ergänzt.',
      ],
      AppLang.spanish: [
        'Elige un dispositivo en el radar o abre su menú contextual para chatear, enviar archivos o quitarlo.',
        'Conéctate por Desk Code en la misma red. El otro dispositivo debe aceptar la solicitud.',
        'Revisa el destinatario, los nombres, tamaños y vistas previas. Añade o quita archivos antes de enviar.',
        'Arrastra archivos y carpetas desde el Explorador de Windows. En Android revisa la selección en un panel inferior y recupera una selección interrumpida.',
        'Cancela una transferencia y vuelve a enviar los archivos cuya entrega siga pendiente de confirmación.',
        'Los archivos entrantes se guardan de forma temporal. El receptor verifica el número de bytes antes de asignar el nombre final.',
        'El código QR se genera en el dispositivo. La aprobación con PIN es por sesión del navegador y las descargas activas cuentan para el límite.',
        'Busca por archivo o dispositivo en el historial y abre la carpeta de un archivo guardado.',
        'La barra lateral de Windows muestra dispositivos cercanos, archivos enviados y recibidos y descargas del enlace activo.',
        'Las pestañas cargan al abrirse y las ocultas pausan sus animaciones. Se añadieron alemán, español y francés.',
      ],
      AppLang.french: [
        'Sélectionnez un appareil dans le radar ou utilisez son menu contextuel pour discuter, envoyer des fichiers ou le retirer.',
        'Connectez-vous avec un Desk Code sur le même réseau. L’autre appareil doit accepter la demande.',
        'Vérifiez le destinataire, les noms, tailles et aperçus. Ajoutez ou retirez des fichiers avant l’envoi.',
        'Glissez-déposez fichiers et dossiers depuis l’Explorateur Windows. Sur Android, vérifiez la sélection dans un panneau inférieur et récupérez une sélection interrompue.',
        'Annulez un envoi et reprenez avec les fichiers dont la réception reste à confirmer.',
        'Les fichiers entrants sont enregistrés temporairement. Le nombre d’octets est vérifié avant de leur attribuer leur nom final.',
        'Le QR code est généré sur l’appareil. Le PIN autorise une session de navigateur et les téléchargements en cours comptent dans le quota.',
        'Recherchez un fichier ou un appareil dans l’historique et ouvrez le dossier d’un fichier enregistré.',
        'La barre latérale Windows affiche les appareils, les fichiers envoyés et reçus et les téléchargements du lien actif.',
        'Les onglets se chargent à leur première ouverture et suspendent leurs animations lorsqu’ils sont masqués. L’allemand, l’espagnol et le français ont été ajoutés.',
      ],
    },
  ),
  ChangelogItem(
    '3.0.5',
    {
      AppLang.english: 'Android scrolling and display refresh',
      AppLang.turkish: 'Android kaydırma ve ekran yenileme',
      AppLang.russian: 'Прокрутка и частота обновления на Android',
      AppLang.german: 'Scrollleiste und Bildwiederholrate unter Android',
      AppLang.spanish: 'Desplazamiento y frecuencia de pantalla en Android',
      AppLang.french: 'Défilement et fréquence de l’écran sur Android',
    },
    {
      AppLang.english: [
        'Fixed the Android scrollbar and limited radar animation to active scans.',
        'This release requested the highest refresh mode available at the current resolution on supported Android devices.',
      ],
      AppLang.turkish: [
        'Android kaydırma çubuğu düzeltildi ve radar animasyonu etkin taramalarla sınırlandı.',
        'Bu sürüm, desteklenen Android cihazlarda mevcut çözünürlükteki en yüksek yenileme hızını istiyordu.',
      ],
      AppLang.russian: [
        'Исправлена полоса прокрутки. Радар анимируется только во время поиска.',
        'На поддерживаемых устройствах Android эта версия запрашивала максимальную частоту обновления для текущего разрешения.',
      ],
      AppLang.german: [
        'Die Android-Scrollleiste wurde korrigiert. Das Radar animiert nur während der Suche.',
        'Auf unterstützten Geräten wurde die höchste Bildwiederholrate der aktuellen Auflösung angefragt.',
      ],
      AppLang.spanish: [
        'Se corrigió la barra de desplazamiento de Android y se limitó la animación del radar a la búsqueda activa.',
        'En dispositivos compatibles se solicitaba la frecuencia de pantalla más alta para la resolución actual.',
      ],
      AppLang.french: [
        'La barre de défilement Android a été corrigée. Le radar ne s’anime que pendant la recherche.',
        'Sur les appareils compatibles, cette version demandait la fréquence la plus élevée pour la résolution actuelle.',
      ],
    },
  ),
  ChangelogItem(
    '3.0.0',
    {
      AppLang.english: 'Device discovery and desktop settings',
      AppLang.turkish: 'Cihaz keşfi ve masaüstü ayarları',
      AppLang.russian: 'Поиск устройств и настройки',
      AppLang.german: 'Geräteerkennung und Desktop-Einstellungen',
      AppLang.spanish: 'Descubrimiento de dispositivos y ajustes de escritorio',
      AppLang.french: 'Découverte des appareils et paramètres bureau',
    },
    {
      AppLang.english: [
        "Faster startup: the app, the server and your history now load at the same time, and the logo animation is shorter by default (new Startup animation setting: Off, Quick or Full)",
        "Much faster device scanning: devices appear the moment they answer, devices seen before are checked first, and the scan no longer waits for the slowest address",
        "New Scan speed setting (Balanced, Fast, Turbo): faster scans find devices sooner but use more network and battery",
        "Smarter scanning: VPN, virtual machine and Docker networks are skipped (new Scan VPN and virtual networks setting), auto scan only re-checks known devices between full sweeps, and devices no longer flicker when one scan misses them",
        "Share links now list only your real network addresses",
        "Eleven new settings: status bar on/off, light follows the mouse, background glow strength, 24-hour clock, sort devices (name, address, found order), sound when a transfer ends, confirm before sending, start turned on, confirm before clearing history, hover effects and side menu stats",
        "New look: a redesigned What's new window, a nicer Devices header, What's new and Made by links at the bottom of the side menu, the Turn on / Turn off button now sits at the top right of the Devices page, and the scroll bar sits at the edge of the window",
        "Settings page redesigned for big windows: category list on the left, a search box for settings and a Reset preferences button",
        "New status bar at the bottom of the window with the connection state, server port and your address",
        "The light around the mouse cursor is smaller and softer",
        "The background glow now follows your mouse smoothly and breathes gently where the cursor rests",
        "Settings rows now match the new look: hover and press effects, rounded icon badges, new switches, sliders, menus and text fields",
        "The side menu is fuller: your device card (Windows / Android, name and IP), live stats, a power button and the connection status",
        "Devices page: new Quick settings card, bigger cards and bars, so the page no longer feels empty",
        "New receive settings: accept only from trusted devices, incoming size limit and open the folder after receiving",
        "Snackbars and menus use the new rounded dark style",
        "The background light now follows the mouse instantly, with no delay",
        "New bridge logo in the assets folder, also used as the real app icon of the .exe and .apk (no more Flutter logo)",
      ],
      AppLang.turkish: [
        "Daha hızlı açılış: uygulama, sunucu ve geçmişin artık aynı anda yükleniyor, logo animasyonu varsayılan olarak daha kısa (yeni Açılış animasyonu ayarı: Kapalı, Kısa veya Uzun)",
        "Çok daha hızlı cihaz taraması: cihazlar cevap verdiği anda görünüyor, daha önce görülen cihazlar önce kontrol ediliyor ve tarama artık en yavaş adresi beklemiyor",
        "Yeni Tarama hızı ayarı (Dengeli, Hızlı, Turbo): daha hızlı tarama cihazları daha çabuk bulur ama daha fazla ağ ve pil kullanır",
        "Daha akıllı tarama: VPN, sanal makine ve Docker ağları atlanıyor (yeni VPN ve sanal ağları tara ayarı), otomatik tarama tam taramalar arasında yalnızca bilinen cihazları kontrol ediyor ve bir tarama cihazı kaçırınca cihazlar artık listeden titreyerek kaybolmuyor",
        "Paylaşım bağlantıları artık yalnızca gerçek ağ adreslerini listeliyor",
        "On bir yeni ayar: durum çubuğunu aç/kapat, ışık fareyi takip etsin, arka plan parlama gücü, 24 saat biçimi, cihazları sırala (isim, adres, bulunma sırası), aktarım bitince ses, göndermeden önce onay, açık başlat, geçmişi silmeden önce onay, üzerine gelme efektleri ve yan menü istatistikleri",
        "Yeni görünüm: yenilenen Yenilikler penceresi, daha güzel Cihazlar başlığı, yan menünün altında Yenilikler ve Made by bağlantıları, Aç / Kapat düğmesi artık Cihazlar sayfasının sağ üstünde ve kaydırma çubuğu pencerenin kenarında",
        "Ayarlar sayfası büyük pencereler için yenilendi: solda kategori listesi, ayar arama kutusu ve Ayarları sıfırla düğmesi",
        "Pencerenin altında bağlantı durumu, sunucu portu ve adresini gösteren yeni durum çubuğu",
        "Fare imlecinin etrafındaki ışık daha küçük ve daha yumuşak",
        "Arka plan ışığı artık fareni akıcı şekilde takip ediyor ve imlecin durduğu yerde hafifçe nefes alıyor",
        "Ayar satırları yeni görünüme uyumlu: üzerine gelme ve basma efektleri, yuvarlak ikon rozetleri, yeni anahtarlar, kaydırıcılar, menüler ve yazı alanları",
        "Yan menü daha dolu: cihaz kartın (Windows / Android, ad ve IP), canlı istatistikler, güç düğmesi ve bağlantı durumu",
        "Cihazlar sayfası: yeni Hızlı ayarlar kartı, daha büyük kartlar ve çubuklar, sayfa artık boş hissettirmiyor",
        "Yeni alma ayarları: yalnızca güvenilir cihazlardan kabul, gelen dosya boyutu sınırı ve aldıktan sonra klasörü açma",
        "Bildirimler ve menüler yeni yuvarlak koyu stili kullanıyor",
        "Arka plan ışığı artık fareyi gecikmesiz, anında takip ediyor",
        "assets klasöründe yeni köprü logosu var; .exe ve .apk uygulamalarının gerçek simgesi de bu logo (Flutter logosu kalktı)",
      ],
      AppLang.russian: [
        "Быстрее запуск: приложение, сервер и история теперь загружаются одновременно, а анимация логотипа по умолчанию короче (новая настройка Анимация запуска: Выкл, Короткая или Полная)",
        "Намного быстрее поиск устройств: устройства появляются сразу после ответа, ранее найденные проверяются первыми, а сканирование больше не ждёт самый медленный адрес",
        "Новая настройка Скорость сканирования (Сбалансированная, Быстрая, Турбо): быстрое сканирование находит устройства раньше, но использует больше сети и батареи",
        "Умнее сканирование: сети VPN, виртуальных машин и Docker пропускаются (новая настройка Сканировать VPN и виртуальные сети), автоматическое сканирование между полными проходами проверяет только известные устройства, а устройства больше не мигают в списке, если один проход их пропустил",
        "Ссылки для раздачи теперь показывают только реальные сетевые адреса",
        "Одиннадцать новых настроек: строка состояния вкл/выкл, свет следует за мышью, сила свечения фона, 24-часовой формат, сортировка устройств (имя, адрес, порядок обнаружения), звук по окончании передачи, подтверждение отправки, запуск включённым, подтверждение очистки истории, эффекты наведения и статистика в боковом меню",
        "Новый вид: переработанное окно «Что нового», более красивый заголовок устройств, ссылки «Что нового» и Made by внизу бокового меню, кнопка включения и выключения теперь вверху справа на странице устройств, а полоса прокрутки у края окна",
        "Страница настроек переработана для больших окон: список категорий слева, поиск по настройкам и кнопка сброса настроек",
        "Новая строка состояния внизу окна: состояние подключения, порт сервера и ваш адрес",
        "Свет вокруг курсора мыши стал меньше и мягче",
        "Фоновое свечение теперь плавно следует за мышью и мягко «дышит» там, где остановился курсор",
        "Строки настроек в новом стиле: эффекты наведения и нажатия, круглые значки, новые переключатели, ползунки, меню и поля ввода",
        "Боковое меню стало насыщеннее: карточка устройства (Windows / Android, имя и IP), живая статистика, кнопка питания и состояние подключения",
        "Страница устройств: новая карточка быстрых настроек, карточки и панели крупнее, страница больше не кажется пустой",
        "Новые настройки приёма: только от доверенных устройств, лимит размера входящих и открытие папки после получения",
        "Уведомления и меню в новом закруглённом тёмном стиле",
        "Фоновый свет теперь следует за мышью мгновенно, без задержки",
        "Новый логотип моста в папке assets, он же настоящая иконка .exe и .apk (логотипа Flutter больше нет)",
      ],
      AppLang.german: [
        'Schnellerer Start: App, Server und Verlauf laden parallel, und die Startanimation ist konfigurierbar (Aus, Kurz, Voll).',
        'Deutlich schnellere Geräteerkennung: Geräte erscheinen sofort bei Antwort und bekannte Geräte werden zuerst geprüft.',
        'Neue Suchgeschwindigkeit (Ausgewogen, Schnell, Turbo) und übersprungene VPN-/VM-/Docker-Adapter.',
        'Elf neue Desktop-Einstellungen, neu gestaltete zweispaltige Einstellungen mit Suche, Statusleiste und Seitenmenü-Statistik.',
        'Neues Bridge-Logo als natives App-Icon für Windows (.exe) und Android (.apk).',
      ],
      AppLang.spanish: [
        'Inicio más rápido: la app, el servidor y el historial cargan en paralelo, con animación de arranque configurable (Desactivada, Corta, Completa).',
        'Escaneo mucho más ágil: los dispositivos aparecen al responder y los conocidos se comprueban primero.',
        'Nueva velocidad de búsqueda (Equilibrada, Rápida, Turbo) y omisión inteligente de adaptadores VPN, VM y Docker.',
        'Once ajustes nuevos, pantalla de ajustes rediseñada con búsqueda, barra de estado inferior y estadísticas en la barra lateral.',
        'Nuevo logotipo del puente como icono nativo para Windows (.exe) y Android (.apk).',
      ],
      AppLang.french: [
        'Démarrage plus rapide : application, serveur et historique se chargent en parallèle, avec animation configurable (Désactivée, Courte, Complète).',
        'Découverte bien plus rapide : les appareils apparaissent dès leur réponse et les appareils connus sont vérifiés en premier.',
        'Nouvelle vitesse de recherche (Équilibrée, Rapide, Turbo) et filtrage intelligent des interfaces VPN, VM et Docker.',
        'Onze nouveaux paramètres, page Paramètres repensée avec recherche, barre d’état inférieure et statistiques latérales.',
        'Nouveau logo du pont utilisé comme icône native pour Windows (.exe) et Android (.apk).',
      ],
    },
  ),
  ChangelogItem(
    '2.0.0',
    {
      AppLang.english: 'Big Update: Desktop Layout & Side Menu',
      AppLang.turkish: 'Büyük Güncelleme: Masaüstü Düzeni ve Yan Menü',
      AppLang.russian: 'Большое обновление: десктопный макет и боковое меню',
      AppLang.german: 'Großes Update: Desktop-Layout & Seitenmenü',
      AppLang.spanish: 'Gran actualización: diseño de escritorio y menú lateral',
      AppLang.french: 'Grande mise à jour : interface bureau et menu latéral',
    },
    {
      AppLang.english: [
        "Big update: LocalBridge 2.0.0 now looks great in full screen and on big monitors",
        "New side menu on wide windows replaces the bottom bar",
        "The Devices page now has two columns: radar, sharing and link options on the left, nearby devices and more sharing settings on the right",
        "Sharing settings are now right on the Devices page, no separate screen to open",
        "Settings uses two columns on wide windows instead of one long narrow strip",
        "History is tidier on wide windows: a totals row and a multi-column grid",
        "Phones and small windows keep the familiar single column and bottom bar",
        'New radar hub: nearby devices appear on the radar and can be tapped to send',
        'Devices are now shown in a responsive grid with big Send buttons',
        'Floating bottom navigation bar',
        "New quick action tile for sharing via link",
        'History: filter chips (All / Sent / Received) and totals',
        'Settings: profile header and icon section headers',
        'Power switch: tap "Active" at the top right to turn LocalBridge off. It stops scanning and becomes invisible to other devices',
        'Hover animations: cards, buttons and navigation react when you move the mouse over them',
        'The "What\'s new" list is now translated into Turkish and Russian too',
        'New sharing settings: download limit, PIN attempt limit, a custom message on the download page, optional QR code and automatic link copying',
        'Completely removed legacy brand references and leftover text from the UI',
        'Fixed various UI layout shifts and pixel alignment issues',
        'Resolved a rare background crash issue during network scanning',
        'Optimized memory usage during large file transfers',
        'Fixed a bug causing background services to drop the Wi-Fi connection',
        'Corrected missing and inaccurate translations in Turkish and Russian language files',
        'Optimized the instant loading delay on the QR code generation screen',
        'Fixed a UI freezing issue when clearing the file transfer history list',
        'Removed AMOLED dark theme support because for New UI',
        'Added a dedicated inline QR Code area when clicking Share via Link ',
        "Sharing settings for one-time downloads, extension filters, PIN and auto-stop controls",
        'Cursor glow: a soft spotlight follows your mouse on the background and inside cards, like modern websites',
        'Devices page reworked on wide windows: radar on the left, nearby devices and sharing on the right, sharing settings in three even columns, fewer empty gaps',
        'Share via link is now a slim horizontal bar',
        'The GitHub link now opens directly in your browser instead of copying',
        'New startup animation: the bridge logo draws itself on a black screen when the app opens',
        'New bridge logo and app icon (Windows .exe, Android, macOS)',
      ],
      AppLang.turkish: [
        "Büyük güncelleme: LocalBridge 2.0.0 artık tam ekranda ve büyük monitörlerde çok daha iyi görünüyor",
        "Geniş pencerelerde alt çubuğun yerini yeni yan menü alıyor",
        "Cihazlar sayfası artık iki sütunlu: solda radar, paylaşım ve bağlantı seçenekleri, sağda yakındaki cihazlar ve diğer paylaşım ayarları",
        "Paylaşım ayarları artık doğrudan Cihazlar sayfasında, ayrı bir ekran açmana gerek yok",
        "Ayarlar, geniş pencerelerde tek uzun dar şerit yerine iki sütunda gösteriliyor",
        "Geçmiş geniş pencerelerde daha derli toplu: toplam satırı ve çok sütunlu ızgara",
        "Telefonlarda ve küçük pencerelerde alışkın olduğun tek sütun ve alt çubuk aynen kalıyor",
        "Yeni radar merkezi: yakındaki cihazlar radarda görünür ve dokunarak dosya gönderebilirsin",
        "Cihazlar artık büyük Gönder butonlu, ekrana uyumlu bir ızgarada gösteriliyor",
        "Yüzen alt gezinme çubuğu",
        "Bağlantıyla paylaşım için yeni hızlı eylem kutucuğu",
        "Geçmiş: filtre çipleri (Tümü / Gönderilen / Alınan) ve toplamlar",
        "Ayarlar: profil başlığı ve simgeli bölüm başlıkları",
        "Güç anahtarı: sağ üstteki \"Aktif\" yazısına dokununca LocalBridge kapanır, tarama durur ve diğer cihazlar seni göremez",
        "Fare animasyonları: kartlar, butonlar ve gezinme çubuğu fareyle üzerine gelince tepki verir",
        "\"Yenilikler\" listesi artık Türkçe ve Rusça olarak da çevriliyor",
        "Yeni paylaşım ayarları: indirme limiti, PIN deneme sınırı, indirme sayfasında özel mesaj, isteğe bağlı QR kod ve bağlantıyı otomatik kopyalama",
        'Eski marka adı ve arayüzde kalan eski metinler tamamen kaldırıldı',
        'Çeşitli arayüz kaymaları ve piksel hizalama sorunları düzeltildi',
        'Ağ taraması sırasında nadiren görülen arka plan çökmesi giderildi',
        'Büyük dosya aktarımları sırasında bellek kullanımı iyileştirildi',
        'Arka plan hizmetlerinin Wi-Fi bağlantısını düşürmesine neden olan hata düzeltildi',
        'Türkçe ve Rusça dil dosyalarındaki eksik ve hatalı çeviriler düzeltildi',
        'QR kod oluşturma ekranındaki yükleme gecikmesi azaltıldı',
        'Dosya aktarım geçmişi temizlenirken oluşan arayüz donması düzeltildi',
        'Yeni arayüz nedeniyle AMOLED koyu tema desteği kaldırıldı',
        "Bağlantı ile Paylaş'a tıklanınca özel bir QR kod alanı eklendi",
        "Tek seferlik indirme, uzantı filtresi, PIN ve otomatik durdurma için paylaşım ayarları",
        'İmleç parlaması: modern web siteleri gibi arka planda ve kartların içinde fareni takip eden yumuşak bir ışık eklendi',
        'Geniş pencerelerde Cihazlar sayfası yenilendi: solda radar, sağda yakındaki cihazlar ve paylaşım, paylaşım ayarları üç eşit sütunda, daha az boşluk',
        'Bağlantı ile paylaş artık ince yatay bir çubuk',
        'GitHub bağlantısı artık kopyalamak yerine doğrudan tarayıcıda açılıyor',
        'Yeni açılış animasyonu: uygulama açılırken siyah ekranda köprü logosu kendini çiziyor',
        'Yeni köprü logosu ve uygulama simgesi (Windows .exe, Android, macOS)',
      ],
      AppLang.russian: [
        "Большое обновление: LocalBridge 2.0.0 теперь отлично выглядит в полноэкранном режиме и на больших мониторах",
        "Новое боковое меню в широких окнах заменяет нижнюю панель",
        "Страница устройств теперь в две колонки: слева радар, раздача и параметры ссылки, справа ближайшие устройства и остальные настройки раздачи",
        "Настройки раздачи теперь прямо на странице устройств, отдельный экран открывать не нужно",
        "Настройки в широких окнах располагаются в две колонки вместо одной длинной узкой полосы",
        "История в широких окнах стала аккуратнее: строка итогов и сетка из нескольких колонок",
        "На телефонах и в маленьких окнах остаются привычная одна колонка и нижняя панель",
        'Новый радар-хаб: ближайшие устройства отображаются на радаре, нажмите на устройство, чтобы отправить файл',
        'Устройства теперь показаны в адаптивной сетке с большими кнопками «Отправить»',
        'Плавающая нижняя панель навигации',
        "Новая плитка быстрого действия для раздачи по ссылке",
        'История: фильтры (Все / Отправленные / Полученные) и итоги',
        'Настройки: заголовок профиля и разделы с иконками',
        'Кнопка питания: нажмите «Активен» справа вверху, чтобы выключить LocalBridge. Сканирование остановится, а другие устройства вас не увидят',
        'Анимации при наведении: карточки, кнопки и навигация реагируют на курсор мыши',
        'Список «Что нового» теперь переведён на турецкий и русский',
        'Новые настройки раздачи: лимит загрузок, лимит попыток PIN, своё сообщение на странице загрузки, необязательный QR-код и автокопирование ссылки',
        'Полностью удалены упоминания старого бренда и остатки старого текста в интерфейсе',
        'Исправлены сдвиги макета и проблемы с выравниванием пикселей',
        'Устранён редкий фоновый сбой при сканировании сети',
        'Оптимизировано использование памяти при передаче больших файлов',
        'Исправлена ошибка, из-за которой фоновые службы разрывали соединение Wi-Fi',
        'Исправлены отсутствующие и неточные переводы в турецком и русском языках',
        'Сокращена задержка загрузки на экране создания QR-кода',
        'Исправлено зависание интерфейса при очистке истории передач',
        'Поддержка тёмной темы AMOLED удалена из-за нового интерфейса',
        'Добавлена отдельная область QR-кода при нажатии «Поделиться ссылкой»',
        "Настройки раздачи: разовая загрузка, фильтр расширений, PIN и автоостановка",
        'Подсветка курсора: мягкий свет следует за мышью на фоне и внутри карточек, как на современных сайтах',
        'Страница устройств в широких окнах обновлена: слева радар, справа ближайшие устройства и раздача, настройки раздачи в три равные колонки, меньше пустых мест',
        '«Поделиться ссылкой» теперь компактная горизонтальная панель',
        'Ссылка на GitHub теперь открывается прямо в браузере, а не копируется',
        'Новая анимация запуска: логотип моста рисуется на чёрном экране при открытии приложения',
        'Новый логотип моста и значок приложения (Windows .exe, Android, macOS)',
      ],
      AppLang.german: [
        'Neues Vollbild- und Breitbild-Desktop-Layout mit festem Seitenmenü und zweispaltigen Ansichten.',
        'Neues Radar-Zentrum, schwebende mobile Navigationsleiste und direkte Freigabeeinstellungen.',
        'Erweiterte Freigabekontrollen: Download-Limit, PIN-Versuchslimit, eigene Nachricht, QR-Code und automatisches Link-Kopieren.',
        'Optimierter Speicherverbrauch bei großen Dateiübertragungen und behobene Stabilitäts- und Layoutfehler.',
      ],
      AppLang.spanish: [
        'Nuevo diseño de escritorio para pantalla completa con menú lateral y vistas en dos columnas.',
        'Nuevo centro de radar, barra de navegación móvil flotante y ajustes de compartición integrados.',
        'Nuevos controles de enlace: límite de descargas, límite de intentos de PIN, mensaje personalizado, QR y copia automática.',
        'Menor uso de memoria en archivos grandes y correcciones de estabilidad y alineación visual.',
      ],
      AppLang.french: [
        'Nouvelle mise en page bureau plein écran avec menu latéral et vues à deux colonnes.',
        'Nouveau radar central, barre de navigation mobile flottante et paramètres de partage intégrés.',
        'Nouveaux contrôles de partage : limite de téléchargements, limite d’essais PIN, message personnalisé, QR code et copie automatique.',
        'Mémoire optimisée pour les gros transferts et multiples corrections de stabilité et d’alignement.',
      ],
    },
  ),
  ChangelogItem(
    '1.4.0',
    {
      AppLang.english: 'Multi-language & Extra Sharing Settings',
      AppLang.turkish: 'Çoklu Dil ve Ek Paylaşım Ayarları',
      AppLang.russian: 'Мультиязычность и дополнительные настройки раздачи',
      AppLang.german: 'Mehrsprachigkeit & erweiterte Freigabeoptionen',
      AppLang.spanish: 'Multidioma y opciones extra de compartición',
      AppLang.french: 'Multilingue et options de partage avancées',
    },
    {
      AppLang.english: [
        'Languages: English, Turkish, Russian support added',
        'Link sharing: One-time download mode & allowed file extension filter',
        'More security and sharing controls',
      ],
      AppLang.turkish: [
        'Diller: İngilizce, Türkçe ve Rusça desteği eklendi',
        'Bağlantı paylaşımı: tek seferlik indirme modu ve izin verilen dosya uzantısı filtresi',
        'Daha fazla güvenlik ve paylaşım kontrolü',
      ],
      AppLang.russian: [
        'Языки: добавлена поддержка английского, турецкого и русского',
        'Раздача по ссылке: режим одноразовой загрузки и фильтр разрешённых расширений',
        'Больше настроек безопасности и раздачи',
      ],
      AppLang.german: [
        'Sprachen: Unterstützung für Englisch, Türkisch und Russisch hinzugefügt',
        'Link-Freigabe: Einmaliger Download und Filter für erlaubte Dateiendungen',
        'Zusätzliche Sicherheits- und Freigabekontrollen',
      ],
      AppLang.spanish: [
        'Idiomas: soporte añadido para inglés, turco y ruso',
        'Compartición por enlace: descarga única y filtro de extensiones permitidas',
        'Más controles de seguridad y compartición',
      ],
      AppLang.french: [
        'Langues : prise en charge de l’anglais, du turc et du russe ajoutée',
        'Partage par lien : téléchargement unique et filtre d’extensions autorisées',
        'Davantage de contrôles de sécurité et de partage',
      ],
    },
  ),
  ChangelogItem(
    '1.3.0',
    {
      AppLang.english: 'Trusted Devices & Custom Save Folders',
      AppLang.turkish: 'Güvenilir Cihazlar ve Özel Kayıt Klasörleri',
      AppLang.russian: 'Доверенные устройства и свои папки сохранения',
      AppLang.german: 'Vertrauenswürdige Geräte & eigene Speicherordner',
      AppLang.spanish: 'Dispositivos de confianza y carpetas personalizadas',
      AppLang.french: 'Appareils de confiance et dossiers personnalisés',
    },
    {
      AppLang.english: [
        'Added trusted devices system to auto-accept transfers',
        'Custom save directory selection for Windows, Android, and macOS',
        'Improved network scanning stability',
      ],
      AppLang.turkish: [
        'Aktarımları otomatik kabul etmek için güvenilir cihazlar sistemi eklendi',
        'Windows, Android ve macOS için özel kayıt klasörü seçimi',
        'Ağ tarama kararlılığı iyileştirildi',
      ],
      AppLang.russian: [
        'Добавлена система доверенных устройств для автоприёма передач',
        'Выбор своей папки сохранения для Windows, Android и macOS',
        'Улучшена стабильность сканирования сети',
      ],
      AppLang.german: [
        'System für vertrauenswürdige Geräte zur automatischen Annahme hinzugefügt',
        'Eigener Speicherordner für Windows, Android und macOS wählbar',
        'Verbesserte Stabilität der Netzwerksuche',
      ],
      AppLang.spanish: [
        'Sistema de dispositivos de confianza para aceptar envíos automáticamente',
        'Selección de carpeta de destino personalizada para Windows, Android y macOS',
        'Mayor estabilidad en el escaneo de red',
      ],
      AppLang.french: [
        'Système d’appareils de confiance pour accepter automatiquement les transferts',
        'Choix d’un dossier de réception personnalisé sur Windows, Android et macOS',
        'Stabilité améliorée de la découverte réseau',
      ],
    },
  ),
  ChangelogItem(
    '1.2.0',
    {
      AppLang.english: 'File Transfer History & Progress Indicators',
      AppLang.turkish: 'Aktarım Geçmişi ve İlerleme Göstergeleri',
      AppLang.russian: 'История передач и индикаторы прогресса',
      AppLang.german: 'Übertragungsverlauf & Fortschrittsanzeigen',
      AppLang.spanish: 'Historial de transferencias e indicadores de progreso',
      AppLang.french: 'Historique des transferts et indicateurs de progression',
    },
    {
      AppLang.english: [
        'Persistent history log for sent and received files',
        'Real-time transfer progress bars and speed calculation',
        'AMOLED dark theme support',
      ],
      AppLang.turkish: [
        'Gönderilen ve alınan dosyalar için kalıcı geçmiş kaydı',
        'Gerçek zamanlı aktarım ilerleme çubukları ve hız hesabı',
        'AMOLED koyu tema desteği',
      ],
      AppLang.russian: [
        'Постоянный журнал отправленных и полученных файлов',
        'Индикаторы прогресса передачи в реальном времени и расчёт скорости',
        'Поддержка тёмной темы AMOLED',
      ],
      AppLang.german: [
        'Dauerhafter Verlauf für gesendete und empfangene Dateien',
        'Echtzeit-Fortschrittsbalken und Geschwindigkeitsberechnung',
        'Unterstützung für dunkles AMOLED-Design',
      ],
      AppLang.spanish: [
        'Registro persistente de archivos enviados y recibidos',
        'Barras de progreso y cálculo de velocidad en tiempo real',
        'Soporte para tema oscuro AMOLED',
      ],
      AppLang.french: [
        'Journal persistant des fichiers envoyés et reçus',
        'Barres de progression et calcul du débit en temps réel',
        'Prise en charge du thème sombre AMOLED',
      ],
    },
  ),
  ChangelogItem(
    '1.1.0',
    {
      AppLang.english: 'Web Browser Sharing via Link',
      AppLang.turkish: 'Bağlantı ile Tarayıcıdan Paylaşım',
      AppLang.russian: 'Раздача через браузер по ссылке',
      AppLang.german: 'Browser-Freigabe per Link',
      AppLang.spanish: 'Compartir por navegador mediante enlace',
      AppLang.french: 'Partage par lien dans le navigateur',
    },
    {
      AppLang.english: [
        'Share files with anyone on the same Wi-Fi using a browser link',
        'Optional PIN protection for browser downloads',
        'Configurable server port and discovery options',
      ],
      AppLang.turkish: [
        "Aynı Wi-Fi'daki herkesle tarayıcı bağlantısı üzerinden dosya paylaş",
        'Tarayıcı indirmeleri için isteğe bağlı PIN koruması',
        'Ayarlanabilir sunucu portu ve keşif seçenekleri',
      ],
      AppLang.russian: [
        'Делитесь файлами с любым в той же Wi-Fi сети через ссылку в браузере',
        'Необязательная защита PIN-кодом для загрузок из браузера',
        'Настраиваемый порт сервера и параметры обнаружения',
      ],
      AppLang.german: [
        'Dateien per Browser-Link mit allen im selben WLAN teilen',
        'Optionaler PIN-Schutz für Browser-Downloads',
        'Konfigurierbarer Server-Port und Erkennungsoptionen',
      ],
      AppLang.spanish: [
        'Comparte archivos con cualquiera en el mismo Wi-Fi mediante un enlace web',
        'Protección opcional con PIN para descargas desde el navegador',
        'Puerto del servidor y opciones de descubrimiento configurables',
      ],
      AppLang.french: [
        'Partagez des fichiers avec toute personne sur le même Wi-Fi via un lien navigateur',
        'Protection par code PIN en option pour les téléchargements web',
        'Port serveur et options de découverte configurables',
      ],
    },
  ),
  ChangelogItem(
    '1.0.0',
    {
      AppLang.english: 'Initial Release',
      AppLang.turkish: 'İlk Sürüm',
      AppLang.russian: 'Первый релиз',
      AppLang.german: 'Erstveröffentlichung',
      AppLang.spanish: 'Lanzamiento inicial',
      AppLang.french: 'Version initiale',
    },
    {
      AppLang.english: [
        'Local network peer discovery and fast file transfer',
        'Clean Material 3 user interface',
        'Cross-platform support for Windows, Android, macOS, and Linux',
      ],
      AppLang.turkish: [
        'Yerel ağda cihaz keşfi ve hızlı dosya aktarımı',
        'Temiz Material 3 kullanıcı arayüzü',
        'Windows, Android, macOS ve Linux için çoklu platform desteği',
      ],
      AppLang.russian: [
        'Обнаружение устройств в локальной сети и быстрая передача файлов',
        'Чистый интерфейс Material 3',
        'Кроссплатформенная поддержка Windows, Android, macOS и Linux',
      ],
      AppLang.german: [
        'Geräteerkennung im lokalen Netzwerk und schnelle Dateiübertragung',
        'Aufgeräumte Material-3-Benutzeroberfläche',
        'Plattformübergreifende Unterstützung für Windows, Android, macOS und Linux',
      ],
      AppLang.spanish: [
        'Descubrimiento de dispositivos en red local y transferencia rápida de archivos',
        'Interfaz limpia con Material 3',
        'Soporte multiplataforma para Windows, Android, macOS y Linux',
      ],
      AppLang.french: [
        'Découverte d’appareils sur le réseau local et transfert rapide de fichiers',
        'Interface claire basée sur Material 3',
        'Compatibilité multiplateforme pour Windows, Android, macOS et Linux',
      ],
    },
  ),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap decoded image cache tightly (8 MB / 40 images vs 100 MB default) to keep desktop/mobile RAM lean (§4.2).
  PaintingBinding.instance.imageCache
    ..maximumSize = 40
    ..maximumSizeBytes = 8 << 20;
  final settings = Settings();
  await settings.load();
  await StudioBackground.prepare();
  settings.syncOpacity();
  if (settings.liteMode) {
    PaintingBinding.instance.imageCache
      ..maximumSize = 6
      ..maximumSizeBytes = 2 << 20;
    if (Platform.isWindows) {
      unawaited(
        const MethodChannel('localbridge/window')
            .invokeMethod<void>('setLitePerfMode', true)
            .catchError((_) {}),
      );
    }
  }
  runApp(LocalBridgeApp(settings: settings));
}

// ------------------------------------------------------------- i18n (Localization)

enum AppLang {
  english('English'),
  turkish('Türkçe'),
  russian('Русский'),
  german('Deutsch'),
  spanish('Español'),
  french('Français');

  const AppLang(this.label);
  final String label;
}

class L10n {
  static final Map<AppLang, Map<String, String>> keys = {
    AppLang.english: {
      'devices': 'Devices',
      'history': 'History',
      'settings': 'Settings',
      'scan': 'Rescan',
      'scanning': 'Scanning…',
      'ready': 'Ready to receive',
      'serverOff': 'Server off',
      'autoAccept': 'Auto-accept',
      'askFirst': 'Ask first',
      'nearby': 'Nearby devices',
      'noDevices': 'No devices found',
      'shareViaLink': 'Share via link',
      'shareDesc': 'Anyone on your local network can download in a browser',
      'shareBtn': 'Share',
      'stopShare': 'Stop sharing',
      'copyLink': 'Copy link',
      'linkCopied': 'Link copied',
      'showQr': 'QR Code',
      'qrTitle': 'Scan to Download',
      'send': 'Send',
      'clearHistory': 'Clear history',
      'noTransfers': 'No transfers yet',
      'device': 'Device',
      'deviceName': 'Device name',
      'appearance': 'Appearance',
      'receive': 'Receive',
      'network': 'Network',
      'about': 'About',
      'language': 'Language',

      'amoledTitle': 'Pure black (AMOLED)',
      'amoledSub': 'True black background in dark mode',
      'radarTitle': 'Device radar',
      'radarSub': 'Show devices and animate active scans',
      'compactTitle': 'Compact header',
      'compactSub': 'Hide the big radar to fit more on screen',
      'ipTitle': 'Show IP addresses',
      'ipSub': 'Turn off to hide IPs on screen',
      'hapticTitle': 'Haptic feedback',
      'hapticSub': 'Vibrate when a transfer finishes',
      'textSize': 'Text size',

      'autoAcceptTitle': 'Auto-accept',
      'autoAcceptSub': 'Save incoming files without asking.',
      'saveFolder': 'Save folder',
      'openFolder': 'Open save folder',
      'groupBySender': 'Group by sender',
      'groupBySenderSub': 'Save files into a folder named after the sender',
      'overwrite': 'Overwrite existing files',
      'overwriteSub': 'Off: keeps both and adds numbers',
      'trustedAuto': 'Auto-accept from trusted devices',
      'trustedAutoSub': 'Tap the star next to a device to trust it',
      'trustedDevs': 'Trusted devices',
      'timeout': 'Request timeout',

      'sharingSettings': 'Sharing Settings',
      'sharingSettingsDesc': 'Configure link sharing rules, PIN, and filters',
      'linkSharingOptions': 'Link sharing options',
      'oneTimeDownload': 'One-time download',
      'oneTimeDownloadDesc': 'Stop sharing automatically after the first successful download',
      'allowedExtensions': 'Allowed extensions filter',
      'allowedExtensionsDesc': 'All files allowed (e.g. png,jpg,pdf)',
      'askBeforeDownload': 'Ask before download',
      'askBeforeDownloadDesc': 'Approve each browser before download',
      'pin': 'PIN',
      'autoStopSharing': 'Auto-stop sharing',

      'visibleToDevices': 'Visible to other devices',
      'visibleToDevicesDesc': 'Off: others cannot find you in a scan',
      'autoScan': 'Auto scan',
      'autoScanDesc': 'Look for devices periodically',
      'scanInterval': 'Scan interval',
      'scanSpeed': 'Scan speed',
      'scanSpeedDesc': 'Faster scans find devices sooner but use more network and battery',
      'scanBalanced': 'Balanced',
      'scanFast': 'Fast',
      'scanTurbo': 'Turbo',
      'scanVirtual': 'Scan VPN and virtual networks',
      'scanVirtualDesc': 'Off: skips VPN, VM and Docker adapters, so scanning is faster',
      'bootAnim': 'Startup animation',
      'bootAnimDesc': 'Choose how long the logo animation plays when the app opens',
      'bootOff': 'Off',
      'bootQuick': 'Quick',
      'bootFull': 'Full',
      'searchSettings': 'Search settings...',
      'resetPrefs': 'Reset preferences',
      'noResults': 'No settings found',
      'statusConnected': 'connected',
      'statusOffline': 'Offline',
      'statusScanning': 'Scanning...',
      'statusServer': 'Server',
      'subLanguage': 'Choose the language of the app.',
      'subAppearance': 'Colors, text size, startup and how the app looks.',
      'subReceive': 'Where files go and who may send you files.',
      'subLink': 'Options for sharing files with a link.',
      'subNetwork': 'Visibility, scanning and port.',
      'subHistory': 'Keep or clear the list of transfers.',
      'subAbout': 'Version, changelog and reset.',
      'copied': 'Copied',
      'remoteTitle': 'Remote access',
      'subRemote': 'Send files to devices on other networks over the internet.',
      'remoteAllow': 'Allow remote access',
      'remoteAllowDesc': 'Let devices outside your Wi-Fi send you files. Forward the port on your router or use a VPN such as Tailscale',
      'remoteKey': 'Access key',
      'remoteNewKey': 'New key',
      'remoteAddress': 'Your public address',
      'remoteAddressDesc': 'Tap the magnifier to look it up (asks api.ipify.org)',
      'remoteConnect': 'Connect to a device',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Your Desk Code',
      'deskHelp': 'Paste the Desk Code of a device on your local network. The other device must accept.',
      'deskOwnCodeError': 'Enter the other device’s code.',
      'deskNotFound': 'Device not found. Check the code and make sure both devices are on the same local network.',
      'incomingMessage': 'New message from {name}',
      'incomingFile': 'File received from {name}',
      'deskOffline': 'Turn on LocalBridge before connecting.',
      'deskDeclined': 'Connection declined or access key rejected.',
      'deskBusy': 'The other device is handling a request. Try again.',
      'deskUpdateRequired': 'Update LocalBridge on the other device to use Desk Code approval.',
      'deskIncoming': '{name} wants to connect',
      'deskApprove': 'Allow connection',
      'deskApprovalInfo': 'Allow this device to open a chat and request file transfers.',
      'deskConnected': 'Connected to {name}',
      'deviceRemove': 'Remove device',
      'chatSendFailed': 'Message could not be sent. Check the selected device’s connection.',
      'chatApprovalPending': 'Waiting for the other device to accept…',
      'muteChat': 'Mute notifications',
      'unmuteChat': 'Unmute notifications',
      'muteChatUntil': 'Muted until {time}',
      'muteMinutes': '{n} minutes',
      'muteHours': '{n} hours',
      'chatOnline': 'Online',
      'globalChatConnect': 'Connect to remote chat',
      'globalChatHelp': 'Enter IP:port (or a VPN address) and the receiving device’s access key. A Desk Code finds devices on the local network.',
      'remoteConnectDesc': 'Add a device on another network by its address',
      'remoteConnectHelp': 'Enter the public address of the other device and its access key. For VPN addresses such as Tailscale the key can stay empty.',
      'remoteAddrHint': 'Address (for example 203.0.113.5:53317)',
      'remoteKeyHint': 'Access key',
      'remoteConnectBtn': 'Connect',
      'remoteBadAddr': 'That address is not valid',
      'remoteUnreach': 'Could not reach the device. Check the address, the port forwarding and that LocalBridge is turned on there',
      'remoteDenied': 'Access denied. Wrong key, or remote access is off on that device',
      'remoteWarnTitle': 'Not encrypted',
      'remoteWarn': 'Remote transfers use plain HTTP, so the key and files can be read on the way. Use a VPN such as Tailscale for private files',
      'statusBar': 'Status bar',
      'statusBarDesc': 'Show the bar at the bottom of big windows',
      'mouseGlow': 'Light follows the mouse',
      'mouseGlowDesc': 'A soft glow under the mouse cursor',
      'glowLevel': 'Background glow',
      'use24h': '24-hour clock',
      'use24hDesc': 'Off: show times with AM and PM',
      'sortDevices': 'Sort devices',
      'sortName': 'Name',
      'sortIp': 'Address',
      'sortFound': 'Found order',
      'soundDone': 'Sound when a transfer ends',
      'soundDoneDesc': 'Play a short sound after sending or receiving',
      'confirmSend': 'Confirm before sending',
      'confirmSendDesc': 'Ask before files are sent to a device',
      'sendConfirm': 'Send to {n}?',
      'startOnline': 'Start turned on',
      'startOnlineDesc': 'Off: LocalBridge stays hidden until you press the power button',
      'confirmClear': 'Confirm before clearing history',
      'confirmClearDesc': 'Ask before the transfer list is deleted',
      'hoverFx': 'Hover effects',
      'hoverFxDesc': 'Cards grow and glow when the mouse is over them',
      'liteMode': 'Lite Mode (Potato Mode)',
      'liteModeShort': 'Lite Mode',
      'liteModeDesc': 'Disables shadows, gradients, animations, and background sweeps for ultra-low CPU/RAM on slower hardware',
      'trimRamTip': 'Live process CPU & RAM · Click to trim RAM now',
      'railStats': 'Side menu statistics',
      'railStatsDesc': 'Show nearby, sent and received counts in the side menu',
      'keepScreenAwake': 'Keep screen awake during transfers',
      'keepScreenAwakeDesc': 'Prevent display sleep while sending, receiving, or hosting QR shares',
      'floatingMobileDock': 'Floating Glass Dock',
      'floatingMobileDockDesc': 'Use the elevated floating capsule bar with centered Send button',
      'swipeNavigation': 'Swipe navigation',
      'swipeNavigationDesc': 'Swipe left or right between Home, Global Connect, QR Share, and Chat',
      'showSpeedGraph': 'Live speed sparkline',
      'showSpeedGraphDesc': 'Show real-time throughput waveform on active transfer cards',
      'autoCopyReceivedText': 'Auto-copy received chat text',
      'autoCopyReceivedTextDesc': 'Automatically copy incoming Bridge Chat messages and links to clipboard',
      'wifiOnlyGuard': 'Local Wi-Fi safety guard',
      'wifiOnlyGuardDesc': 'Warn before sending if no private local Wi-Fi / LAN address is active',
      'hapticStrength': 'Haptic feedback strength',
      'hapticStrengthDesc': 'Choose tactile vibration feel for buttons, switches, and dock taps',
      'hapticOff': 'Off',
      'hapticLight': 'Light',
      'hapticCrisp': 'Crisp',
      'wifiGuardBlocked': 'No private local Wi-Fi detected — Local Wi-Fi guard is enabled',
      'mobileQuickHub': 'Quick Hub',
      'actionSendSub': 'Direct LAN transfer',
      'actionQrSub': 'Scan from browser',
      'actionLinkSub': 'Temporary URL & PIN',
      'actionDeskSub': 'Pair via Desk Code',
      'homeDropPrompt': 'Drop files anywhere or browse',
      'homeDropBrowse': 'Select files',
      'radarHubTooltip': 'Click to sonar-ping local network',
      'telemetryTitle': 'Live Bridge Pulse',
      'telemetryJustNow': 'Scanned just now',
      'telemetryAgoSec': '{s}s ago',
      'telemetryListening': 'Listening',
      'telemetryCertFp': 'TLS Fingerprint',
      'telemetryKnownOffline': 'Known offline',
      'chatChannels': 'Channels',
      'chatPersonalVault': 'Personal Vault',
      'chatVaultSub': 'Saved notes & snippets',
      'chatVaultEmptyTitle': 'Your Local Clipboard Vault',
      'chatVaultEmptySub': 'Save notes, links, or code snippets offline and forward them to any device in one click.',
      'chatSearchHint': 'Search messages…',
      'chatCodeMode': 'Code block',
      'chatQuickTools': 'Quick insert',
      'chatInsertIp': 'Insert IP & Port',
      'chatInsertDesk': 'Insert Desk Code',
      'chatPin': 'Pin',
      'chatUnpin': 'Unpin',
      'chatReply': 'Quote',
      'chatForward': 'Forward to device',
      'chatExport': 'Copy chat log',
      'chatOpenVault': 'Open Personal Vault',
      'chatForwarded': 'Forwarded',
      'delete': 'Delete',
      'devicesManualPairHint': 'Or paste a Desk Code on the right to connect directly across LAN or VPN.',
      'deviceSpecsTitle': 'Device Specifications',
      'deviceFormDesktop': 'Desktop',
      'deviceFormLaptop': 'Laptop',
      'specProcessor': 'Processor',
      'specGraphics': 'Graphics',
      'specMemory': 'Memory',
      'specOs': 'Operating System',
      'specArch': 'Architecture',
      'copyIpOnly': 'Copy IP address',
      'copyPortOnly': 'Copy port',
      'copyFullAddress': 'Copy full address (IP:Port)',
      'copyAllSpecs': 'Copy specs',
      'specThreads': 'threads',
      'port': 'Port',

      'saveHistory': 'Save history',
      'historySize': 'History size',
      'resetSettings': 'Reset settings',
      'whatsNew': "What's new",
      'current': 'Current',
      'update': 'Update',
      'cancel': 'Cancel',
      'save': 'Save',
      'reset': 'Reset',
      'clear': 'Clear',
      'resetConfirm': 'Reset all settings?',

      'filterAll': 'All',
      'filterSent': 'Sent',
      'filterReceived': 'Received',
      'to': 'To',
      'from': 'From',
      'active': 'Active',
      'sharingNow': 'Sharing now',
      'noDevicesHint': 'Make sure $kAppName is open on the other device and both are on the same Wi-Fi, Ethernet, or local network.',
      'firewallHint': 'If Windows Firewall asks, allow "Private networks".',

      'disabled': 'Disabled',
      'turnOn': 'Turn on',
      'turnOff': 'Turn off',
      'offlineTitle': '$kAppName is turned off',
      'offlineHint': 'Nothing is scanned and other devices cannot see you. Tap the button at the top right to turn it back on.',
      'security': 'Security',
      'sharePage': 'Share page',
      'maxDownloads': 'Download limit',
      'maxDownloadsDesc': 'Stop sharing after this many downloads',
      'unlimited': 'Unlimited',
      'off': 'Off',
      'pinAttempts': 'PIN attempt limit',
      'pinAttemptsDesc': 'Block a browser after too many wrong PINs',
      'shareMessage': 'Message on download page',
      'shareMessageDesc': 'Optional note shown to people who open your link',
      'shareMessageHint': 'e.g. Photos from the trip',
      'showQrTitle': 'Show QR code',
      'showQrDesc': 'Display a QR code while sharing',
      'autoCopy': 'Copy link automatically',
      'autoCopyDesc': 'Copy the link to the clipboard when sharing starts',

      'quickSettings': 'Quick settings',
      'trustedOnly': 'Trusted devices only',
      'trustedOnlyDesc': 'Ignore transfer requests from devices you have not starred',
      'maxReceive': 'Incoming size limit',
      'maxReceiveDesc': 'Reject transfers bigger than this',
      'openAfter': 'Open folder after receiving',
      'openAfterDesc': 'Show the saved file when a transfer finishes',
      'sidebarNearby': 'Nearby',
      'globalConnect': 'Global Connect',
      'globalTransfer': 'Global Transfer',
      'bridgeChat': 'Bridge Chat',
      'globalConnectDesc': 'Connect to peers on other networks via Public IP, Tailscale, or ZeroTier',
      'globalTransferDesc': 'Send files directly to local & remote devices or share instant web links',
      'bridgeChatDesc': 'Instant P2P messages, links, and clipboard sync with connected devices',
      'chatPlaceholder': 'Write a message, link, or code snippet…',
      'sendClipboard': 'Send Clipboard',
      'broadcastAll': 'All Devices (Broadcast)',
      'noMessages': 'No messages yet',
      'noMessagesHint': 'Send instant P2P messages, links, or clipboard text to any connected device.',
      'selectFiles': 'Choose Files to Transfer',
      'dropZoneSub': 'Direct high-speed P2P transfer to any local or global peer',
      'savedPeers': 'Saved Global Peers',
      'noSavedPeers': 'No remote devices saved yet',
      'nodeIdentity': 'Global Node Identity',
      'clearChat': 'Clear chat',
      'globalNodeCard': 'Your Global Node Identity',
      'globalActiveBadge': 'Global Access Active — Ready for remote peers',
      'copyInviteInfo': 'Copy Connection Invite',
      'inviteCopied': 'Connection invite copied to clipboard',
      'globalConnectSub': 'Connect using Desk Code to chat and send files',
      'globalTransferSub': 'Send files directly to local & remote devices or share instant web links',
      'bridgeChatSub': 'Instant P2P messages, links, and clipboard sync with connected devices',
      'dropZoneTitle': 'Send files',
      'selectTargetPeer': 'Target Device / Channel',
      'allPeersChannel': 'All Devices (Broadcast)',
      'chatEmpty': 'No messages yet',
      'chatEmptySub': 'Send instant P2P messages, links, or clipboard text to any connected device.',
      'chatInputHint': 'Write a message, link, or code snippet…',
      'sendMsg': 'Send',
      'portForwardTitle': 'Router Port Forwarding (Direct Internet)',
      'portForwardDesc': 'Forward TCP port 53317 on your router to this device and share your public IP + Access Key.',
      'tailscaleTitle': 'Tailscale Mesh VPN (Zero-Config Encrypted)',
      'tailscaleDesc': 'Enter your peer\'s 100.x.y.z Tailscale IP address. Works across NAT & firewalls without port forwarding.',
      'zerotierTitle': 'ZeroTier Virtual LAN',
      'zerotierDesc': 'Join the same ZeroTier network ID and connect using the managed virtual IP address.',
      'remoteSaved': 'Saved Global Peers',
      'remoteNone': 'No remote devices saved yet',
    },
    AppLang.turkish: {
      'devices': 'Cihazlar',
      'history': 'Geçmiş',
      'settings': 'Ayarlar',
      'scan': 'Yeniden Tara',
      'scanning': 'Taranıyor…',
      'ready': 'Almaya hazır',
      'serverOff': 'Sunucu kapalı',
      'autoAccept': 'Otomatik kabul',
      'askFirst': 'Önce sor',
      'nearby': 'Yakındaki cihazlar',
      'noDevices': 'Cihaz bulunamadı',
      'shareViaLink': 'Bağlantı ile paylaş',
      'shareDesc': 'Yerel ağındaki herkes tarayıcıdan indirebilir',
      'shareBtn': 'Paylaş',
      'stopShare': 'Paylaşımı durdur',
      'copyLink': 'Bağlantıyı kopyala',
      'linkCopied': 'Bağlantı kopyalandı',
      'showQr': 'QR Kod',
      'qrTitle': 'İndirmek için Tarayın',
      'send': 'Gönder',
      'clearHistory': 'Geçmişi temizle',
      'noTransfers': 'Henüz transfer yok',
      'device': 'Cihaz',
      'deviceName': 'Cihaz adı',
      'appearance': 'Görünüm',
      'receive': 'Alma',
      'network': 'Ağ',
      'about': 'Hakkında',
      'language': 'Dil / Language',

      'amoledTitle': 'Saf siyah (AMOLED)',
      'amoledSub': 'Karanlık modda tam siyah arka plan',
      'radarTitle': 'Cihaz radarı',
      'radarSub': 'Cihazları göster ve tarama sırasında radarı hareketlendir',
      'compactTitle': 'Kompakt başlık',
      'compactSub': 'Ekrana daha çok şey sığdırmak için büyük radarı gizle',
      'ipTitle': 'IP adreslerini göster',
      'ipSub': 'Ekrandaki IP\'leri gizlemek için kapat',
      'hapticTitle': 'Titreşim geri bildirimi',
      'hapticSub': 'Aktarım bittiğinde titreş',
      'textSize': 'Metin boyutu',

      'autoAcceptTitle': 'Otomatik kabul',
      'autoAcceptSub': 'Gelen dosyaları sormadan kaydet.',
      'saveFolder': 'Kayıt klasörü',
      'openFolder': 'Kayıt klasörünü aç',
      'groupBySender': 'Gönderene göre grupla',
      'groupBySenderSub': 'Dosyaları gönderenin adıyla kaydet',
      'overwrite': 'Mevcut dosyaların üzerine yaz',
      'overwriteSub': 'Kapalı: ikisini de tutar ve numara ekler',
      'trustedAuto': 'Güvenilir cihazlardan otomatik kabul',
      'trustedAutoSub': 'Cihazlar sekmesinde yıldıza dokunarak güvenin',
      'trustedDevs': 'Güvenilir cihazlar',
      'timeout': 'İstek zaman aşımı',

      'sharingSettings': 'Paylaşım Ayarları',
      'sharingSettingsDesc': 'Bağlantı paylaşım kurallarını, PIN ve filtreleri yönet',
      'linkSharingOptions': 'Bağlantı paylaşım seçenekleri',
      'oneTimeDownload': 'Tek seferlik indirme',
      'oneTimeDownloadDesc': 'İlk başarılı indirmeden sonra paylaşımı otomatik durdur',
      'allowedExtensions': 'İzin verilen uzantı filtresi',
      'allowedExtensionsDesc': 'Tüm dosyalar serbest (örn. png,jpg,pdf)',
      'askBeforeDownload': 'İndirmeden önce sor',
      'askBeforeDownloadDesc': 'Tarayıcıların dosyalarınızı görmesini onaylayın',
      'pin': 'PIN',
      'autoStopSharing': 'Paylaşımı otomatik durdur',

      'visibleToDevices': 'Diğer cihazlarca görülebilir',
      'visibleToDevicesDesc': 'Kapalı: başkaları sizi aramada göremez',
      'autoScan': 'Otomatik tarama',
      'autoScanDesc': 'Periyodik olarak cihazları ara',
      'scanInterval': 'Tarama aralığı',
      'scanSpeed': 'Tarama hızı',
      'scanSpeedDesc': 'Daha hızlı tarama cihazları daha çabuk bulur ama daha fazla ağ ve pil kullanır',
      'scanBalanced': 'Dengeli',
      'scanFast': 'Hızlı',
      'scanTurbo': 'Turbo',
      'scanVirtual': 'VPN ve sanal ağları tara',
      'scanVirtualDesc': 'Kapalı: VPN, sanal makine ve Docker adaptörleri atlanır, tarama daha hızlı olur',
      'bootAnim': 'Açılış animasyonu',
      'bootAnimDesc': 'Uygulama açılırken logo animasyonunun ne kadar süreceğini seç',
      'bootOff': 'Kapalı',
      'bootQuick': 'Kısa',
      'bootFull': 'Uzun',
      'searchSettings': 'Ayarlarda ara...',
      'resetPrefs': 'Ayarları sıfırla',
      'noResults': 'Ayar bulunamadı',
      'statusConnected': 'bağlı',
      'statusOffline': 'Kapalı',
      'statusScanning': 'Taranıyor...',
      'statusServer': 'Sunucu',
      'subLanguage': 'Uygulamanın dilini seç.',
      'subAppearance': 'Renkler, yazı boyutu, açılış ve uygulamanın görünümü.',
      'subReceive': 'Dosyaların nereye gideceği ve kimlerin dosya gönderebileceği.',
      'subLink': 'Dosyaları bağlantı ile paylaşma seçenekleri.',
      'subNetwork': 'Görünürlük, tarama ve port.',
      'subHistory': 'Aktarım listesini sakla veya temizle.',
      'subAbout': 'Sürüm, değişiklik günlüğü ve sıfırlama.',
      'copied': 'Kopyalandı',
      'remoteTitle': 'Uzaktan erişim',
      'subRemote': 'Başka ağlardaki cihazlara internet üzerinden dosya gönder.',
      'remoteAllow': 'Uzaktan erişime izin ver',
      'remoteAllowDesc': 'Wi-Fi ağın dışındaki cihazların sana dosya göndermesine izin verir. Router\'da portu yönlendir ya da Tailscale gibi bir VPN kullan',
      'remoteKey': 'Erişim anahtarı',
      'remoteNewKey': 'Yeni anahtar',
      'remoteAddress': 'Genel adresin',
      'remoteAddressDesc': 'Bulmak için büyüteç simgesine dokun (api.ipify.org\'a sorar)',
      'remoteConnect': 'Cihaza bağlan',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Senin Desk Code’un',
      'deskHelp': 'Aynı yerel ağdaki cihazın Desk Code’unu yapıştır. Karşı cihaz isteği onaylamalı.',
      'deskOwnCodeError': 'Karşı cihazın kodunu gir.',
      'deskNotFound': 'Cihaz bulunamadı. Kodu ve iki cihazın da aynı yerel ağda olduğunu kontrol et.',
      'incomingMessage': '{name} cihazından yeni mesaj',
      'incomingFile': '{name} cihazından dosya geldi',
      'deskOffline': 'Bağlanmak için LocalBridge’i aç.',
      'deskDeclined': 'Bağlantı reddedildi veya erişim anahtarı geçersiz.',
      'deskBusy': 'Karşı cihaz başka bir isteği işliyor. Tekrar dene.',
      'deskUpdateRequired': 'Desk Code onayı için karşı cihazdaki LocalBridge’i güncelle.',
      'deskIncoming': '{name} bağlanmak istiyor',
      'deskApprove': 'Bağlantıya izin ver',
      'deskApprovalInfo': 'Bu cihaz sohbet başlatabilir ve dosya gönderme isteği iletebilir.',
      'deskConnected': '{name} cihazına bağlanıldı',
      'deviceRemove': 'Cihazı kaldır',
      'chatSendFailed': 'Mesaj gönderilemedi. Seçili cihazın bağlantısını kontrol et.',
      'chatApprovalPending': 'Karşı cihazın onayı bekleniyor…',
      'muteChat': 'Bildirimleri sustur',
      'unmuteChat': 'Bildirimlerin sesini aç',
      'muteChatUntil': '{time} saatine kadar sessizde',
      'muteMinutes': '{n} dakika',
      'muteHours': '{n} saat',
      'chatOnline': 'Çevrimiçi',
      'globalChatConnect': 'Uzak sohbete bağlan',
      'globalChatHelp': 'IP:port veya VPN adresini ve karşı cihazın erişim anahtarını gir. Desk Code yerel ağdaki cihazları bulur.',
      'remoteConnectDesc': 'Başka ağdaki bir cihazı adresiyle ekle',
      'remoteConnectHelp': 'Diğer cihazın genel adresini ve erişim anahtarını gir. Tailscale gibi VPN adreslerinde anahtar boş kalabilir.',
      'remoteAddrHint': 'Adres (örnek 203.0.113.5:53317)',
      'remoteKeyHint': 'Erişim anahtarı',
      'remoteConnectBtn': 'Bağlan',
      'remoteBadAddr': 'Bu adres geçerli değil',
      'remoteUnreach': 'Cihaza ulaşılamadı. Adresi, port yönlendirmeyi ve orada LocalBridge\'in açık olduğunu kontrol et',
      'remoteDenied': 'Erişim reddedildi. Anahtar yanlış ya da o cihazda uzaktan erişim kapalı',
      'remoteWarnTitle': 'Şifreli değil',
      'remoteWarn': 'Uzak aktarımlar düz HTTP kullanır, anahtar ve dosyalar yolda okunabilir. Özel dosyalar için Tailscale gibi bir VPN kullan',
      'statusBar': 'Durum çubuğu',
      'statusBarDesc': 'Büyük pencerelerde alttaki çubuğu göster',
      'mouseGlow': 'Işık fareyi takip etsin',
      'mouseGlowDesc': 'Fare imlecinin altında yumuşak bir parlama',
      'glowLevel': 'Arka plan parlaması',
      'use24h': '24 saat biçimi',
      'use24hDesc': 'Kapalı: saatler ÖÖ/ÖS ile gösterilir',
      'sortDevices': 'Cihazları sırala',
      'sortName': 'İsim',
      'sortIp': 'Adres',
      'sortFound': 'Bulunma sırası',
      'soundDone': 'Aktarım bitince ses çal',
      'soundDoneDesc': 'Gönderme veya alma sonrası kısa bir ses çalar',
      'confirmSend': 'Göndermeden önce onayla',
      'confirmSendDesc': 'Dosyalar bir cihaza gönderilmeden önce sorar',
      'sendConfirm': '{n} cihazına gönderilsin mi?',
      'startOnline': 'Açık başlat',
      'startOnlineDesc': 'Kapalı: güç düğmesine basana kadar LocalBridge gizli kalır',
      'confirmClear': 'Geçmişi silmeden önce onayla',
      'confirmClearDesc': 'Aktarım listesi silinmeden önce sorar',
      'hoverFx': 'Üzerine gelme efektleri',
      'hoverFxDesc': 'Fare üzerine gelince kartlar büyür ve parlar',
      'liteMode': 'Hafif Mod (Patates Modu)',
      'liteModeShort': 'Hafif Mod',
      'liteModeDesc': 'Düşük sistemlerde kasma ve donmayı önlemek için tüm gölgeleri, efektleri, animasyonları ve arka plan taramalarını kapatır',
      'trimRamTip': 'Anlık CPU ve RAM kullanımı · Belleği temizlemek için tıkla',
      'railStats': 'Yan menü istatistikleri',
      'railStatsDesc': 'Yan menüde yakındaki, gönderilen ve alınan sayılarını göster',
      'keepScreenAwake': 'Aktarımda ekranı açık tut',
      'keepScreenAwakeDesc': 'Dosya gönderirken, alırken veya QR paylaşımında ekranın kapanmasını önler',
      'floatingMobileDock': 'Yüzen Cam Alt Çubuk',
      'floatingMobileDockDesc': 'Ortada Gönder düğmeli yüzen cam alt çubuğu kullan',
      'swipeNavigation': 'Kaydırarak sekme geçişi',
      'swipeNavigationDesc': 'Ana Sayfa, Global Connect, QR ve Sohbet arasında yana kaydırarak geç',
      'showSpeedGraph': 'Canlı hız grafiği',
      'showSpeedGraphDesc': 'Aktif aktarım kartlarında anlık hız dalgasını göster',
      'autoCopyReceivedText': 'Gelen mesajları otomatik kopyala',
      'autoCopyReceivedTextDesc': 'Bridge Chat üzerinden gelen metin ve bağlantıları panoya otomatik kopyalar',
      'wifiOnlyGuard': 'Yalnızca yerel Wi-Fi koruması',
      'wifiOnlyGuardDesc': 'Yerel özel Wi-Fi / LAN ağı algılanmazsa göndermeden önce uyarır',
      'hapticStrength': 'Titreşim şiddeti',
      'hapticStrengthDesc': 'Düğmeler, anahtarlar ve alt çubuk dokunuşları için titreşim hissi',
      'hapticOff': 'Kapalı',
      'hapticLight': 'Hafif',
      'hapticCrisp': 'Net',
      'wifiGuardBlocked': 'Yerel özel Wi-Fi algılanamadı — yerel Wi-Fi koruması açık',
      'mobileQuickHub': 'Hızlı Menü',
      'actionSendSub': 'Doğrudan LAN aktarımı',
      'actionQrSub': 'Tarayıcıdan indir',
      'actionLinkSub': 'Geçici link ve PIN',
      'actionDeskSub': 'Masa Kodu ile bağlan',
      'homeDropPrompt': 'Dosyaları pencereye bırak veya seç',
      'homeDropBrowse': 'Dosya Seç',
      'radarHubTooltip': 'Ağı anında taramak için tıkla',
      'telemetryTitle': 'Canlı Ağ Nabzı',
      'telemetryJustNow': 'Az önce tarandı',
      'telemetryAgoSec': '{s} sn önce',
      'telemetryListening': 'Dinleniyor',
      'telemetryCertFp': 'TLS Parmak İzi',
      'telemetryKnownOffline': 'Çevrimdışı kayıtlı',
      'chatChannels': 'Kanallar',
      'chatPersonalVault': 'Kişisel Notlar',
      'chatVaultSub': 'Notlar, linkler ve kodlar',
      'chatVaultEmptyTitle': 'Kişisel Pano ve Not Kasanız',
      'chatVaultEmptySub': 'Cihaz bağlı olmasa bile not, link veya kod parçası kaydedin; cihaz bağlanınca tek tıkla iletin.',
      'chatSearchHint': 'Mesajlarda ara…',
      'chatCodeMode': 'Kod bloğu',
      'chatQuickTools': 'Hızlı ekle',
      'chatInsertIp': 'IP ve Port ekle',
      'chatInsertDesk': 'Masa Kodu ekle',
      'chatPin': 'Sabitle',
      'chatUnpin': 'Sabitlemeyi kaldır',
      'chatReply': 'Alıntıla',
      'chatForward': 'Cihaza ilet',
      'chatExport': 'Sohbeti kopyala',
      'chatOpenVault': 'Kişisel Notları Aç',
      'chatForwarded': 'İletildi',
      'delete': 'Sil',
      'devicesManualPairHint': 'Doğrudan bağlanmak için sağ taraftan Masa Kodu yapıştırabilir veya uzak cihaz ekleyebilirsiniz.',
      'deviceSpecsTitle': 'Cihaz Özellikleri',
      'deviceFormDesktop': 'Masaüstü',
      'deviceFormLaptop': 'Dizüstü',
      'specProcessor': 'İşlemci',
      'specGraphics': 'Ekran Kartı',
      'specMemory': 'Bellek (RAM)',
      'specOs': 'İşletim Sistemi',
      'specArch': 'Sistem Mimarisi',
      'copyIpOnly': 'IP adresini kopyala',
      'copyPortOnly': 'Portu kopyala',
      'copyFullAddress': 'Tam adresi kopyala (IP:Port)',
      'copyAllSpecs': 'Özellikleri kopyala',
      'specThreads': 'iş parçacığı',
      'port': 'Port',

      'saveHistory': 'Geçmişi kaydet',
      'historySize': 'Geçmiş boyutu',
      'resetSettings': 'Ayarları sıfırla',
      'whatsNew': 'Yenilikler neler?',
      'current': 'Mevcut',
      'update': 'Güncelleme',
      'cancel': 'İptal',
      'save': 'Kaydet',
      'reset': 'Sıfırla',
      'clear': 'Temizle',
      'resetConfirm': 'Tüm ayarlar sıfırlansın mı?',

      'filterAll': 'Tümü',
      'filterSent': 'Gönderilen',
      'filterReceived': 'Alınan',
      'to': 'Alıcı',
      'from': 'Gönderen',
      'active': 'Aktif',
      'sharingNow': 'Şu an paylaşılıyor',
      'noDevicesHint': '$kAppName uygulamasının diğer cihazda açık ve ikisinin de aynı Wi-Fi, Ethernet veya yerel ağda olduğundan emin ol.',
      'firewallHint': 'Windows Güvenlik Duvarı sorarsa "Özel ağlar"a izin ver.',

      'disabled': 'Devre dışı',
      'turnOn': 'Aç',
      'turnOff': 'Kapat',
      'offlineTitle': '$kAppName kapalı',
      'offlineHint': 'Tarama yapılmıyor ve diğer cihazlar seni göremez. Yeniden açmak için sağ üstteki düğmeye dokun.',
      'security': 'Güvenlik',
      'sharePage': 'Paylaşım sayfası',
      'maxDownloads': 'İndirme limiti',
      'maxDownloadsDesc': 'Bu kadar indirmeden sonra paylaşımı durdur',
      'unlimited': 'Sınırsız',
      'off': 'Kapalı',
      'pinAttempts': 'PIN deneme sınırı',
      'pinAttemptsDesc': 'Çok fazla yanlış PIN girince tarayıcıyı engelle',
      'shareMessage': 'İndirme sayfası mesajı',
      'shareMessageDesc': 'Bağlantıyı açanlara gösterilen isteğe bağlı not',
      'shareMessageHint': 'örn. Tatil fotoğrafları',
      'showQrTitle': 'QR kodu göster',
      'showQrDesc': 'Paylaşım sırasında QR kod göster',
      'autoCopy': 'Bağlantıyı otomatik kopyala',
      'autoCopyDesc': 'Paylaşım başlayınca bağlantıyı panoya kopyala',

      'quickSettings': 'Hızlı ayarlar',
      'trustedOnly': 'Yalnızca güvenilir cihazlar',
      'trustedOnlyDesc': 'Yıldızlamadığın cihazların gönderme isteklerini yok say',
      'maxReceive': 'Gelen dosya boyutu sınırı',
      'maxReceiveDesc': 'Bundan büyük aktarımları reddet',
      'openAfter': 'Aldıktan sonra klasörü aç',
      'openAfterDesc': 'Aktarım bitince kaydedilen dosyayı göster',
      'sidebarNearby': 'Yakında',
      'globalConnect': 'Global Connect',
      'globalTransfer': 'Global Transfer',
      'bridgeChat': 'Bridge Chat',
      'globalConnectDesc': 'Genel IP, Tailscale veya ZeroTier üzerinden başka ağlardaki cihazlara bağlan',
      'globalTransferDesc': 'Yerel ve küresel cihazlara doğrudan dosya gönder veya anında web bağlantısı paylaş',
      'bridgeChatDesc': 'Bağlı cihazlarla anlık P2P mesajlaşma, bağlantı ve pano senkronizasyonu',
      'chatPlaceholder': 'Bir mesaj, bağlantı veya kod parçası yaz…',
      'sendClipboard': 'Panoyu Gönder',
      'broadcastAll': 'Tüm Cihazlar (Yayın)',
      'noMessages': 'Henüz mesaj yok',
      'noMessagesHint': 'Bağlı herhangi bir cihaza anında P2P mesaj, bağlantı veya pano metni gönder.',
      'selectFiles': 'Aktarılacak Dosyaları Seç',
      'dropZoneSub': 'Yerel veya küresel herhangi bir cihaza tam hızda doğrudan P2P aktarım',
      'savedPeers': 'Kayıtlı Küresel Cihazlar',
      'noSavedPeers': 'Henüz kayıtlı uzak cihaz yok',
      'nodeIdentity': 'Küresel Düğüm Kimliği',
      'clearChat': 'Sohbeti temizle',
      'globalNodeCard': 'Küresel Düğüm Kimliğin',
      'globalActiveBadge': 'Uzaktan Erişim Aktif — Küresel bağlantılara hazır',
      'copyInviteInfo': 'Bağlantı Davetini Kopyala',
      'inviteCopied': 'Bağlantı daveti panoya kopyalandı',
      'globalConnectSub': 'Desk Code ile bağlan, mesaj ve dosya gönder',
      'globalTransferSub': 'Yerel ve küresel cihazlara doğrudan dosya gönder veya anında web bağlantısı paylaş',
      'bridgeChatSub': 'Bağlı cihazlarla anlık P2P mesajlaşma, bağlantı ve pano senkronizasyonu',
      'dropZoneTitle': 'Yüksek Hızlı P2P Aktarım Merkezi',
      'selectTargetPeer': 'Hedef Cihaz / Kanal',
      'allPeersChannel': 'Tüm Cihazlar (Yayın)',
      'chatEmpty': 'Henüz mesaj yok',
      'chatEmptySub': 'Bağlı herhangi bir cihaza anında P2P mesaj, bağlantı veya pano metni gönder.',
      'chatInputHint': 'Bir mesaj, bağlantı veya kod parçası yaz…',
      'sendMsg': 'Gönder',
      'portForwardTitle': 'Router Port Yönlendirme (Doğrudan İnternet)',
      'portForwardDesc': 'Modeminizden 53317 TCP portunu bu cihaza yönlendirin ve Genel IP + Erişim Anahtarınızı paylaşın.',
      'tailscaleTitle': 'Tailscale Mesh VPN (Şifreli & Ayarsız)',
      'tailscaleDesc': 'Karşı cihazın 100.x.y.z Tailscale IP adresini girin. Port açmadan tüm güvenlik duvarlarını aşar.',
      'zerotierTitle': 'ZeroTier Sanal LAN',
      'zerotierDesc': 'Aynı ZeroTier ağına katılın ve atanan sanal IP adresiyle doğrudan bağlanın.',
      'remoteSaved': 'Kayıtlı Küresel Cihazlar',
      'remoteNone': 'Henüz kayıtlı uzak cihaz yok',
    },
    AppLang.russian: {
      'devices': 'Устройства',
      'history': 'История',
      'settings': 'Настройки',
      'scan': 'Сканировать',
      'scanning': 'Сканирование…',
      'ready': 'Готов к приему',
      'serverOff': 'Сервер выключен',
      'autoAccept': 'Автоприем',
      'askFirst': 'Спрашивать',
      'nearby': 'Устройства поблизости',
      'noDevices': 'Устройства не найдены',
      'shareViaLink': 'Поделиться ссылкой',
      'shareDesc': 'Любой в вашей локальной сети может скачать через браузер',
      'shareBtn': 'Поделиться',
      'stopShare': 'Остановить обмен',
      'copyLink': 'Копировать ссылку',
      'linkCopied': 'Ссылка скопирована',
      'showQr': 'QR-код',
      'qrTitle': 'Сканируйте для скачивания',
      'send': 'Отправить',
      'clearHistory': 'Очистить историю',
      'noTransfers': 'Нет переводов',
      'device': 'Устройство',
      'deviceName': 'Имя устройства',
      'appearance': 'Внешний вид',
      'receive': 'Получение',
      'network': 'Сеть',
      'about': 'О программе',
      'language': 'Язык',

      'amoledTitle': 'Чистый черный (AMOLED)',
      'amoledSub': 'Истинно черный фон в темном режиме',
      'radarTitle': 'Радар устройств',
      'radarSub': 'Показывать устройства и анимировать поиск',
      'compactTitle': 'Компактный заголовок',
      'compactSub': 'Скрыть большой радар',
      'ipTitle': 'Показывать IP-адреса',
      'ipSub': 'Отключите, чтобы скрыть IP',
      'hapticTitle': 'Виброотклик',
      'hapticSub': 'Вибрация по завершении передачи',
      'textSize': 'Размер текста',

      'autoAcceptTitle': 'Автоприем',
      'autoAcceptSub': 'Сохранять входящие файлы без вопросов.',
      'saveFolder': 'Папка сохранения',
      'openFolder': 'Открыть папку сохранения',
      'groupBySender': 'Группировать по отправителю',
      'groupBySenderSub': 'Сохранять файлы в папку отправителя',
      'overwrite': 'Перезаписывать существующие',
      'overwriteSub': 'Выкл: сохраняет оба файла',
      'trustedAuto': 'Автоприем от доверенных устройств',
      'trustedAutoSub': 'Нажмите звездочку рядом с устройством',
      'trustedDevs': 'Доверенные устройства',
      'timeout': 'Тайм-аут запроса',

      'sharingSettings': 'Настройки общего доступа',
      'sharingSettingsDesc': 'Управление правилами ссылок, PIN и фильтрами',
      'linkSharingOptions': 'Параметры ссылок',
      'oneTimeDownload': 'Одноразовая загрузка',
      'oneTimeDownloadDesc': 'Остановить обмен после первой загрузки',
      'allowedExtensions': 'Фильтр расширений',
      'allowedExtensionsDesc': 'Разрешены все файлы',
      'askBeforeDownload': 'Спрашивать перед скачиванием',
      'askBeforeDownloadDesc': 'Подтверждать доступ для браузера',
      'pin': 'PIN-код',
      'autoStopSharing': 'Авто-остановка',

      'visibleToDevices': 'Видим для других',
      'visibleToDevicesDesc': 'Выкл: вас не найдут в поиске',
      'autoScan': 'Автосканирование',
      'autoScanDesc': 'Искать устройства периодически',
      'scanInterval': 'Интервал сканирования',
      'scanSpeed': 'Скорость сканирования',
      'scanSpeedDesc': 'Быстрое сканирование находит устройства раньше, но использует больше сети и батареи',
      'scanBalanced': 'Сбалансированная',
      'scanFast': 'Быстрая',
      'scanTurbo': 'Турбо',
      'scanVirtual': 'Сканировать VPN и виртуальные сети',
      'scanVirtualDesc': 'Выкл: адаптеры VPN, виртуальных машин и Docker пропускаются, сканирование быстрее',
      'bootAnim': 'Анимация запуска',
      'bootAnimDesc': 'Выберите, как долго играет анимация логотипа при запуске',
      'bootOff': 'Выкл',
      'bootQuick': 'Короткая',
      'bootFull': 'Полная',
      'searchSettings': 'Поиск настроек...',
      'resetPrefs': 'Сбросить настройки',
      'noResults': 'Настройки не найдены',
      'statusConnected': 'подключено',
      'statusOffline': 'Выключено',
      'statusScanning': 'Сканирование...',
      'statusServer': 'Сервер',
      'subLanguage': 'Выберите язык приложения.',
      'subAppearance': 'Цвета, размер текста, запуск и внешний вид.',
      'subReceive': 'Куда сохраняются файлы и кто может их отправлять.',
      'subLink': 'Параметры раздачи файлов по ссылке.',
      'subNetwork': 'Видимость, сканирование и порт.',
      'subHistory': 'Хранить или очистить список передач.',
      'subAbout': 'Версия, список изменений и сброс.',
      'copied': 'Скопировано',
      'remoteTitle': 'Удалённый доступ',
      'subRemote': 'Отправка файлов на устройства в других сетях через интернет.',
      'remoteAllow': 'Разрешить удалённый доступ',
      'remoteAllowDesc': 'Позволяет устройствам вне вашей Wi-Fi сети отправлять вам файлы. Пробросьте порт на роутере или используйте VPN, например Tailscale',
      'remoteKey': 'Ключ доступа',
      'remoteNewKey': 'Новый ключ',
      'remoteAddress': 'Ваш публичный адрес',
      'remoteAddressDesc': 'Нажмите на лупу, чтобы узнать (запрос к api.ipify.org)',
      'remoteConnect': 'Подключиться к устройству',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Ваш Desk Code',
      'deskHelp': 'Вставьте Desk Code устройства в локальной сети. Второе устройство должно принять запрос.',
      'deskOwnCodeError': 'Введите код другого устройства.',
      'deskNotFound': 'Устройство не найдено. Проверьте код и убедитесь, что оба устройства в одной локальной сети.',
      'incomingMessage': 'Новое сообщение от {name}',
      'incomingFile': 'Получен файл от {name}',
      'deskOffline': 'Включите LocalBridge перед подключением.',
      'deskDeclined': 'Подключение отклонено или ключ доступа неверен.',
      'deskBusy': 'Устройство обрабатывает другой запрос. Попробуйте снова.',
      'deskUpdateRequired': 'Обновите LocalBridge на другом устройстве для подтверждения по Desk Code.',
      'deskIncoming': '{name} запрашивает подключение',
      'deskApprove': 'Разрешить подключение',
      'deskApprovalInfo': 'Устройство сможет открыть чат и запросить передачу файлов.',
      'deskConnected': 'Подключено к {name}',
      'deviceRemove': 'Удалить устройство',
      'chatSendFailed': 'Не удалось отправить сообщение. Проверьте подключение выбранного устройства.',
      'chatApprovalPending': 'Ожидание подтверждения на другом устройстве…',
      'chatOnline': 'В сети',
      'globalChatConnect': 'Подключиться к удалённому чату',
      'globalChatHelp': 'Введите IP:порт или VPN-адрес и ключ доступа второго устройства. Desk Code находит устройства в локальной сети.',
      'muteChat': 'Отключить уведомления',
      'unmuteChat': 'Включить уведомления',
      'muteChatUntil': 'Без уведомлений до {time}',
      'muteMinutes': '{n} мин',
      'muteHours': '{n} ч',
      'remoteConnectDesc': 'Добавить устройство в другой сети по адресу',
      'remoteConnectHelp': 'Введите публичный адрес другого устройства и его ключ доступа. Для VPN-адресов, например Tailscale, ключ можно не вводить.',
      'remoteAddrHint': 'Адрес (например 203.0.113.5:53317)',
      'remoteKeyHint': 'Ключ доступа',
      'remoteConnectBtn': 'Подключиться',
      'remoteBadAddr': 'Неверный адрес',
      'remoteUnreach': 'Не удалось связаться с устройством. Проверьте адрес, проброс порта и что LocalBridge там включён',
      'remoteDenied': 'Доступ запрещён. Неверный ключ или удалённый доступ выключен на том устройстве',
      'remoteWarnTitle': 'Без шифрования',
      'remoteWarn': 'Удалённые передачи идут по обычному HTTP, ключ и файлы могут быть прочитаны по пути. Для личных файлов используйте VPN, например Tailscale',
      'statusBar': 'Строка состояния',
      'statusBarDesc': 'Показывать полосу внизу больших окон',
      'mouseGlow': 'Свет следует за мышью',
      'mouseGlowDesc': 'Мягкое свечение под курсором мыши',
      'glowLevel': 'Свечение фона',
      'use24h': '24-часовой формат',
      'use24hDesc': 'Выкл: время с AM и PM',
      'sortDevices': 'Сортировка устройств',
      'sortName': 'Имя',
      'sortIp': 'Адрес',
      'sortFound': 'Порядок обнаружения',
      'soundDone': 'Звук по окончании передачи',
      'soundDoneDesc': 'Короткий звук после отправки или получения',
      'confirmSend': 'Подтверждать отправку',
      'confirmSendDesc': 'Спрашивать перед отправкой файлов на устройство',
      'sendConfirm': 'Отправить на {n}?',
      'startOnline': 'Запускать включённым',
      'startOnlineDesc': 'Выкл: LocalBridge скрыт, пока вы не нажмёте кнопку питания',
      'confirmClear': 'Подтверждать очистку истории',
      'confirmClearDesc': 'Спрашивать перед удалением списка передач',
      'hoverFx': 'Эффекты наведения',
      'hoverFxDesc': 'Карточки увеличиваются и светятся под мышью',
      'railStats': 'Статистика в боковом меню',
      'railStatsDesc': 'Показывать число найденных, отправленных и полученных в боковом меню',
      'keepScreenAwake': 'Не выключать экран при передаче',
      'keepScreenAwakeDesc': 'Предотвращает сон экрана во время отправки, приёма и QR-раздачи',
      'floatingMobileDock': 'Плавающая стеклянная панель',
      'floatingMobileDockDesc': 'Современная нижняя панель с кнопкой «Отправить» по центру',
      'swipeNavigation': 'Навигация свайпом',
      'swipeNavigationDesc': 'Переключайте Главную, Global Connect, QR и Чат свайпом влево/вправо',
      'showSpeedGraph': 'График скорости в реальном времени',
      'showSpeedGraphDesc': 'Показывать волну скорости на карточках активной передачи',
      'autoCopyReceivedText': 'Автокопирование входящего текста',
      'autoCopyReceivedTextDesc': 'Автоматически копировать сообщения Bridge Chat в буфер обмена',
      'wifiOnlyGuard': 'Защита локального Wi-Fi',
      'wifiOnlyGuardDesc': 'Предупреждать перед отправкой, если не найдена частная локальная сеть',
      'hapticStrength': 'Сила виброотклика',
      'hapticStrengthDesc': 'Интенсивность тактильной отдачи кнопок и навигации',
      'hapticOff': 'Выкл',
      'hapticLight': 'Мягко',
      'hapticCrisp': 'Чётко',
      'wifiGuardBlocked': 'Локальный Wi-Fi не обнаружен — включена защита локальной сети',
      'mobileQuickHub': 'Быстрый доступ',
      'actionSendSub': 'Прямая передача',
      'actionQrSub': 'Скачать в браузере',
      'actionLinkSub': 'Ссылка и PIN',
      'actionDeskSub': 'По коду стола',
      'homeDropPrompt': 'Перетащите файлы или выберите',
      'homeDropBrowse': 'Выбрать файлы',
      'radarHubTooltip': 'Нажмите для сканирования сети',
      'telemetryTitle': 'Пульс сети',
      'telemetryJustNow': 'Только что',
      'telemetryAgoSec': '{s} с назад',
      'telemetryListening': 'Ожидание',
      'telemetryCertFp': 'Отпечаток TLS',
      'telemetryKnownOffline': 'Известные офлайн',
      'chatChannels': 'Каналы',
      'chatPersonalVault': 'Личные заметки',
      'chatVaultSub': 'Заметки, ссылки и код',
      'chatVaultEmptyTitle': 'Личное хранилище заметок',
      'chatVaultEmptySub': 'Сохраняйте заметки, ссылки и код офлайн и пересылайте на любое устройство в один клик.',
      'chatSearchHint': 'Поиск сообщений…',
      'chatCodeMode': 'Блок кода',
      'chatQuickTools': 'Быстрая вставка',
      'chatInsertIp': 'Вставить IP и порт',
      'chatInsertDesk': 'Вставить Desk Code',
      'chatPin': 'Закрепить',
      'chatUnpin': 'Открепить',
      'chatReply': 'Цитировать',
      'chatForward': 'Переслать',
      'chatExport': 'Копировать чат',
      'chatOpenVault': 'Открыть заметки',
      'chatForwarded': 'Переслано',
      'delete': 'Удалить',
      'devicesManualPairHint': 'Или вставьте Desk Code справа для прямого подключения по LAN или VPN.',
      'deviceSpecsTitle': 'Характеристики устройства',
      'deviceFormDesktop': 'Настольный ПК',
      'deviceFormLaptop': 'Ноутбук',
      'specProcessor': 'Процессор',
      'specGraphics': 'Видеокарта',
      'specMemory': 'Память (ОЗУ)',
      'specOs': 'Операционная система',
      'specArch': 'Архитектура',
      'copyIpOnly': 'Копировать IP',
      'copyPortOnly': 'Копировать порт',
      'copyFullAddress': 'Копировать полный адрес',
      'copyAllSpecs': 'Копировать всё',
      'specThreads': 'потоков',
      'port': 'Порт',

      'saveHistory': 'Сохранять историю',
      'historySize': 'Размер истории',
      'resetSettings': 'Сбросить настройки',
      'whatsNew': 'Что нового',
      'current': 'Текущая',
      'update': 'Обновление',
      'cancel': 'Отмена',
      'save': 'Сохранить',
      'reset': 'Сбросить',
      'clear': 'Очистить',
      'resetConfirm': 'Сбросить все настройки?',

      'filterAll': 'Все',
      'filterSent': 'Отправленные',
      'filterReceived': 'Полученные',
      'to': 'Кому',
      'from': 'От',
      'active': 'Активен',
      'sharingNow': 'Идёт раздача',
      'noDevicesHint': 'Убедитесь, что $kAppName открыт на другом устройстве и оба подключены к одной сети Wi-Fi, Ethernet или LAN.',
      'firewallHint': 'Если брандмауэр Windows спросит, разрешите «Частные сети».',

      'disabled': 'Отключено',
      'turnOn': 'Включить',
      'turnOff': 'Выключить',
      'offlineTitle': '$kAppName выключен',
      'offlineHint': 'Сканирование остановлено, другие устройства вас не видят. Чтобы включить снова, нажмите кнопку справа вверху.',
      'security': 'Безопасность',
      'sharePage': 'Страница раздачи',
      'maxDownloads': 'Лимит загрузок',
      'maxDownloadsDesc': 'Остановить обмен после указанного числа загрузок',
      'unlimited': 'Без лимита',
      'off': 'Выкл',
      'pinAttempts': 'Лимит попыток PIN',
      'pinAttemptsDesc': 'Блокировать браузер после нескольких неверных PIN',
      'shareMessage': 'Сообщение на странице загрузки',
      'shareMessageDesc': 'Необязательная заметка для открывших ссылку',
      'shareMessageHint': 'например, Фото из поездки',
      'showQrTitle': 'Показывать QR-код',
      'showQrDesc': 'Показывать QR-код во время раздачи',
      'autoCopy': 'Копировать ссылку автоматически',
      'autoCopyDesc': 'Копировать ссылку в буфер обмена при начале раздачи',

      'quickSettings': 'Быстрые настройки',
      'trustedOnly': 'Только доверенные устройства',
      'trustedOnlyDesc': 'Игнорировать запросы от устройств без звёздочки',
      'maxReceive': 'Лимит размера входящих',
      'maxReceiveDesc': 'Отклонять передачи больше этого размера',
      'openAfter': 'Открывать папку после получения',
      'openAfterDesc': 'Показывать сохранённый файл по завершении передачи',
      'sidebarNearby': 'Рядом',
      'globalConnect': 'Global Connect',
      'globalTransfer': 'Global Transfer',
      'bridgeChat': 'Bridge Chat',
      'globalConnectDesc': 'Подключение к устройствам в других сетях через публичный IP, Tailscale или ZeroTier',
      'globalTransferDesc': 'Прямая отправка файлов на локальные и удалённые устройства или раздача по ссылке',
      'bridgeChatDesc': 'Мгновенный P2P-чат, обмен ссылками и буфером с подключёнными устройствами',
      'chatPlaceholder': 'Введите сообщение, ссылку или код…',
      'sendClipboard': 'Отправить буфер',
      'broadcastAll': 'Все устройства (Эфир)',
      'noMessages': 'Сообщений пока нет',
      'noMessagesHint': 'Отправляйте мгновенные P2P-сообщения, ссылки или текст из буфера.',
      'selectFiles': 'Выбрать файлы для отправки',
      'dropZoneSub': 'Прямая высокоскоростная P2P-передача на любое устройство',
      'savedPeers': 'Сохранённые удалённые устройства',
      'noSavedPeers': 'Удалённых устройств пока нет',
      'nodeIdentity': 'Глобальный идентификатор узла',
      'clearChat': 'Очистить чат',
      'globalNodeCard': 'Ваш глобальный узел',
      'globalActiveBadge': 'Удалённый доступ активен',
      'copyInviteInfo': 'Скопировать приглашение',
      'inviteCopied': 'Приглашение скопировано в буфер обмена',
      'globalConnectSub': 'Подключайтесь по Desk Code, отправляйте сообщения и файлы',
      'globalTransferSub': 'Прямая отправка файлов на локальные и удалённые устройства или раздача по ссылке',
      'bridgeChatSub': 'Мгновенный P2P-чат, обмен ссылками и буфером с подключёнными устройствами',
      'dropZoneTitle': 'Центр высокоскоростной P2P-передачи',
      'selectTargetPeer': 'Целевое устройство / Канал',
      'allPeersChannel': 'Все устройства (Эфир)',
      'chatEmpty': 'Сообщений пока нет',
      'chatEmptySub': 'Отправляйте мгновенные P2P-сообщения, ссылки или текст из буфера.',
      'chatInputHint': 'Введите сообщение, ссылку или код…',
      'sendMsg': 'Отправить',
      'portForwardTitle': 'Проброс портов роутера (Прямой Интернет)',
      'portForwardDesc': 'Пробросьте TCP-порт 53317 на роутере и передайте публичный IP и ключ доступа.',
      'tailscaleTitle': 'Tailscale Mesh VPN (Зашифровано)',
      'tailscaleDesc': 'Введите IP-адрес Tailscale (100.x.y.z) без необходимости проброса портов.',
      'zerotierTitle': 'Виртуальная сеть ZeroTier',
      'zerotierDesc': 'Подключитесь к одной сети ZeroTier и используйте виртуальный IP-адрес.',
      'remoteSaved': 'Сохранённые удалённые устройства',
      'remoteNone': 'Удалённых устройств пока нет',
    },
    AppLang.german: {
      'devices': 'Geräte',
      'history': 'Verlauf',
      'settings': 'Einstellungen',
      'language': 'Sprache',
      'appearance': 'Darstellung',
      'about': 'Über LocalBridge',
      'network': 'Netzwerk',
      'device': 'Gerät',
      'deviceName': 'Gerätename',
      'receive': 'Empfangen',
      'scan': 'Erneut suchen',
      'scanning': 'Suche läuft…',
      'ready': 'Empfangsbereit',
      'serverOff': 'Server aus',
      'statusOffline': 'Offline',
      'statusConnected': 'verbunden',
      'disabled': 'Deaktiviert',
      'turnOn': 'Einschalten',
      'turnOff': 'Ausschalten',
      'askFirst': 'Vorher fragen',
      'autoAccept': 'Automatisch annehmen',
      'nearby': 'Geräte in der Nähe',
      'noDevices': 'Keine Geräte gefunden',
      'noDevicesHint': 'Öffne LocalBridge auf beiden Geräten und verbinde sie mit demselben lokalen Netz.',
      'firewallHint': 'Erlaube LocalBridge für private Netzwerke, wenn Windows danach fragt.',
      'offlineTitle': 'LocalBridge ist offline',
      'offlineHint': 'Aktiviere LocalBridge, um Geräte zu finden und Dateien zu übertragen.',
      'send': 'Senden',
      'cancel': 'Abbrechen',
      'copied': 'Kopiert',
      'copyLink': 'Link kopieren',
      'deviceRemove': 'Gerät entfernen',
      'globalConnect': 'Verbinden',
      'globalConnectSub': 'Mit Desk Code verbinden und Nachrichten oder Dateien senden',
      'globalTransfer': 'Dateiübertragung',
      'globalTransferSub': 'Dateien direkt versenden oder per Link teilen',
      'bridgeChat': 'Bridge-Chat',
      'bridgeChatSub': 'Nachrichten und Links an verbundene Geräte senden',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Dein Desk Code',
      'deskHelp': 'Füge den Desk Code eines Geräts im lokalen Netz ein. Das andere Gerät muss zustimmen.',
      'deskOwnCodeError': 'Gib den Code des anderen Geräts ein.',
      'deskNotFound': 'Gerät nicht gefunden. Prüfe den Code und das lokale Netz.',
      'deskOffline': 'Schalte LocalBridge ein, um dich zu verbinden.',
      'deskDeclined': 'Verbindung abgelehnt oder Zugangsschlüssel ungültig.',
      'deskBusy': 'Das andere Gerät bearbeitet bereits eine Anfrage.',
      'deskUpdateRequired': 'Aktualisiere LocalBridge auf dem anderen Gerät.',
      'deskIncoming': '{name} möchte sich verbinden',
      'deskApprove': 'Verbindung zulassen',
      'deskApprovalInfo': 'Dieses Gerät darf chatten und Dateiübertragungen anfragen.',
      'deskConnected': 'Mit {name} verbunden',
      'remoteConnectBtn': 'Verbinden',
      'remoteConnect': 'Gerät verbinden',
      'remoteBadAddr': 'Ungültiger Code oder ungültige Adresse.',
      'remoteUnreach': 'Das Gerät ist nicht erreichbar.',
      'remoteTitle': 'Fernzugriff',
      'remoteSaved': 'Gespeicherte Geräte',
      'remoteNone': 'Keine Geräte gespeichert',
      'shareViaLink': 'Per Link teilen',
      'shareDesc': 'Dateien im lokalen Netz im Browser herunterladen',
      'shareBtn': 'Teilen',
      'stopShare': 'Freigabe beenden',
      'linkCopied': 'Link kopiert',
      'showQr': 'QR-Code',
      'selectFiles': 'Dateien auswählen',
      'selectTargetPeer': 'Ziel auswählen',
      'dropZoneTitle': 'Dateien senden',
      'dropZoneSub': 'Dateien direkt an ein Gerät übertragen',
      'allPeersChannel': 'Alle Geräte',
      'broadcastAll': 'Alle Geräte',
      'chatEmpty': 'Keine Nachrichten',
      'chatEmptySub': 'Sende Nachrichten, Links oder Text an ein verbundenes Gerät.',
      'chatInputHint': 'Nachricht schreiben…',
      'sendMsg': 'Senden',
      'sendClipboard': 'Zwischenablage senden',
      'clearChat': 'Chat leeren',
      'chatSendFailed': 'Nachricht konnte nicht gesendet werden.',
      'chatApprovalPending': 'Warte auf die Bestätigung des anderen Geräts…',
      'chatOnline': 'Online',
      'globalChatConnect': 'Mit entferntem Chat verbinden',
      'globalChatHelp': 'IP:Port oder VPN-Adresse und den Zugangsschlüssel des Zielgeräts eingeben. Desk Code findet Geräte im lokalen Netzwerk.',
      'muteChat': 'Benachrichtigungen stummschalten',
      'unmuteChat': 'Benachrichtigungen einschalten',
      'muteChatUntil': 'Stumm bis {time}',
      'muteMinutes': '{n} Minuten',
      'muteHours': '{n} Stunden',
      'incomingMessage': 'Neue Nachricht von {name}',
      'incomingFile': 'Datei von {name} empfangen',
      'filterSent': 'Gesendet',
      'filterReceived': 'Empfangen',
      'clearHistory': 'Verlauf löschen',
      'noTransfers': 'Noch keine Übertragungen',
      'whatsNew': 'Neuigkeiten',
      'radarTitle': 'Geräteradar',
      'radarSub': 'Geräte anzeigen und die Suche animieren',
    },
    AppLang.spanish: {
      'devices': 'Dispositivos',
      'history': 'Historial',
      'settings': 'Ajustes',
      'language': 'Idioma',
      'appearance': 'Apariencia',
      'about': 'Acerca de LocalBridge',
      'network': 'Red',
      'device': 'Dispositivo',
      'deviceName': 'Nombre del dispositivo',
      'receive': 'Recepción',
      'scan': 'Volver a buscar',
      'scanning': 'Buscando…',
      'ready': 'Listo para recibir',
      'serverOff': 'Servidor apagado',
      'statusOffline': 'Sin conexión',
      'statusConnected': 'conectados',
      'disabled': 'Desactivado',
      'turnOn': 'Activar',
      'turnOff': 'Desactivar',
      'askFirst': 'Preguntar antes',
      'autoAccept': 'Aceptar automáticamente',
      'nearby': 'Dispositivos cercanos',
      'noDevices': 'No se encontraron dispositivos',
      'noDevicesHint': 'Abre LocalBridge en ambos dispositivos y conéctalos a la misma red local.',
      'firewallHint': 'Si Windows lo solicita, permite LocalBridge en redes privadas.',
      'offlineTitle': 'LocalBridge está sin conexión',
      'offlineHint': 'Activa LocalBridge para buscar dispositivos y transferir archivos.',
      'send': 'Enviar',
      'cancel': 'Cancelar',
      'copied': 'Copiado',
      'copyLink': 'Copiar enlace',
      'deviceRemove': 'Quitar dispositivo',
      'globalConnect': 'Conexión',
      'globalConnectSub': 'Conéctate con un Desk Code para enviar mensajes y archivos',
      'globalTransfer': 'Transferencia',
      'globalTransferSub': 'Envía archivos directamente o compártelos por enlace',
      'bridgeChat': 'Chat de Bridge',
      'bridgeChatSub': 'Envía mensajes y enlaces a dispositivos conectados',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Tu Desk Code',
      'deskHelp': 'Pega el Desk Code de un dispositivo de tu red local. El otro dispositivo debe aceptar.',
      'deskOwnCodeError': 'Introduce el código del otro dispositivo.',
      'deskNotFound': 'No se encontró el dispositivo. Comprueba el código y la red local.',
      'deskOffline': 'Activa LocalBridge para conectarte.',
      'deskDeclined': 'Conexión rechazada o clave de acceso incorrecta.',
      'deskBusy': 'El otro dispositivo está atendiendo una solicitud.',
      'deskUpdateRequired': 'Actualiza LocalBridge en el otro dispositivo.',
      'deskIncoming': '{name} quiere conectarse',
      'deskApprove': 'Permitir conexión',
      'deskApprovalInfo': 'Este dispositivo podrá chatear y solicitar transferencias.',
      'deskConnected': 'Conectado a {name}',
      'remoteConnectBtn': 'Conectar',
      'remoteConnect': 'Conectar un dispositivo',
      'remoteBadAddr': 'Código o dirección no válidos.',
      'remoteUnreach': 'No se puede acceder al dispositivo.',
      'remoteTitle': 'Acceso remoto',
      'remoteSaved': 'Dispositivos guardados',
      'remoteNone': 'Sin dispositivos guardados',
      'shareViaLink': 'Compartir por enlace',
      'shareDesc': 'Descarga en el navegador dentro de la red local',
      'shareBtn': 'Compartir',
      'stopShare': 'Dejar de compartir',
      'linkCopied': 'Enlace copiado',
      'showQr': 'Código QR',
      'selectFiles': 'Elegir archivos',
      'selectTargetPeer': 'Elegir destino',
      'dropZoneTitle': 'Enviar archivos',
      'dropZoneSub': 'Transfiere archivos directamente a un dispositivo',
      'allPeersChannel': 'Todos los dispositivos',
      'broadcastAll': 'Todos los dispositivos',
      'chatEmpty': 'Sin mensajes',
      'chatEmptySub': 'Envía mensajes, enlaces o texto a un dispositivo conectado.',
      'chatInputHint': 'Escribe un mensaje…',
      'sendMsg': 'Enviar',
      'sendClipboard': 'Enviar portapapeles',
      'clearChat': 'Borrar chat',
      'chatSendFailed': 'No se pudo enviar el mensaje.',
      'chatApprovalPending': 'Esperando la confirmación del otro dispositivo…',
      'chatOnline': 'En línea',
      'globalChatConnect': 'Conectar al chat remoto',
      'globalChatHelp': 'Introduce la IP:puerto o dirección VPN y la clave del otro dispositivo. Desk Code encuentra dispositivos en la red local.',
      'muteChat': 'Silenciar notificaciones',
      'unmuteChat': 'Activar notificaciones',
      'muteChatUntil': 'En silencio hasta las {time}',
      'muteMinutes': '{n} minutos',
      'muteHours': '{n} horas',
      'incomingMessage': 'Nuevo mensaje de {name}',
      'incomingFile': 'Archivo recibido de {name}',
      'filterSent': 'Enviados',
      'filterReceived': 'Recibidos',
      'clearHistory': 'Borrar historial',
      'noTransfers': 'Aún no hay transferencias',
      'whatsNew': 'Novedades',
      'radarTitle': 'Radar de dispositivos',
      'radarSub': 'Muestra los dispositivos y anima la búsqueda',
    },
    AppLang.french: {
      'devices': 'Appareils',
      'history': 'Historique',
      'settings': 'Paramètres',
      'language': 'Langue',
      'appearance': 'Apparence',
      'about': 'À propos de LocalBridge',
      'network': 'Réseau',
      'device': 'Appareil',
      'deviceName': 'Nom de l’appareil',
      'receive': 'Réception',
      'scan': 'Relancer la recherche',
      'scanning': 'Recherche en cours…',
      'ready': 'Prêt à recevoir',
      'serverOff': 'Serveur arrêté',
      'statusOffline': 'Hors ligne',
      'statusConnected': 'connectés',
      'disabled': 'Désactivé',
      'turnOn': 'Activer',
      'turnOff': 'Désactiver',
      'askFirst': 'Demander d’abord',
      'autoAccept': 'Accepter automatiquement',
      'nearby': 'Appareils à proximité',
      'noDevices': 'Aucun appareil trouvé',
      'noDevicesHint': 'Ouvrez LocalBridge sur les deux appareils et connectez-les au même réseau local.',
      'firewallHint': 'Si Windows le demande, autorisez LocalBridge sur les réseaux privés.',
      'offlineTitle': 'LocalBridge est hors ligne',
      'offlineHint': 'Activez LocalBridge pour trouver des appareils et transférer des fichiers.',
      'send': 'Envoyer',
      'cancel': 'Annuler',
      'copied': 'Copié',
      'copyLink': 'Copier le lien',
      'deviceRemove': 'Retirer l’appareil',
      'globalConnect': 'Connexion',
      'globalConnectSub': 'Connectez-vous avec un Desk Code pour envoyer des messages et des fichiers',
      'globalTransfer': 'Transfert',
      'globalTransferSub': 'Envoyez des fichiers ou partagez-les par lien',
      'bridgeChat': 'Chat Bridge',
      'bridgeChatSub': 'Envoyez des messages et des liens aux appareils connectés',
      'deskTitle': 'Desk Code',
      'deskOwnCode': 'Votre Desk Code',
      'deskHelp': 'Collez le Desk Code d’un appareil du réseau local. L’autre appareil doit accepter.',
      'deskOwnCodeError': 'Saisissez le code de l’autre appareil.',
      'deskNotFound': 'Appareil introuvable. Vérifiez le code et le réseau local.',
      'deskOffline': 'Activez LocalBridge pour vous connecter.',
      'deskDeclined': 'Connexion refusée ou clé d’accès incorrecte.',
      'deskBusy': 'L’autre appareil traite déjà une demande.',
      'deskUpdateRequired': 'Mettez LocalBridge à jour sur l’autre appareil.',
      'deskIncoming': '{name} souhaite se connecter',
      'deskApprove': 'Autoriser la connexion',
      'deskApprovalInfo': 'Cet appareil pourra discuter et demander des transferts.',
      'deskConnected': 'Connecté à {name}',
      'remoteConnectBtn': 'Connecter',
      'remoteConnect': 'Connecter un appareil',
      'remoteBadAddr': 'Code ou adresse invalide.',
      'remoteUnreach': 'L’appareil est inaccessible.',
      'remoteTitle': 'Accès à distance',
      'remoteSaved': 'Appareils enregistrés',
      'remoteNone': 'Aucun appareil enregistré',
      'shareViaLink': 'Partager par lien',
      'shareDesc': 'Téléchargez depuis le navigateur sur le réseau local',
      'shareBtn': 'Partager',
      'stopShare': 'Arrêter le partage',
      'linkCopied': 'Lien copié',
      'showQr': 'Code QR',
      'selectFiles': 'Choisir les fichiers',
      'selectTargetPeer': 'Choisir un destinataire',
      'dropZoneTitle': 'Envoyer des fichiers',
      'dropZoneSub': 'Transférez les fichiers directement vers un appareil',
      'allPeersChannel': 'Tous les appareils',
      'broadcastAll': 'Tous les appareils',
      'chatEmpty': 'Aucun message',
      'chatEmptySub': 'Envoyez des messages, liens ou du texte à un appareil connecté.',
      'chatInputHint': 'Écrivez un message…',
      'sendMsg': 'Envoyer',
      'sendClipboard': 'Envoyer le presse-papiers',
      'clearChat': 'Effacer la discussion',
      'chatSendFailed': 'Impossible d’envoyer le message.',
      'chatApprovalPending': 'En attente de confirmation sur l’autre appareil…',
      'chatOnline': 'En ligne',
      'globalChatConnect': 'Se connecter au chat distant',
      'globalChatHelp': 'Saisissez IP:port ou une adresse VPN et la clé de l’autre appareil. Desk Code trouve les appareils du réseau local.',
      'muteChat': 'Couper les notifications',
      'unmuteChat': 'Rétablir les notifications',
      'muteChatUntil': 'En sourdine jusqu’à {time}',
      'muteMinutes': '{n} minutes',
      'muteHours': '{n} heures',
      'incomingMessage': 'Nouveau message de {name}',
      'incomingFile': 'Fichier reçu de {name}',
      'filterSent': 'Envoyés',
      'filterReceived': 'Reçus',
      'clearHistory': 'Effacer l’historique',
      'noTransfers': 'Aucun transfert pour le moment',
      'whatsNew': 'Nouveautés',
      'radarTitle': 'Radar des appareils',
      'radarSub': 'Affiche les appareils et anime la recherche',
    },
  };

  static String get(AppLang lang, String key) {
    final code = switch (lang) {
      AppLang.english => 'en',
      AppLang.turkish => 'tr',
      AppLang.russian => 'ru',
      AppLang.german => 'de',
      AppLang.spanish => 'es',
      AppLang.french => 'fr',
    };
    return kV310LocalizedStrings[code]?[key] ??
        keys[lang]?[key] ??
        kExtraLocalizedStrings[code]?[key] ??
        kV310LocalizedStrings['en']?[key] ??
        keys[AppLang.english]?[key] ??
        kExtraLocalizedStrings['en']?[key] ??
        key;
  }
}

// ------------------------------------------------------------- settings

const List<Color> kAccents = kBridgeAccents;

/// Serves only the bundled static page. No files or application API are exposed.
Future<Uri> openBridgePage() async {
  final page = await rootBundle.loadString('site/bridge/index.html');
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final random = Random.secure();
  final path = '/${base64UrlEncode(List.generate(24, (_) => random.nextInt(256)))}';
  final uri = Uri.http('127.0.0.1:${server.port}', path);
  final timeout = Timer(const Duration(minutes: 2), () => server.close(force: true));
  server.listen((req) async {
    final response = req.response;
    if (req.method != 'GET' || req.uri.path != path || req.headers.host != '127.0.0.1') {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    timeout.cancel();
    response.headers
      ..contentType = ContentType.html
      ..set('X-Frame-Options', 'DENY')
      ..set('Cache-Control', 'no-store');
    response.write(page);
    try {
      await response.close();
    } finally {
      await server.close(force: true);
    }
  });
  return uri;
}

class Settings extends ChangeNotifier {
  Directory? defaultStorageDirectory;
  String deviceName = _defaultName();
  ThemeMode themeMode = ThemeMode.dark;
  Studio? studio;
  final customThemes = <Studio>[];
  bool animateThemes = true;
  int glassOpacity = 90;
  int _lastAlpha = 255;
  void syncOpacity() {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) return;
    final alpha = studio == Studio.glass ? (glassOpacity * 255 / 100).round() : 255;
    if (_lastAlpha == alpha) return;
    _lastAlpha = alpha;
    unawaited(const MethodChannel('localbridge/window')
      .invokeMethod<void>('setGlassOpacity', alpha)
      .catchError((Object error) { debugPrint('Glass: $error'); }));
  }

  void selectStudio(Studio? value) {
    studio = value;
    amoled = false;
    themeMode = value?.light == true ? ThemeMode.light : ThemeMode.dark;
  }

  int accent = 0; // Default: Signature Steel Blue (#6E8BAF)
  int? customAccent; // Optional user-defined ARGB accent color

  Color get resolvedAccent => studio?.accent ?? _manualAccent;
  Color get _manualAccent => customAccent != null
      ? Color(customAccent! | 0xFF000000)
      : kAccents[accent.clamp(0, kAccents.length - 1)];

  String get resolvedAccentHex {
    final v = resolvedAccent.toARGB32() & 0x00FFFFFF;
    return '#${v.toRadixString(16).toUpperCase().padLeft(6, '0')}';
  }
  bool defenderScan = Platform.isWindows;
  bool clamScan = false;
  bool get scanEnabled => Platform.isLinux ? clamScan : Platform.isWindows && defenderScan;
  int lockMinutes=0;
  bool screenLocked=false;
  static const lockChoices=[0,1,3,5,10,15,30];
  bool protectMode = false;
  bool requireIncomingTls = false;
  bool get incomingTlsOnly => protectMode || requireIncomingTls;
  bool blockRiskyFiles = false;
  bool get allowAuto => !protectMode && autoAccept;
  bool get allowTrustedAuto => !protectMode && autoAcceptTrusted;
  bool get filterRisky => protectMode || blockRiskyFiles;

  static final _risk = RegExp(
    r'\.(exe|com|msi|msp|scr|bat|cmd|ps1|vbs|vbe|js|jse|wsf|hta|lnk|reg|apk|aab|jar|sh|url|dll|desktop|appimage|run|deb|rpm|bash|zsh|fish|py|pl|so|pkg\.tar\.(?:zst|xz|gz))[. ]*$',
    caseSensitive: false,
  );
  bool blocksName(String name) => filterRisky && _risk.hasMatch(name.trim());

  bool autoAccept = false;
  bool autoScan = true;
  int scanSeconds = 8;
  int port = kDefaultPort;
  String saveDir = '';
  bool keepHistory = true;
  bool askShare = true;
  String sharePin = '';
  bool autoAcceptTrusted = true;
  Set<String> trusted = {};
  int requestTimeout = 60;
  bool overwrite = false;
  bool groupBySender = false;
  int historyLimit = 200;
  int shareMinutes = 0;
  bool discoverable = true;
  double textScale = 1.0;
  bool amoled = false; // Default: Atelier Dark (not AMOLED)
  bool showRadar = true;
  bool showIps = true;
  bool haptics = true;
  bool compactHeader = false;
  AppLang language = AppLang.english;

  bool oneTimeDownload = false;
  String allowedExtensionFilter = '';

  // sharing settings (2.0.0)
  int maxDownloads = 0; // 0 = unlimited
  int pinAttempts = 5; // 0 = off
  String shareMessage = '';
  bool showQr = true;
  bool autoCopyLink = false;

  // receive settings (2.1.0)
  bool trustedOnly = false;
  int maxReceiveMb = 0; // 0 = unlimited
  bool openAfterReceive = false;

  // speed settings (2.1.0)
  int scanSpeed = 0; // 0 balanced, 1 fast, 2 turbo
  bool scanVirtual = false; // also scan VPN / VM / Docker networks
  int bootAnim = 2; // 0 off, 1 short (1.2s), 2 full (2.0s) — default Full (§8)
  bool motionV5Applied = true; // additive one-time migration flag (§8)
  // extra settings (2.1.0)
  bool showStatusBar = true;
  bool mouseGlow = true;
  int glowLevel = 100; // background glow strength in percent
  bool use24h = true;
  int sortDevices = 0; // 0 name, 1 address, 2 order found
  bool soundOnDone = true;
  bool soundDefaultV31Applied = true;
  bool confirmSend = false;
  bool startOnline = true;
  bool confirmClear = true;
  bool hoverFx = true;
  bool liteMode = false;
  bool showRailStats = true;
  bool sidebarCollapsed = false;
  // mobile & UX enhancements (additive v3.1.0+ keys)
  bool keepScreenAwake = true;
  bool floatingMobileDock = true;
  bool swipeNavigation = true;
  bool showSpeedGraph = true;
  bool autoCopyReceivedText = false;
  bool wifiOnlyGuard = false;
  int hapticStrength = 1; // 0 off, 1 light, 2 crisp
  // transfer engine & queue preferences (3.1.0+)
  int settingsVersion = kLocalBridgeSettingsVersion;
  int bandwidthLimitKBps = 0; // 0 = unlimited
  int maxConcurrentTransfers = 2; // 1..4
  TransferConflictPolicy conflictPolicy = TransferConflictPolicy.rename;
  TransferPostAction postTransferAction = TransferPostAction.notifyOnly;
  // remote access over the internet (3.1.0+)
  bool remoteEnabled = false;
  bool trustMeshVpn = false; // explicit opt-in for 100.64.0.0/10 (Tailscale)
  bool allowInsecureRemoteHttp = false; // default false: TLS mandatory for remote WAN
  String remoteKey = SecurityGuards.generateRemoteKey();
  String deskId = Settings.newKey();
  List<Map<String, dynamic>> remotes = []; // saved devices on other networks

  static String newKey() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
  }

  static String newRemoteKey() => SecurityGuards.generateRemoteKey();

  static String _defaultName() {
    final os = Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iPhone'
            : Platform.isWindows
                ? 'Windows'
                : Platform.isMacOS
                    ? 'Mac'
                    : 'Linux';
    return '$os-${Random().nextInt(900) + 100}';
  }

  Future<File> _file([Directory? storageDirectory]) async {
    final d = storageDirectory ??
        defaultStorageDirectory ??
        await getApplicationSupportDirectory();
    defaultStorageDirectory ??= d;
    await d.create(recursive: true);
    return File(p.join(d.path, 'settings.json'));
  }

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) {
        await _save();
        return;
      }
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final isV3Theme = (j['themeVersion'] as int?) == 3;
      deviceName = (j['deviceName'] as String?) ?? deviceName;
      themeMode = isV3Theme
          ? ThemeMode.values[((j['themeMode'] as int?) ?? ThemeMode.dark.index)
              .clamp(0, ThemeMode.values.length - 1)]
          : ThemeMode.dark;
      accent = isV3Theme
          ? ((j['accent'] as int?) ?? 0).clamp(0, kAccents.length - 1)
          : 0;
      customAccent = isV3Theme && j['customAccent'] is int
          ? (j['customAccent'] as int) | 0xFF000000
          : null;
      clamScan=j['clamScan']==true;
      defenderScan = (j['defenderScan'] as bool?) ?? Platform.isWindows;
      lockMinutes=Platform.isLinux ? 0 : lockChoices.firstWhere((n)=>n==j['lockMinutes'],orElse:()=>0);
      protectMode = j['protectMode'] == true;
      requireIncomingTls = j['requireIncomingTls'] == true;
      blockRiskyFiles = j['blockRiskyFiles'] == true;
      autoAccept = (j['autoAccept'] as bool?) ?? false;
      autoScan = (j['autoScan'] as bool?) ?? true;
      scanSeconds = ((j['scanSeconds'] as int?) ?? 8).clamp(3, 120);
      port = ((j['port'] as int?) ?? kDefaultPort).clamp(1024, 65535);
      saveDir = (j['saveDir'] as String?) ?? '';
      keepHistory = (j['keepHistory'] as bool?) ?? true;
      askShare = (j['askShare'] as bool?) ?? true;
      sharePin = await PlatformSecretStore.unprotect((j['sharePin'] as String?) ?? '');
      autoAcceptTrusted = (j['autoAcceptTrusted'] as bool?) ?? true;
      trusted = ((j['trusted'] as List?) ?? []).map((e) => '$e').toSet();
      requestTimeout = ((j['requestTimeout'] as int?) ?? 60).clamp(15, 120);
      overwrite = (j['overwrite'] as bool?) ?? false;
      groupBySender = (j['groupBySender'] as bool?) ?? false;
      historyLimit = ((j['historyLimit'] as int?) ?? 200).clamp(10, 1000);
      shareMinutes = (j['shareMinutes'] as int?) ?? 0;
      discoverable = (j['discoverable'] as bool?) ?? true;
      textScale = ((j['textScale'] as num?)?.toDouble() ?? 1.0).clamp(0.8, 1.4).toDouble();
      amoled = isV3Theme ? ((j['amoled'] as bool?) ?? false) : false;
      customThemes.clear();
      if (j['customThemes'] is List) {
        for (final item in (j['customThemes'] as List).whereType<Map>().take(24)) {
          try { customThemes.add(Studio.custom(item)); } on FormatException { continue; }
        }
      }
      studio = [...Studio.values,...customThemes].where((v) => v.name == j['studio']).firstOrNull;
      if (studio != null) selectStudio(studio);
      animateThemes = j['animateThemes'] != false;
      glassOpacity = ((j['glassOpacity'] as int?) ?? 90).clamp(65, 100);
      showRadar = (j['showRadar'] as bool?) ?? true;
      showIps = (j['showIps'] as bool?) ?? true;
      haptics = (j['haptics'] as bool?) ?? true;
      compactHeader = (j['compactHeader'] as bool?) ?? false;
      language = AppLang.values[((j['language'] as int?) ?? 0).clamp(0, AppLang.values.length - 1)];
      oneTimeDownload = (j['oneTimeDownload'] as bool?) ?? false;
      allowedExtensionFilter = (j['allowedExtensionFilter'] as String?) ?? '';
      maxDownloads = ((j['maxDownloads'] as int?) ?? 0).clamp(0, 1000);
      pinAttempts = ((j['pinAttempts'] as int?) ?? 5).clamp(0, 100);
      shareMessage = (j['shareMessage'] as String?) ?? '';
      showQr = (j['showQr'] as bool?) ?? true;
      autoCopyLink = (j['autoCopyLink'] as bool?) ?? false;
      trustedOnly = (j['trustedOnly'] as bool?) ?? false;
      maxReceiveMb = ((j['maxReceiveMb'] as int?) ?? 0).clamp(0, 1000000);
      openAfterReceive = (j['openAfterReceive'] as bool?) ?? false;
      scanSpeed = ((j['scanSpeed'] as int?) ?? 0).clamp(0, 2);
      scanVirtual = (j['scanVirtual'] as bool?) ?? false;
      bootAnim = isV3Theme ? ((j['bootAnim'] as int?) ?? 2).clamp(0, 2) : 2;
      final hadMotionV5 = (j['motionV5Applied'] as bool?) ?? false;
      motionV5Applied = true;
      var migratedMotionV5 = false;
      if (!hadMotionV5) {
        // §8 one-time migration: reset legacy saved Off (0) once to Full (2)
        if (bootAnim == 0) bootAnim = 2;
        migratedMotionV5 = true;
      }
      showStatusBar = (j['showStatusBar'] as bool?) ?? true;
      mouseGlow = (j['mouseGlow'] as bool?) ?? true;
      glowLevel = ((j['glowLevel'] as int?) ?? 100).clamp(0, 200);
      use24h = (j['use24h'] as bool?) ?? true;
      sortDevices = ((j['sortDevices'] as int?) ?? 0).clamp(0, 2);
      soundOnDone = (j['soundOnDone'] as bool?) ?? true;
      final hadSoundV31 = j['soundDefaultV31Applied'] == true;
      soundDefaultV31Applied = true;
      var migratedSoundV31 = false;
      if (!hadSoundV31) {
        soundOnDone = true;
        migratedSoundV31 = true;
      }
      confirmSend = (j['confirmSend'] as bool?) ?? false;
      startOnline = (j['startOnline'] as bool?) ?? true;
      confirmClear = (j['confirmClear'] as bool?) ?? true;
      hoverFx = (j['hoverFx'] as bool?) ?? true;
      liteMode = (j['liteMode'] as bool?) ?? false;
      showRailStats = (j['showRailStats'] as bool?) ?? true;
      sidebarCollapsed = (j['sidebarCollapsed'] as bool?) ?? false;
      keepScreenAwake = (j['keepScreenAwake'] as bool?) ?? true;
      floatingMobileDock = (j['floatingMobileDock'] as bool?) ?? true;
      swipeNavigation = (j['swipeNavigation'] as bool?) ?? true;
      showSpeedGraph = (j['showSpeedGraph'] as bool?) ?? true;
      autoCopyReceivedText = (j['autoCopyReceivedText'] as bool?) ?? false;
      wifiOnlyGuard = (j['wifiOnlyGuard'] as bool?) ?? false;
      hapticStrength = ((j['hapticStrength'] as int?) ?? (haptics ? 1 : 0)).clamp(0, 2);
      final loadedSettingsVer = (j['settingsVersion'] as int?) ?? 1;
      settingsVersion = kLocalBridgeSettingsVersion;
      bandwidthLimitKBps = ((j['bandwidthLimitKBps'] as int?) ?? 0).clamp(0, 10000000);
      maxConcurrentTransfers = ((j['maxConcurrentTransfers'] as int?) ?? 2).clamp(1, 4);
      conflictPolicy = TransferConflictPolicy.values[
          ((j['conflictPolicy'] as int?) ?? (overwrite ? 1 : 0))
              .clamp(0, TransferConflictPolicy.values.length - 1)];
      postTransferAction = TransferPostAction.values[
          ((j['postTransferAction'] as int?) ?? (openAfterReceive ? 2 : 1))
              .clamp(0, TransferPostAction.values.length - 1)];
      remoteEnabled = (j['remoteEnabled'] as bool?) ?? false;
      trustMeshVpn = (j['trustMeshVpn'] as bool?) ?? false;
      allowInsecureRemoteHttp = (j['allowInsecureRemoteHttp'] as bool?) ?? false;
      final rawRk = j['remoteKey'];
      final rk = rawRk is String ? await PlatformSecretStore.unprotect(rawRk) : '';
      if (rk.length >= 6) remoteKey = rk;
      final id = j['deskId'];
      if (id is String && RegExp(r'^[A-Z2-9]{8}$').hasMatch(id)) {
        deskId = id;
      }
      final loadedRemotes = <Map<String, dynamic>>[];
      for (final e in ((j['remotes'] as List?) ?? const [])) {
        if (e is Map && e['host'] is String) {
          final map = Map<String, dynamic>.from(e);
          if (map['key'] is String && (map['key'] as String).isNotEmpty) {
            map['key'] = await PlatformSecretStore.unprotect(map['key'] as String);
          }
          loadedRemotes.add(map);
        }
      }
      remotes = loadedRemotes;
      if (deskId != id ||
          loadedSettingsVer < kLocalBridgeSettingsVersion ||
          migratedMotionV5 ||
          migratedSoundV31) {
        await _save();
      }
    } catch (_) {}
  }

  Future<void> _settingsWrite = Future.value();
  Timer? _saveDebounce;

  Future<void> _save([Directory? storageDirectory]) {
    final data = <String, dynamic>{
      'themeVersion': 3,
      'studio': studio?.name,
      'customThemes': customThemes.map((v)=>v.toJson()).toList(),
      'animateThemes': animateThemes,
      'glassOpacity': glassOpacity,
      'deviceName': deviceName,
      'themeMode': themeMode.index,
      'accent': accent,
      if (customAccent != null) 'customAccent': customAccent,
      'clamScan': clamScan,
      'defenderScan': defenderScan,
      'lockMinutes': lockMinutes,
      'protectMode': protectMode,
      'requireIncomingTls': requireIncomingTls,
      'blockRiskyFiles': blockRiskyFiles,
      'autoAccept': autoAccept,
      'autoScan': autoScan,
      'scanSeconds': scanSeconds,
      'port': port,
      'saveDir': saveDir,
      'keepHistory': keepHistory,
      'askShare': askShare,
      'sharePin': sharePin,
      'autoAcceptTrusted': autoAcceptTrusted,
      'trusted': trusted.toList(),
      'requestTimeout': requestTimeout,
      'overwrite': overwrite,
      'groupBySender': groupBySender,
      'historyLimit': historyLimit,
      'shareMinutes': shareMinutes,
      'discoverable': discoverable,
      'textScale': textScale,
      'amoled': amoled,
      'showRadar': showRadar,
      'showIps': showIps,
      'haptics': haptics,
      'compactHeader': compactHeader,
      'language': language.index,
      'oneTimeDownload': oneTimeDownload,
      'allowedExtensionFilter': allowedExtensionFilter,
      'maxDownloads': maxDownloads,
      'pinAttempts': pinAttempts,
      'shareMessage': shareMessage,
      'showQr': showQr,
      'autoCopyLink': autoCopyLink,
      'trustedOnly': trustedOnly,
      'maxReceiveMb': maxReceiveMb,
      'openAfterReceive': openAfterReceive,
      'scanSpeed': scanSpeed,
      'scanVirtual': scanVirtual,
      'bootAnim': bootAnim,
      'motionV5Applied': motionV5Applied,
      'showStatusBar': showStatusBar,
      'mouseGlow': mouseGlow,
      'glowLevel': glowLevel,
      'use24h': use24h,
      'sortDevices': sortDevices,
      'soundOnDone': soundOnDone,
      'soundDefaultV31Applied': soundDefaultV31Applied,
      'confirmSend': confirmSend,
      'startOnline': startOnline,
      'confirmClear': confirmClear,
      'hoverFx': hoverFx,
      'liteMode': liteMode,
      'showRailStats': showRailStats,
      'sidebarCollapsed': sidebarCollapsed,
      'keepScreenAwake': keepScreenAwake,
      'floatingMobileDock': floatingMobileDock,
      'swipeNavigation': swipeNavigation,
      'showSpeedGraph': showSpeedGraph,
      'autoCopyReceivedText': autoCopyReceivedText,
      'wifiOnlyGuard': wifiOnlyGuard,
      'hapticStrength': hapticStrength,
      'settingsVersion': settingsVersion,
      'bandwidthLimitKBps': bandwidthLimitKBps,
      'maxConcurrentTransfers': maxConcurrentTransfers,
      'conflictPolicy': conflictPolicy.index,
      'postTransferAction': postTransferAction.index,
      'remoteEnabled': remoteEnabled,
      'trustMeshVpn': trustMeshVpn,
      'allowInsecureRemoteHttp': allowInsecureRemoteHttp,
      'remoteKey': remoteKey,
      'deskId': deskId,
      'remotes': [for (final r in remotes) Map<String, dynamic>.from(r)],
    };
    return _settingsWrite = _settingsWrite.then((_) async {
      try {
        if ((data['sharePin'] as String).isNotEmpty) {
          data['sharePin'] = await PlatformSecretStore.protect(data['sharePin'] as String);
        }
        if ((data['remoteKey'] as String).isNotEmpty) {
          data['remoteKey'] = await PlatformSecretStore.protect(data['remoteKey'] as String);
        }
        final remList = data['remotes'] as List<Map<String, dynamic>>;
        for (final r in remList) {
          final k = r['key'];
          if (k is String && k.isNotEmpty) {
            r['key'] = await PlatformSecretStore.protect(k);
          }
        }
        await _writeJsonAtomically(await _file(storageDirectory), jsonEncode(data));
      } on MissingPluginException {
        // Headless test environment without path_provider plugin channel
      } catch (error, stack) {
        debugPrintStack(label: 'LocalBridge settings save failed: $error', stackTrace: stack);
      }
    });
  }

  void update(void Function() change, {Directory? storageDirectory, bool debounce = false}) {
    change();
    syncOpacity();
    notifyListeners();
    if (debounce && !Platform.environment.containsKey('FLUTTER_TEST')) {
      _saveDebounce?.cancel();
      _saveDebounce = Timer(const Duration(milliseconds: 220), () {
        _saveDebounce = null;
        unawaited(_save(storageDirectory));
      });
    } else {
      _saveDebounce?.cancel();
      _saveDebounce = null;
      _save(storageDirectory);
    }
  }

  void reset() {
    final wasLite = liteMode;
    update(() {
      deviceName = _defaultName();
      themeMode = ThemeMode.dark;
      studio = null;
      customThemes.clear();
      animateThemes = true;
      glassOpacity = 90;
      accent = 0;
      customAccent = null;
      clamScan=false;
      defenderScan = Platform.isWindows;
      lockMinutes=0;
      protectMode = false;
      requireIncomingTls = false;
      blockRiskyFiles = false;
      autoAccept = false;
      autoScan = true;
      scanSeconds = 8;
      port = kDefaultPort;
      saveDir = '';
      keepHistory = true;
      askShare = true;
      sharePin = '';
      autoAcceptTrusted = true;
      trusted = {};
      requestTimeout = 60;
      overwrite = false;
      groupBySender = false;
      historyLimit = 200;
      shareMinutes = 0;
      discoverable = true;
      textScale = 1.0;
      amoled = false;
      showRadar = true;
      showIps = true;
      haptics = true;
      compactHeader = false;
      language = AppLang.english;
      oneTimeDownload = false;
      allowedExtensionFilter = '';
      maxDownloads = 0;
      pinAttempts = 5;
      shareMessage = '';
      showQr = true;
      autoCopyLink = false;
      trustedOnly = false;
      maxReceiveMb = 0;
      openAfterReceive = false;
      scanSpeed = 0;
      scanVirtual = false;
      bootAnim = 2;
      showStatusBar = true;
      mouseGlow = true;
      glowLevel = 100;
      use24h = true;
      sortDevices = 0;
      soundOnDone = true;
      confirmSend = false;
      startOnline = true;
      confirmClear = true;
      hoverFx = true;
      liteMode = false;
      showRailStats = true;
      sidebarCollapsed = false;
      keepScreenAwake = true;
      floatingMobileDock = true;
      swipeNavigation = true;
      showSpeedGraph = true;
      autoCopyReceivedText = false;
      wifiOnlyGuard = false;
      hapticStrength = 1;
      remoteEnabled = false;
      trustMeshVpn = false;
      allowInsecureRemoteHttp = false;
      remoteKey = SecurityGuards.generateRemoteKey();
      remotes = [];
    });
    if (wasLite) {
      try {
        final cache = PaintingBinding.instance.imageCache;
        cache.maximumSize = 32;
        cache.maximumSizeBytes = 8 << 20;
      } catch (_) {}
      if (Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(
          const MethodChannel('localbridge/window')
              .invokeMethod<void>('setLitePerfMode', false)
              .catchError((_) {}),
        );
      }
    }
  }

  void toggleTrusted(String name) {
    update(() {
      if (!trusted.remove(name)) trusted.add(name);
    });
  }

  void setLiteMode(bool enabled) {
    if (liteMode == enabled) return;
    update(() => liteMode = enabled);
    try {
      final cache = PaintingBinding.instance.imageCache;
      cache.maximumSize = enabled ? 6 : 32;
      cache.maximumSizeBytes = enabled ? (2 << 20) : (8 << 20);
      if (enabled) {
        cache.clear();
        cache.clearLiveImages();
      }
    } catch (_) {}
    if (Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST')) {
      const ch = MethodChannel('localbridge/window');
      unawaited(
        ch.invokeMethod<void>('setLitePerfMode', enabled).catchError((_) {}),
      );
      if (enabled) {
        // After the flat zero-shadow Lite UI finishes laying out, trim evicted GPU/Skia buffers.
        Future<void>.delayed(const Duration(milliseconds: 420), () {
          if (liteMode) {
            unawaited(ch.invokeMethod<void>('trimMemory').catchError((_) {}));
          }
        });
      }
    }
  }

  String trustKeyFor(Device d) {
    final fp = d.certFingerprint.trim().toLowerCase();
    if (fp.length == 64) return 'fp:$fp|${d.alias}';
    final id = d.deskId.trim();
    if (id.isNotEmpty) return 'id:$id|${d.alias}';
    return 'ip:${d.ip}|${d.alias}';
  }

  bool isDeviceTrusted(Device d) {
    final fp = d.certFingerprint.trim().toLowerCase();
    final id = d.deskId.trim();
    if (fp.length == 64) {
      if (trusted.any((e) => e == 'fp:$fp' || e.startsWith('fp:$fp|'))) {
        return true;
      }
      // Security hardening: if a pinned TLS fingerprint already exists for this
      // device alias or deskId with a DIFFERENT fingerprint, reject immediately
      // instead of falling through to legacy id:/ip: matches (prevents MITM spoofing).
      final hasConflictingPin = trusted.any((e) {
        if (!e.startsWith('fp:')) return false;
        final bar = e.indexOf('|');
        if (bar <= 3 || bar >= e.length - 1) return false;
        final pinnedFp = e.substring(3, bar).toLowerCase();
        if (pinnedFp == fp) return false;
        final pinnedLabel = e.substring(bar + 1);
        return pinnedLabel == d.alias || (id.isNotEmpty && pinnedLabel == id);
      });
      if (hasConflictingPin) {
        return false;
      }
    }
    if (id.isNotEmpty) {
      if (trusted.any((e) => e == 'id:$id' || e.startsWith('id:$id|'))) {
        return true;
      }
    }
    if (trusted.contains('ip:${d.ip}|${d.alias}')) return true;
    if (d.connectionToken.isNotEmpty && trusted.contains(d.alias)) return true;
    return false;
  }

  void toggleTrustedDevice(Device d) {
    update(() {
      final fp = d.certFingerprint.trim().toLowerCase();
      final id = d.deskId.trim();
      final key = trustKeyFor(d);
      final currentlyTrusted = isDeviceTrusted(d);
      if (currentlyTrusted) {
        trusted.remove(key);
        if (fp.length == 64) {
          trusted.removeWhere((e) => e == 'fp:$fp' || e.startsWith('fp:$fp|'));
        }
        if (id.isNotEmpty) {
          trusted.removeWhere((e) => e == 'id:$id' || e.startsWith('id:$id|'));
        }
        trusted.remove('ip:${d.ip}|${d.alias}');
        trusted.remove(d.alias);
      } else {
        trusted.remove(d.alias);
        trusted.add(key);
      }
    });
  }

  static String formatTrustedEntry(String raw) {
    if (raw.startsWith('fp:')) {
      final rest = raw.substring(3);
      final bar = rest.indexOf('|');
      if (bar > 0 && bar < rest.length - 1) {
        final fp = rest.substring(0, bar).toUpperCase();
        final shortFp = fp.length >= 8 ? '${fp.substring(0, 4)}-${fp.substring(4, 8)}' : fp;
        final name = rest.substring(bar + 1);
        return '$name (TLS $shortFp)';
      }
      return rest;
    }
    if (raw.startsWith('id:')) {
      final rest = raw.substring(3);
      final bar = rest.indexOf('|');
      if (bar > 0 && bar < rest.length - 1) {
        final id = rest.substring(0, bar);
        final name = rest.substring(bar + 1);
        return '$name ($id)';
      }
      return rest;
    }
    if (raw.startsWith('ip:')) {
      final rest = raw.substring(3);
      final bar = rest.indexOf('|');
      if (bar > 0 && bar < rest.length - 1) {
        final ip = rest.substring(0, bar);
        final name = rest.substring(bar + 1);
        return '$name ($ip)';
      }
      return rest;
    }
    return raw;
  }

  String tr(String key) => L10n.get(language, key);
}

// --------------------------------------------------------------- models

class Device {
  final String alias;
  final String ip;
  final String platform;
  final int port; // 0 = the normal LocalBridge port
  final int tlsPort; // 0 = unknown / legacy HTTP-only peer
  final String certFingerprint; // 64-char SHA-256 hex of peer TLS cert
  final String key; // access key for remote devices
  final bool remote; // reached over the internet or a VPN
  final String connectionToken;
  final String deskId;
  final int? latencyMs;
  final DateTime lastSeen;

  Device(
    this.alias,
    this.ip,
    this.platform, {
    this.port = 0,
    this.tlsPort = 0,
    this.certFingerprint = '',
    this.key = '',
    this.remote = false,
    this.connectionToken = '',
    this.deskId = '',
    this.latencyMs,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  bool get isPhone => platform == 'android' || platform == 'ios';
  bool get hasTls => tlsPort > 0;
  String get shortFingerprint {
    final up = certFingerprint.toUpperCase();
    return up.length >= 8 ? '${up.substring(0, 4)}-${up.substring(4, 8)}' : '';
  }
}

class RequestFileItem {
  final String name;
  final int size;
  RequestFileItem(this.name, this.size);

  factory RequestFileItem.fromJson(Map<String, dynamic> json) {
    return RequestFileItem(
      json['name']?.toString() ?? 'file',
      (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

class IncomingRequest {
  final String from;
  final List<RequestFileItem> files;
  final bool download;
  final bool connection;
  final bool unverifiedTrustClaim;
  final String peerIp;
  final bool encrypted;
  final String peerDeskId;
  final String peerFingerprint;
  final Completer<bool> decision = Completer<bool>();

  IncomingRequest(
    this.from,
    this.files, {
    this.download = false,
    this.connection = false,
    this.unverifiedTrustClaim = false,
    this.peerIp = '',
    this.encrypted = false,
    this.peerDeskId = '',
    this.peerFingerprint = '',
  });
}

class _Session {
  final List<String> names;
  final List<int> sizes;
  final String from;
  final String peerIp;
  final String? connectionToken;
  DateTime expires = DateTime.now().add(const Duration(minutes: 15));
  final Set<int> uploading = {};
  final Set<int> completed = {};
  final Map<int, File> partFiles = {};
  _Session(this.names, this.sizes, this.from, this.peerIp, this.connectionToken);
}

class _ResumablePartial {
  final File partFile;
  final int totalSize;
  DateTime updatedAt;
  _ResumablePartial(this.partFile, this.totalSize) : updatedAt = DateTime.now();
}

class ShareSession {
  String token;
  final List<QrShareItem> items;
  String? pin;
  bool requireApproval;
  QrShareMode mode;
  final DateTime createdAt;
  DateTime? expiresAt;
  int maxDownloads;
  bool hasExplicitLimit;
  final Set<String> allowed = {};
  final Map<String, QrShareReceiver> receivers = {};
  final Set<String> revokedIps = {};
  final Map<String, int> pinFails = {};
  final Map<String, int> rangeBytesServed = {};
  final Set<String> previewQuotaCounted = {};
  final List<QrPendingApproval> pendingApprovals = [];
  int downloads = 0;
  int activeDownloads = 0;

  static QrShareMode computeMode(String? pin, bool requireApproval) {
    final hasPin = pin != null && pin.isNotEmpty;
    if (requireApproval) return QrShareMode.private;
    if (hasPin) return QrShareMode.secure;
    return QrShareMode.quick;
  }

  /// Backward-compatible constructor used by v3.0.6 callers & tests.
  ShareSession(
    this.token,
    List<PlatformFile> files,
    List<int> sizes,
    this.pin, {
    this.requireApproval = false,
    this.maxDownloads = 0,
    this.hasExplicitLimit = false,
    this.expiresAt,
    QrShareMode? mode,
  })  : createdAt = DateTime.now(),
        mode = mode ?? computeMode(pin, requireApproval),
        items = [
          for (var i = 0; i < files.length; i++)
            QrShareItem(
              id: '$i',
              name: files[i].name,
              relativePath: files[i].name,
              size: i < sizes.length ? sizes[i] : 0,
              localPath: (files[i].path != null && files[i].path!.isNotEmpty)
                  ? files[i].path
                  : null,
              platformFile: files[i],
            ),
        ];

  /// Native v3.1.0 QR Share constructor supporting files, folders, and dynamic management.
  ShareSession.native({
    required this.token,
    required List<QrShareItem> items,
    required this.mode,
    this.pin,
    required this.requireApproval,
    this.expiresAt,
    this.maxDownloads = 0,
    this.hasExplicitLimit = true,
  })  : createdAt = DateTime.now(),
        items = List<QrShareItem>.of(items);

  List<PlatformFile> get files => [
        for (final item in items)
          if (item.platformFile != null) item.platformFile!,
      ];

  List<int> get sizes => [for (final item in items) item.size];

  int get totalBytes => items.fold<int>(0, (sum, e) => sum + e.size);

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  Duration? get remainingDuration {
    final exp = expiresAt;
    if (exp == null) return null;
    final rem = exp.difference(DateTime.now());
    return rem.isNegative ? Duration.zero : rem;
  }

  QrShareItem? findItem(String idOrIndex) {
    for (final item in items) {
      if (item.id == idOrIndex) return item;
    }
    final idx = int.tryParse(idOrIndex);
    if (idx != null && idx >= 0 && idx < items.length) {
      return items[idx];
    }
    return null;
  }
}

class HistoryItem {
  final String name;
  final int size;
  final bool sent;
  final String peer;
  final DateTime time;
  final String? path;
  final String status; // 'completed', 'failed', 'cancelled'
  final String? errorDetail;
  final String? scannedBy;

  HistoryItem(
    this.name,
    this.size,
    this.sent,
    this.peer,
    this.time,
    this.path, {
    this.status = 'completed',
    this.errorDetail,
    this.scannedBy,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        'sent': sent,
        'peer': peer,
        'time': time.millisecondsSinceEpoch,
        'path': path,
        'status': status,
        if (scannedBy != null) 'scannedBy': scannedBy,
        if (errorDetail != null && errorDetail!.isNotEmpty) 'errorDetail': errorDetail,
      };

  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(
        '${j['name']}',
        (j['size'] as num?)?.toInt() ?? 0,
        (j['sent'] as bool?) ?? false,
        '${j['peer']}',
        DateTime.fromMillisecondsSinceEpoch((j['time'] as num?)?.toInt() ?? 0),
        j['path'] as String?,
        status: (j['status'] as String?) ?? 'completed',
        errorDetail: j['errorDetail'] as String?,
        scannedBy: j['scannedBy'] as String?,
      );
}

class _ChatChannel {
  static const maxRequestBytes = 16 * 1024;
  static const _timeout = Duration(seconds: 5);
  final WebSocket _socket;
  final bool Function(String) _receive;
  final VoidCallback _onClosed;
  final _pending = <int, Completer<bool>>{};
  final _ready = Completer<bool>();
  int _nextId = 0;
  bool _closed = false;

  final bool secure;
  _ChatChannel(this._socket, this.secure, this._receive, this._onClosed) {
    _socket.pingInterval = const Duration(seconds: 15);
    _socket.listen(_onFrame, onDone: _finish, onError: (Object _) => _finish());
  }

  void _onFrame(dynamic frame) {
    if (_closed || frame is! String || frame.length > maxRequestBytes) return;
    if (frame == 'ready') {
      if (!_ready.isCompleted) _ready.complete(true);
      return;
    }
    try {
      final data = jsonDecode(frame);
      if (data is! Map<String, dynamic> || data['id'] is! int) return;
      final id = data['id'] as int;
      if (data['text'] case final String text) {
        _socket.add(jsonEncode({'id': id, 'ok': _receive(text)}));
      } else if (data['ok'] case final bool ok) {
        _pending.remove(id)?.complete(ok);
      }
    } on FormatException {
      close();
    } on StateError {
      close();
    }
  }

  Future<bool> send(String text) async {
    if (_closed || _socket.readyState != WebSocket.open) return false;
    final id = ++_nextId;
    final frame = jsonEncode({'id': id, 'text': text});
    if (utf8.encode(frame).length > maxRequestBytes) return false;
    final result = _pending[id] = Completer<bool>();
    try {
      _socket.add(frame);
      return await result.future.timeout(_timeout, onTimeout: () => false);
    } on StateError {
      close();
      return false;
    } finally {
      _pending.remove(id);
    }
  }

  void _finish() {
    if (_closed) return;
    _closed = true;
    if (!_ready.isCompleted) _ready.complete(false);
    for (final result in _pending.values) {
      result.complete(false);
    }
    _pending.clear();
    _onClosed();
  }

  void close() {
    _finish();
    unawaited(_socket.close(WebSocketStatus.goingAway));
  }

  void signalReady() => _socket.add('ready');

  Future<bool> waitUntilReady() =>
      _ready.future.timeout(_timeout, onTimeout: () => false);
}

class ChatMessage {
  final String id;
  final String sender;
  final String peerIp;
  final String text;
  final DateTime time;
  final bool outgoing;
  final bool failed;

  ChatMessage({
    required this.id,
    required this.sender,
    required this.peerIp,
    required this.text,
    required this.time,
    required this.outgoing,
    this.failed = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'peerIp': peerIp,
        'text': text,
        'time': time.millisecondsSinceEpoch,
        'outgoing': outgoing,
        if (failed) 'failed': true,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: '${j['id'] ?? ''}',
        sender: '${j['sender'] ?? ''}',
        peerIp: '${j['peerIp'] ?? ''}',
        text: '${j['text'] ?? ''}',
        time: DateTime.fromMillisecondsSinceEpoch((j['time'] as num?)?.toInt() ?? 0),
        outgoing: (j['outgoing'] as bool?) ?? false,
        failed: (j['failed'] as bool?) ?? false,
      );
}

enum StatusKind { info, success, error }

String fmtSize(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

String fmtTime(DateTime t, [bool h24 = true]) {
  String two(int n) => n.toString().padLeft(2, '0');
  if (h24) return '${two(t.day)}.${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '${two(t.day)}.${two(t.month)} $h:${two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

bool _isDiskFullError(Object e) {
  if (e is FileSystemException) {
    final code = e.osError?.errorCode;
    if (code == 28 || code == 112 || code == 39) return true;
    final msg = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    if (msg.contains('no space') ||
        msg.contains('disk full') ||
        msg.contains('not enough space')) {
      return true;
    }
  }
  return false;
}

// --------------------------------------------------------------- service

enum SecurityEvent {
  scanned('Antivirüs taraması geçti','Antivirus scan passed'),
  scanDenied('Antivirüs onaylamadı, dosya reddedildi','Antivirus did not clear the file'),
  scanFailed('Tarama tamamlanamadı, dosya reddedildi','Scan incomplete, file rejected'),
  tls('Şifresiz istek engellendi','Unencrypted request blocked'),
  key('Geçersiz erişim anahtarı','Invalid access key'),
  trust('Güvenilmeyen gönderici engellendi','Untrusted sender blocked'),
  size('Boyut sınırı aşıldı','Size limit exceeded'),
  extension('Dosya türü engellendi','File type blocked'),
  connected('Bağlantı onaylandı','Connection approved'),
  accepted('Aktarım onaylandı','Transfer approved'),
  declined('İstek reddedildi veya süresi doldu','Request declined or timed out'),
  offline('Ağ kapatıldı','Network stopped');
  const SecurityEvent(this.tr,this.en);
  final String tr,en;
}

class DropService extends ChangeNotifier {
  // No device identifiers, filenames, chat text or access keys are retained.
  final _audit = <({DateTime time, SecurityEvent event,int count})>[];
  List<({DateTime time, SecurityEvent event,int count})> get audit => List.unmodifiable(_audit);
  void clearAudit(){_audit.clear();_notify();}
  void _logSecurity(SecurityEvent event){
    final now=DateTime.now();
    int count=1;
    if(_audit.isNotEmpty && _audit.first.event==event && now.difference(_audit.first.time).inSeconds<5){
      count+=_audit.removeAt(0).count;
    }
    _audit.insert(0,(time:now,event:event,count:count));
    if(_audit.length>60)_audit.removeLast();
    _notify();
  }

  final Settings cfg;
  final Directory? storageDirectory;
  late final TransferQueueStore transferQueue;
  ResumablePartialStore? _partialStore;
  late final BandwidthLimiter _bandwidthLimiter;

  final Future<ScanResult> Function(File) scanFile;
  DropService(this.cfg, {Directory? storageDirectory, this.scanFile=scanIncomingFile})
      : storageDirectory = storageDirectory ?? cfg.defaultStorageDirectory {
    if (storageDirectory != null) {
      cfg.defaultStorageDirectory ??= storageDirectory;
    }
    final baseDir = storageDirectory ?? cfg.defaultStorageDirectory;
    transferQueue = TransferQueueStore(
      storagePath: baseDir != null ? p.join(baseDir.path, 'transfer_queue.json') : null,
      maxConcurrentTransfers: cfg.maxConcurrentTransfers,
      bandwidthLimitKBps: cfg.bandwidthLimitKBps,
    );
    if (baseDir != null) {
      _partialStore = ResumablePartialStore(p.join(baseDir.path, 'resumable_partials.json'));
    }
    _bandwidthLimiter = BandwidthLimiter(() => cfg.bandwidthLimitKBps * 1024);
  }

  Future<void> _initPersistenceStores() async {
    try {
      if (_partialStore == null) {
        final dir = storageDirectory ??
            cfg.defaultStorageDirectory ??
            await getApplicationSupportDirectory();
        _partialStore = ResumablePartialStore(p.join(dir.path, 'resumable_partials.json'));
      }
      await transferQueue.load();
      final persisted = await _partialStore!.loadValid();
      for (final entry in persisted.entries) {
        _resumableParts[entry.key] = _ResumablePartial(
          File(entry.value.partPath),
          entry.value.totalSize,
        );
      }
    } catch (_) {}
  }

  final Map<String, Device> devices = {};
  final Map<String, Device> _connections = {};
  final Map<String, _ChatChannel> _chatChannels = {};
  final Set<String> myIps = {};
  final Map<String, _Session> _sessions = {};
  final Map<String, _ResumablePartial> _resumableParts = {};
  final Set<String> _reservedPaths = {};
  HttpClient? _outgoingTransfer;
  HttpClient? _activeUploadClient;
  bool _sendCancelled = false;
  bool _sendPaused = false;
  Completer<void>? _pauseResumeGate;
  bool get isOutgoingPaused => _sendPaused;
  final List<HistoryItem> history = [];
  int _sentFiles = 0;
  int _receivedFiles = 0;
  final List<ActiveTransfer> activeTransfers = [];
  final List<QrShareItem> qrDraftItems = [];
  final ThroughputTracker throughput = ThroughputTracker();
  Timer? _throughputTimer;
  bool _initialTrimDone = false;
  final Map<String, String> _endedShareReasons = {};
  String? selectedShareIp;
  final List<ChatMessage> messages = [];
  final List<({String title, String body, String? chatAddress})> _notices = [];
  HttpServer? _server;
  HttpServer? _tlsServer;
  BridgeTlsIdentity? _tlsIdentity;
  int tlsPort = 0;
  final RemoteAuthRateLimiter _remoteLimiter = RemoteAuthRateLimiter();
  final List<HttpResponse> _shareSseClients = [];
  final Map<String, ({Device peer, int attempts})> _chatReconnects = {};
  Timer? _chatReconnectTimer;
  RawDatagramSocket? _discovery;
  Timer? _timer;
  IncomingRequest? pending;
  ShareSession? share;
  Timer? _shareTimer;
  String status = '';
  StatusKind kind = StatusKind.info;
  double? progress;
  bool scanning = false;
  bool serverUp = false;
  int? get httpPort => online && serverUp ? _server?.port : null;
  int? get discoveryPort => online && _discovery != null ? _discoveryPort : null;
  int get secureChatCount => _chatChannels.values.where((c) => c.secure).length;
  int get plainChatCount => _chatChannels.length - secureChatCount;
  bool get tlsActive => _tlsServer != null && tlsPort > 0;
  String get certFingerprint => _tlsIdentity?.fingerprint ?? '';
  String get shortFingerprint => _tlsIdentity?.shortFingerprint ?? '';
  bool online = true; // master power switch (the "Active" button)
  bool _changingPower = false;
  bool _disposed = false;
  int _networkGeneration = 0;
  bool _appBackgrounded = false;

  void setAppBackgrounded(bool bg) {
    if (_appBackgrounded == bg) return;
    _appBackgrounded = bg;
    if (bg) {
      _timer?.cancel();
      _timer = null;
    } else {
      reschedule();
    }
  }

  // scanning state
  DateTime? _lastSweep; // last time the whole network was swept
  DateTime? get lastSweep => _lastSweep;
  final Map<String, int> _miss = {}; // ip -> consecutive scans without an answer
  Map<String, Device> _known = {}; // devices seen before (saved on disk)

  /// Known previously discovered devices that are currently offline/unreachable.
  List<Device> get knownOfflineDevices {
    final activeIps = devices.values.map((d) => d.ip).toSet();
    final activeDeskIds =
        devices.values.map((d) => d.deskId).where((id) => id.isNotEmpty).toSet();
    final out = <Device>[];
    for (final d in _known.values) {
      if (activeIps.contains(d.ip)) continue;
      if (d.deskId.isNotEmpty && activeDeskIds.contains(d.deskId)) continue;
      out.add(d);
    }
    out.sort((a, b) => a.alias.toLowerCase().compareTo(b.alias.toLowerCase()));
    return out;
  }
  Future<void> _knownWrite = Future.value();
  final Set<String> _hiddenDevices = {};
  bool _rescanRequested = false;
  final Map<String, Device> _chatPeers = {};
  final Map<String, DateTime> _chatMutedUntil = {};
  final Map<String, Timer> _chatMuteTimers = {};

  DateTime? chatMutedUntil(String address) {
    final until = _chatMutedUntil[address];
    return until != null && until.isAfter(DateTime.now()) ? until : null;
  }

  void muteChat(String address, Duration duration) {
    _chatMuteTimers.remove(address)?.cancel();
    if (duration == Duration.zero) {
      _chatMutedUntil.remove(address);
    } else {
      _chatMutedUntil[address] = DateTime.now().add(duration);
      _chatMuteTimers[address] = Timer(duration, () {
        _chatMuteTimers.remove(address);
        _chatMutedUntil.remove(address);
        _notify();
      });
    }
    _notify();
  }

  Future<void> rescan() async {
    if (!online || _disposed) return;
    if (scanning) {
      _rescanRequested = true;
      return;
    }
    _hiddenDevices.clear();
    await scan();
  }

  String get alias => cfg.deviceName;

  String addressOf(Device d) => '${d.ip}:${d.port == 0 ? cfg.port : d.port}';
  Device? connectedDevice(String address) => devices[address];

  List<String> get shareUrls {
    final s = share;
    if (s == null) return [];
    final ordered = <String>[
      if (selectedShareIp != null && myIps.contains(selectedShareIp))
        selectedShareIp!,
      for (final ip in myIps)
        if (ip != selectedShareIp) ip,
    ];
    return [for (final ip in ordered) 'http://$ip:${cfg.port}/s/${s.token}'];
  }

  String? get primaryShareUrl => shareUrls.isEmpty ? null : shareUrls.first;

  int get activeSessionCount {
    var count = _connections.length;
    if (share != null) count++;
    count += activeTransfers.length;
    return count;
  }

  int get pendingQrApprovalCount => share?.pendingApprovals.length ?? 0;

  /// True only when direct incoming transfers require confirmation or verified
  /// trusted-device identity (never masked as protected just because browser
  /// download approval is on).
  bool get isProtectedMode => !cfg.allowAuto || cfg.trustedOnly;

  /// True when auto-accept is on but strictly restricted to verified trusted peers.
  bool get isTrustedAutoMode => cfg.allowAuto && cfg.trustedOnly;

  String get securityModeKey {
    if (!cfg.allowAuto) return 'securityModeSafe';
    if (cfg.trustedOnly) return 'securityModeTrusted';
    return 'securityModeOpen';
  }

  String get receiveLabel {
    if (cfg.protectMode) return 'Protect Mode';
    if (cfg.allowAuto) return cfg.tr(securityModeKey);
    return cfg.tr(cfg.allowTrustedAuto ? 'trustedAuto' : 'askFirst');
  }

  /// Human-readable breakdown of actual enforced security policies for tooltips & Security settings.
  String securityPolicyDetails() {
    final tr = cfg.tr;
    final lines = <String>[
      'HTTPS / TLS: ${online && tlsPort > 0 ? '${tr('activeLabel')} (:$tlsPort)' : (online ? tr('unavailable') : tr('statusOffline'))}',
      '${tr('receive')}: $receiveLabel',
      '${tr('qrApprovalToggle')}: ${cfg.askShare ? tr('powerOn') : tr('off')}',
      if (cfg.allowedExtensionFilter.trim().isNotEmpty)
        tr('sharingExtFilterActive').replaceAll('{ext}', cfg.allowedExtensionFilter.trim()),
    ];
    return lines.join('\n');
  }

  /// Converts staged transfer items into QR draft items so users can seamlessly
  /// switch from Sharing to QR Share or Create Link without re-picking files.
  Future<int> stageItemsToQrDraft(List<StagedFileItem> staged) async {
    var added = 0;
    for (final s in staged) {
      if (s.path == null || s.path!.isEmpty) continue;
      final dup = qrDraftItems.any((e) => e.localPath == s.path);
      if (dup) continue;
      final item = await QrShareItem.fromLocalFile(File(s.path!));
      if (item != null) {
        qrDraftItems.add(item);
        added++;
      }
    }
    if (added > 0) _notify();
    return added;
  }

  /// Starts a local link/QR share directly from already-staged files using the
  /// user's default sharing rules (zero re-picking!).
  Future<bool> startShareFromStaged(List<StagedFileItem> staged) async {
    if (!online || staged.isEmpty) return false;
    final items = <QrShareItem>[];
    for (final s in staged) {
      if (s.path != null && s.path!.isNotEmpty) {
        final item = await QrShareItem.fromLocalFile(File(s.path!));
        if (item != null) items.add(item);
      }
    }
    if (items.isEmpty) return false;
    final pin = cfg.sharePin.trim();
    final mode = ShareSession.computeMode(pin.isEmpty ? null : pin, cfg.askShare);
    await startQrShare(
      items: items,
      mode: mode,
      pin: pin.isEmpty ? null : pin,
      requireApproval: cfg.askShare,
      expireMinutes: cfg.shareMinutes,
      maxDownloads: cfg.oneTimeDownload ? 1 : cfg.maxDownloads,
    );
    return share != null;
  }

  void _ensureThroughputTimer() {
    if (_disposed || _throughputTimer != null) return;
    final period = cfg.liteMode
        ? const Duration(milliseconds: 1500)
        : const Duration(milliseconds: 650);
    _throughputTimer = Timer.periodic(period, (_) {
      if (_disposed) {
        _throughputTimer?.cancel();
        _throughputTimer = null;
        return;
      }
      final changed = throughput.tick();
      if (changed) _notify();
      if (activeTransfers.isEmpty &&
          throughput.currentRxBytesPerSec == 0 &&
          throughput.currentTxBytesPerSec == 0) {
        _throughputTimer?.cancel();
        _throughputTimer = null;
      }
    });
  }

  void _syncAndroidForegroundService() {
    if (!Platform.isAndroid || Platform.environment.containsKey('FLUTTER_TEST')) return;
    final active = online && (activeTransfers.isNotEmpty || share != null);
    final text = activeTransfers.isNotEmpty
        ? '${activeTransfers.length} active transfer${activeTransfers.length == 1 ? '' : 's'}'
        : 'QR Web Share active';
    unawaited(PlatformBridge.setAndroidForegroundService(
      active: active,
      title: kAppName,
      text: text,
    ));
    unawaited(PlatformBridge.setAndroidKeepScreenOn(active && cfg.keepScreenAwake));
  }

  void _broadcastShareSseEvent(String eventName) {
    if (_shareSseClients.isEmpty) return;
    final payload = 'event: $eventName\ndata: ${DateTime.now().millisecondsSinceEpoch}\n\n';
    for (final client in List<HttpResponse>.of(_shareSseClients)) {
      try {
        client.write(payload);
        unawaited(client.flush().catchError((_) {}));
      } catch (_) {
        _shareSseClients.remove(client);
      }
    }
  }

  void _closeShareSseClients() {
    for (final client in List<HttpResponse>.of(_shareSseClients)) {
      try {
        unawaited(client.close().catchError((_) {}));
      } catch (_) {}
    }
    _shareSseClients.clear();
  }

  ActiveTransfer _registerTransfer({
    required String fileName,
    required String peerName,
    required TransferDirection direction,
    required int totalBytes,
    bool encrypted = false,
    bool sha256Verified = false,
    int? fileIndex,
    int? totalFiles,
    int resumedFromBytes = 0,
    void Function()? onCancel,
    void Function()? onPauseToggle,
  }) {
    final t = ActiveTransfer(
      id: generateSecureToken(12),
      fileName: fileName,
      peerName: peerName,
      direction: direction,
      totalBytes: totalBytes,
      encrypted: encrypted,
      sha256Verified: sha256Verified,
      fileIndex: fileIndex,
      totalFiles: totalFiles,
      resumedFromBytes: resumedFromBytes,
      transferredBytes: resumedFromBytes,
      onCancel: onCancel,
      onPauseToggle: onPauseToggle,
    );
    activeTransfers.add(t);
    _ensureThroughputTimer();
    _syncAndroidForegroundService();
    _notify();
    return t;
  }

  void _finishTransfer(ActiveTransfer t) {
    activeTransfers.remove(t);
    _syncAndroidForegroundService();
    _notify();
  }

  void cancelTransferById(String id) {
    for (final t in activeTransfers) {
      if (t.id == id) {
        t.cancelled = true;
        t.onCancel?.call();
        _notify();
        break;
      }
    }
  }

  void togglePauseTransferById(String id) {
    for (final t in activeTransfers) {
      if (t.id == id && t.canPause) {
        t.onPauseToggle?.call();
        _notify();
        break;
      }
    }
  }

  Timer? _notifyTimer;

  /// Updates the screen at most about 16 times a second, so a busy scan or a
  /// fast transfer does not flood the UI with rebuilds (keeps scrolling smooth).
  void _notify() {
    if (_disposed || _notifyTimer != null) return;
    _notifyTimer = Timer(const Duration(milliseconds: 60), () {
      _notifyTimer = null;
      if (!_disposed) notifyListeners();
    });
  }

  void _setStatus(String s, [StatusKind k = StatusKind.info]) {
    status = s;
    kind = k;
  }

  void clearStatus() {
    status = '';
    progress = null;
    _notify();
  }

  void _buzz() {
    if (cfg.haptics && cfg.hapticStrength > 0) {
      try {
        final fut = cfg.hapticStrength >= 2
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.lightImpact();
        unawaited(fut.catchError((_) {}));
      } catch (_) {}
    }
    if (cfg.soundOnDone) {
      try {
        unawaited(SystemSound.play(SystemSoundType.alert).catchError((_) {}));
      } catch (_) {}
    }
  }

  void _incomingNotice(String title, String body, {String? chatAddress}) {
    _notices.add((title: title, body: body, chatAddress: chatAddress));
    if (_notices.length > 5) _notices.removeAt(0);
    _notify();
  }

  /// Devices in the order chosen in Settings (name, address or found order).
  List<Device> sortedDevices() {
    final list = devices.values.toList();
    if (cfg.sortDevices == 0) {
      list.sort((a, b) => a.alias.toLowerCase().compareTo(b.alias.toLowerCase()));
    } else if (cfg.sortDevices == 1) {
      int key(String ip) {
        final p = ip.split('.').map((e) => int.tryParse(e) ?? 0).toList();
        return p.fold<int>(0, (a, b) => a * 256 + b);
      }
      list.sort((a, b) => key(a.ip).compareTo(key(b.ip)));
    }
    return list;
  }

  Future<void> start() async {
    // Independent startup work runs side by side instead of one after another,
    // so the app is ready (and scanning) sooner.
    unawaited(_loadHistory().then((_) => _notify()));
    unawaited(_loadChatHistory().then((_) => _notify()));
    final ready = _initPersistenceStores().then((_) => _notify());
    if (!cfg.startOnline) {
      // "Start turned on" is off: stay hidden until the power button is pressed.
      online = false;
      _notify();
      await ready;
      return;
    }
    await ready;
    if (_disposed || !online) return;
    final bound = _bind();
    final generation = _networkGeneration;
    final ips = _localIps();
    final known = _loadKnown();
    await bound;
    final addresses = await ips;
    if (!online || _disposed || generation != _networkGeneration) return;
    myIps
      ..clear()
      ..addAll(addresses);
    await known;
    if (!online || _disposed || generation != _networkGeneration) return;
    if (cfg.autoScan) unawaited(_broadcastUdpDiscovery());
    _notify();
    reschedule();
    if (cfg.bootAnim > 0 && !cfg.liteMode) {
      final delayMs = cfg.bootAnim == 2 ? 2150 : 880;
      await Future<void>.delayed(Duration(milliseconds: delayMs));
      if (!online || _disposed || generation != _networkGeneration) return;
    }
    // In Lite Mode, avoid spawning a 254-IP Isolate sweep on startup — check known/connected peers only;
    // manual Rescan still performs a lean subnet scan on demand.
    if (cfg.autoScan) await scan(full: !cfg.liteMode);
    if (cfg.liteMode) {
      unawaited(_trimWindowsWorkingSet());
      // Follow-up settle compaction once first-frame fonts & GPU init finish (~5s after boot).
      Future<void>.delayed(const Duration(seconds: 5), () {
        if (_disposed || !cfg.liteMode) return;
        try {
          PaintingBinding.instance.imageCache.clear();
        } catch (_) {}
        unawaited(_trimWindowsWorkingSet());
      });
    }
  }

  /// Turns LocalBridge fully on/off. Off = no scanning, the server is closed
  /// (other devices cannot see you or send to you) and any link share stops.
  Future<void> setOnline(bool v) async {
    if (_disposed || _changingPower || online == v) return;
    _changingPower = true;
    try {
      await _applyOnline(v);
    } finally {
      _changingPower = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _applyOnline(bool v) async {
    online = v;
    if (cfg.haptics) HapticFeedback.selectionClick();
    if (!v) {
      _logSecurity(SecurityEvent.offline);
      final peers = _connections.values.toList();
      final directPeers = peers.where((d) => !_chatChannels.containsKey(d.connectionToken)).toList();
      _networkGeneration++;
      cancelOutgoingTransfer();
      scanning = false;
      _rescanRequested = false;
      serverUp = false;
      _timer?.cancel();
      _timer = null;
      _shareTimer?.cancel();
      _shareTimer = null;
      if (share case final activeShare?) {
        _recordEndedShare(activeShare.token, 'ended');
        for (final pReq in activeShare.pendingApprovals) {
          if (!pReq.decision.isCompleted) pReq.decision.complete(false);
        }
        activeShare.pendingApprovals.clear();
      }
      share = null;
      _throughputTimer?.cancel();
      _throughputTimer = null;
      activeTransfers.clear();
      throughput.reset();
      final pr = pending;
      if (pr != null) resolve(pr, false);
      _sessions.clear();
      _connections.clear();
      _closeChatChannels();
      _discovery?.close();
      _discovery = null;
      devices.clear();
      progress = null;
      status = '';
      kind = StatusKind.info;
      _notifyTimer?.cancel();
      _notifyTimer = null;
      if (!_disposed) notifyListeners();
      unawaited(Future.wait(directPeers.map(_disconnect)));
      final srv = _server;
      _server = null;
      final tlsSrv = _tlsServer;
      _tlsServer = null;
      tlsPort = 0;
      _closeShareSseClients();
      _chatReconnectTimer?.cancel();
      _chatReconnectTimer = null;
      _chatReconnects.clear();
      unawaited(PlatformBridge.setAndroidMulticastLock(false));
      _syncAndroidForegroundService();
      try {
        await srv?.close(force: true);
      } catch (_) {}
      try {
        await tlsSrv?.close(force: true);
      } catch (_) {}
    } else {
      _notifyTimer?.cancel();
      _notifyTimer = null;
      if (!_disposed) notifyListeners();
      final bound = _bind();
      final generation = _networkGeneration;
      await bound;
      final addresses = await _localIps();
      if (!online || _disposed || generation != _networkGeneration) return;
      myIps
        ..clear()
        ..addAll(addresses);
      if (serverUp) {
        reschedule();
        unawaited(scan(full: !cfg.liteMode));
      }
    }
  }

  void reschedule() {
    _timer?.cancel();
    _timer = null;
    if (!cfg.autoScan || cfg.liteMode || !online || _appBackgrounded) return;
    _timer = Timer.periodic(Duration(seconds: cfg.scanSeconds), (_) => _autoScan());
  }

  Future<Directory> _resolveStorageDir() async {
    final d = storageDirectory ??
        cfg.defaultStorageDirectory ??
        await getApplicationSupportDirectory();
    await d.create(recursive: true);
    return d;
  }

  Future<void> _bind() async {
    final generation = ++_networkGeneration;
    _discovery?.close();
    _discovery = null;
    final previous = _server;
    final previousTls = _tlsServer;
    _server = null;
    _tlsServer = null;
    tlsPort = 0;
    serverUp = false;
    scanning = false;
    _rescanRequested = false;
    try {
      await previous?.close(force: true);
      await previousTls?.close(force: true);
      if (!online || _disposed || generation != _networkGeneration) return;
      final server = await HttpServer.bind(InternetAddress.anyIPv4, cfg.port);
      if (!online || _disposed || generation != _networkGeneration) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.listen((req) => _handle(req, isTls: false), onError: (_) {});

      // Bind paired TLS 1.2/1.3 listener (ECDSA P-256 self-signed X.509 v3) for
      // encrypted app-to-app LAN transfers, Desk Code, Bridge Chat, and Global Connect.
      try {
        Directory idDir;
        try {
          idDir = await _resolveStorageDir();
        } catch (_) {
          idDir = Directory.systemTemp;
        }
        _tlsIdentity ??= await BridgeTlsIdentity.loadOrCreate(idDir);
        final ctx = _tlsIdentity!.toServerContext();
        final preferredTls = cfg.port == 0
            ? 0
            : (cfg.port + 2 <= 65535 ? cfg.port + 2 : 0);
        HttpServer tlsSrv;
        try {
          tlsSrv = await HttpServer.bindSecure(
            InternetAddress.anyIPv4,
            preferredTls,
            ctx,
          );
        } catch (_) {
          tlsSrv = await HttpServer.bindSecure(
            InternetAddress.anyIPv4,
            0,
            ctx,
          );
        }
        if (!online || _disposed || generation != _networkGeneration) {
          await tlsSrv.close(force: true);
          return;
        }
        _tlsServer = tlsSrv;
        tlsPort = tlsSrv.port;
        tlsSrv.listen((req) => _handle(req, isTls: true), onError: (_) {});
      } catch (e) {
        debugPrint('LocalBridge TLS bind skipped: $e');
      }

      serverUp = true;
      unawaited(PlatformBridge.setAndroidMulticastLock(true));
      await _bindDiscovery(generation);
    } catch (e) {
      if (generation != _networkGeneration) return;
      serverUp = false;
      _setStatus('Could not start server (port ${cfg.port}): $e', StatusKind.error);
    }
    _notify();
  }

  static const _discoveryPort = 53318;
  static const _multicastGroup = '224.0.0.167';

  String _buildUdpHelloPayload() => 'LBH:${jsonEncode({
        'app': kAppId,
        'alias': alias,
        'platform': Platform.operatingSystem,
        'port': cfg.port,
        'tlsPort': tlsPort,
        'deskId': cfg.deskId,
        'fp': certFingerprint,
      })}';

  /// Broadcasts passive LAN presence (`LBW:` / `LBH:`) so peers find each other
  /// in <100ms without spawning a heavy 254-IP `/24` isolate port sweep.
  Future<void> _broadcastUdpDiscovery({bool queryPeers = true}) async {
    if (!online || !serverUp || _disposed) return;
    RawDatagramSocket? sender;
    try {
      sender = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sender.broadcastEnabled = true;
      final targets = <String>{
        _multicastGroup,
        '255.255.255.255',
        for (final ip in myIps) '${ip.substring(0, ip.lastIndexOf('.'))}.255',
      };
      final whoisBytes = utf8.encode('LBW:${cfg.deskId}:${cfg.port}');
      final helloBytes = cfg.discoverable ? utf8.encode(_buildUdpHelloPayload()) : null;
      for (final target in targets) {
        final addr = InternetAddress.tryParse(target);
        if (addr == null) continue;
        try {
          if (queryPeers) sender.send(whoisBytes, addr, _discoveryPort);
          if (helloBytes != null) sender.send(helloBytes, addr, _discoveryPort);
        } on SocketException {
          continue;
        }
      }
    } catch (_) {
    } finally {
      sender?.close();
    }
  }

  Future<void> _bindDiscovery(int generation) async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      if (_disposed || !online || generation != _networkGeneration) {
        socket.close();
        return;
      }
      try {
        socket.joinMulticast(InternetAddress(_multicastGroup));
      } catch (_) {}
      _discovery = socket;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? packet;
        while ((packet = socket.receive()) != null) {
          final request = packet!;
          if (!_isLocalAddr(request.address)) continue;
          final msg = utf8.decode(request.data, allowMalformed: true);
          // 1. Desk Code lookup: honor discoverable flag (privacy guard).
          if (msg == 'LB:${cfg.deskId}') {
            if (!cfg.discoverable) continue;
            socket.send(
              ascii.encode('LB:${cfg.deskId}:${cfg.port}:$tlsPort'),
              request.address,
              request.port,
            );
            continue;
          }
          // 2. Passive LAN presence query (`LBW:<deskId>:<port>`)
          if (msg.startsWith('LBW:')) {
            if (!cfg.discoverable) continue;
            final parts = msg.split(':');
            if (parts.length >= 2 && parts[1] == cfg.deskId) continue;
            socket.send(
              utf8.encode(_buildUdpHelloPayload()),
              request.address,
              _discoveryPort,
            );
            continue;
          }
          // 3. Passive LAN presence announcement (`LBH:{...}`)
          if (msg.startsWith('LBH:') && msg.length <= 2048 && cfg.autoScan) {
            try {
              final j = jsonDecode(msg.substring(4));
              if (j is! Map || j['app'] != kAppId) continue;
              final peerDeskId = '${j['deskId'] ?? ''}';
              if (peerDeskId == cfg.deskId) continue;
              final peerIp = request.address.address;
              if (myIps.contains(peerIp)) continue;
              final peerPort = (j['port'] as num?)?.toInt() ?? cfg.port;
              final peerTlsPort = (j['tlsPort'] as num?)?.toInt() ?? 0;
              final peerFp = '${j['fp'] ?? ''}'.toLowerCase();
              if (peerPort < 1 || peerPort > 65535) continue;
              final d = Device(
                '${j['alias'] ?? peerIp}',
                peerIp,
                '${j['platform'] ?? ''}',
                port: peerPort == cfg.port ? 0 : peerPort,
                tlsPort: peerTlsPort,
                certFingerprint: peerFp.length == 64 ? peerFp : '',
                deskId: peerDeskId,
              );
              final addr = addressOf(d);
              if (_hiddenDevices.contains(addr)) continue;
              final old = devices[addr];
              if (old != null && old.connectionToken.isNotEmpty) continue;
              if (old == null ||
                  old.alias != d.alias ||
                  old.tlsPort != d.tlsPort ||
                  old.certFingerprint != d.certFingerprint) {
                devices[addr] = d;
                _miss.remove(addr);
                _notify();
              }
            } catch (_) {}
          }
        }
      }, onError: (Object _) => socket.close());
    } catch (_) {
      // HTTP discovery can still find devices when UDP is unavailable.
    }
  }

  Future<({String host, int port, int tlsPort})?> _findDesk(String code) async {
    for (final device in devices.values) {
      if (device.deskId == code) {
        return (host: device.ip, port: device.port == 0 ? cfg.port : device.port, tlsPort: device.tlsPort);
      }
    }
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    final found = Completer<({String host, int port, int tlsPort})?>();
    try {
      final client = socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      client.broadcastEnabled = true;
      subscription = client.listen((event) {
        if (event != RawSocketEvent.read || found.isCompleted) return;
        Datagram? packet;
        while ((packet = client.receive()) != null) {
          final response = packet!;
          final message = ascii.decode(response.data, allowInvalid: true);
          if (!_isLocalAddr(response.address) || !message.startsWith('LB:$code:')) continue;
          final parts = message.split(':');
          final port = parts.length >= 3 ? int.tryParse(parts[2]) : null;
          if (port == null || port < 1024 || port > 65535) continue;
          final secure = parts.length >= 4 ? int.tryParse(parts[3]) : null;
          found.complete((host: response.address.address, port: port, tlsPort: secure ?? 0));
          return;
        }
      }, onError: (Object _) {
        if (!found.isCompleted) found.complete(null);
      });
      final targets = {_multicastGroup, '255.255.255.255', '127.0.0.1',
        for (final ip in myIps) '${ip.substring(0, ip.lastIndexOf('.'))}.255',
      };
      final payload = ascii.encode('LB:$code');
      for (final wait in [350, 650, 1000]) {
        if (!online || _disposed) return null;
        for (final host in targets) {
          try {
            client.send(payload, InternetAddress(host), _discoveryPort);
          } on SocketException {
            continue;
          }
        }
        final match = await found.future.timeout(Duration(milliseconds: wait), onTimeout: () => null);
        if (match != null || found.isCompleted) return match;
      }
      return null;
    } on SocketException {
      return null;
    } finally {
      await subscription?.cancel();
      socket?.close();
    }
  }

  Future<void> restartServer() async {
    if (!online) return;
    cancelOutgoingTransfer();
    _sessions.clear();
    if (pending case final request?) resolve(request, false);
    _connections.clear();
    _closeChatChannels();
    final binding = _bind();
    final generation = _networkGeneration;
    await binding;
    if (!online || _disposed || generation != _networkGeneration) return;
    devices.clear();
    await scan();
  }

  @override
  void dispose() {
    _disposed = true;
    _closeChatChannels();
    _closeShareSseClients();
    _chatReconnectTimer?.cancel();
    _chatReconnectTimer = null;
    _chatReconnects.clear();
    for (final timer in _chatMuteTimers.values) {
      timer.cancel();
    }
    _networkGeneration++;
    cancelOutgoingTransfer();
    if (pending case final request?) resolve(request, false);
    if (share case final activeShare?) {
      for (final req in activeShare.pendingApprovals) {
        if (!req.decision.isCompleted) req.decision.complete(false);
      }
      activeShare.pendingApprovals.clear();
    }
    _discovery?.close();
    _notifyTimer?.cancel();
    _throughputTimer?.cancel();
    _timer?.cancel();
    _shareTimer?.cancel();
    _server?.close(force: true);
    _tlsServer?.close(force: true);
    transferQueue.dispose();
    unawaited(PlatformBridge.setAndroidMulticastLock(false));
    unawaited(PlatformBridge.setAndroidForegroundService(active: false));
    unawaited(PlatformBridge.setAndroidKeepScreenOn(false));
    super.dispose();
  }

  static final RegExp _skipStart = RegExp(
      r'^(lo|tun|tap|utun|ppp|wg|zt|veth|docker|br-|virbr|vmnet|vboxnet|rmnet|ccmni|dummy|awdl|llw|bridge|ip6tnl|sit|tailscale)',
      caseSensitive: false);
  static final RegExp _skipAny = RegExp(
      r'(loopback|vethernet|vmware|virtualbox|hyper-v|wsl|zerotier|tailscale|teredo|isatap|pseudo|bluetooth|npcap|tap-windows|openvpn|nordlynx|wireguard|vpn)',
      caseSensitive: false);

  static bool _isPrivate(String ip) {
    final parts = ip.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.contains(null)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }

  /// Local IPv4 addresses worth using, real LAN adapters first. VPN, virtual
  /// machine and Docker adapters are skipped (unless the setting allows them)
  /// so scans and share links do not waste time on networks nobody else is on.
  Future<List<String>> _localIps() async {
    final all = <String>[];
    final real = <String>[];
    try {
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in i.addresses) {
          final ip = a.address;
          if (a.isLoopback || ip.startsWith('169.254.')) continue;
          all.add(ip);
          if (!_isPrivate(ip)) continue;
          if (!cfg.scanVirtual && (_skipStart.hasMatch(i.name) || _skipAny.hasMatch(i.name))) {
            continue;
          }
          real.add(ip);
        }
      }
    } catch (_) {}
    final out = (real.isNotEmpty ? real : all).toSet().toList();
    int rank(String ip) => ip.startsWith('192.168.') ? 0 : (ip.startsWith('10.') ? 1 : 2);
    out.sort((x, y) => rank(x).compareTo(rank(y)));
    return out;
  }

  Future<File> _knownFile() async {
    final d = storageDirectory ?? await getApplicationSupportDirectory();
    await d.create(recursive: true);
    return File(p.join(d.path, 'known_devices.json'));
  }

  Future<void> _loadKnown() async {
    try {
      final f = await _knownFile();
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      _known = {
        for (final e in list)
          if (e is Map && e['ip'] is String)
            e['ip'] as String: Device('${e['alias']}', e['ip'] as String, '${e['platform'] ?? ''}',
              port: (e['port'] as num?)?.toInt() ?? 0, deskId: e['deskId'] as String? ?? '',
              lastSeen: DateTime.tryParse(e['lastSeen'] as String? ?? '')),
      };
    } catch (_) {}
  }

  /// Remembers devices between runs so the next start can check them first.
  Future<void> _saveKnown() async {
    if (!devices.values.any((d) {
      final old = _known[d.ip];
      return !d.remote && (old == null || old.alias != d.alias || old.port != d.port ||
          old.deskId != d.deskId || old.platform != d.platform);
    })) {
      return;
    }
    final merged = <String, Device>{..._known};
    for (final d in devices.values) {
      if (d.remote) continue;
      merged.remove(d.ip);
      merged[d.ip] = d;
    }
    while (merged.length > 24) {
      merged.remove(merged.keys.first);
    }
    _known = merged;
    await _writeKnown();
  }

  Future<void> _writeKnown() {
    final entries = [
      for (final d in _known.values) {'alias': d.alias, 'ip': d.ip, 'platform': d.platform,
        'port': d.port, 'deskId': d.deskId, 'lastSeen': d.lastSeen.toIso8601String()},
    ];
    return _knownWrite = _knownWrite.then((_) async {
      try {
        final f = await _knownFile();
        await f.writeAsString(jsonEncode(entries));
      } catch (_) {}
    });
  }

  Future<File> _historyFile() async {
    final d = storageDirectory ?? await getApplicationSupportDirectory();
    await d.create(recursive: true);
    return File(p.join(d.path, 'history.json'));
  }

  Future<void> _loadHistory() async {
    try {
      final f = await _historyFile();
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      final records = list.map((e) => HistoryItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      if (_disposed) return;
      history
        ..clear()
        ..addAll(records);
      _refreshHistoryCounts();
    } catch (_) {}
  }

  Future<void> _historyWrite = Future.value();

  Future<void> _saveHistory() {
    final snapshot = jsonEncode(history.map((e) => e.toJson()).toList());
    return _historyWrite = _historyWrite.then((_) async {
      try {
        await _writeJsonAtomically(await _historyFile(), snapshot);
      } catch (error, stack) {
        debugPrintStack(label: 'LocalBridge history save failed: $error', stackTrace: stack);
      }
    });
  }

  void _addHistory(HistoryItem h) {
    if (!cfg.keepHistory) return;
    history.insert(0, h);
    final lim = cfg.historyLimit;
    if (history.length > lim) history.removeRange(lim, history.length);
    _refreshHistoryCounts();
    _saveHistory();
  }

  void _refreshHistoryCounts() {
    _sentFiles = 0;
    _receivedFiles = 0;
    for (final record in history) {
      if (record.status != 'completed') continue;
      if (record.sent) {
        _sentFiles++;
      } else {
        _receivedFiles++;
      }
    }
  }

  void clearHistory() {
    history.clear();
    _refreshHistoryCounts();
    _saveHistory();
    _notify();
  }

  void deleteHistoryItem(HistoryItem item) {
    if (history.remove(item)) {
      _refreshHistoryCounts();
      _saveHistory();
      _notify();
    }
  }

  Future<void> _json(HttpRequest req, int code, Object body) async {
    req.response.statusCode = code;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
    await req.response.close();
  }

  Future<void> _html(HttpRequest req, int code, String body) async {
    req.response.statusCode = code;
    req.response.headers.contentType = ContentType.html;
    req.response.write(body);
    await req.response.close();
  }

  /// True for RFC1918 / loopback / link-local addresses.
  /// CGNAT 100.64.0.0/10 is ONLY treated as local if the user explicitly enabled
  /// `trustMeshVpn` AND this device actually holds a 100.64.0.0/10 adapter.
  bool _isLocalAddr(InternetAddress a) => SecurityGuards.isLocalAddress(
        a,
        trustMeshVpn: cfg.trustMeshVpn,
        localIps: myIps,
      );

  Future<void> _handle(HttpRequest req, {bool isTls = false}) async {
    try {
      final peer = req.connectionInfo?.remoteAddress;
      final peerIp = peer?.address ?? '';
      final path = req.uri.path;
      final segs = req.uri.pathSegments;
      final token = req.headers.value('x-lb-connection');
      final connected = token == null ? null : _connections[token];
      final approved = connected != null && connected.ip == peerIp;
      final suppliedKey = req.headers.value('x-lb-key');
      final isLocal = peer == null || _isLocalAddr(peer);
      final browserShare = (req.method == 'GET' || req.method == 'POST' || req.method == 'HEAD') &&
          segs.isNotEmpty && segs[0] == 's';

      // Rate-limited constant-time remote access key verification.
      var keyMatches = false;
      if (suppliedKey != null && suppliedKey.isNotEmpty) {
        if (_remoteLimiter.isLockedOut(peerIp)) {
          await _json(req, 429, {'error': 'too many failed access key attempts'});
          return;
        }
        keyMatches = SecurityGuards.verifyRemoteKey(suppliedKey, cfg.remoteKey);
        if (keyMatches) {
          _remoteLimiter.clearIp(peerIp);
        } else if (!isLocal || !approved) {
          _logSecurity(SecurityEvent.key);
          _remoteLimiter.recordFailure(peerIp);
          if (_remoteLimiter.isLockedOut(peerIp)) {
            await _json(req, 429, {'error': 'too many failed access key attempts'});
            return;
          }
        }
      }

      if (token != null && !approved) {
        await _json(req, 403, {'error': 'connection ended'});
        return;
      }

      // CSRF, DNS rebinding, and Content-Type enforcement for all /api/* routes.
      if (!browserShare && path.startsWith('/api/')) {
        final isStateChanging = req.method != 'GET' && req.method != 'HEAD';
        final requireJson = req.method == 'POST' &&
            (path == '/api/send-request' ||
                path == '/api/connect' ||
                path == '/api/disconnect' ||
                path == '/api/chat');
        final rejection = SecurityGuards.validateApiRequest(
          req,
          localIps: myIps,
          isStateChanging: isStateChanging,
          requireJson: requireJson,
          remoteEnabled: cfg.remoteEnabled,
        );
        if (rejection != null) {
          await _json(req, rejection.status, {'error': rejection.error});
          return;
        }
      }

      if (peer != null && !isLocal && !approved &&
          !(cfg.remoteEnabled && (keyMatches || browserShare))) {
        await _json(req, 403, {'error': 'remote access'});
        return;
      }

      // Mandatory TLS policy for non-local (WAN/internet) API requests unless explicitly opted out.
      if (peer != null &&
          (cfg.incomingTlsOnly || (!isLocal && !cfg.allowInsecureRemoteHttp)) &&
          !browserShare &&
          !isTls &&
          path != '/api/info') {
        _logSecurity(SecurityEvent.tls);
        await _json(req, 426, {
          'error': 'tls_required',
          'tlsPort': tlsPort,
          'certFingerprint': certFingerprint,
        });
        return;
      }

      if (browserShare) {
        await _onShare(req, segs);
      } else if (req.method == 'GET' && path == '/api/info') {
        if (!cfg.discoverable && !approved && !keyMatches) {
          await _json(req, 403, {'error': 'hidden'});
          return;
        }
        await _json(req, 200, {
          'app': kAppId,
          'alias': alias,
          'platform': Platform.operatingSystem,
          'deskId': cfg.deskId,
          'tlsPort': tlsPort,
          'certFingerprint': certFingerprint,
          'protocolVersion': kLocalBridgeProtocolVersion,
          'minProtocolVersion': kLocalBridgeMinProtocolVersion,
        });
      } else if (req.method == 'POST' && path == '/api/send-request') {
        await _onSendRequest(req, approved ? connected : null, isTls: isTls);
      } else if (req.method == 'POST' && path == '/api/connect' && peer != null) {
        await _onConnect(req, peer.address);
      } else if (path == '/api/chat-stream' && approved &&
          req.method == 'GET' && WebSocketTransformer.isUpgradeRequest(req)) {
        final socket = await WebSocketTransformer.upgrade(req, compression: CompressionOptions.compressionOff);
        _attachChatChannel(connected, socket, isTls)?.signalReady();
      } else if (req.method == 'POST' && path == '/api/disconnect' && approved) {
        _forgetConnection(connected);
        await _json(req, 200, {'ok': true});
      } else if (req.method == 'GET' && path == '/api/upload-status') {
        await _onUploadStatus(req);
      } else if (req.method == 'POST' && path == '/api/upload-cancel') {
        await _onUploadCancel(req);
      } else if (req.method == 'PUT' && path == '/api/upload') {
        await _onUpload(req, isTls: isTls);
      } else if (req.method == 'POST' && path == '/api/chat') {
        if (!approved) {
          await _json(req, 403, {'error': 'chat requires an approved connection'});
        } else {
          await _onChat(req, connected);
        }
      } else {
        await _json(req, 404, {'error': 'not found'});
      }
    } on FormatException {
      await _json(req, 400, {'error': 'invalid request'});
    } on TimeoutException {
      await _json(req, 408, {'error': 'request timed out'});
    } catch (e, stack) {
      debugPrintStack(label: 'LocalBridge request failed: $e', stackTrace: stack);
      try {
        await _json(req, 500, {'error': 'request failed'});
      } catch (_) {}
    }
  }

  Future<String> _readBody(HttpRequest req, {int limit = 128 * 1024}) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in req.timeout(const Duration(seconds: 10))) {
      if (chunk.length > limit - bytes.length) {
        throw const FormatException('Request body is too large');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  Future<void> _onConnect(HttpRequest req, String host) async {
    final body = jsonDecode(await _readBody(req, limit: 4096));
    final port = body is Map ? body['port'] : null;
    final token = body is Map ? body['token'] : null;
    if (body is Map && (body['deskId'] == cfg.deskId ||
        (body['target'] != null && body['target'] != cfg.deskId))) {
      await _json(req, 404, {'error': 'unknown desk'});
      return;
    }
    if (port is! int || port < 1 || port > 65535 ||
        token is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(token)) {
      await _json(req, 400, {'error': 'invalid connection'});
      return;
    }
    final peerTlsPort = body is Map && body['tlsPort'] is int ? body['tlsPort'] as int : 0;
    final peerFp = body is Map && body['certFingerprint'] is String
        ? (body['certFingerprint'] as String).trim().toLowerCase()
        : '';
    final device = Device(
      '${body['alias'] ?? host}', host, '${body['platform'] ?? ''}',
      port: port,
      tlsPort: peerTlsPort,
      certFingerprint: peerFp.length == 64 ? peerFp : '',
      remote: true,
      connectionToken: token,
      deskId: '${body['deskId'] ?? ''}',
    );
    if (_connections.containsKey(token) || pending != null) {
      await _json(req, 409, {'error': 'busy'});
      return;
    }
    if (!await _awaitDecision(IncomingRequest(device.alias, [], connection: true)) ||
        !online || _disposed) {
      await _json(req, 403, {'error': 'declined'});
      return;
    }
    _rememberConnection(device);
    await _json(req, 200, {
      'app': kAppId,
      'alias': alias,
      'platform': Platform.operatingSystem,
      'deskId': cfg.deskId,
      'tlsPort': tlsPort,
      'certFingerprint': certFingerprint,
      'chatStream': true,
    });
  }

  void _rememberConnection(Device d) {
    final address = addressOf(d);
    final previous = devices[address];
    if (previous != null && previous.connectionToken.isNotEmpty) {
      _forgetConnection(previous);
    }
    if (d.deskId.isNotEmpty) {
      devices.removeWhere(
        (k, existing) =>
            k != address &&
            existing.deskId == d.deskId &&
            existing.connectionToken.isEmpty,
      );
    }
    _connections[d.connectionToken] = d;
    _hiddenDevices.remove(address);
    devices[address] = d;
    _chatPeers[address] = d;
    _notify();
  }

  void _forgetConnection(Device d) {
    _connections.remove(d.connectionToken);
    _chatChannels.remove(d.connectionToken)?.close();
    final address = addressOf(d);
    if (devices[address]?.connectionToken == d.connectionToken) devices.remove(address);
    _notify();
  }

  void _closeChatChannels() {
    final channels = _chatChannels.values.toList();
    _chatChannels.clear();
    for (final channel in channels) {
      channel.close();
    }
  }

  Uri _peerUri(Device d, String pathAndQuery) {
    final useTls = d.hasTls;
    final port = useTls ? d.tlsPort : (d.port == 0 ? cfg.port : d.port);
    return Uri.parse('${useTls ? 'https' : 'http'}://${d.ip}:$port$pathAndQuery');
  }

  _ChatChannel? _attachChatChannel(Device peer, WebSocket socket, bool secure) {
    final token = peer.connectionToken;
    if (_disposed || !online || !identical(_connections[token], peer)) {
      unawaited(socket.close());
      return null;
    }
    _chatChannels.remove(token)?.close();
    _chatReconnects.remove(token);
    late final _ChatChannel channel;
    channel = _ChatChannel(socket, secure, (message) => _receiveChat(peer, message), () {
      if (identical(_chatChannels[token], channel)) {
        _chatChannels.remove(token);
        _notify();
        final code = socket.closeCode;
        final intentional = code == WebSocketStatus.goingAway ||
            code == WebSocketStatus.normalClosure;
        if (!intentional && online && !_disposed && identical(_connections[token], peer)) {
          _scheduleChatReconnect(peer);
        } else {
          _forgetConnection(peer);
        }
      }
    });
    _chatChannels[token] = channel;
    _notify();
    return channel;
  }

  void _scheduleChatReconnect(Device peer) {
    final token = peer.connectionToken;
    if (_disposed || !online || !identical(_connections[token], peer)) return;
    final prev = _chatReconnects[token]?.attempts ?? 0;
    if (prev >= 3) {
      _chatReconnects.remove(token);
      _forgetConnection(peer);
      return;
    }
    _chatReconnects[token] = (peer: peer, attempts: prev + 1);
    final delaySec = 1 << prev; // 1s, 2s, 4s exponential backoff
    _chatReconnectTimer?.cancel();
    _chatReconnectTimer = Timer(Duration(seconds: delaySec), () async {
      if (_disposed || !online) return;
      final pendingList = _chatReconnects.values.toList();
      for (final item in pendingList) {
        if (!identical(_connections[item.peer.connectionToken], item.peer)) {
          _chatReconnects.remove(item.peer.connectionToken);
          continue;
        }
        final c = SecurityGuards.createTlsHttpClient(
          connectionTimeout: const Duration(seconds: 4),
          expectedFingerprint: item.peer.certFingerprint,
        );
        try {
          await _openChatChannel(item.peer, c);
        } finally {
          c.close(force: true);
        }
        if (!_chatChannels.containsKey(item.peer.connectionToken) &&
            identical(_connections[item.peer.connectionToken], item.peer)) {
          _scheduleChatReconnect(item.peer);
        }
      }
    });
  }

  Future<void> _openChatChannel(Device peer, HttpClient client) async {
    var timedOut = false;
    final useTls = peer.hasTls;
    final port = useTls ? peer.tlsPort : (peer.port == 0 ? cfg.port : peer.port);
    final wsUrl = '${useTls ? 'wss' : 'ws'}://${peer.ip}:$port/api/chat-stream';
    try {
      final socket = await WebSocket.connect(
        wsUrl,
        headers: {
          'x-lb-connection': peer.connectionToken,
          if (peer.key.isNotEmpty) 'x-lb-key': peer.key,
        },
        compression: CompressionOptions.compressionOff,
        customClient: client,
      ).then((socket) async {
        if (timedOut) await socket.close();
        return socket;
      }).timeout(const Duration(seconds: 5));
      final channel = _attachChatChannel(peer, socket, useTls);
      if (channel != null && !await channel.waitUntilReady()) {
        channel.close();
      }
    } catch (_) {
      timedOut = true;
    }
  }

  Future<void> _disconnect(Device d) async {
    final client = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 3),
      expectedFingerprint: d.certFingerprint,
    );
    try {
      final req = await client.postUrl(_peerUri(d, '/api/disconnect'));
      _identifyPeer(req, d);
      req.headers.contentType = ContentType.json;
      req.write('{}');
      await (await req.close().timeout(const Duration(seconds: 3))).drain<void>();
    } catch (_) {
      // The other endpoint may already be offline.
    } finally {
      client.close(force: true);
    }
  }

  void _identifyPeer(HttpClientRequest request, Device d) {
    if (d.key.isNotEmpty) request.headers.set('x-lb-key', d.key);
    if (d.connectionToken.isNotEmpty) {
      request.headers.set('x-lb-connection', d.connectionToken);
    }
  }

  String _safeName(String name) => SecurityGuards.sanitizeFileName(name);

  Future<bool> _awaitDecision(IncomingRequest r) async {
    pending = r;
    _notify();
    final ok = await r.decision.future.timeout(Duration(seconds: cfg.requestTimeout),
        onTimeout: () {
      resolve(r, false);
      return false;
    });
    pending = null;
    _notify();
    return ok;
  }

  /// Verifies sender identity against Trusted Devices.
  ///
  /// Accepts:
  /// 1. An active approved Desk Code connection (`connected`) that is trusted.
  /// 2. A discovered LAN peer at the exact same IP (`peerIp`) whose `deskId`
  ///    and (if present) TLS certificate fingerprint match a trusted entry.
  /// Rejects unverified alias claims from unknown IPs or mismatched IDs/fingerprints.
  ({bool verified, bool unverifiedClaim}) _verifySenderTrust(
    Device? connected,
    String from, {
    required String peerIp,
    String? claimedDeskId,
    String? claimedFingerprint,
  }) {
    if (connected != null && cfg.isDeviceTrusted(connected)) {
      return (verified: true, unverifiedClaim: false);
    }
    final cleanDesk = (claimedDeskId ?? '').trim();
    final cleanFp = (claimedFingerprint ?? '').trim().toLowerCase();
    for (final known in devices.values) {
      if (known.ip != peerIp) continue;
      if (!cfg.isDeviceTrusted(known)) continue;
      // If peer has a known TLS fingerprint, verify it matches.
      if (known.certFingerprint.isNotEmpty &&
          cleanFp.isNotEmpty &&
          !constantTimeEquals(known.certFingerprint.toLowerCase(), cleanFp)) {
        continue;
      }
      // If peer has a known deskId, require matching deskId (or exact IP+alias match when legacy).
      if (known.deskId.isNotEmpty) {
        if (cleanDesk.isNotEmpty && constantTimeEquals(known.deskId, cleanDesk)) {
          return (verified: true, unverifiedClaim: false);
        }
      } else if (known.alias == from) {
        return (verified: true, unverifiedClaim: false);
      }
    }
    final claimsTrustedName = cfg.trusted.any(
      (e) => e == from || e.endsWith('|$from'),
    );
    return (verified: false, unverifiedClaim: claimsTrustedName);
  }

  Future<void> _onSendRequest(
    HttpRequest req,
    Device? connected, {
    bool isTls = false,
  }) async {
    final decoded = jsonDecode(await _readBody(req));
    if (decoded is! Map<String, dynamic>) throw const FormatException('Invalid metadata');
    final body = decoded;
    final rawFiles = body['files'];
    if (rawFiles is! List || rawFiles.isEmpty || rawFiles.length > 256 ||
        rawFiles.any((f) => f is! Map || f['name'] is! String ||
            (f['name'] as String).length > 240 || f['size'] is! int ||
            (f['size'] as int) < 0 || (f['size'] as int) > 0x1FFFFFFFFFFFFF)) {
      throw const FormatException('Invalid file metadata');
    }
    final fileItems = rawFiles
        .map((e) => RequestFileItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final peerIp = req.connectionInfo?.remoteAddress.address;
    _sessions.removeWhere((_, s) => s.uploading.isEmpty && DateTime.now().isAfter(s.expires));
    if (peerIp == null || _sessions.length >= 64) {
      await _json(req, 503, {'error': 'transfer capacity reached'});
      return;
    }
    if (pending != null) {
      await _json(req, 409, {'error': 'busy'});
      return;
    }
    final from = connected?.alias ?? '${body['alias'] ?? req.connectionInfo?.remoteAddress.address}';
    final trustCheck = _verifySenderTrust(
      connected,
      from,
      peerIp: peerIp,
      claimedDeskId: body['deskId']?.toString(),
      claimedFingerprint: body['certFingerprint']?.toString(),
    );

    // 2.1.0+: only verified trusted devices may send when trustedOnly is enabled
    // (if a device claims a trusted name without verified identity, reject if trustedOnly,
    // or require manual confirmation otherwise).
    if (cfg.trustedOnly && !trustCheck.verified) {
      _logSecurity(SecurityEvent.trust);
      await _json(req, 403, {'accepted': false});
      return;
    }
    if (cfg.maxReceiveMb > 0) {
      final total = fileItems.fold<int>(0, (a, f) => a + f.size);
      if (total > cfg.maxReceiveMb * 1024 * 1024) {
        _logSecurity(SecurityEvent.size);
        await _json(req, 403, {'accepted': false, 'error': 'size_limit_exceeded'});
        return;
      }
    }
    if (cfg.filterRisky || cfg.allowedExtensionFilter.trim().isNotEmpty) {
      final blocked = [
        for (final f in fileItems)
          if (cfg.blocksName(f.name) || cfg.blocksName(_safeName(f.name)) || !_passesExtensionFilter(f.name)) f.name,
      ];
      if (blocked.isNotEmpty) {
        _logSecurity(SecurityEvent.extension);
        _setStatus(
          'Blocked disallowed file extension: ${blocked.first}',
          StatusKind.error,
        );
        _notify();
        await _json(req, 403, {
          'accepted': false,
          'error': 'extension_blocked',
          'blocked': blocked,
        });
        return;
      }
    }

    final fromTrusted = cfg.allowTrustedAuto && trustCheck.verified;
    final mustPromptUnverified = trustCheck.unverifiedClaim && !trustCheck.verified;
    final claimedDeskId = body['deskId']?.toString() ?? '';
    final claimedFp = body['certFingerprint']?.toString() ?? '';
    final ok = (!mustPromptUnverified && (cfg.allowAuto || fromTrusted))
        ? true
        : await _awaitDecision(
            IncomingRequest(
              from,
              fileItems,
              unverifiedTrustClaim: mustPromptUnverified,
              peerIp: peerIp,
              encrypted: isTls,
              peerDeskId: claimedDeskId,
              peerFingerprint: claimedFp,
            ),
          );
    if (!ok || !online || _disposed) {
      await _json(req, 403, {'accepted': false});
      return;
    }
    _pruneResumableParts();
    final rnd = Random.secure();
    final sid = List.generate(32, (_) => rnd.nextInt(16).toRadixString(16)).join();
    final safeNames = fileItems.map((f) => _safeName(f.name)).toList();
    final fileSizes = fileItems.map((f) => f.size).toList();
    final session = _Session(
      safeNames,
      fileSizes,
      from,
      peerIp,
      connected?.connectionToken,
    );
    final resumeOffsets = <int>[];
    for (var i = 0; i < safeNames.length; i++) {
      final key = _resumeKey(peerIp, safeNames[i], fileSizes[i]);
      final existing = _resumableParts[key];
      var offset = 0;
      if (existing != null && await existing.partFile.exists()) {
        final len = await existing.partFile.length();
        if (len > 0 && len < fileSizes[i]) {
          offset = len;
          session.partFiles[i] = existing.partFile;
          existing.updatedAt = DateTime.now();
        } else {
          _resumableParts.remove(key);
        }
      }
      resumeOffsets.add(offset);
    }
    _sessions[sid] = session;
    await _json(req, 200, {
      'accepted': true,
      'sessionId': sid,
      'resumable': true,
      'resumeOffsets': resumeOffsets,
    });
  }

  void resolve(IncomingRequest r, bool ok) {
    if (r.decision.isCompleted) return;
    _logSecurity(!ok ? SecurityEvent.declined : r.connection ? SecurityEvent.connected : SecurityEvent.accepted);
    r.decision.complete(ok);
  }

  Future<void> _onChat(HttpRequest req, Device connected) async {
    final text = await _readBody(req, limit: _ChatChannel.maxRequestBytes);
    final body = jsonDecode(text);
    final accepted = body is Map && _receiveChat(connected, body['text']);
    await _json(req, accepted ? 200 : 400, {'ok': accepted});
  }

  bool _receiveChat(Device connected, Object? text) {
    if (_disposed || !online || !identical(_connections[connected.connectionToken], connected) ||
        text is! String) {
      return false;
    }
    final msgText = text.trim();
    if (msgText.isEmpty) return false;
    final fromAlias = connected.alias;
    final address = addressOf(connected);
    messages.insert(
      0,
      ChatMessage(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        sender: fromAlias,
        peerIp: address,
        text: msgText,
        time: DateTime.now(),
        outgoing: false,
      ),
    );
    if (cfg.autoCopyReceivedText) {
      try {
        unawaited(Clipboard.setData(ClipboardData(text: msgText)).catchError((_) {}));
      } catch (_) {}
    }
    if (messages.length > 200) messages.removeRange(200, messages.length);
    if (chatMutedUntil(address) == null) _buzz();
    _incomingNotice(
      cfg.tr('incomingMessage').replaceAll('{name}', fromAlias),
      msgText.length > 120 ? '${msgText.substring(0, 120)}…' : msgText,
      chatAddress: address,
    );
    _setStatus('Bridge Chat • $fromAlias: $msgText', StatusKind.info);
    _notify();
    return true;
  }

  Future<bool> sendChatMessage(Device? target, String text) async {
    final clean = text.trim();
    if (clean.isEmpty || !online) return false;
    final peerLabel = target == null ? cfg.tr('broadcastAll') : target.alias;
    final peerAddr = target == null ? 'broadcast' : addressOf(target);
    final targets = (target != null ? <Device>[target] : devices.values)
        .where((d) => d.connectionToken.isNotEmpty)
        .toList();
    if (targets.isEmpty) return false;

    var anyOk = false;
    try {
      final results = await Future.wait(targets.map((d) async {
        final client = SecurityGuards.createTlsHttpClient(
          connectionTimeout: const Duration(seconds: 4),
          expectedFingerprint: d.certFingerprint,
        );
        try {
          final channel = _chatChannels[d.connectionToken];
          if (channel != null) return await channel.send(clean);
          final req = await client.postUrl(_peerUri(d, '/api/chat'));
          _identifyPeer(req, d);
          req.headers.contentType = ContentType.json;
          req.write(jsonEncode({'sender': alias, 'text': clean, 'port': cfg.port}));
          final resp = await req.close().timeout(const Duration(seconds: 4));
          await resp.drain<void>().timeout(const Duration(seconds: 4));
          return resp.statusCode == 200;
        } catch (_) {
          return false;
        } finally {
          client.close(force: true);
        }
      }));
      anyOk = results.contains(true);
      if (anyOk && online && !_disposed) {
        final now = DateTime.now();
        messages.insert(0, ChatMessage(
          id: '${now.microsecondsSinceEpoch}', sender: alias, peerIp: peerAddr,
          text: clean, time: now, outgoing: true,
        ));
        if (messages.length > 200) messages.removeRange(200, messages.length);
        _saveChatHistory();
        _setStatus('Message sent to $peerLabel', StatusKind.success);
      }
    } finally {
      _notify();
    }
    return anyOk;
  }

  void clearChat({String? peerAddress}) {
    if (peerAddress == null || peerAddress.isEmpty) {
      messages.removeWhere((m) => m.peerIp != selfNotesChannel);
    } else {
      messages.removeWhere((m) => m.peerIp == peerAddress);
    }
    _saveChatHistory();
    _notify();
  }

  void recordFailedChatMessage({String? peerAddress, required String text}) {
    final clean = text.trim();
    if (clean.isEmpty || _disposed) return;
    final now = DateTime.now();
    messages.insert(
      0,
      ChatMessage(
        id: '${now.microsecondsSinceEpoch}',
        sender: alias,
        peerIp: (peerAddress == null || peerAddress.isEmpty) ? 'broadcast' : peerAddress,
        text: clean,
        time: now,
        outgoing: true,
        failed: true,
      ),
    );
    if (messages.length > 200) messages.removeRange(200, messages.length);
    _saveChatHistory();
    _notify();
  }

  static const String selfNotesChannel = '__self_notes__';
  final Set<String> pinnedChatMessageIds = <String>{};

  void addSelfNote(String text) {
    final clean = text.trim();
    if (clean.isEmpty || _disposed) return;
    final now = DateTime.now();
    messages.insert(
      0,
      ChatMessage(
        id: 'note_${now.microsecondsSinceEpoch}',
        sender: alias,
        peerIp: selfNotesChannel,
        text: clean,
        time: now,
        outgoing: true,
      ),
    );
    _saveChatHistory();
    _notify();
  }

  void togglePinChatMessage(String id) {
    if (pinnedChatMessageIds.contains(id)) {
      pinnedChatMessageIds.remove(id);
    } else {
      pinnedChatMessageIds.add(id);
    }
    _notify();
  }

  void removeChatMessage(String id) {
    messages.removeWhere((m) => m.id == id);
    pinnedChatMessageIds.remove(id);
    _saveChatHistory();
    _notify();
  }

  Future<void> _chatWrite = Future.value();

  Future<File> _chatFile() async {
    final d = await _resolveStorageDir();
    return File(p.join(d.path, 'chat_history.json'));
  }

  Future<void> _loadChatHistory() async {
    try {
      final f = await _chatFile();
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      final parsed = [
        for (final e in list)
          if (e is Map) ChatMessage.fromJson(Map<String, dynamic>.from(e)),
      ];
      if (_disposed) return;
      messages
        ..clear()
        ..addAll(parsed.take(200));
    } catch (_) {}
  }

  Future<void> _saveChatHistory() {
    if (Platform.environment.containsKey('FLUTTER_TEST') && storageDirectory == null) {
      return Future.value();
    }
    final snap = jsonEncode([for (final m in messages.take(200)) m.toJson()]);
    return _chatWrite = _chatWrite.then((_) async {
      try {
        await _writeJsonAtomically(await _chatFile(), snap);
      } catch (_) {}
    });
  }

  Future<Directory> defaultSaveDir() async {
    try {
      Directory? base;
      if (Platform.isAndroid) {
        final d = Directory('/storage/emulated/0/Download/$kAppName');
        try {
          await d.create(recursive: true);
          final t = File(p.join(d.path, '.write_test'));
          await t.writeAsString('x');
          await t.delete();
          return d;
        } catch (_) {}
        base = await getExternalStorageDirectory();
      } else {
        base = await getDownloadsDirectory();
      }
      base ??= await getApplicationDocumentsDirectory();
      final d = Directory(p.join(base.path, kAppName));
      await d.create(recursive: true);
      return d;
    } catch (_) {
      if(Platform.isLinux)rethrow;
      return Directory.systemTemp;
    }
  }

  Future<Directory> _saveDir() async {
    if (cfg.saveDir.trim().isNotEmpty) {
      try {
        final d = Directory(cfg.saveDir.trim());
        await d.create(recursive: true);
        return d;
      } catch (_) {}
    }
    return defaultSaveDir();
  }

  String _pathKey(String path) => Platform.isWindows ? path.toLowerCase() : path;

  Future<File> _reserveUploadPath(Directory dir, String name) async {
    var f = File(p.join(dir.path, name));
    final overwrite = cfg.overwrite;
    final base = p.basenameWithoutExtension(name);
    final ext = p.extension(name);
    var i = 1;
    while (!(overwrite || !await f.exists()) || !_reservedPaths.add(_pathKey(f.path))) {
      f = File(p.join(dir.path, '$base ($i)$ext'));
      i++;
    }
    return f;
  }

  /// Desktop & Android: reveals the received file / Downloads folder.
  Future<void> _revealFile(File f) async {
    await PlatformBridge.revealFile(f.path);
  }

  static int _fnv1aUpdate(int hash, List<int> bytes) {
    var h = hash;
    for (var i = 0; i < bytes.length; i++) {
      h ^= (bytes[i] & 0xFF);
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }

  bool _passesExtensionFilter(String fileName) {
    final raw = cfg.allowedExtensionFilter.trim();
    if (raw.isEmpty) return true;
    final allowed = raw
        .toLowerCase()
        .split(',')
        .map((e) => e.trim().replaceAll('.', ''))
        .where((e) => e.isNotEmpty)
        .toSet();
    if (allowed.isEmpty) return true;
    final ext = p.extension(fileName).toLowerCase().replaceAll('.', '');
    return allowed.contains(ext);
  }

  String _resumeKey(String peerIp, String safeName, int size) =>
      '$peerIp|$safeName|$size';

  void _pruneResumableParts() {
    final cutoff = DateTime.now().subtract(const Duration(hours: 2));
    final expiredKeys = <String>[];
    _resumableParts.forEach((k, v) {
      if (v.updatedAt.isBefore(cutoff)) {
        expiredKeys.add(k);
      }
    });
    for (final k in expiredKeys) {
      final entry = _resumableParts.remove(k);
      if (entry != null) {
        unawaited(entry.partFile.delete().catchError((_) => entry.partFile));
      }
    }
    while (_resumableParts.length > 32) {
      final oldestKey = _resumableParts.keys.first;
      final entry = _resumableParts.remove(oldestKey);
      if (entry != null) {
        unawaited(entry.partFile.delete().catchError((_) => entry.partFile));
      }
    }
  }

  Future<void> _onUploadStatus(HttpRequest req) async {
    final sid = req.uri.queryParameters['sessionId'];
    final idx = int.tryParse(req.uri.queryParameters['index'] ?? '');
    final s = sid == null ? null : _sessions[sid];
    if (s == null ||
        idx == null ||
        idx < 0 ||
        idx >= s.names.length ||
        s.peerIp != req.connectionInfo?.remoteAddress.address ||
        s.connectionToken != req.headers.value('x-lb-connection')) {
      await _json(req, 403, {'error': 'invalid session'});
      return;
    }
    var offset = 0;
    final part = s.partFiles[idx];
    if (part != null && await part.exists()) {
      offset = await part.length();
    } else {
      final key = _resumeKey(s.peerIp, s.names[idx], s.sizes[idx]);
      final cached = _resumableParts[key];
      if (cached != null && await cached.partFile.exists()) {
        offset = await cached.partFile.length();
        s.partFiles[idx] = cached.partFile;
      }
    }
    String? prefixHash;
    if (offset > 0 && req.uri.queryParameters['verify'] == '1' && !s.uploading.contains(idx)) {
      final hash = _Sha256Collector();
      await for (final chunk in s.partFiles[idx]!.openRead(0, offset)) {
        hash.add(chunk);
      }
      prefixHash = hash.closeAndHex();
    }
    await _json(req, 200, {
      'prefixSha256': ?prefixHash,
      'offset': offset,
      'total': s.sizes[idx],
      'completed': s.completed.contains(idx),
    });
  }

  Future<void> _onUploadCancel(HttpRequest req) async {
    final sid = req.uri.queryParameters['sessionId'];
    final idx = int.tryParse(req.uri.queryParameters['index'] ?? '');
    final s = sid == null ? null : _sessions[sid];
    if (s == null ||
        idx == null ||
        idx < 0 ||
        idx >= s.names.length ||
        s.peerIp != req.connectionInfo?.remoteAddress.address ||
        s.connectionToken != req.headers.value('x-lb-connection')) {
      await _json(req, 403, {'error': 'invalid session'});
      return;
    }
    final key = _resumeKey(s.peerIp, s.names[idx], s.sizes[idx]);
    final cached = _resumableParts.remove(key);
    final part = s.partFiles.remove(idx) ?? cached?.partFile;
    if (part != null) {
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {}
    }
    await _json(req, 200, {'ok': true});
  }

  Future<void> _onUpload(HttpRequest req, {bool isTls = false}) async {
    final sid = req.uri.queryParameters['sessionId'];
    final idx = int.tryParse(req.uri.queryParameters['index'] ?? '');
    final s = sid == null ? null : _sessions[sid];
    if (s == null || idx == null || idx < 0 || idx >= s.names.length ||
        s.peerIp != req.connectionInfo?.remoteAddress.address ||
        s.connectionToken != req.headers.value('x-lb-connection') ||
        (s.uploading.isEmpty && DateTime.now().isAfter(s.expires))) {
      await _json(req, 403, {'error': 'invalid session'});
      return;
    }
    if (cfg.blocksName(s.names[idx])) {
      _logSecurity(SecurityEvent.extension);
      await _json(req, 403, {'error': 'extension_blocked'});
      return;
    }
    if (s.completed.contains(idx) || !s.uploading.add(idx)) {
      await _json(req, 409, {'error': 'file index already used'});
      return;
    }
    final resumable = req.headers.value('x-lb-resumable') == '1';
    final requestedOffset =
        resumable ? (int.tryParse(req.headers.value('x-lb-offset') ?? '0') ?? 0) : 0;
    final resumeKey = _resumeKey(s.peerIp, s.names[idx], s.sizes[idx]);
    File? target;
    File? tempFile;
    RandomAccessFile? sink;
    final total = s.sizes[idx];
    var got = requestedOffset;
    var hash = 0x811C9DC5;
    final expectedHashHeader = req.headers.value('x-lb-fnv32');
    final expectedSha256Header = req.headers.value('x-lb-sha256');
    final sha256Sink =
        requestedOffset == 0 && expectedSha256Header != null && expectedSha256Header.isNotEmpty
            ? _Sha256Collector()
            : null;
    final sw = Stopwatch()..start();
    var rxCancelled = false;
    var integrityFailed = false;
    final scanAtStart = cfg.scanEnabled;
    String? scannedBy;
    final activeTransfer = _registerTransfer(
      fileName: s.names[idx],
      peerName: s.from,
      direction: TransferDirection.receive,
      totalBytes: total,
      encrypted: isTls,
      fileIndex: idx + 1,
      totalFiles: s.names.length,
      resumedFromBytes: requestedOffset,
      onCancel: () => rxCancelled = true,
    );
    try {
      var dir = Directory(await (await _saveDir()).resolveSymbolicLinks());
      if (cfg.groupBySender) {
        final group = Directory(p.join(dir.path, _safeName(s.from)));
        await group.create(recursive: true);
        final resolved = await group.resolveSymbolicLinks();
        if (!p.isWithin(dir.path, resolved)) {
          throw const FileSystemException('Invalid receive directory');
        }
        dir = Directory(resolved);
      }
      target = await _reserveUploadPath(dir, s.names[idx]);
      final existingPart = s.partFiles[idx] ?? _resumableParts[resumeKey]?.partFile;
      if (Platform.isLinux && existingPart != null &&
          (await FileSystemEntity.type(existingPart.path,followLinks:false)!=FileSystemEntityType.file ||
           p.dirname(await existingPart.resolveSymbolicLinks())!=dir.path)) {
        throw const FileSystemException('Invalid partial file');
      }
      if (resumable && requestedOffset > 0) {
        if (existingPart == null || !await existingPart.exists()) {
          s.uploading.remove(idx);
          await _json(req, 409, {'error': 'partial file missing', 'offset': 0});
          return;
        }
        final actualLen = await existingPart.length();
        if (actualLen != requestedOffset || requestedOffset > total) {
          s.uploading.remove(idx);
          await _json(req, 409, {'error': 'offset mismatch', 'offset': actualLen});
          return;
        }
        tempFile = existingPart;
        sink = await tempFile.open(mode: FileMode.writeOnlyAppend);
      } else {
        tempFile = existingPart ?? File(p.join(dir.path, '.localbridge-$sid-$idx.lbpart'));
        if (Platform.isLinux && existingPart == null) {
          await tempFile.create(exclusive:true);
        }
        sink = await tempFile.open(mode: FileMode.write);
        got = 0;
      }
      if (resumable) {
        s.partFiles[idx] = tempFile;
        _resumableParts[resumeKey] = _ResumablePartial(tempFile, total);
        unawaited(_partialStore?.put(resumeKey, tempFile, total));
      }
      await for (final chunk in req.timeout(const Duration(seconds: 30))) {
        if (rxCancelled || !online || _disposed) {
          throw const FileSystemException('Transfer cancelled');
        }
        got += chunk.length;
        throughput.recordRx(chunk.length);
        activeTransfer.updateProgress(got);
        if (total >= 0 && got > total) {
          integrityFailed = true;
          throw FileSystemException(cfg.tr('stageIntegrityFailed'), target.path);
        }
        if (requestedOffset == 0 && expectedHashHeader != null) {
          hash = _fnv1aUpdate(hash, chunk);
        }
        sha256Sink?.add(chunk);
        await sink.writeFrom(chunk);
        if (sw.elapsedMilliseconds > 100) {
          sw.reset();
          progress = total > 0 ? (got / total).clamp(0.0, 1.0) : null;
          _setStatus('Receiving from ${s.from}: ${p.basename(target.path)}');
          _notify();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (got < total && resumable && !rxCancelled && online && !_disposed) {
        _resumableParts[resumeKey] = _ResumablePartial(tempFile, total);
        unawaited(_partialStore?.put(resumeKey, tempFile, total));
        s.partFiles[idx] = tempFile;
        progress = null;
        _setStatus(
          'Paused receive (${(total > 0 ? got * 100 ~/ total : 0)}%): ${p.basename(target.path)}',
        );
        _notify();
        try {
          await _json(req, 206, {'ok': false, 'resumable': true, 'offset': got});
        } catch (_) {}
        return;
      }

      if (got != total) {
        integrityFailed = true;
        throw FileSystemException(cfg.tr('stageIntegrityFailed'), target.path);
      }
      if (expectedSha256Header != null && expectedSha256Header.isNotEmpty) {
        String actualSha;
        if (sha256Sink != null) {
          actualSha = sha256Sink.closeAndHex();
        } else {
          final fullSha = _Sha256Collector();
          await for (final c in tempFile.openRead()) {
            fullSha.add(c);
          }
          actualSha = fullSha.closeAndHex();
        }
        if (!constantTimeEquals(actualSha, expectedSha256Header.trim().toLowerCase())) {
          integrityFailed = true;
          throw FileSystemException(cfg.tr('stageIntegrityFailed'), target.path);
        }
      }
      if (expectedHashHeader != null && expectedHashHeader.isNotEmpty) {
        int finalHash = hash;
        if (requestedOffset > 0) {
          finalHash = 0x811C9DC5;
          await for (final c in tempFile.openRead()) {
            finalHash = _fnv1aUpdate(finalHash, c);
          }
        }
        final actualHex = finalHash.toRadixString(16).padLeft(8, '0');
        if (actualHex.toLowerCase() != expectedHashHeader.trim().toLowerCase()) {
          integrityFailed = true;
          throw FileSystemException(cfg.tr('stageIntegrityFailed'), target.path);
        }
      }

      if (rxCancelled || !online || _disposed || !identical(_sessions[sid], s)) {
        throw const FileSystemException('Transfer cancelled');
      }
      if (scanAtStart || cfg.scanEnabled) {
        _setStatus(cfg.language==AppLang.turkish ? '$scannerName tarıyor…' : 'Scanning with $scannerName…');
        _notify();
        ScanResult verdict;
        try {
          verdict = await scanFile(tempFile);
        } catch (_) {
          verdict = ScanResult.unavailable;
        }
        if(verdict!=ScanResult.clean){
          integrityFailed=true;
          _logSecurity(verdict==ScanResult.rejected?SecurityEvent.scanDenied:SecurityEvent.scanFailed);
          throw FileSystemException(cfg.language==AppLang.turkish
              ? '$scannerName onayı alınamadı. Dosya reddedildi.'
              : '$scannerName scan did not clear the file. Transfer rejected.');
        }
        if(rxCancelled || !online || _disposed || !identical(_sessions[sid],s)){
          throw const FileSystemException('Transfer cancelled');
        }
        scannedBy = scannerName;
        _logSecurity(SecurityEvent.scanned);
      }
      await PlatformBridge.replaceFileAtomically(tempFile, target);
      _resumableParts.remove(resumeKey);
      unawaited(_partialStore?.remove(resumeKey));
      s.partFiles.remove(idx);
      if (Platform.isAndroid && cfg.saveDir.trim().isEmpty) {
        await PlatformBridge.exportToAndroidDownloads(
          sourcePath: target.path,
          fileName: p.basename(target.path),
        );
      }
      s.completed.add(idx);
    } catch (e) {
      try {
        await sink?.flush();
      } catch (_) {}
      try {
        await sink?.close();
      } catch (_) {}
      final isDiskFull = _isDiskFullError(e);
      final keepPartial = resumable &&
          !rxCancelled &&
          !integrityFailed &&
          !isDiskFull &&
          tempFile != null &&
          got > 0 &&
          got < total;
      if (keepPartial) {
        _resumableParts[resumeKey] = _ResumablePartial(tempFile, total);
        unawaited(_partialStore?.put(resumeKey, tempFile, total));
        s.partFiles[idx] = tempFile;
        progress = null;
        _setStatus('Transfer paused at ${fmtSize(got)} / ${fmtSize(total)} — ready to resume');
        _notify();
        try {
          await _json(req, 206, {'ok': false, 'resumable': true, 'offset': got});
        } catch (_) {}
        return;
      }
      _resumableParts.remove(resumeKey);
      unawaited(_partialStore?.remove(resumeKey));
      s.partFiles.remove(idx);
      try {
        if (tempFile != null && await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      progress = null;
      final errMsg = rxCancelled
          ? cfg.tr('stageTransferCancelled')
          : isDiskFull
              ? cfg.tr('stageInsufficientStorage')
              : e is FileSystemException
                  ? (e.message.isNotEmpty ? e.message : cfg.tr('stageDiskError'))
                  : '${cfg.tr('stageTransferFailed')} ($e)';
      _setStatus(errMsg, StatusKind.error);
      _addHistory(
        HistoryItem(
          s.names[idx],
          got,
          false,
          s.from,
          DateTime.now(),
          null,
          status: rxCancelled ? 'cancelled' : 'failed',
          errorDetail: errMsg,
        ),
      );
      _notify();
      try {
        await _json(req, isDiskFull ? 507 : 400, {'ok': false, 'error': errMsg});
      } catch (_) {}
      return;
    } finally {
      _finishTransfer(activeTransfer);
      if (target != null) _reservedPaths.remove(_pathKey(target.path));
      s.uploading.remove(idx);
      s.expires = DateTime.now().add(const Duration(minutes: 15));
    }
    final allDone = s.completed.length == s.names.length;
    if (allDone) _sessions.remove(sid);
    progress = null;
    final savedPath = cfg.tr('stageSavedTo').replaceAll('{path}', target.path);
    final savedMsg = scannedBy == null
        ? savedPath
        : '$scannedBy ✓ · $savedPath';
    _setStatus(savedMsg, StatusKind.success);
    _buzz();
    _addHistory(
      HistoryItem(
        p.basename(target.path),
        got,
        false,
        s.from,
        DateTime.now(),
        target.path,
        scannedBy: scannedBy,
        status: 'completed',
      ),
    );
    _incomingNotice(
      cfg.tr('incomingFile').replaceAll('{name}', s.from),
      '${p.basename(target.path)}\n$savedMsg',
    );
    _notify();
    if (cfg.keepHistory && !_disposed) {
      final now = DateTime.now();
      final record = TransferFileRecord(id: '$sid-$idx', name: p.basename(target.path),
        localPath: target.path, totalBytes: total, transferredBytes: got, resumedFromBytes: requestedOffset,
        sha256Hex: expectedSha256Header, digestConfirmed: expectedSha256Header?.isNotEmpty == true,
        status: TransferLifecycleState.completed);
      transferQueue.addJob(TransferJob(id:'received-$sid-$idx', direction:TransferDirection.receive,
        peerAlias:s.from, peerIp:s.peerIp, peerPort:0, encrypted:isTls, files:[record],
        startedAt:activeTransfer.startedAt, updatedAt:now, completedAt:now, state:TransferLifecycleState.completed));
    }
    await _json(req, 200, {'ok': true, 'size': got, 'resumedFrom': requestedOffset,
      if (expectedSha256Header?.isNotEmpty == true) 'verifiedSha256': expectedSha256Header!.trim().toLowerCase(),
    });
    if (allDone && cfg.openAfterReceive) _revealFile(target);
  }

  void _recordEndedShare(String token, String reason) {
    _endedShareReasons[token] = reason;
    while (_endedShareReasons.length > 24) {
      _endedShareReasons.remove(_endedShareReasons.keys.first);
    }
  }

  /// Backward-compatible quick launcher for PlatformFile link/QR shares.
  Future<void> startShare(List<PlatformFile> files) async {
    if (!online) return;
    try {
      List<PlatformFile> filteredFiles = files;
      if (cfg.allowedExtensionFilter.trim().isNotEmpty) {
        final allowed = cfg.allowedExtensionFilter
            .toLowerCase()
            .split(',')
            .map((e) => e.trim().replaceAll('.', ''))
            .where((e) => e.isNotEmpty)
            .toSet();
        filteredFiles = files.where((f) {
          final ext = p.extension(f.name).toLowerCase().replaceAll('.', '');
          return allowed.contains(ext);
        }).toList();
      }

      if (filteredFiles.isEmpty) {
        _setStatus('No files matched extension filter', StatusKind.error);
        _notify();
        return;
      }

      final items = <QrShareItem>[];
      for (var i = 0; i < filteredFiles.length; i++) {
        final f = filteredFiles[i];
        final n = f.lengthSync() ?? await f.length();
        if (n == null) throw 'Could not read file size: ${f.name}';
        final lp = (f.path != null && f.path!.isNotEmpty) ? f.path : null;
        items.add(
          QrShareItem(
            id: '$i',
            name: f.name,
            relativePath: f.name,
            size: n,
            localPath: lp,
            platformFile: f,
          ),
        );
      }

      final pin = cfg.sharePin.trim();
      final mode = pin.isNotEmpty
          ? (cfg.askShare ? QrShareMode.private : QrShareMode.secure)
          : QrShareMode.quick;
      await startQrShare(
        items: items,
        mode: mode,
        pin: pin.isEmpty ? null : pin,
        requireApproval: cfg.askShare,
        expireMinutes: cfg.shareMinutes,
        maxDownloads: cfg.oneTimeDownload ? 1 : cfg.maxDownloads,
      );
    } catch (e) {
      _setStatus('Error: $e', StatusKind.error);
      _notify();
    }
  }

  /// Starts a Native v3.1.0 QR Share session with 128-bit CSPRNG token and zero-copy local serving.
  Future<void> startQrShare({
    required List<QrShareItem> items,
    required QrShareMode mode,
    String? pin,
    required bool requireApproval,
    int expireMinutes = 0,
    int maxDownloads = 0,
    bool hasExplicitLimit = true,
  }) async {
    if (!online || items.isEmpty) return;
    final filtered = [
      for (final item in items)
        if (_passesExtensionFilter(item.name)) item,
    ];
    if (filtered.isEmpty) {
      _setStatus('No files matched extension filter', StatusKind.error);
      _notify();
      return;
    }
    if (share case final previous?) {
      _recordEndedShare(previous.token, 'ended');
      for (final req in previous.pendingApprovals) {
        if (!req.decision.isCompleted) req.decision.complete(false);
      }
      _closeShareSseClients();
    }
    final cleanPin = (pin ?? '').trim();
    final token = generateSecureToken(32);
    final expiresAt = expireMinutes > 0
        ? DateTime.now().add(Duration(minutes: expireMinutes))
        : null;
    final effectiveMode = ShareSession.computeMode(
      cleanPin.isEmpty ? null : cleanPin,
      requireApproval,
    );
    share = ShareSession.native(
      token: token,
      items: filtered,
      mode: effectiveMode,
      pin: cleanPin.isEmpty ? null : cleanPin,
      requireApproval: requireApproval,
      expiresAt: expiresAt,
      maxDownloads: maxDownloads.clamp(0, 1000),
      hasExplicitLimit: hasExplicitLimit,
    );
    _shareTimer?.cancel();
    if (expireMinutes > 0) {
      _shareTimer = Timer(Duration(minutes: expireMinutes), () {
        stopShare(reason: 'expired');
      });
    }
    final ips = await _localIps();
    myIps
      ..clear()
      ..addAll(ips);
    if (selectedShareIp == null || !myIps.contains(selectedShareIp)) {
      selectedShareIp = myIps.isEmpty ? null : myIps.first;
    }
    _syncAndroidForegroundService();
    _notify();
  }

  Future<int> addItemsToActiveShare(List<QrShareItem> newItems) async {
    final s = share;
    if (s == null || newItems.isEmpty) return 0;
    var added = 0;
    for (final item in newItems) {
      if (!_passesExtensionFilter(item.name)) continue;
      final dup = s.items.any((existing) =>
          (existing.localPath != null &&
              item.localPath != null &&
              existing.localPath == item.localPath) ||
          (existing.localPath == null &&
              item.localPath == null &&
              existing.name == item.name &&
              existing.size == item.size));
      if (!dup) {
        s.items.add(item);
        added++;
      }
    }
    if (added > 0) {
      _broadcastShareSseEvent('files');
      _notify();
    }
    return added;
  }

  Future<int> collectFolderItems(String dirPath, List<QrShareItem> out) async {
    final dir = Directory(dirPath);
    if (!await dir.exists()) return 0;
    final parentRoot = p.dirname(dirPath);
    var added = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (added >= 400) break;
        if (entity is File) {
          final item = await QrShareItem.fromLocalFile(entity, baseRoot: parentRoot);
          if (item != null) {
            out.add(item);
            added++;
          }
        }
      }
    } catch (_) {}
    return added;
  }

  void removeItemFromActiveShare(String itemId) {
    final s = share;
    if (s == null) return;
    s.items.removeWhere((e) => e.id == itemId);
    if (s.items.isEmpty) {
      stopShare(reason: 'ended');
      return;
    }
    _broadcastShareSseEvent('files');
    _notify();
  }

  /// Regenerates the QR session token immediately, invalidating the old link & all cookies.
  void regenerateShareToken() {
    final s = share;
    if (s == null) return;
    _recordEndedShare(s.token, 'ended');
    for (final req in s.pendingApprovals) {
      if (!req.decision.isCompleted) req.decision.complete(false);
    }
    s.pendingApprovals.clear();
    s.allowed.clear();
    s.receivers.clear();
    s.revokedIps.clear();
    s.pinFails.clear();
    s.rangeBytesServed.clear();
    s.previewQuotaCounted.clear();
    _closeShareSseClients();
    s.token = generateSecureToken(32);
    _setStatus(cfg.tr('qrInvalidatedNotice'), StatusKind.info);
    _notify();
  }

  void updateActiveShareSecurity({
    String? pin,
    bool? clearPin,
    bool? requireApproval,
    int? maxDownloads,
    int? expireMinutes,
  }) {
    final s = share;
    if (s == null) return;
    var tightened = false;
    if (clearPin == true) {
      s.pin = null;
    } else if (pin != null) {
      final clean = pin.trim();
      final nextPin = clean.isEmpty ? null : clean;
      if (nextPin != null && nextPin != s.pin) tightened = true;
      s.pin = nextPin;
    }
    if (requireApproval != null) {
      if (requireApproval && !s.requireApproval) tightened = true;
      s.requireApproval = requireApproval;
    }
    if (tightened) {
      s.allowed.clear();
      for (final r in s.receivers.values) {
        if (s.pin != null && s.pin!.isNotEmpty) r.pinVerified = false;
        if (s.requireApproval && r.approvalState == ReceiverApprovalState.approved) {
          r.approvalState = ReceiverApprovalState.none;
        }
      }
    }
    if (maxDownloads != null) {
      s.maxDownloads = maxDownloads.clamp(0, 1000);
      s.hasExplicitLimit = true;
      if (s.maxDownloads > 0 && s.downloads >= s.maxDownloads) {
        stopShare(reason: 'limit_reached');
        return;
      }
    }
    if (expireMinutes != null) {
      _shareTimer?.cancel();
      if (expireMinutes <= 0) {
        s.expiresAt = null;
      } else {
        s.expiresAt = DateTime.now().add(Duration(minutes: expireMinutes));
        _shareTimer = Timer(Duration(minutes: expireMinutes), () {
          stopShare(reason: 'expired');
        });
      }
    }
    s.mode = ShareSession.computeMode(s.pin, s.requireApproval);
    _broadcastShareSseEvent('state');
    _notify();
  }

  void setSelectedShareIp(String ip) {
    if (myIps.contains(ip) && selectedShareIp != ip) {
      selectedShareIp = ip;
      _notify();
    }
  }

  void resolveQrApproval(String approvalId, bool approve) {
    final s = share;
    if (s == null) return;
    final idx = s.pendingApprovals.indexWhere((a) => a.id == approvalId);
    if (idx < 0) return;
    final req = s.pendingApprovals.removeAt(idx);
    final receiver = s.receivers[req.receiverSessionId];
    if (receiver != null) {
      receiver.approvalState = approve
          ? ReceiverApprovalState.approved
          : ReceiverApprovalState.denied;
      if (approve) {
        s.allowed.add(receiver.sessionId);
      } else {
        s.allowed.remove(receiver.sessionId);
      }
    }
    if (!req.decision.isCompleted) {
      req.decision.complete(approve);
    }
    _broadcastShareSseEvent('state');
    _notify();
  }

  void revokeQrReceiver(String receiverSessionId) {
    final s = share;
    if (s == null) return;
    s.allowed.remove(receiverSessionId);
    final receiver = s.receivers[receiverSessionId];
    if (receiver != null) {
      receiver.approvalState = ReceiverApprovalState.revoked;
      receiver.pinVerified = false;
      if (receiver.ip.isNotEmpty) {
        s.revokedIps.add(receiver.ip);
        // Revoke any other sessions originating from the same revoked IP in this share.
        for (final other in s.receivers.values) {
          if (other.ip == receiver.ip) {
            other.approvalState = ReceiverApprovalState.revoked;
            other.pinVerified = false;
            s.allowed.remove(other.sessionId);
          }
        }
      }
    }
    s.pendingApprovals.removeWhere((a) {
      if (a.receiverSessionId == receiverSessionId ||
          (receiver != null && a.receiverIp == receiver.ip)) {
        if (!a.decision.isCompleted) a.decision.complete(false);
        return true;
      }
      return false;
    });
    _broadcastShareSseEvent('state');
    _notify();
  }

  void stopShare({String reason = 'ended'}) {
    _shareTimer?.cancel();
    _shareTimer = null;
    final s = share;
    if (s != null) {
      _recordEndedShare(s.token, reason);
      for (final req in s.pendingApprovals) {
        if (!req.decision.isCompleted) req.decision.complete(false);
      }
      s.pendingApprovals.clear();
    }
    share = null;
    _broadcastShareSseEvent('ended');
    _closeShareSseClients();
    _syncAndroidForegroundService();
    _notify();
  }

  void _applyWebSecurityHeaders(
    HttpResponse res, {
    bool allowSameOriginFrame = false,
  }) {
    res.headers.set('cache-control', 'no-store, no-cache, must-revalidate');
    res.headers.set('referrer-policy', 'no-referrer');
    res.headers.set('x-content-type-options', 'nosniff');
    res.headers.set('x-frame-options', allowSameOriginFrame ? 'SAMEORIGIN' : 'DENY');
    res.headers.set(
      'content-security-policy',
      "default-src 'self'; img-src 'self' data: blob:; media-src 'self' blob:; "
          "frame-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
          "frame-ancestors ${allowSameOriginFrame ? "'self'" : "'none'"}; base-uri 'none'",
    );
  }

  ({int start, int end})? _parseByteRange(String? header, int totalLength) {
    if (header == null || !header.startsWith('bytes=')) return null;
    final spec = header.substring(6).split(',').first.trim();
    final dash = spec.indexOf('-');
    if (dash < 0) return null;
    final startStr = spec.substring(0, dash).trim();
    final endStr = spec.substring(dash + 1).trim();
    if (startStr.isEmpty) {
      // Suffix byte range: bytes=-500
      final suffix = int.tryParse(endStr);
      if (suffix == null || suffix <= 0) return null;
      final start = max(0, totalLength - suffix);
      return (start: start, end: totalLength - 1);
    }
    final start = int.tryParse(startStr);
    if (start == null || start < 0 || start >= totalLength) return null;
    final end = endStr.isEmpty
        ? totalLength - 1
        : (int.tryParse(endStr) ?? -1);
    if (end < start) return null;
    return (start: start, end: min(end, totalLength - 1));
  }

  int _effectiveShareLimit(ShareSession s) {
    if (s.hasExplicitLimit) return s.maxDownloads;
    if (s.maxDownloads > 0) return s.maxDownloads;
    return cfg.oneTimeDownload ? 1 : cfg.maxDownloads;
  }

  bool _isShareIpLockedOut(ShareSession s, String ip) {
    final limit = cfg.pinAttempts;
    return s.pin != null && s.pin!.isNotEmpty && limit > 0 && (s.pinFails[ip] ?? 0) >= limit;
  }

  void _recordSharePinFailure(ShareSession s, String ip) {
    s.pinFails[ip] = (s.pinFails[ip] ?? 0) + 1;
    while (s.pinFails.length > 512) {
      s.pinFails.remove(s.pinFails.keys.first);
    }
  }

  bool _isReceiverAuthorized(
    ShareSession s,
    QrShareReceiver? receiver,
    String? cookieId, {
    String ip = '',
  }) {
    if (cookieId == null || cookieId.isEmpty) return false;
    if (ip.isNotEmpty && (_isShareIpLockedOut(s, ip) || s.revokedIps.contains(ip))) {
      return false;
    }
    if (receiver == null || !s.receivers.containsKey(cookieId)) return false;
    if (receiver.approvalState == ReceiverApprovalState.revoked ||
        receiver.approvalState == ReceiverApprovalState.denied) {
      return false;
    }
    final pinOk = (s.pin == null || s.pin!.isEmpty) || receiver.pinVerified;
    final approvalOk = !s.requireApproval ||
        receiver.approvalState == ReceiverApprovalState.approved;
    if (pinOk && approvalOk) {
      s.allowed.add(cookieId);
      return true;
    }
    s.allowed.remove(cookieId);
    return false;
  }

  Future<void> _serveQrItem({
    required HttpRequest req,
    required ShareSession s,
    required QrShareItem item,
    required String ip,
    required QrShareReceiver? receiver,
    required bool inlinePreview,
  }) async {
    final out = req.response;
    _applyWebSecurityHeaders(
      out,
      allowSameOriginFrame: inlinePreview && item.previewKind == 'pdf',
    );

    if (inlinePreview && !item.canPreviewSafely) {
      await _json(req, 403, {'error': 'preview not permitted for this file type'});
      return;
    }

    final liveLen = await item.resolveLiveSize();
    if (liveLen == null) {
      await _html(
        req,
        410,
        LocalBridgeWebUi.renderStatusPage(
          version: kVersion,
          title: cfg.tr('webFileUnavailableTitle'),
          message: cfg.tr('webFileUnavailableMsg'),
          badgeText: cfg.tr('webBadgeMissing'),
          badgeClass: 'warn',
        ),
      );
      return;
    }

    final limit = _effectiveShareLimit(s);
    if (limit > 0 && s.downloads + s.activeDownloads >= limit) {
      await _html(
        req,
        409,
        LocalBridgeWebUi.renderStatusPage(
          version: kVersion,
          title: cfg.tr('webDownloadLimitTitle'),
          message: cfg.tr('webDownloadLimitMsg'),
          badgeText: cfg.tr('webBadgeLimit'),
          badgeClass: 'warn',
        ),
      );
      return;
    }

    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    int start = 0;
    int end = liveLen > 0 ? liveLen - 1 : 0;
    var isPartial = false;

    if (rangeHeader != null && liveLen > 0) {
      final parsed = _parseByteRange(rangeHeader, liveLen);
      if (parsed == null) {
        out.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        out.headers.set('content-range', 'bytes */$liveLen');
        await out.close();
        return;
      }
      start = parsed.start;
      end = parsed.end;
      isPartial = true;
    }

    final sendLen = liveLen == 0 ? 0 : (end - start + 1);
    final safeDispName = _safeName(item.name);

    out.statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok;
    out.headers.set('accept-ranges', 'bytes');
    out.headers.set('content-type', inlinePreview ? item.safeMimeType : 'application/octet-stream');
    out.headers.contentLength = sendLen;
    if (isPartial) {
      out.headers.set('content-range', 'bytes $start-$end/$liveLen');
    }
    out.headers.set(
      'content-disposition',
      "${inlinePreview ? 'inline' : 'attachment'}; "
      "filename=\"${safeDispName.replaceAll('"', '')}\"; "
      "filename*=UTF-8''${Uri.encodeComponent(item.name)}",
    );

    if (req.method == 'HEAD') {
      await out.close();
      return;
    }

    if (!inlinePreview) s.activeDownloads++;
    var sent = 0;
    final sw = Stopwatch()..start();
    var transferCancelled = false;
    final activeTransfer = !inlinePreview
        ? _registerTransfer(
            fileName: item.name,
            peerName: receiver?.deviceLabel ?? 'Browser ($ip)',
            direction: TransferDirection.qrServe,
            totalBytes: sendLen,
            onCancel: () {
              transferCancelled = true;
            },
          )
        : null;

    try {
      if (liveLen > 0) {
        final stream = isPartial
            ? item.openRangeStream(start, end + 1)
            : item.openRangeStream();
        await out.addStream(
          stream.map((chunk) {
            if (transferCancelled || !online || _disposed || !identical(share, s)) {
              throw const FileSystemException('Share cancelled');
            }
            sent += chunk.length;
            throughput.recordTx(chunk.length);
            activeTransfer?.updateProgress(sent);
            if (!inlinePreview && sw.elapsedMilliseconds > 100) {
              sw.reset();
              progress = sendLen > 0 ? (sent / sendLen).clamp(0.0, 1.0) : null;
              _setStatus('Sending ${item.name} to $ip');
              _notify();
            }
            return chunk;
          }),
        );
      }

      // Quota accounting:
      // 1) Inline preview counts once per (session, item) when a download quota is active
      //    so full-file inline previews cannot bypass oneTimeDownload / maxDownloads.
      if (inlinePreview && limit > 0 && sent == sendLen && sent >= liveLen) {
        final pKey = '${receiver?.sessionId ?? ip}:${item.id}';
        if (s.previewQuotaCounted.add(pKey)) {
          s.downloads++;
          if (receiver != null) receiver.downloadsCount++;
          if (identical(share, s) && s.downloads >= limit) {
            stopShare(reason: 'limit_reached');
          }
        }
      }

      // 2) Attachment download counts on full completion OR once cumulative Range bytes
      //    for this (session, item) reach >= 90% of file length (prevents 0..(len-2) bypass).
      if (!inlinePreview && sent == sendLen) {
        final rKey = '${receiver?.sessionId ?? ip}:${item.id}';
        var countAsCompleted = !isPartial || end == liveLen - 1;
        if (!countAsCompleted && isPartial && liveLen > 0) {
          final acc = (s.rangeBytesServed[rKey] ?? 0) + sent;
          s.rangeBytesServed[rKey] = acc;
          if (acc >= (liveLen * 9) ~/ 10) {
            countAsCompleted = true;
            s.rangeBytesServed.remove(rKey);
          }
        } else if (countAsCompleted) {
          s.rangeBytesServed.remove(rKey);
        }
        if (countAsCompleted) {
          s.downloads++;
          if (receiver != null) receiver.downloadsCount++;
          progress = null;
          _setStatus('${item.name} downloaded by $ip', StatusKind.success);
          _addHistory(
            HistoryItem(
              item.name,
              liveLen,
              true,
              receiver != null ? '${receiver.deviceLabel} ($ip)' : 'Browser ($ip)',
              DateTime.now(),
              item.localPath,
              status: 'completed',
            ),
          );
          if (identical(share, s) && limit > 0 && s.downloads >= limit) {
            stopShare(reason: 'limit_reached');
          }
        }
      }
      await out.close();
    } catch (e) {
      progress = null;
      if (!inlinePreview) {
        _setStatus(
          transferCancelled
              ? cfg.tr('stageTransferCancelled')
              : 'Download interrupted: ${item.name}',
          StatusKind.error,
        );
      }
      try {
        await out.close();
      } catch (_) {}
    } finally {
      if (!inlinePreview) s.activeDownloads = max(0, s.activeDownloads - 1);
      if (activeTransfer != null) _finishTransfer(activeTransfer);
    }
    _notify();
  }

  Future<void> _onShare(HttpRequest req, List<String> segs) async {
    final response = req.response;
    _applyWebSecurityHeaders(response);
    final reqToken = segs.length >= 2 ? segs[1] : '';
    final s = share;

    if (s == null || reqToken != s.token || s.isExpired) {
      if (s != null && s.isExpired) {
        stopShare(reason: 'expired');
      }
      final reason = _endedShareReasons[reqToken] ?? 'ended';
      final isApi = segs.length >= 3 && segs[2] == 'api';
      if (isApi) {
        await _json(req, 410, {'status': reason, 'error': 'share ended'});
        return;
      }
      await _html(
        req,
        404,
        LocalBridgeWebUi.renderStatusPage(
          version: kVersion,
          title: reason == 'expired'
              ? cfg.tr('webShareExpiredTitle')
              : reason == 'limit_reached'
                  ? cfg.tr('webDownloadLimitTitle')
                  : cfg.tr('webShareEndedTitle'),
          message: reason == 'expired'
              ? cfg.tr('webShareExpiredMsg')
              : reason == 'limit_reached'
                  ? cfg.tr('webDownloadLimitMsg')
                  : cfg.tr('webShareEndedMsg'),
          badgeText: cfg.tr('webBadgeInactive'),
          badgeClass: 'warn',
        ),
      );
      return;
    }

    final ip = req.connectionInfo?.remoteAddress.address ?? '';
    final cookieName = 'lb_share_${s.token}';
    var browserId = req.cookies
        .where((cookie) => cookie.name == cookieName)
        .map((cookie) => cookie.value)
        .firstOrNull;
    // Defend against session fixation: ignore any client-supplied cookie value
    // that was not minted & registered by this server.
    if (browserId != null && !s.receivers.containsKey(browserId)) {
      browserId = null;
    }

    QrShareReceiver ensureReceiver() {
      if (browserId != null && s.receivers.containsKey(browserId!)) {
        final existing = s.receivers[browserId!]!;
        existing.lastSeenAt = DateTime.now();
        if (s.revokedIps.contains(ip)) {
          existing.approvalState = ReceiverApprovalState.revoked;
          existing.pinVerified = false;
          s.allowed.remove(existing.sessionId);
        }
        return existing;
      }

      // Mint a fresh 128-bit server-controlled session ID.
      browserId = generateSecureToken(32);
      response.cookies.add(
        Cookie(cookieName, browserId!)
          ..httpOnly = true
          ..sameSite = SameSite.strict
          ..path = '/s/${s.token}',
      );

      // Bounded LRU eviction at 256 receivers so unauthenticated flooders cannot
      // lock out legitimate peers or create untracked ghost sessions in `s.allowed`.
      if (s.receivers.length >= 256) {
        String? evictKey;
        DateTime? oldest;
        for (final entry in s.receivers.entries) {
          final isUnauth = entry.value.approvalState != ReceiverApprovalState.approved;
          if (isUnauth && (oldest == null || entry.value.lastSeenAt.isBefore(oldest))) {
            oldest = entry.value.lastSeenAt;
            evictKey = entry.key;
          }
        }
        evictKey ??= s.receivers.entries
            .reduce((a, b) => a.value.lastSeenAt.isBefore(b.value.lastSeenAt) ? a : b)
            .key;
        s.receivers.remove(evictKey);
        s.allowed.remove(evictKey);
      }

      final isIpRevoked = ip.isNotEmpty && s.revokedIps.contains(ip);
      final created = QrShareReceiver(
        sessionId: browserId!,
        ip: ip,
        deviceLabel: QrShareReceiver.parseDeviceLabel(
          req.headers.value(HttpHeaders.userAgentHeader),
        ),
        connectedAt: DateTime.now(),
        pinVerified: !isIpRevoked && (s.pin == null || s.pin!.isEmpty),
        approvalState: isIpRevoked
            ? ReceiverApprovalState.revoked
            : (s.requireApproval
                ? ReceiverApprovalState.none
                : ReceiverApprovalState.approved),
      );
      s.receivers[browserId!] = created;
      if (!isIpRevoked && created.pinVerified && !s.requireApproval) {
        s.allowed.add(browserId!);
      }
      _notify();
      return created;
    }

    final existingReceiver = browserId == null ? null : s.receivers[browserId!];
    if (existingReceiver != null) {
      existingReceiver.lastSeenAt = DateTime.now();
    }

    // ---- JSON API & SSE routes for LocalBridge Web SPA ----
    if (segs.length >= 4 && segs[2] == 'api') {
      final action = segs[3];
      final limit = cfg.pinAttempts;
      final fails = s.pinFails[ip] ?? 0;
      final lockedOut = _isShareIpLockedOut(s, ip);

      if (req.method == 'GET' && action == 'events') {
        ensureReceiver();
        if (_shareSseClients.length >= 64) {
          await _json(req, 503, {'error': 'too many event streams'});
          return;
        }
        response.statusCode = HttpStatus.ok;
        response.headers.set('content-type', 'text/event-stream; charset=utf-8');
        response.headers.set('cache-control', 'no-cache, no-transform');
        response.headers.set('connection', 'keep-alive');
        response.bufferOutput = false;
        _shareSseClients.add(response);
        response.write('event: connected\ndata: ok\n\n');
        await response.flush();
        unawaited(response.done.whenComplete(() => _shareSseClients.remove(response)));
        return;
      }

      if (req.method == 'GET' && action == 'state') {
        final receiver = ensureReceiver();
        final revoked = receiver.approvalState == ReceiverApprovalState.revoked ||
            s.revokedIps.contains(ip);
        final auth = !lockedOut && !revoked && _isReceiverAuthorized(s, receiver, browserId, ip: ip);
        final needsPin = !revoked && s.pin != null && s.pin!.isNotEmpty && !receiver.pinVerified;
        final needsApproval =
            !revoked && !needsPin && s.requireApproval && receiver.approvalState != ReceiverApprovalState.approved;
        await _json(req, 200, {
          'status': 'active',
          'ownerAlias': alias,
          'mode': s.mode.name,
          'needsPin': needsPin,
          'needsApproval': needsApproval,
          'approvalState': revoked ? 'revoked' : receiver.approvalState.name,
          'authorized': auth,
          'lockedOut': lockedOut,
          'revoked': revoked,
          'remainingAttempts': (s.pin != null && limit > 0) ? max(0, limit - fails) : null,
          'message': auth ? cfg.shareMessage.trim() : '',
          'expiresAt': s.expiresAt?.millisecondsSinceEpoch,
        });
        return;
      }

      if (req.method == 'POST' && action == 'verify-pin') {
        final receiver = ensureReceiver();
        if (lockedOut) {
          await _json(req, 429, {'ok': false, 'error': 'Too many wrong PIN attempts.'});
          return;
        }
        if (receiver.approvalState == ReceiverApprovalState.revoked ||
            s.revokedIps.contains(ip)) {
          await _json(req, 403, {'ok': false, 'error': 'Access has been revoked.'});
          return;
        }
        final rawBody = await _readBody(req, limit: 1024);
        String given = '';
        try {
          final parsed = jsonDecode(rawBody);
          if (parsed is Map && parsed['pin'] is String) {
            given = (parsed['pin'] as String).trim();
          }
        } catch (_) {
          given = (Uri.splitQueryString(rawBody)['pin'] ?? '').trim();
        }
        final expected = s.pin ?? '';
        if (expected.isNotEmpty && !constantTimeEquals(given, expected)) {
          _recordSharePinFailure(s, ip);
          final nextFails = s.pinFails[ip] ?? 1;
          final rem = limit > 0 ? max(0, limit - nextFails) : null;
          _notify();
          await _json(req, (limit > 0 && nextFails >= limit) ? 429 : 401, {
            'ok': false,
            'error': cfg.tr('webWrongPinMsg'),
            'remainingAttempts': rem,
          });
          return;
        }
        receiver.pinVerified = true;
        if (!s.requireApproval) {
          receiver.approvalState = ReceiverApprovalState.approved;
          s.allowed.add(receiver.sessionId);
        }
        _notify();
        await _json(req, 200, {'ok': true});
        return;
      }

      if (req.method == 'POST' && action == 'request-access') {
        final receiver = ensureReceiver();
        if (lockedOut ||
            receiver.approvalState == ReceiverApprovalState.revoked ||
            s.revokedIps.contains(ip)) {
          await _json(req, 403, {'ok': false, 'error': 'access denied'});
          return;
        }
        if (s.pin != null && s.pin!.isNotEmpty && !receiver.pinVerified) {
          await _json(req, 401, {'ok': false, 'error': 'pin required'});
          return;
        }
        if (!s.requireApproval) {
          receiver.approvalState = ReceiverApprovalState.approved;
          s.allowed.add(receiver.sessionId);
          _notify();
          await _json(req, 200, {'ok': true, 'approvalState': 'approved'});
          return;
        }
        if (receiver.approvalState != ReceiverApprovalState.pending &&
            receiver.approvalState != ReceiverApprovalState.approved) {
          if (s.pendingApprovals.length >= 32) {
            await _json(req, 429, {'ok': false, 'error': 'too many pending approval requests'});
            return;
          }
          receiver.approvalState = ReceiverApprovalState.pending;
          final approval = QrPendingApproval(
            id: generateSecureToken(12),
            receiverSessionId: receiver.sessionId,
            receiverIp: ip,
            receiverDevice: receiver.deviceLabel,
            summary: '${s.items.length} file${s.items.length == 1 ? '' : 's'}',
          );
          s.pendingApprovals.add(approval);
          _buzz();
          _incomingNotice(
            '${receiver.deviceLabel} ($ip)',
            cfg.tr('qrPendingApprovals'),
          );
          _notify();
        }
        await _json(req, 200, {'ok': true, 'approvalState': receiver.approvalState.name});
        return;
      }

      if (req.method == 'GET' && action == 'files') {
        if (!_isReceiverAuthorized(s, existingReceiver, browserId, ip: ip)) {
          await _json(req, 403, {'error': 'unauthorized'});
          return;
        }
        final list = <Map<String, dynamic>>[];
        for (final item in s.items) {
          final liveSize = await item.resolveLiveSize();
          if (liveSize == null) continue;
          list.add({
            'id': item.id,
            'name': item.name,
            'relativePath': item.relativePath,
            'folder': item.folderPath,
            'size': liveSize,
            'ext': item.extension,
            'previewKind': item.previewKind,
          });
        }
        await _json(req, 200, {'files': list});
        return;
      }

      await _json(req, 404, {'error': 'unknown endpoint'});
      return;
    }

    // ---- File Download (/s/<token>/f/<idOrIndex>) ----
    if ((req.method == 'GET' || req.method == 'HEAD') &&
        segs.length == 4 &&
        segs[2] == 'f') {
      final authorized = _isReceiverAuthorized(s, existingReceiver, browserId, ip: ip);
      final item = s.findItem(segs[3]);
      if (!authorized || item == null) {
        await response.redirect(Uri(path: '/s/${s.token}'));
        return;
      }
      await _serveQrItem(
        req: req,
        s: s,
        item: item,
        ip: ip,
        receiver: existingReceiver,
        inlinePreview: false,
      );
      return;
    }

    // ---- Safe Inline Preview (/s/<token>/preview/<idOrIndex>) ----
    if ((req.method == 'GET' || req.method == 'HEAD') &&
        segs.length == 4 &&
        segs[2] == 'preview') {
      if (!_isReceiverAuthorized(s, existingReceiver, browserId, ip: ip)) {
        await _json(req, 403, {'error': 'unauthorized'});
        return;
      }
      final item = s.findItem(segs[3]);
      if (item == null) {
        await _json(req, 404, {'error': 'not found'});
        return;
      }
      await _serveQrItem(
        req: req,
        s: s,
        item: item,
        ip: ip,
        receiver: existingReceiver,
        inlinePreview: true,
      );
      return;
    }

    // ---- Streaming Multi-File ZIP/ZIP64 Download (/s/<token>/bundle.zip) ----
    if (req.method == 'GET' && segs.length == 3 && segs[2] == 'bundle.zip') {
      if (!_isReceiverAuthorized(s, existingReceiver, browserId, ip: ip)) {
        await response.redirect(Uri(path: '/s/${s.token}'));
        return;
      }
      final limit = _effectiveShareLimit(s);
      if (limit > 0 && s.downloads + s.activeDownloads >= limit) {
        await _html(
          req,
          409,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: 'Download Limit Reached',
            message: 'This share session reached its maximum allowed downloads.',
            badgeText: 'Limit Reached',
            badgeClass: 'warn',
          ),
        );
        return;
      }
      final idsParam = req.uri.queryParameters['ids'] ?? '';
      final reqIds = idsParam
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet();
      final chosen = reqIds.isEmpty
          ? List<QrShareItem>.of(s.items)
          : [
              for (final item in s.items)
                if (reqIds.contains(item.id)) item,
            ];
      final zipEntries = <ZipStreamEntry>[];
      var expectedTotal = 0;
      for (final item in chosen) {
        final sz = await item.resolveLiveSize();
        if (sz == null) continue;
        expectedTotal += sz;
        zipEntries.add(
          ZipStreamEntry(
            pathInZip: item.relativePath,
            openStream: () => item.openRangeStream(),
            modified: item.initialModified,
          ),
        );
      }
      if (zipEntries.isEmpty) {
        await _json(req, 410, {'error': 'no available files'});
        return;
      }

      s.activeDownloads++;
      response.statusCode = HttpStatus.ok;
      response.headers.set('content-type', 'application/zip');
      response.headers.set(
        'content-disposition',
        'attachment; filename="LocalBridge-${_safeName(alias)}.zip"',
      );
      var streamedBytes = 0;
      var zipCancelled = false;
      final activeTransfer = _registerTransfer(
        fileName: 'LocalBridge-${_safeName(alias)}.zip (${zipEntries.length} files)',
        peerName: existingReceiver?.deviceLabel ?? 'Browser ($ip)',
        direction: TransferDirection.qrServe,
        totalBytes: expectedTotal,
        onCancel: () {
          zipCancelled = true;
        },
      );
      try {
        await response.addStream(
          StreamingZipBuilder.build(
            zipEntries,
            isCancelled: () =>
                zipCancelled || !online || _disposed || !identical(share, s),
            forceZip64: expectedTotal >= 0xFFFFFFFF,
          ).map((chunk) {
            if (zipCancelled || !online || _disposed || !identical(share, s)) {
              throw const FileSystemException('Share ended');
            }
            streamedBytes += chunk.length;
            throughput.recordTx(chunk.length);
            activeTransfer.updateProgress(min(streamedBytes, expectedTotal));
            return chunk;
          }),
        );
        s.downloads++;
        if (existingReceiver != null) existingReceiver.downloadsCount++;
        _addHistory(
          HistoryItem(
            'LocalBridge-${zipEntries.length}-files.zip',
            streamedBytes,
            true,
            existingReceiver != null
                ? '${existingReceiver.deviceLabel} ($ip)'
                : 'Browser ($ip)',
            DateTime.now(),
            null,
            status: 'completed',
          ),
        );
        if (identical(share, s) && limit > 0 && s.downloads >= limit) {
          stopShare(reason: 'limit_reached');
        }
        await response.close();
      } catch (_) {
        try {
          await response.close();
        } catch (_) {}
      } finally {
        s.activeDownloads = max(0, s.activeDownloads - 1);
        _finishTransfer(activeTransfer);
        _notify();
      }
      return;
    }

    // ---- Non-JS Fallback Route (/s/<token>/noscript) ----
    if (req.method == 'GET' && segs.length == 3 && segs[2] == 'noscript') {
      final receiver = ensureReceiver();
      final lockedOut = _isShareIpLockedOut(s, ip);
      if (lockedOut ||
          receiver.approvalState == ReceiverApprovalState.revoked ||
          s.revokedIps.contains(ip)) {
        await _html(
          req,
          lockedOut ? 429 : 403,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: lockedOut ? cfg.tr('webPinLockoutTitle') : cfg.tr('webAccessDeniedTitle'),
            message: lockedOut
                ? cfg.tr('webPinLockoutMsg')
                : cfg.tr('webAccessDeniedPermMsg'),
            badgeText: lockedOut ? cfg.tr('webBadgeLocked') : cfg.tr('webBadgeDenied'),
            badgeClass: 'err',
          ),
        );
        return;
      }
      if (_isReceiverAuthorized(s, receiver, browserId, ip: ip)) {
        await _html(
          req,
          200,
          LocalBridgeWebUi.renderNoScriptFilesPage(
            token: s.token,
            version: kVersion,
            ownerAlias: alias,
            items: s.items,
            message: cfg.shareMessage.trim(),
          ),
        );
      } else {
        await _html(
          req,
          200,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: s.pin != null && s.pin!.isNotEmpty
                ? cfg.tr('webPinVerifyTitle')
                : cfg.tr('webApprovalRequiredTitle'),
            message: s.pin != null && s.pin!.isNotEmpty
                ? cfg.tr('webPinVerifyMsg').replaceAll('{alias}', alias)
                : cfg.tr('webApprovalRequiredMsg').replaceAll('{alias}', alias),
            badgeText: s.pin != null && s.pin!.isNotEmpty
                ? cfg.tr('webBadgePinProtected')
                : cfg.tr('qrModePrivate'),
            pinFormAction: '/s/${s.token}',
          ),
        );
      }
      return;
    }

    // ---- Classic Form POST PIN Verification (non-JS & HTTP client compatible) ----
    if (req.method == 'POST' && segs.length == 2) {
      if (s.revokedIps.contains(ip) ||
          existingReceiver?.approvalState == ReceiverApprovalState.revoked) {
        await _html(
          req,
          403,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: cfg.tr('webAccessRevokedTitle'),
            message: cfg.tr('webAccessRevokedMsg'),
            badgeText: cfg.tr('webBadgeRevoked'),
            badgeClass: 'err',
          ),
        );
        return;
      }
      if (_isShareIpLockedOut(s, ip)) {
        await _html(
          req,
          429,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: cfg.tr('webPinLockoutTitle'),
            message: cfg.tr('webPinLockoutMsg'),
            badgeText: cfg.tr('webBadgeLocked'),
            badgeClass: 'err',
          ),
        );
        return;
      }
      final form = Uri.splitQueryString(await _readBody(req, limit: 1024));
      final given = (form['pin'] ?? '').trim();
      if (s.pin != null && !constantTimeEquals(given, s.pin!)) {
        _recordSharePinFailure(s, ip);
        await _html(
          req,
          401,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: cfg.tr('webPinVerifyTitle'),
            message: cfg.tr('webPinVerifyMsg').replaceAll('{alias}', alias),
            badgeText: cfg.tr('webBadgePinProtected'),
            pinFormAction: '/s/${s.token}',
            wrongPin: true,
          ),
        );
        return;
      }
      final receiver = ensureReceiver();
      receiver.pinVerified = true;
      if (s.requireApproval) {
        if (pending != null) {
          await _html(
            req,
            409,
            LocalBridgeWebUi.renderStatusPage(
              version: kVersion,
              title: cfg.tr('webOwnerBusyTitle'),
              message: cfg.tr('webOwnerBusyMsg'),
              badgeText: cfg.tr('webBadgeBusy'),
              badgeClass: 'warn',
              retryHref: '/s/${s.token}',
            ),
          );
          return;
        }
        final browserFiles = [
          for (final item in s.items) RequestFileItem(item.name, item.size),
        ];
        final r = IncomingRequest('Browser ($ip)', browserFiles, download: true);
        final ok = await _awaitDecision(r);
        if (!ok) {
          receiver.approvalState = ReceiverApprovalState.denied;
          await _html(
            req,
            403,
            LocalBridgeWebUi.renderStatusPage(
              version: kVersion,
              title: cfg.tr('webAccessDeniedTitle'),
              message: cfg.tr('webAccessDeniedMsg'),
              badgeText: cfg.tr('webBadgeDeclined'),
              badgeClass: 'err',
            ),
          );
          return;
        }
      }
      if (!identical(share, s)) {
        await _html(
          req,
          409,
          LocalBridgeWebUi.renderStatusPage(
            version: kVersion,
            title: cfg.tr('webShareUnavailableTitle'),
            message: cfg.tr('webShareUnavailableMsg'),
            badgeText: cfg.tr('unavailable'),
            badgeClass: 'warn',
          ),
        );
        return;
      }
      receiver.approvalState = ReceiverApprovalState.approved;
      s.allowed.add(receiver.sessionId);
      _notify();
      await response.redirect(Uri(path: '/s/${s.token}'), status: 303);
      return;
    }

    // ---- Main Interactive LocalBridge Web SPA Entry (/s/<token>) ----
    ensureReceiver();
    await _html(
      req,
      200,
      LocalBridgeWebUi.renderInteractiveApp(
        token: s.token,
        version: kVersion,
        ownerAlias: alias,
        requiresPin: s.pin != null && s.pin!.isNotEmpty,
        requiresApproval: s.requireApproval,
        langCode: const ['en', 'tr', 'ru', 'de', 'es', 'fr'][cfg.language.index],
        accentHex: cfg.resolvedAccentHex,
      ),
    );
  }

  /// Scan tuning for the "Scan speed" setting. More workers and shorter
  /// timeouts find devices sooner but send more requests at once.
  ({int workers, int connectMs, int sweepSec}) get _tune {
    switch (cfg.scanSpeed) {
      case 2: // turbo: fast sweep every 12s
        return (workers: 48, connectMs: 180, sweepSec: 12);
      case 1: // fast
        return (workers: 32, connectMs: 220, sweepSec: 30);
      default: // balanced: low CPU/RAM footprint
        return (workers: 24, connectMs: 260, sweepSec: 60);
    }
  }

  /// Timer scan: only re-checks known devices, and sweeps the whole network
  /// periodically depending on the scan speed.
  void _autoScan() {
    final sweep = _tune.sweepSec;
    final last = _lastSweep;
    final due = last == null || DateTime.now().difference(last).inSeconds >= sweep;
    scan(full: due, auto: true);
  }

  Future<void> _trimWindowsWorkingSet() async {
    if (!Platform.isWindows || _disposed) return;
    try {
      await const MethodChannel('localbridge/window').invokeMethod<void>('trimMemory');
    } catch (_) {}
  }

  Future<Device?> _probe(HttpClient c, String ip) async {
    final sw = Stopwatch()..start();
    try {
      final r = await c.getUrl(Uri.parse('http://$ip:${cfg.port}/api/info'));
      final resp = await r.close().timeout(const Duration(seconds: 2));
      final text = await SecurityGuards.readBoundedUtf8(resp, timeout: const Duration(seconds: 2));
      final j = jsonDecode(text);
      if (j is! Map) return null;
      if (j['app'] != kAppId && j['app'] != 'localdrop') return null;
      return Device(
        '${j['alias']}',
        ip,
        '${j['platform'] ?? ''}',
        deskId: '${j['deskId'] ?? ''}',
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (_) {
      return null;
    }
  }

  // ---- remote devices & AnyDesk-style Bridge Code (other networks or LAN)

  /// Converts an IPv4 address (e.g. `192.168.1.104`) into a 10-digit AnyDesk-style
  /// Bridge Code formatted in groups (`323 223 5880`).
  static String ipToBridgeCode(String ip) {
    final parts = ip.trim().split('.');
    if (parts.length == 4) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      final d = int.tryParse(parts[3]);
      if (a != null && b != null && c != null && d != null &&
          a >= 0 && a <= 255 && b >= 0 && b <= 255 && c >= 0 && c <= 255 && d >= 0 && d <= 255) {
        final n = ((a << 24) | (b << 16) | (c << 8) | d) & 0xFFFFFFFF;
        final s = n.toString().padLeft(10, '0');
        return '${s.substring(0, 3)} ${s.substring(3, 6)} ${s.substring(6)}';
      }
    }
    return ip;
  }

  String get deskCode {
    if (!online || !serverUp) return '';
    final id = cfg.deskId;
    return '${id.substring(0, 4)}-${id.substring(4)}';
  }

  ({String host, int port})? parseAddress(String raw) {
    var t = raw.trim().replaceAll(RegExp(r'^https?://'), '');
    t = t.split('/').first.split('#').first.split('|').first.trim();
    if (t.isEmpty) return null;

    var host = t;
    var port = cfg.port;
    final i = t.lastIndexOf(':');
    if (i > 0) {
      host = t.substring(0, i).trim();
      port = int.tryParse(t.substring(i + 1)) ?? -1;
    }
    if (port < 1 || port > 65535) return null;

    final compactDigits = host.replaceAll(RegExp(r'[\s\-]'), '');
    if (RegExp(r'^\d{7,10}$').hasMatch(compactDigits)) {
      final n = int.tryParse(compactDigits);
      if (n != null && n > 0 && n <= 0xFFFFFFFF) {
        final a = (n >> 24) & 0xFF;
        final b = (n >> 16) & 0xFF;
        final c = (n >> 8) & 0xFF;
        final d = n & 0xFF;
        return (host: '$a.$b.$c.$d', port: i > 0 ? port : kDefaultPort);
      }
      return null;
    }
    if (!RegExp(r'^[A-Za-z0-9.\-]+$').hasMatch(host)) return null;
    return (host: host, port: port);
  }

  ({int tls, String pin}) _endpoint(String host, int port, [Device? peer]) {
    final saved = cfg.remotes.where((r) => r['host'] == host && _savedPort(r) == port).firstOrNull;
    final known = peer ?? devices['$host:$port'];
    final pin = saved?['fingerprint'] as String? ?? '';
    return (tls: known != null && known.hasTls ? known.tlsPort :
                (saved?['tlsPort'] as int? ?? port + 2),
            pin: pin.isNotEmpty ? pin : known?.certFingerprint ?? '');
  }

  Future<({Device? dev, String err})> _probeRemote(
      String host, int port, String key, {String connectionToken = '', Device? peer}) async {
    final target = _endpoint(host, port, peer);
    if (target.tls < 1 || target.tls > 65535) return (dev:null,err:'unreach');
    String observed = target.pin;
    final c = SecurityGuards.createTlsHttpClient(expectedFingerprint: target.pin,
      onObservedFingerprint: (fp) => observed = fp);
    try {
      final r = await c.getUrl(Uri.https('$host:${target.tls}', '/api/info'));
      r.followRedirects = false;
      if (key.isNotEmpty) r.headers.set('x-lb-key', key);
      if (connectionToken.isNotEmpty) r.headers.set('x-lb-connection', connectionToken);
      final resp = await r.close().timeout(const Duration(seconds: 4));
      final text = await SecurityGuards.readBoundedUtf8(resp, timeout: const Duration(seconds: 3));
      if (resp.statusCode == 403) return (dev: null, err: 'denied');
      final j = jsonDecode(text);
      if (j is! Map || j['app'] != kAppId) return (dev: null, err: 'unreach');
      return (
        dev: Device('${j['alias']}', host, '${j['platform'] ?? ''}',
            port: port, key: key, remote: true, tlsPort: target.tls,
            certFingerprint: observed, deskId: '${j['deskId'] ?? ''}'),
        err: ''
      );
    } catch (_) {
      return (dev: null, err: 'unreach');
    } finally {
      c.close(force: true);
    }
  }

  /// Saves a device on another network. Returns null on success or an error
  /// code: 'bad' (address), 'unreach' (no answer) or 'denied' (wrong key).
  Future<({Device? device, String? error})> connectDesk(String address, [String key = '']) =>
      _connectDesk(address, key, saveDevice: true);

  Future<({Device? device, String? error})> connectChat(Device device) =>
      _connectDesk(addressOf(device), device.key, saveDevice: false);

  Future<({Device? device, String? error})> _connectDesk(
    String address,
    String key, {
    required bool saveDevice,
  }) async {
    address = address.trim();
    final separator = address.indexOf('#');
    if (separator >= 0) {
      key = address.substring(separator + 1);
      address = address.substring(0, separator);
    }
    if (!online || !serverUp) return (device: null, error: 'deskOffline');
    final code = address.toUpperCase().replaceAll(RegExp(r'[\s·-]'), '');
    final isDeskCode = RegExp(r'^[A-Z2-9]{8}$').hasMatch(code);
    if (code == cfg.deskId) return (device: null, error: 'deskOwnCodeError');
    final desk = isDeskCode ? await _findDesk(code) : null;
    final a = desk == null ? parseAddress(address) : (host: desk.host, port: desk.port);
    if (desk == null && isDeskCode) return (device: null, error: 'deskNotFound');
    if (a == null || (a.port == cfg.port &&
        (myIps.contains(a.host) || a.host == '127.0.0.1' || a.host == 'localhost'))) {
      return (device: null, error: 'remoteBadAddr');
    }
    if (!online || !serverUp || _disposed) return (device: null, error: 'deskOffline');
    final generation = _networkGeneration;
    final saved = _endpoint(a.host, a.port);
    final securePort = desk != null && desk.tlsPort > 0 ? desk.tlsPort : saved.tls;
    if (securePort < 1 || securePort > 65535) return (device: null, error: 'remoteBadAddr');
    String fingerprint = saved.pin;
    final c = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 5),
      expectedFingerprint: saved.pin,
      onObservedFingerprint: (fp) => fingerprint = fp,
    );
    try {
      key = key.trim().toUpperCase();
      final random = Random.secure();
      final token = List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
      final req = await c.postUrl(Uri.https('${a.host}:$securePort', '/api/connect'));
      req.followRedirects = false;
      if (key.isNotEmpty) req.headers.set('x-lb-key', key);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'alias': alias, 'port': cfg.port, 'platform': Platform.operatingSystem, 'token': token,
        'deskId': cfg.deskId, if (isDeskCode) 'target': code,
        'tlsPort': tlsPort, 'certFingerprint': certFingerprint,
      }));
      final resp = await req.close().timeout(const Duration(seconds: 150));
      final body = await SecurityGuards.readBoundedUtf8(resp, timeout: const Duration(seconds: 5));
      if (resp.statusCode != 200) {
        return (device: null, error: switch (resp.statusCode) {
          403 => 'deskDeclined',
          404 => 'deskUpdateRequired',
          409 => 'deskBusy',
          _ => 'remoteUnreach',
        });
      }
      final result = jsonDecode(body);
      if (_disposed || !online || generation != _networkGeneration ||
          result is! Map || result['app'] != kAppId ||
          (isDeskCode && result['deskId'] != code)) {
        return (device: null, error: 'remoteUnreach');
      }
      final d = Device('${result['alias'] ?? a.host}', a.host, '${result['platform'] ?? ''}',
          port: a.port, key: key, remote: true, connectionToken: token,
          tlsPort: securePort, certFingerprint: fingerprint,
          deskId: '${result['deskId'] ?? ''}');
      _rememberConnection(d);
      if (result['chatStream'] == true) {
        await _openChatChannel(d, c);
      }
      if (!identical(_connections[token], d)) {
        return (device: null, error: 'remoteUnreach');
      }
      if (saveDevice) {
        cfg.update(() {
          cfg.remotes.removeWhere((r) => r['host'] == a.host && _savedPort(r) == a.port);
          cfg.remotes.add({
            'host': a.host, 'port': a.port, 'tlsPort': securePort, 'fingerprint': fingerprint, 'key': d.key, 'alias': d.alias, 'deskId': d.deskId,
          });
        }, storageDirectory: storageDirectory);
      }
      return (device: d, error: null);
    } catch (_) {
      return (device: null, error: 'remoteUnreach');
    } finally {
      c.close(force: true);
    }
  }

  int _savedPort(Map<String, dynamic> remote) => (remote['port'] as int?) ?? cfg.port;

  void removeRemote(String host, int port) {
    final address = '$host:$port';
    _hiddenDevices.add(address);
    final device = devices[address];
    if (device != null && device.connectionToken.isNotEmpty) {
      final streamed = _chatChannels.containsKey(device.connectionToken);
      _forgetConnection(device);
      if (!streamed) unawaited(_disconnect(device));
    } else {
      devices.remove(address);
    }
    _chatPeers.remove(address);
    _miss.remove(address);
    if (port == cfg.port && _known.remove(host) != null) unawaited(_writeKnown());
    if (cfg.remotes.any((r) => r['host'] == host && _savedPort(r) == port)) {
      cfg.update(() => cfg.remotes.removeWhere((r) => r['host'] == host && _savedPort(r) == port),
          storageDirectory: storageDirectory);
    }
    _notify();
  }

  void removeDevice(Device d) => removeRemote(d.ip, d.port == 0 ? cfg.port : d.port);

  /// Your public IP address (only asked when you tap the button).
  Future<String?> fetchPublicIp() async {
    final c = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 5),
    );
    try {
      final r = await c.getUrl(Uri.parse('https://api.ipify.org'));
      final resp = await r.close().timeout(const Duration(seconds: 6));
      final t = (await SecurityGuards.readBoundedUtf8(resp, maxBytes: 1024, timeout: const Duration(seconds: 5))).trim();
      return RegExp(r'^[0-9a-fA-F:.]{3,45}$').hasMatch(t) ? t : null;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  /// Probes [ips] with a fixed number of workers that each grab the next
  /// address as soon as they finish (no waiting for the slowest one).
  Future<void> _probeAll(HttpClient c, Iterable<String> ips, int workers,
      void Function(Device) onFound) async {
    final it = ips.iterator;
    final generation = _networkGeneration;
    Future<void> worker() async {
      while (online && !_disposed && generation == _networkGeneration && it.moveNext()) {
        final d = await _probe(c, it.current);
        if (d != null) onFound(d);
      }
    }

    final n = max(1, min(workers, ips.length));
    await Future.wait([for (var i = 0; i < n; i++) worker()]);
  }

  /// [full] sweeps the whole network, otherwise only known devices are checked.
  /// [auto] marks timer scans, which tolerate one missed answer before a
  /// device disappears from the list.
  Future<void> scan({bool full = true, bool auto = false}) async {
    if (scanning || !online || _disposed || (auto && _appBackgrounded)) return;
    final generation = _networkGeneration;

    // Fast idle path: on periodic non-full auto ticks, check local interfaces first.
    // If nothing changed and there are no known/connected/remote/chat peers to probe,
    // return silently without flipping `scanning`, allocating HttpClient, or rebuilding UI.
    final mine = await _localIps();
    if (!online || _disposed || generation != _networkGeneration) return;
    final networkChanged = mine.length != myIps.length ||
        !mine.every(myIps.contains);
    if (networkChanged) {
      myIps
        ..clear()
        ..addAll(mine);
      _lastSweep = null;
      if (selectedShareIp == null || !myIps.contains(selectedShareIp)) {
        selectedShareIp = myIps.isEmpty ? null : myIps.first;
      }
      _notify();
      full = true;
    }

    final hasTargetsToRecheck = _connections.isNotEmpty ||
        devices.isNotEmpty ||
        _known.isNotEmpty ||
        cfg.remotes.isNotEmpty ||
        _chatPeers.isNotEmpty;
    if (auto && !full && !hasTargetsToRecheck) {
      return;
    }

    scanning = true;
    if (!auto || full) _notify();
    final t = _tune;
    final patient = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 900)
      ..idleTimeout = const Duration(seconds: 1);
    try {
      final mineSet = mine.toSet();
      final prefixes = <String>[];
      for (final ip in mine) {
        final parts = ip.split('.');
        if (parts.length != 4) continue;
        final pre = parts.sublist(0, 3).join('.');
        if (!prefixes.contains(pre) && prefixes.length < 4) prefixes.add(pre);
      }

      final found = <String, Device>{};
      void onFound(Device d) {
        if (!online || _disposed || generation != _networkGeneration) return;
        final address = addressOf(d);
        if (_hiddenDevices.contains(address)) return;
        // Deduplicate dual-homed LAN peers sharing the same deskId (keep connected or lower-latency entry)
        if (d.deskId.isNotEmpty) {
          final dupKeys = [
            for (final entry in devices.entries)
              if (entry.key != address &&
                  entry.value.deskId == d.deskId &&
                  entry.value.connectionToken.isEmpty &&
                  !entry.value.remote)
                entry.key,
          ];
          for (final dup in dupKeys) {
            devices.remove(dup);
            _miss.remove(dup);
          }
        }
        found[address] = d;
        _miss.remove(address);
        final old = devices[address];
        if (old?.connectionToken.isNotEmpty ?? false) return;
        if (old == null ||
            old.alias != d.alias ||
            old.platform != d.platform ||
            old.deskId != d.deskId ||
            old.latencyMs != d.latencyMs ||
            (d.remote && (!old.remote || old.key != d.key))) {
          devices[address] = d;
          _notify();
        }
      }

      final connected = _connections.values.toList();
      await Future.wait(connected.map((device) async {
        final address = addressOf(device);
        if (_chatChannels.containsKey(device.connectionToken)) {
          onFound(device);
          return;
        }
        final alive = await _probeRemote(device.ip,
            device.port == 0 ? cfg.port : device.port, device.key,
            connectionToken: device.connectionToken, peer: device);
        if (generation != _networkGeneration ||
            devices[address]?.connectionToken != device.connectionToken) {
          return;
        }
        if (alive.dev != null) {
          onFound(device);
        } else if (!auto || (_miss[address] ?? 0) >= 1) {
          _miss.remove(address);
          _forgetConnection(device);
        } else {
          _miss[address] = 1;
        }
      }));
      if (generation != _networkGeneration) return;

      // 1) devices we already know answer first (short and cheap)
      final known = <String>{...devices.values.where((d) => !d.remote).map((d) => d.ip),
        ..._known.keys}..removeAll(mineSet);
      known.removeWhere((ip) => !prefixes.any((pre) => ip.startsWith('$pre.')));
      await _probeAll(patient, known, 32, onFound);
      if (generation != _networkGeneration) return;

      // 1b) saved remote devices (other networks)
      await Future.wait([
        for (final r in List<Map<String, dynamic>>.of(cfg.remotes))
          () async {
            final res = await _probeRemote(
                '${r['host']}', (r['port'] as int?) ?? cfg.port, '${r['key'] ?? ''}');
            if (res.dev != null) onFound(res.dev!);
          }()
      ]);
      if (generation != _networkGeneration) return;

      await Future.wait(_chatPeers.entries.toList().map((entry) async {
        if (found.containsKey(entry.key) || _hiddenDevices.contains(entry.key) ||
            devices[entry.key]?.connectionToken.isNotEmpty == true ||
            cfg.remotes.any((r) => '${r['host']}:${_savedPort(r)}' == entry.key)) {
          return;
        }
        final peer = entry.value;
        final result = await _probeRemote(
          peer.ip, peer.port == 0 ? cfg.port : peer.port, peer.key, peer: peer,
        );
        if (result.dev case final device?) onFound(device);
      }));
      if (generation != _networkGeneration) return;

      // 2) then everything else on the network(s) — offloaded via a top-level
      // Isolate runner so `this` (DropService) is never captured in the closure.
      if (full) {
        final sweepPrefixes = cfg.liteMode && prefixes.length > 1
            ? prefixes.take(1).toList()
            : prefixes;
        final rest = <String>[
          for (final pre in sweepPrefixes)
            for (var n = 1; n < 255; n++)
              if (!known.contains('$pre.$n') && !mineSet.contains('$pre.$n')) '$pre.$n',
        ];
        if (rest.isNotEmpty) {
          final rawDevices = await _runSubnetSweepInIsolate(
            rest,
            cfg.port,
            cfg.liteMode ? min(t.connectMs, 140) : t.connectMs,
            cfg.liteMode ? 10 : min(t.workers, 64),
          );
          if (!online || _disposed || generation != _networkGeneration) return;
          for (final item in rawDevices) {
            onFound(
              Device(
                item['alias'] ?? '',
                item['ip'] ?? '',
                item['platform'] ?? '',
                deskId: item['deskId'] ?? '',
              ),
            );
          }
        }
        _lastSweep = DateTime.now();
      }
      if (!online || _disposed || generation != _networkGeneration) return;

      // forget devices that stopped answering
      for (final address in devices.keys.toList()) {
        if (found.containsKey(address) || devices[address]!.connectionToken.isNotEmpty ||
            _hiddenDevices.contains(address)) {
          continue;
        }
        final m = (_miss[address] ?? 0) + 1;
        if (auto && m < 2) {
          _miss[address] = m;
          continue;
        }
        devices.remove(address);
        _miss.remove(address);
      }
      _saveKnown();
    } catch (e) {
      _setStatus('Scan error: $e', StatusKind.error);
    } finally {
      patient.close(force: true);
      if (generation == _networkGeneration) {
        scanning = false;
        _notify();
        if (!_initialTrimDone && full) {
          _initialTrimDone = true;
          unawaited(_trimWindowsWorkingSet());
        }
        if (_rescanRequested) {
          _rescanRequested = false;
          unawaited(rescan());
        }
      }
    }
  }

  Future<void> sendFiles(Device d, List<PlatformFile> files) async {
    final staged = <StagedFileItem>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final n = f.lengthSync() ?? await f.length();
      if (n == null) {
        _setStatus('${cfg.tr('stageProviderError')} (${f.name})', StatusKind.error);
        _notify();
        return;
      }
      staged.add(
        StagedFileItem(
          id: 'pf:$i:${f.name}:$n',
          name: f.name,
          size: n,
          path: f.path,
          streamFactory: () => f.readAsByteStream(),
        ),
      );
    }
    await sendStagedFiles(d, staged);
  }

  void pauseOutgoingTransfer() {
    if (_outgoingTransfer == null || _sendCancelled || _sendPaused) return;
    _sendPaused = true;
    _pauseResumeGate = Completer<void>();
    for (final t in activeTransfers) {
      if (t.direction == TransferDirection.send) {
        t.markPaused();
      }
    }
    _activeUploadClient?.close(force: true);
    _activeUploadClient = null;
    _setStatus('Transfer paused — click Resume to continue');
    _notify();
  }

  void resumeOutgoingTransfer() {
    if (!_sendPaused) return;
    _sendPaused = false;
    final gate = _pauseResumeGate;
    _pauseResumeGate = null;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
    _notify();
  }

  void togglePauseOutgoingTransfer() {
    if (_sendPaused) {
      resumeOutgoingTransfer();
    } else {
      pauseOutgoingTransfer();
    }
  }

  void cancelOutgoingTransfer() {
    final client = _outgoingTransfer;
    if (client == null) return;
    _sendCancelled = true;
    _sendPaused = false;
    final gate = _pauseResumeGate;
    _pauseResumeGate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
    _activeUploadClient?.close(force: true);
    _activeUploadClient = null;
    client.close(force: true);
  }

  Future<int> _queryRemoteUploadOffset(Device d, String sid, int idx, StagedFileItem source) async {
    final c = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 5),
      expectedFingerprint: d.certFingerprint,
    );
    try {
      final req = await c.getUrl(_peerUri(d, '/api/upload-status?sessionId=$sid&index=$idx&verify=1'));
      _identifyPeer(req, d);
      final resp = await req.close().timeout(const Duration(minutes: 5));
      final body = await SecurityGuards.readBoundedUtf8(
        resp,
        timeout: const Duration(minutes: 5),
      );
      if (resp.statusCode == 200) {
        final j = jsonDecode(body);
        if (j is! Map || j['offset'] is! int || j['prefixSha256'] is! String) return 0;
        final offset = j['offset'] as int;
        if (offset <= 0 || offset > source.size) return 0;
        final hash = _Sha256Collector();
        var remaining = offset;
        await for (final chunk in source.openReadStream()) {
          if (_sendCancelled || !online) return 0;
          final n = min(remaining, chunk.length);
          hash.add(n == chunk.length ? chunk : chunk.sublist(0,n));
          remaining -= n;
          if (remaining == 0) break;
        }
        return remaining == 0 && hash.closeAndHex() == j['prefixSha256'] ? offset : 0;
      }
    } catch (_) {
    } finally {
      c.close(force: true);
    }
    return 0;
  }

  Future<void> _notifyRemoteUploadCancel(Device d, String sid, int idx) async {
    final c = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 3),
      expectedFingerprint: d.certFingerprint,
    );
    try {
      final req = await c.postUrl(_peerUri(d, '/api/upload-cancel?sessionId=$sid&index=$idx'));
      _identifyPeer(req, d);
      final resp = await req.close().timeout(const Duration(seconds: 4));
      await resp.drain<void>().timeout(const Duration(seconds: 4));
    } catch (_) {
    } finally {
      c.close(force: true);
    }
  }

  Future<bool> sendStagedFiles(
    Device d,
    List<StagedFileItem> files, {
    void Function(int currentIdx, int sentCount)? onProgress,
    TransferJob? existingJob,
  }) async {
    if (!online || files.isEmpty || _outgoingTransfer != null) return false;

    final fileRecords = <TransferFileRecord>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      int? modMs;
      if (f.path != null && f.path!.isNotEmpty) {
        try {
          modMs = (await File(f.path!).stat()).modified.millisecondsSinceEpoch;
        } catch (_) {}
      }
      fileRecords.add(TransferFileRecord(
        id: 'f_${DateTime.now().microsecondsSinceEpoch}_$i',
        name: f.name,
        localPath: f.path,
        totalBytes: f.size,
        sourceModifiedMs: modMs,
        status: TransferLifecycleState.preparing,
      ));
    }

    final job = existingJob ??
        TransferJob(
          id: 'job_${DateTime.now().microsecondsSinceEpoch}',
          direction: TransferDirection.send,
          peerAlias: d.alias,
          peerIp: d.ip,
          peerPort: d.port,
          peerDeskId: d.deskId,
          peerCertFingerprint: d.certFingerprint,
          encrypted: d.hasTls,
          protocolVersion: kLocalBridgeProtocolVersion,
          conflictPolicy: cfg.conflictPolicy,
          postAction: cfg.postTransferAction,
          state: TransferLifecycleState.preparing,
          files: fileRecords,
        );
    if (existingJob == null) {
      job.addEvent('Prepared ${files.length} file(s) for ${d.alias} (${d.hasTls ? "TLS 1.3" : "Direct LAN"}).');
      transferQueue.addJob(job);
    } else {
      job.state = TransferLifecycleState.recovering;
      job.errorCode = null;
      job.errorMessage = null;
      job.addEvent('Recovering transfer to ${d.alias} from verified offset.');
      transferQueue.updateJob(job, immediateSave: true);
    }

    final client = SecurityGuards.createTlsHttpClient(
      connectionTimeout: const Duration(seconds: 5),
      expectedFingerprint: d.certFingerprint,
    );
    _outgoingTransfer = client;
    _sendCancelled = false;
    _sendPaused = false;
    _pauseResumeGate = null;
    try {
      job.state = TransferLifecycleState.waitingForApproval;
      job.startedAt ??= DateTime.now();
      job.addEvent('Requesting receiver approval from ${d.alias}.');
      transferQueue.updateJob(job, immediateSave: true);

      _setStatus('Waiting for ${d.alias} to accept…');
      progress = null;
      _notify();
      final sizes = <int>[for (final f in files) f.size];
      final req = await client.postUrl(_peerUri(d, '/api/send-request'));
      _identifyPeer(req, d);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'alias': alias,
        'deskId': cfg.deskId,
        'certFingerprint': certFingerprint,
        'protocolVersion': kLocalBridgeProtocolVersion,
        'files': [
          for (var i = 0; i < files.length; i++)
            {'name': files[i].name, 'size': sizes[i]}
        ],
      }));
      final resp = await req.close().timeout(const Duration(seconds: 150));
      final text = await SecurityGuards.readBoundedUtf8(
        resp,
        timeout: const Duration(seconds: 10),
      );
      if (resp.statusCode != 200) {
        final declined = resp.statusCode == 403;
        job.state = declined ? TransferLifecycleState.cancelled : TransferLifecycleState.failed;
        job.errorCode = declined ? 'DECLINED' : 'HTTP_${resp.statusCode}';
        job.errorMessage = declined ? 'The other device declined' : 'Error: ${resp.statusCode} $text';
        job.addEvent(job.errorMessage!, level: declined ? 'warning' : 'error');
        transferQueue.updateJob(job, immediateSave: true);
        _setStatus(
          declined ? 'The other device declined' : 'Error: ${resp.statusCode} $text',
          StatusKind.error,
        );
        return false;
      }
      final respMap = jsonDecode(text) as Map;
      final sid = respMap['sessionId'] as String;
      final peerSupportsResume = respMap['resumable'] == true;
      final initialOffsets = <int>[
        for (var i = 0; i < files.length; i++)
          (respMap['resumeOffsets'] is List && i < (respMap['resumeOffsets'] as List).length)
              ? ((respMap['resumeOffsets'] as List)[i] as num?)?.toInt() ?? 0
              : 0,
      ];
      job.state = TransferLifecycleState.transferring;
      job.addEvent(
        peerSupportsResume
            ? 'Receiver approved (resumable transfer protocol active).'
            : 'Receiver approved (legacy protocol v1).',
        level: 'success',
      );
      transferQueue.updateJob(job, immediateSave: true);

      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        final len = sizes[i];
        final rec = i < job.files.length ? job.files[i] : null;
        if (rec != null && rec.isCompleted) {
          onProgress?.call(i, i + 1);
          continue;
        }
        onProgress?.call(i, i);
        // Compute streaming SHA-256 + FNV-1a checksum without RAM buffering for local files up to 128 MB
        String? fnvHex;
        String? shaHex;
        if (f.path != null && f.path!.isNotEmpty && len > 0 && len <= 128 * 1024 * 1024) {
          try {
            var h = 0x811C9DC5;
            final sha = _Sha256Collector();
            await for (final chunk in File(f.path!).openRead()) {
              if (_sendCancelled) break;
              if (len <= 64 * 1024 * 1024) h = _fnv1aUpdate(h, chunk);
              sha.add(chunk);
            }
            if (!_sendCancelled) {
              if (len <= 64 * 1024 * 1024) {
                fnvHex = h.toRadixString(16).padLeft(8, '0');
              }
              shaHex = sha.closeAndHex();
              if (rec != null) rec.sha256Hex = shaHex;
            }
          } catch (_) {}
        }
        var offset = peerSupportsResume && initialOffsets[i] > 0
            ? await _queryRemoteUploadOffset(d, sid, i, f) : 0;
        rec?.digestConfirmed = false;
        var sent = offset;
        if (rec != null) {
          rec.resumedFromBytes = offset;
          rec.transferredBytes = offset;
          rec.status = offset > 0
              ? TransferLifecycleState.recovering
              : TransferLifecycleState.transferring;
          if (offset > 0) {
            job.addEvent('Resuming ${f.name} from verified offset ${fmtSize(offset)}.');
          }
          transferQueue.updateJob(job);
        }
        final activeTransfer = _registerTransfer(
          fileName: f.name,
          peerName: d.alias,
          direction: TransferDirection.send,
          totalBytes: len,
          encrypted: d.hasTls,
          fileIndex: i + 1,
          totalFiles: files.length,
          resumedFromBytes: offset,
          onCancel: cancelOutgoingTransfer,
          onPauseToggle: peerSupportsResume ? togglePauseOutgoingTransfer : null,
        );
        try {
          var completedFile = false;
          while (!completedFile) {
            if (_sendCancelled || !online || _disposed) {
              throw const FileSystemException('Transfer cancelled');
            }
            if (_sendPaused) {
              activeTransfer.markPaused();
              job.state = TransferLifecycleState.paused;
              rec?.status = TransferLifecycleState.paused;
              job.addEvent('Paused ${f.name} at ${fmtSize(sent)}.');
              transferQueue.updateJob(job, immediateSave: true);
              _notify();
              await _pauseResumeGate?.future;
              if (_sendCancelled || !online || _disposed) {
                throw const FileSystemException('Transfer cancelled');
              }
              offset = await _queryRemoteUploadOffset(d, sid, i, f);
              sent = offset;
              activeTransfer.markResumed(offset);
              job.state = TransferLifecycleState.transferring;
              if (rec != null) {
                rec.resumedFromBytes = offset;
                rec.transferredBytes = offset;
                rec.status = TransferLifecycleState.transferring;
              }
              job.addEvent('Resumed ${f.name} from ${fmtSize(offset)}.');
              transferQueue.updateJob(job, immediateSave: true);
              _notify();
            }
            final upClient = SecurityGuards.createTlsHttpClient(
              connectionTimeout: const Duration(seconds: 5),
              expectedFingerprint: d.certFingerprint,
            );
            _activeUploadClient = upClient;
            var lastPct = -1;
            try {
              final up = await upClient
                  .putUrl(_peerUri(d, '/api/upload?sessionId=$sid&index=$i'));
              _identifyPeer(up, d);
              if (peerSupportsResume) {
                up.headers.set('x-lb-resumable', '1');
                up.headers.set('x-lb-offset', '$offset');
              }
              if (fnvHex != null) up.headers.set('x-lb-fnv32', fnvHex);
              if (shaHex != null) up.headers.set('x-lb-sha256', shaHex);
              up.contentLength = len - offset;
              sent = offset;
              await up
                  .addStream(
                    f
                        .openReadStream(start: offset)
                        .timeout(const Duration(seconds: 30))
                        .asyncMap((chunk) async {
                      if (cfg.bandwidthLimitKBps > 0) {
                        await _bandwidthLimiter.throttle(chunk.length);
                      }
                      sent += chunk.length;
                      throughput.recordTx(chunk.length);
                      activeTransfer.updateProgress(sent);
                      final pct = len > 0 ? (sent * 100 ~/ len) : 0;
                      if (pct != lastPct) {
                        lastPct = pct;
                        progress = len > 0 ? (sent / len).clamp(0.0, 1.0) : null;
                        job.liveSpeedBytesPerSec = activeTransfer.speedBytesPerSec;
                        if (rec != null) {
                          rec.transferredBytes = sent;
                          rec.status = TransferLifecycleState.transferring;
                        }
                        transferQueue.updateJob(job);
                        _setStatus(
                          offset > 0
                              ? 'Resuming (${i + 1}/${files.length}): ${f.name}'
                              : 'Sending (${i + 1}/${files.length}): ${f.name}',
                        );
                        _notify();
                      }
                      return chunk;
                    }),
                  )
                  .timeout(const Duration(hours: 6));
              if (sent != len) {
                throw FileSystemException(cfg.tr('stageIntegrityFailed'), f.name);
              }
              if (shaHex != null) {
                job.state = TransferLifecycleState.verifying;
                rec?.status = TransferLifecycleState.verifying;
                transferQueue.updateJob(job);
              }
              final r2 = await up.close().timeout(const Duration(seconds: 150));
              final r2Body = await utf8.decoder
                  .bind(r2)
                  .join()
                  .timeout(const Duration(seconds: 10));
              if (r2.statusCode == 409 && peerSupportsResume) {
                // Resync offset from receiver if partial state shifted
                final previous = offset;
                offset = await _queryRemoteUploadOffset(d, sid, i, f);
                if (offset == previous) throw const FileSystemException('Receiver could not resume at the requested offset');
                activeTransfer.markResumed(offset);
                continue;
              }
              if (r2.statusCode != 200) {
                throw 'Upload failed (${r2.statusCode}): $r2Body';
              }
              if (rec != null && shaHex != null) {
                // Older receivers may return an empty body on success.
                Object? receipt;
                try { receipt = jsonDecode(r2Body); } on FormatException { receipt = null; }
                rec.digestConfirmed = receipt is Map && receipt['verifiedSha256'] == shaHex;
              }
              completedFile = true;
            } catch (e) {
              if (_sendPaused && !_sendCancelled && peerSupportsResume) {
                // Clean pause triggered mid-stream; loop waits on _pauseResumeGate
                continue;
              }
              rethrow;
            } finally {
              if (identical(_activeUploadClient, upClient)) {
                _activeUploadClient = null;
              }
              upClient.close(force: true);
            }
          }
          if (rec != null) {
            rec.transferredBytes = len;
            rec.status = TransferLifecycleState.completed;
            rec.errorReason = null;
          }
          job.state = TransferLifecycleState.transferring;
          job.addEvent(
            shaHex != null
                ? 'Verified & completed ${f.name} (SHA-256 matched).'
                : 'Completed ${f.name}.',
            level: 'success',
          );
          transferQueue.updateJob(job, immediateSave: true);
          onProgress?.call(i, i + 1);
          _addHistory(
            HistoryItem(
              f.name,
              len,
              true,
              d.alias,
              DateTime.now(),
              f.path,
              status: 'completed',
            ),
          );
        } catch (e) {
          if (_sendCancelled && peerSupportsResume) {
            unawaited(_notifyRemoteUploadCancel(d, sid, i));
          }
          if (rec != null) {
            rec.transferredBytes = sent;
            rec.status = _sendCancelled
                ? TransferLifecycleState.cancelled
                : (peerSupportsResume && sent > 0 && sent < len
                    ? TransferLifecycleState.interrupted
                    : TransferLifecycleState.failed);
            rec.errorReason = _sendCancelled
                ? cfg.tr('stageTransferCancelled')
                : e.toString();
          }
          _addHistory(
            HistoryItem(
              f.name,
              sent,
              true,
              d.alias,
              DateTime.now(),
              f.path,
              status: _sendCancelled ? 'cancelled' : 'failed',
              errorDetail: _sendCancelled
                  ? cfg.tr('stageTransferCancelled')
                  : e.toString(),
            ),
          );
          rethrow;
        } finally {
          _finishTransfer(activeTransfer);
        }
      }
      job.state = TransferLifecycleState.completed;
      job.completedAt = DateTime.now();
      job.liveSpeedBytesPerSec = 0;
      job.addEvent('All ${files.length} file(s) transferred to ${d.alias}.', level: 'success');
      transferQueue.updateJob(job, immediateSave: true);
      _setStatus(
          '${files.length} file${files.length == 1 ? '' : 's'} sent to ${d.alias}',
          StatusKind.success);
      _buzz();
      return true;
    } catch (e) {
      if (_disposed) return false;
      final hasRecoverableOffset = job.files.any((f) =>
          !f.isCompleted &&
          f.transferredBytes > 0 &&
          f.localPath != null &&
          f.localPath!.isNotEmpty);
      job.state = _sendCancelled
          ? TransferLifecycleState.cancelled
          : (hasRecoverableOffset
              ? TransferLifecycleState.interrupted
              : TransferLifecycleState.failed);
      job.errorMessage = _sendCancelled ? cfg.tr('stageTransferCancelled') : '$e';
      job.liveSpeedBytesPerSec = 0;
      job.addEvent(job.errorMessage!, level: _sendCancelled ? 'warning' : 'error');
      transferQueue.updateJob(job, immediateSave: true);
      _setStatus(_sendCancelled ? cfg.tr('stageTransferCancelled') : 'Error: $e', StatusKind.error);
      return false;
    } finally {
      progress = null;
      _sendPaused = false;
      _pauseResumeGate = null;
      _activeUploadClient?.close(force: true);
      _activeUploadClient = null;
      client.close(force: true);
      _outgoingTransfer = null;
      _notify();
    }
  }

  /// Recovers an interrupted, paused, or partially failed [TransferJob] from the
  /// receiver's verified byte offset after validating source files on disk.
  Future<bool> recoverTransferJob(TransferJob job) async {
    if (!online || _outgoingTransfer != null) return false;
    final validation = await job.validateSources();
    if (!validation.hasAnyValid) {
      job.state = TransferLifecycleState.failed;
      job.errorCode = 'SOURCE_UNAVAILABLE';
      job.errorMessage = validation.missingFiles.isNotEmpty
          ? 'Missing source file(s): ${validation.missingFiles.join(', ')}'
          : 'Source file(s) changed on disk: ${validation.modifiedFiles.join(', ')}';
      job.addEvent(job.errorMessage!, level: 'error');
      transferQueue.updateJob(job, immediateSave: true);
      return false;
    }
    if (validation.modifiedFiles.isNotEmpty) {
      job.addEvent(
        'Skipped modified source file(s): ${validation.modifiedFiles.join(', ')}',
        level: 'warning',
      );
    }

    // Resolve live peer (by deskId, IP, or reconstruct from persisted endpoint)
    Device? target;
    for (final dev in devices.values) {
      if ((job.peerDeskId.isNotEmpty && dev.deskId == job.peerDeskId) ||
          (dev.ip == job.peerIp && dev.port == job.peerPort)) {
        target = dev;
        break;
      }
    }
    final resolvedTarget = target ??
        Device(
          job.peerAlias,
          job.peerIp,
          'desktop',
          port: job.peerPort,
          deskId: job.peerDeskId,
          certFingerprint: job.peerCertFingerprint,
        );

    final remainingStaged = <StagedFileItem>[];
    for (final rec in job.files) {
      if (rec.isCompleted) continue;
      if (validation.missingFiles.contains(rec.name) ||
          validation.modifiedFiles.contains(rec.name)) {
        continue;
      }
      final lp = rec.localPath;
      if (lp == null || lp.isEmpty) continue;
      remainingStaged.add(StagedFileItem(
        id: rec.id,
        name: rec.name,
        size: rec.totalBytes,
        path: lp,
      ));
    }
    if (remainingStaged.isEmpty) return false;

    transferQueue.prepareSelectiveRetry(job.id);
    return sendStagedFiles(resolvedTarget, remainingStaged, existingJob: job);
  }
}

/// Incremental streaming SHA-256 digest collector (zero RAM buffering).
class _Sha256Collector {
  crypto.Digest? _digest;
  late final ByteConversionSink _sink = crypto.sha256.startChunkedConversion(
    _SingleDigestSink((d) => _digest = d),
  );

  void add(List<int> chunk) => _sink.add(chunk);

  String closeAndHex() {
    _sink.close();
    return (_digest?.toString() ?? '').toLowerCase();
  }
}

class _SingleDigestSink implements Sink<crypto.Digest> {
  final void Function(crypto.Digest) _onDigest;
  _SingleDigestSink(this._onDigest);
  @override
  void add(crypto.Digest data) => _onDigest(data);
  @override
  void close() {}
}

/// Top-level isolate launcher — kept outside [DropService] so Dart's closure
/// context never captures `this` (`DropService` instance).
Future<List<Map<String, String>>> _runSubnetSweepInIsolate(
  List<String> ips,
  int port,
  int connectMs,
  int workers,
) {
  return Isolate.run(
    () => _sweepSubnetIsolateWorker(ips, port, connectMs, workers),
  );
}

Future<List<Map<String, String>>> _sweepSubnetIsolateWorker(
  List<String> ips,
  int port,
  int connectMs,
  int workers,
) async {
  final found = <Map<String, String>>[];
  if (ips.isEmpty) return found;

  // Phase 1: Lightweight raw TCP SYN pre-filter (zero HttpClient / URI / header overhead
  // on 250+ unreachable LAN addresses; slashes peak RAM, threads, and scan duration).
  final liveIps = <String>[];
  final tcpTimeout = Duration(milliseconds: connectMs.clamp(140, 450));
  final tcpIt = ips.iterator;
  Future<void> tcpWorker() async {
    while (tcpIt.moveNext()) {
      final ip = tcpIt.current;
      Socket? sock;
      try {
        sock = await Socket.connect(ip, port, timeout: tcpTimeout);
        liveIps.add(ip);
      } catch (_) {
      } finally {
        sock?.destroy();
      }
    }
  }

  final nTcp = max(1, min(min(workers, 32), ips.length));
  await Future.wait([for (var i = 0; i < nTcp; i++) tcpWorker()]);
  if (liveIps.isEmpty) return found;

  // Phase 2: Query /api/info ONLY on hosts that actually answered TCP on `port`.
  final client = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 900)
    ..idleTimeout = const Duration(milliseconds: 800);
  try {
    final httpIt = liveIps.iterator;
    Future<void> httpWorker() async {
      while (httpIt.moveNext()) {
        final ip = httpIt.current;
        try {
          final req = await client.getUrl(
            Uri.parse('http://$ip:$port/api/info'),
          );
          final resp = await req.close().timeout(
                const Duration(milliseconds: 1000),
              );
          final text = await utf8.decoder
              .bind(resp)
              .join()
              .timeout(const Duration(milliseconds: 1000));
          final j = jsonDecode(text);
          if (j is Map && (j['app'] == kAppId || j['app'] == 'localdrop')) {
            found.add({
              'alias': '${j['alias']}',
              'ip': ip,
              'platform': '${j['platform'] ?? ''}',
              'deskId': '${j['deskId'] ?? ''}',
            });
          }
        } catch (_) {}
      }
    }

    final nHttp = max(1, min(8, liveIps.length));
    await Future.wait([for (var i = 0; i < nHttp; i++) httpWorker()]);
  } finally {
    client.close(force: true);
  }
  return found;
}

// -------------------------------------------------------------------- UI

const Color kBg = BridgeBrandColors.charcoal;
const Color kCard = BridgeBrandColors.charcoalSurface;
const Color kCard2 = BridgeBrandColors.charcoal;
const Color kLine = BridgeBrandColors.charcoalElevated;
const Color kLineBright = BridgeBrandColors.steelBlueDeep;

/// Desktop hover effect: subtle interactive highlight on desktop pointers.
class _Hover extends StatefulWidget {
  final Widget child;
  double get scale => 1.015;
  double get radius => 20;
  bool get glow => true;
  bool get clickable => true;

  /// Set from the "Hover effects" setting.
  static bool fx = true;
  const _Hover({
    required this.child,
  });

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final on = _hover && _Hover.fx;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reducedMotion ? Duration.zero : const Duration(milliseconds: 160);
    return MouseRegion(
      cursor: widget.clickable
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) {
        if (!_hover) setState(() => _hover = true);
      },
      onExit: (_) {
        if (_hover) setState(() => _hover = false);
      },
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: (on && widget.glow)
              ? [
                  BoxShadow(
                    color: cs.primary.withAlpha(36),
                    blurRadius: 18,
                    spreadRadius: -2,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: AnimatedScale(
          scale: on && !reducedMotion ? widget.scale : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Vertical page scroll with its OWN controller and scroll bar.
class _PageScroll extends StatefulWidget {
  final List<Widget> slivers;
  const _PageScroll({required this.slivers});

  @override
  State<_PageScroll> createState() => _PageScrollState();
}

class _PageScrollState extends State<_PageScroll> {
  final ScrollController _c = ScrollController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: _c,
        interactive: true,
        thickness: 5,
        radius: const Radius.circular(8),
        child: CustomScrollView(
          controller: _c,
          primary: false,
          slivers: widget.slivers,
        ),
      ),
    );
  }
}


/// Custom Windows 11/10 borderless window title bar communicating with `localbridge/window`.
class _CustomTitleBar extends StatefulWidget {
  final DropService svc;
  final VoidCallback onGlobalConnect;
  final VoidCallback? onOpenTransfer;
  final void Function(List<String> paths)? onFilesDropped;
  final bool sidebarCollapsed;
  final VoidCallback? onToggleSidebar;
  final ValueChanged<Offset>? onThemeWave;
  const _CustomTitleBar({
    required this.svc,
    required this.onGlobalConnect,
    this.onOpenTransfer,
    this.onFilesDropped,
    this.sidebarCollapsed = false,
    this.onToggleSidebar,
    this.onThemeWave,
  });

  @override
  State<_CustomTitleBar> createState() => _CustomTitleBarState();
}

class _CustomTitleBarState extends State<_CustomTitleBar> {
  static const MethodChannel _ch = MethodChannel('localbridge/window');
  bool _maximized = false;
  bool _pinned = false;
  bool _miniMode = false;
  bool? _lastDarkFrame;

  @override
  void initState() {
    super.initState();
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onWindowFocusChanged') {
        LbClock.instance.setWindowFocused(call.arguments == true);
      } else if (call.method == 'onWindowVisibilityChanged') {
        final visible = call.arguments == true;
        LbClock.instance.setWindowVisible(visible);
        if (!visible) LbClock.instance.setWindowFocused(false);
        widget.svc.setAppBackgrounded(!visible);
      } else if (call.method == 'onWindowStateChanged' && mounted) {
        final nextMax = call.arguments == true;
        setState(() {
          _maximized = nextMax;
          if (nextMax) _miniMode = false;
        });
      } else if (call.method == 'onFilesDropped' && mounted) {
        final args = call.arguments;
        if (args is List) {
          final paths = args.map((e) => '$e').where((s) => s.isNotEmpty).toList();
          if (paths.isNotEmpty) {
            widget.onFilesDropped?.call(paths);
          }
        }
      }
    });
    _syncWindowState();
  }

  Future<void> _syncWindowState() async {
    try {
      final res = await _ch.invokeMethod<bool>('isMaximized');
      final pinned = await _ch.invokeMethod<bool>('isAlwaysOnTop');
      final focusMap = await _ch.invokeMethod<dynamic>('isWindowFocused');
      if (focusMap is Map) {
        if (focusMap['visible'] is bool) {
          LbClock.instance.setWindowVisible(focusMap['visible'] == true);
        }
        if (focusMap['focused'] is bool) {
          LbClock.instance.setWindowFocused(focusMap['focused'] == true);
        }
      }
      if (mounted) {
        setState(() {
          if (res != null) _maximized = res;
          if (pinned != null) _pinned = pinned;
        });
      }
    } catch (_) {}
  }

  void _syncDarkFrame(bool isDark) {
    if (_lastDarkFrame == isDark) return;
    _lastDarkFrame = isDark;
    if (!Platform.isWindows) return;
    unawaited(_ch.invokeMethod<void>('setDarkFrame', isDark).catchError((_) {}));
  }

  @override
  void dispose() {
    _ch.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _invoke(String m, [dynamic args]) async {
    try {
      final res = await _ch.invokeMethod<dynamic>(m, args);
      if (m == 'toggleMaximize' && mounted && res is bool) {
        setState(() {
          _maximized = res;
          if (res) _miniMode = false;
        });
      } else if (m == 'setAlwaysOnTop' && mounted && res is bool) {
        setState(() => _pinned = res);
      } else if (m == 'toggleMiniMode' && mounted && res is Map) {
        setState(() {
          _miniMode = res['miniMode'] == true;
          _pinned = res['alwaysOnTop'] == true;
          _maximized = res['maximized'] == true;
        });
      }
    } catch (_) {}
  }

  Future<void> _togglePin() => _invoke('setAlwaysOnTop', !_pinned);

  Future<void> _toggleMiniDrop() => _invoke('toggleMiniMode');

  Future<void> _handleClosePressed() async {
    final activeCount = widget.svc.activeTransfers.length;
    if (activeCount <= 0) {
      await _invoke('close');
      return;
    }
    final tr = widget.svc.cfg.tr;
    final p = EditorialTheme.of(context);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.cardElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: p.warning.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.warning.withValues(alpha: 0.42)),
              ),
              child: Icon(Icons.swap_horiz_rounded, color: p.warning, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('winActiveTransferCloseTitle'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          tr('winActiveTransferCloseBody').replaceAll('{n}', '$activeCount'),
          style: TextStyle(color: p.inkSecondary, height: 1.45),
        ),
        actions: [
          BridgeButton(
            label: tr('cancel'),
            variant: BridgeButtonVariant.subtle,
            compact: true,
            onTap: () => Navigator.of(ctx).pop('keep'),
          ),
          BridgeButton(
            label: tr('winMinimizeInstead'),
            icon: Icons.minimize_rounded,
            variant: BridgeButtonVariant.secondary,
            compact: true,
            onTap: () => Navigator.of(ctx).pop('minimize'),
          ),
          BridgeButton(
            label: tr('winCloseAnyway'),
            icon: Icons.close_rounded,
            variant: BridgeButtonVariant.danger,
            compact: true,
            onTap: () => Navigator.of(ctx).pop('close'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'minimize') {
      await _invoke('minimize');
    } else if (action == 'close') {
      await _invoke('close');
    }
  }

  void _cycleThemeMode([Offset? origin]) {
    if (origin != null) {
      widget.onThemeWave?.call(origin);
    }
    final s = widget.svc.cfg;
    s.update(() {
      s.studio = null;
      if (s.themeMode == ThemeMode.dark && !s.amoled) {
        s.themeMode = ThemeMode.light;
      } else if (s.themeMode == ThemeMode.light) {
        s.themeMode = ThemeMode.dark;
        s.amoled = true;
      } else {
        s.themeMode = ThemeMode.dark;
        s.amoled = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final s = widget.svc.cfg;
    final tr = s.tr;
    _syncDarkFrame(t.isDark);
    final activeTransfers = widget.svc.activeTransfers;
    final primaryTransfer = activeTransfers.isNotEmpty ? activeTransfers.first : null;
    final localIp = s.showIps && widget.svc.myIps.isNotEmpty ? widget.svc.myIps.first : '';

    return LbTitleBar(
      online: widget.svc.online,
      serverUp: widget.svc.serverUp,
      peerCount: widget.svc.devices.length,
      localIp: localIp,
      port: s.port,
      activeSessions: widget.svc.activeSessionCount,
      bytesPerSecDown: widget.svc.throughput.currentRxBytesPerSec,
      bytesPerSecUp: widget.svc.throughput.currentTxBytesPerSec,
      activeTransferProgress: primaryTransfer?.progress,
      activeTransferLabel: primaryTransfer != null
          ? '${lbMiddleEllipsis(primaryTransfer.fileName, maxChars: 18)} · ${primaryTransfer.percent}%'
          : null,
      use24h: s.use24h,
      isDark: t.isDark,
      pinned: _pinned,
      miniMode: _miniMode,
      maximized: _maximized,
      sidebarCollapsed: widget.sidebarCollapsed,
      tr: tr,
      onStartDrag: () => _invoke('startDrag'),
      onToggleMaximize: () => _invoke('toggleMaximize'),
      onMinimize: () => _invoke('minimize'),
      onClose: _handleClosePressed,
      onTogglePin: _togglePin,
      onToggleMini: _toggleMiniDrop,
      onToggleTheme: _cycleThemeMode,
      onToggleThemeWithOrigin: _cycleThemeMode,
      onTogglePower: () => widget.svc.setOnline(!widget.svc.online),
      onRescan: () => widget.svc.rescan(),
      onOpenGlobalConnect: widget.onGlobalConnect,
      onOpenTransfers: widget.onOpenTransfer,
      onToggleSidebar: widget.onToggleSidebar,
    );
  }
}

typedef LbStartupStage = ({double progress, String label, bool ready});

class _Boot extends StatefulWidget {
  final Settings settings;
  const _Boot({required this.settings});

  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> with TickerProviderStateMixin {
  late final AnimationController _enterCtrl = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.settings.bootAnim == 2 ? 1680 : 880,
    ),
  );
  late final AnimationController _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final ValueNotifier<LbStartupStage> _stage = ValueNotifier<LbStartupStage>(
    (progress: 0.18, label: widget.settings.tr('bootStarting'), ready: false),
  );

  bool _started = false;
  bool _simplified = false;
  bool _exiting = false;
  bool _done = false;
  Timer? _staticTimer;
  Timer? _maxCapTimer;

  @override
  void initState() {
    super.initState();
    _enterCtrl.addStatusListener(_onEnterStatus);
    _exitCtrl.addStatusListener(_onExitStatus);
    _stage.addListener(_onStageChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _started) return;
    _started = true;
    final disableMotion =
        widget.settings.liteMode || MediaQuery.disableAnimationsOf(context);
    if (widget.settings.bootAnim == 0) {
      _done = true;
      return;
    }
    if (disableMotion) {
      // §8 Lite / reduce-motion: static real logo + real status line for 600ms
      _simplified = true;
      _staticTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _done = true);
      });
      return;
    }
    _enterCtrl.forward();
    // §8 Hard cap at 2600ms total (2280ms entrance + 320ms exit)
    _maxCapTimer = Timer(const Duration(milliseconds: 2280), _beginExit);
  }

  void _onEnterStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      // Minimum duration (1200ms Short / 2000ms Full) reached — begin 320ms fly-to-titlebar exit
      // once real startup stage is ready (or cap timer forces exit by 2600ms).
      if (_stage.value.ready || widget.settings.bootAnim == 1) {
        _beginExit();
      }
    }
  }

  void _onStageChanged() {
    if (_enterCtrl.isCompleted && _stage.value.ready) {
      _beginExit();
    }
  }

  void _beginExit() {
    if (!mounted || _exiting || _done) return;
    _maxCapTimer?.cancel();
    setState(() => _exiting = true);
    _exitCtrl.forward(from: 0.0);
  }

  void _onExitStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _done = true);
    }
  }

  @override
  void dispose() {
    _staticTimer?.cancel();
    _maxCapTimer?.cancel();
    _stage.removeListener(_onStageChanged);
    _stage.dispose();
    _enterCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: !_done && !_exiting,
          child: RepaintBoundary(
            child: Shell(
              settings: widget.settings,
              startupStageNotifier: _stage,
            ),
          ),
        ),
        if (!_done)
          Material(
            key: const ValueKey('launch-screen'),
            color: t.transparent,
            child: AnimatedBuilder(
              animation: Listenable.merge([_enterCtrl, _exitCtrl, _stage]),
              builder: (context, _) {
                final st = _stage.value;
                return LbStartupHero(
                  value: _enterCtrl.value,
                  initProgress: st.progress,
                  exitProgress: _exiting ? _exitCtrl.value : 0.0,
                  subtitle: st.label,
                  simplified: _simplified,
                );
              },
            ),
          ),
      ],
    );
  }
}

class LocalBridgeApp extends StatelessWidget {
  final Settings settings;
  const LocalBridgeApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final seed = settings.resolvedAccent;
        ThemeData theme(Brightness b) {
          final tokens = LbTokens.fromAccent(
            seed,
            b,
            isAmoled: settings.amoled,
            liteMode: settings.liteMode,
          );
          return buildLbThemeData(settings.studio?.apply(tokens, settings.glassOpacity) ?? tokens);
        }

        return MaterialApp(
          title: kAppName,
          scrollBehavior: const BridgeScrollBehavior(),
          debugShowCheckedModeBanner: false,
          themeAnimationDuration:
              settings.liteMode ? Duration.zero : LbMotion.themeSwitch,
          themeAnimationCurve: LbMotion.ease,
          theme: theme(Brightness.light),
          darkTheme: theme(Brightness.dark),
          themeMode: settings.themeMode,
          builder: (context, child) {
            final effectiveBrightness = switch (settings.themeMode) {
              ThemeMode.light => Brightness.light,
              ThemeMode.dark => Brightness.dark,
              ThemeMode.system => MediaQuery.platformBrightnessOf(context),
            };
            final palette = EditorialPalette.fromSettings(
              overrideTokens: Theme.of(context).extension<LbTokens>(),
              brightness: effectiveBrightness,
              accent: seed,
              amoled: settings.amoled,
              liteMode: settings.liteMode,
            );
            final mq = MediaQuery.of(context);
            LbClock.instance.setEffectsDisabled(
              settings.liteMode || mq.disableAnimations,
            );
            return EditorialTheme(
              palette: palette,
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(settings.textScale),
                  disableAnimations: settings.liteMode || mq.disableAnimations,
                ),
                child: AutoLockGate(
                  minutes:settings.lockMinutes,
                  turkish:settings.language==AppLang.turkish,
                  onLock:(locked)=>settings.screenLocked=locked,
                  child:child!,
                ),
              ),
            );
          },
          home: _Boot(settings: settings),
        );
      },
    );
  }
}

class Shell extends StatefulWidget {
  final Settings settings;
  final ValueNotifier<LbStartupStage>? startupStageNotifier;
  const Shell({super.key, required this.settings, this.startupStageNotifier});

  @override
  State<Shell> createState() => _ShellState();
}

class _BridgeToast {
  final String id;
  final String title;
  final String body;
  final String? chatAddress;
  final DateTime createdAt;

  _BridgeToast({
    required this.id,
    required this.title,
    required this.body,
    this.chatAddress,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  late final DropService svc;
  final FileStagingController staging = FileStagingController();
  bool _dialogOpen = false;
  bool _stagingModalOpen = false;
  int _tab = 0;
  int _prevTab = 0;
  final List<int> _tabHistory = [];
  int _lastPrimaryTab = 0;
  static const List<int> _kMobileSwipeTabs = [0, 4, 3, 6];
  PageController _mobilePageController = PageController(initialPage: 0);
  bool _programmaticPageJump = false;
  double _moreDragX = 0.0;
  String? _chatAddress;
  final Set<String> _unreadChats = {};
  final List<_BridgeToast> _toasts = [];
  final Map<String, Timer> _toastTimers = {};
  int _themeWaveId = 0;
  Offset _themeWaveOrigin = Offset.zero;
  Timer? _demoTimer;
  int _demoTick = 0;

  void _initDemoMode() {
    if (kReleaseMode || !kLbDemoMode) return;
    svc.online = true;
    svc.serverUp = true;
    if (svc.myIps.isEmpty) svc.myIps.add('192.168.1.24');

    final d1 = Device('MacBook-Pro', '192.168.1.40', 'macos',
        port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 3);
    final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
        port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 9);
    final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
        port: 53317, tlsPort: 53318, deskId: 'LNX77100', latencyMs: 16);
    final d4 = Device('iPad-Pro', '192.168.1.112', 'ios',
        port: 53317, tlsPort: 53318, deskId: 'IPD31044', latencyMs: 24);
    for (final d in [d1, d2, d3, d4]) {
      svc.devices[svc.addressOf(d)] = d;
    }
    widget.settings.trusted.add('id:MAC42910|MacBook-Pro');

    final now = DateTime.now();
    svc.history
      ..clear()
      ..addAll([
        HistoryItem('GlassShield_Keynote_v310.pdf', 48200000, true,
            'MacBook-Pro', now.subtract(const Duration(minutes: 6)), null,
            status: 'completed'),
        HistoryItem('4K_Studio_Capture_Master.mov', 1240000000, false,
            'Pixel-9-Pro', now.subtract(const Duration(hours: 2)), null,
            status: 'completed'),
        HistoryItem('release_archive_bundle.tar.zst', 84500000, true,
            'Studio-Linux', now.subtract(const Duration(days: 1)), null,
            status: 'failed', errorDetail: 'Peer closed connection'),
      ]);

    // Active QR Share session with PIN + pending approval
    final demoShare = ShareSession.native(
      token: 'demo0123456789abcdef0123456789ab',
      items: [
        QrShareItem(
          id: 'dq1',
          name: 'LocalBridge_Brand_Kit_v310.pdf',
          relativePath: 'LocalBridge_Brand_Kit_v310.pdf',
          size: 14200000,
        ),
        QrShareItem(
          id: 'dq2',
          name: 'GlassShield_Demo_Reel_60fps.mp4',
          relativePath: 'GlassShield_Demo_Reel_60fps.mp4',
          size: 86400000,
        ),
      ],
      mode: QrShareMode.private,
      pin: '739152',
      requireApproval: true,
    );
    demoShare.receivers['demo-browser'] = QrShareReceiver(
      sessionId: 'demo-browser',
      ip: '192.168.1.55',
      deviceLabel: 'Android · Chrome',
      connectedAt: now,
      pinVerified: true,
      approvalState: ReceiverApprovalState.pending,
    );
    demoShare.pendingApprovals.add(
      QrPendingApproval(
        id: 'demo-apr-1',
        receiverSessionId: 'demo-browser',
        receiverIp: '192.168.1.55',
        receiverDevice: 'Android · Chrome',
        summary: '2 files · 100.6 MB',
        createdAt: now,
      ),
    );
    svc.share = demoShare;

    // Animated looping 0% -> 100% demo transfer
    const totalDemoBytes = 1480000000;
    final demoTx = ActiveTransfer(
      id: 'demo-tx-1',
      fileName: '4K_Master_Release_v310.mov',
      peerName: 'MacBook-Pro',
      direction: TransferDirection.send,
      totalBytes: totalDemoBytes,
      encrypted: true,
      sha256Verified: true,
      fileIndex: 1,
      totalFiles: 3,
      transferredBytes: 220000000,
      speedBytesPerSec: 64.2 * 1024 * 1024,
    );
    svc.activeTransfers
      ..clear()
      ..add(demoTx);

    _demoTimer = Timer.periodic(const Duration(milliseconds: 220), (_) {
      if (!mounted) return;
      _demoTick++;
      final wave = 0.5 + 0.5 * sin(_demoTick * 0.25);
      final speed = (52.0 + 26.0 * wave) * 1024 * 1024;
      demoTx.speedBytesPerSec = speed;
      demoTx.transferredBytes =
          (demoTx.transferredBytes + (speed * 0.22).round()) % totalDemoBytes;
      svc.throughput.recordTx((speed * 0.22).round());
      svc.throughput.tick();
      setState(() {});
    });
  }

  void _triggerThemeWave(Offset origin) {
    if (!mounted) return;
    setState(() {
      _themeWaveOrigin = origin;
      _themeWaveId++;
    });
  }

  void _syncStartupStage() {
    final notifier = widget.startupStageNotifier;
    if (notifier == null || notifier.value.ready) return;
    final port = widget.settings.port;
    final tr = widget.settings.tr;
    if (!widget.settings.startOnline) {
      notifier.value = (progress: 1.0, label: tr('statusReady'), ready: true);
      return;
    }
    if (!svc.serverUp) {
      notifier.value = (
        progress: 0.42,
        label: tr('bootBinding').replaceAll('{port}', '$port'),
        ready: false,
      );
      return;
    }
    if (svc.scanning) {
      notifier.value = (progress: 0.78, label: tr('bootScanning'), ready: false);
      return;
    }
    notifier.value = (progress: 1.0, label: tr('statusReady'), ready: true);
  }

  void _dismissToast(String id) {
    _toastTimers.remove(id)?.cancel();
    if (!mounted) return;
    setState(() => _toasts.removeWhere((t) => t.id == id));
  }

  void _resumeToastTimer(String id, {bool isChat = false}) {
    _toastTimers.remove(id)?.cancel();
    _toastTimers[id] = Timer(
      Duration(seconds: isChat ? 6 : 4),
      () => _dismissToast(id),
    );
  }

  void _pushToast({
    required String title,
    required String body,
    String? chatAddress,
  }) {
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_toasts.length}';
    final toast = _BridgeToast(
      id: id,
      title: title,
      body: body,
      chatAddress: chatAddress,
    );
    _toasts.insert(0, toast);
    while (_toasts.length > 3) {
      final removed = _toasts.removeLast();
      _toastTimers.remove(removed.id)?.cancel();
    }
    _resumeToastTimer(id, isChat: chatAddress != null);
  }

  void _selectChat(String? address) {
    _chatAddress = address;
    if (address == null) {
      _unreadChats.clear();
    } else {
      _unreadChats.remove(address);
    }
  }

  void _toggleSidebarCollapsed() {
    widget.settings.update(
      () => widget.settings.sidebarCollapsed = !widget.settings.sidebarCollapsed,
    );
  }

  void _goBack() {
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused.context != null) {
      final editable =
          focused.context!.findAncestorWidgetOfExactType<EditableText>();
      if (editable != null) {
        focused.unfocus();
        return;
      }
    }
    if (_tabHistory.isNotEmpty) {
      final target = _tabHistory.removeLast();
      _selectTab(target, recordHistory: false);
    } else if (_tab != 0) {
      _selectTab(0, recordHistory: false);
    }
  }

  void _selectTab(int index, {bool recordHistory = true}) {
    if (index == 1) index = 0;
    final prevTab = _tab;
    if (recordHistory && prevTab != index) {
      _tabHistory.add(prevTab);
      if (_tabHistory.length > 24) _tabHistory.removeAt(0);
    }
    final targetPrimaryIdx = _kMobileSwipeTabs.indexOf(index);
    final wasInMore = !_kMobileSwipeTabs.contains(prevTab);
    if (targetPrimaryIdx >= 0) {
      _lastPrimaryTab = index;
      if (wasInMore) {
        _mobilePageController.dispose();
        _mobilePageController = PageController(initialPage: targetPrimaryIdx);
      } else if (_mobilePageController.hasClients) {
        final current = _mobilePageController.page?.round() ?? targetPrimaryIdx;
        if (current != targetPrimaryIdx) {
          final instant = widget.settings.liteMode ||
              MediaQuery.disableAnimationsOf(context) ||
              (current - targetPrimaryIdx).abs() > 1;
          if (instant) {
            _mobilePageController.jumpToPage(targetPrimaryIdx);
          } else {
            _programmaticPageJump = true;
            _mobilePageController
                .animateToPage(
                  targetPrimaryIdx,
                  duration: const Duration(milliseconds: 210),
                  curve: Curves.easeOutCubic,
                )
                .whenComplete(() => _programmaticPageJump = false);
          }
        }
      }
    }
    setState(() {
      _prevTab = prevTab;
      _tab = index;
      _moreDragX = 0.0;
      if (index == 6) _selectChat(_chatAddress);
    });
  }
  int _lastPort = 0;
  int _lastScan = 0;
  bool _lastAutoScan = true;

  bool _onHardwareKey(KeyEvent event) {
    if(widget.settings.screenLocked)return false;
    if (event is! KeyDownEvent || !mounted) return false;
    // Never intercept keys while a modal dialog, sheet, or overlay route is open
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;

    if (key == LogicalKeyboardKey.escape) {
      if (_toasts.isNotEmpty) {
        _dismissToast(_toasts.first.id);
        return true;
      }
      if (_tab != 0 || _tabHistory.isNotEmpty) {
        _goBack();
        return true;
      }
      return false;
    }
    if (alt && key == LogicalKeyboardKey.arrowLeft) {
      _goBack();
      return true;
    }
    if (ctrl && key == LogicalKeyboardKey.keyB) {
      _toggleSidebarCollapsed();
      return true;
    }
    if (key == LogicalKeyboardKey.f5) {
      if (svc.online && !svc.scanning) svc.rescan();
      return true;
    }
    if (ctrl) {
      final digitTabs = <LogicalKeyboardKey, int>{
        LogicalKeyboardKey.digit1: 0,
        LogicalKeyboardKey.digit2: 1,
        LogicalKeyboardKey.digit3: 2,
        LogicalKeyboardKey.digit4: 3,
        LogicalKeyboardKey.digit5: 4,
        LogicalKeyboardKey.digit6: 5,
        LogicalKeyboardKey.digit7: 6,
        LogicalKeyboardKey.digit8: 7,
        LogicalKeyboardKey.digit9: 8,
      };
      final tabIdx = digitTabs[key];
      if (tabIdx != null) {
        _selectTab(tabIdx);
        return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    WidgetsBinding.instance.addObserver(this);
    svc = DropService(widget.settings);
    _lastPort = widget.settings.port;
    _lastScan = widget.settings.scanSeconds;
    _lastAutoScan = widget.settings.autoScan;
    svc.addListener(_onChange);
    widget.settings.addListener(_onSettings);
    widget.startupStageNotifier?.value = (
      progress: 0.28,
      label: widget.settings.tr('bootBinding').replaceAll('{port}', '${widget.settings.port}'),
      ready: false,
    );
    svc.start().whenComplete(() {
      if (!kReleaseMode && kLbDemoMode) {
        _initDemoMode();
      }
      _syncStartupStage();
    });
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _recoverAndroidPick());
    }
  }

  @override
  void dispose() {
    _demoTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    for (final timer in _toastTimers.values) {
      timer.cancel();
    }
    _toastTimers.clear();
    WidgetsBinding.instance.removeObserver(this);
    widget.settings.removeListener(_onSettings);
    svc.removeListener(_onChange);
    _mobilePageController.dispose();
    staging.dispose();
    svc.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bg = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    LbClock.instance.setAppLifecycle(state);
    svc.setAppBackgrounded(bg);
    if (mounted) setState(() {});
  }

  void _onSettings() {
    final s = widget.settings;
    if (s.port != _lastPort) {
      _lastPort = s.port;
      svc.stopShare();
      svc.restartServer();
    }
    if (s.scanSeconds != _lastScan || s.autoScan != _lastAutoScan) {
      _lastScan = s.scanSeconds;
      _lastAutoScan = s.autoScan;
      svc.reschedule();
    }
    if (mounted) setState(() {});
  }

  void _onChange() {
    if (!mounted) return;
    _syncStartupStage();
    if (svc._notices.isNotEmpty) {
      for (final notice in svc._notices) {
        final address = notice.chatAddress;
        if (address != null &&
            _tab == 6 &&
            (_chatAddress == null || _chatAddress == address) &&
            !svc._appBackgrounded) {
          continue;
        }
        if (address != null) _unreadChats.add(address);
        if (address != null && svc.chatMutedUntil(address) != null) continue;
        _pushToast(
          title: notice.title,
          body: notice.body,
          chatAddress: address,
        );
      }
      svc._notices.clear();
    }
    setState(() {});
    final r = svc.pending;
    if (r != null && !_dialogOpen) {
      _dialogOpen = true;
      _showRequest(r);
    }
  }

  Future<void> _showRequest(IncomingRequest r) async {
    final total = r.files.fold<int>(0, (a, f) => a + f.size);
    final saveDirPath = widget.settings.saveDir.trim().isNotEmpty
        ? widget.settings.saveDir.trim()
        : (await svc.defaultSaveDir()).path;
    final finalSavePath = widget.settings.groupBySender
        ? p.join(saveDirPath, SecurityGuards.sanitizeFileName(r.from))
        : saveDirPath;
    if (!mounted) {
      _dialogOpen = false;
      svc.resolve(r, false);
      return;
    }
    var watching = false;
    var trustAfterAccept = false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final tr = widget.settings.tr;
        if (!watching) {
          watching = true;
          final route = ModalRoute.of(ctx);
          unawaited(r.decision.future.then((_) {
            if (route != null && route.isActive) {
              route.navigator?.removeRoute(route, false);
            }
          }));
        }
        if (r.connection) {
          final t = LbTokens.of(ctx);
          return LbDialog(
            icon: PhosphorIconsRegular.link,
            iconColor: t.accent,
            title: tr('deskIncoming').replaceAll('{name}', r.from),
            subtitle: tr('deskApprovalInfo'),
            maxWidth: 460,
            actions: [
              LbButton(
                label: tr('transferDecline'),
                variant: LbButtonVariant.ghost,
                onTap: () => Navigator.pop(ctx, false),
              ),
              LbButton(
                label: tr('deskApprove'),
                icon: PhosphorIconsRegular.check,
                onTap: () => Navigator.pop(ctx, true),
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: ShapeDecoration(
                    color: t.raised,
                    shape: lbSquircleShape(
                      LbRadius.sm,
                      side: BorderSide(color: t.rim),
                    ),
                  ),
                  child: Row(
                    children: [
                      const LbAppLogo(size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          svc.alias,
                          style: t.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          PhosphorIconsFill.shieldCheck,
                          size: 20,
                          color: t.accent,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          r.from,
                          textAlign: TextAlign.end,
                          style: t.bodyMedium.copyWith(color: t.accent),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    if (r.peerIp.isNotEmpty) LbChip(label: r.peerIp, mono: true),
                    LbChip(
                      label: r.encrypted ? 'TLS 1.3' : 'LAN',
                      icon: r.encrypted
                          ? PhosphorIconsFill.shieldCheck
                          : PhosphorIconsRegular.wifiHigh,
                      color: r.encrypted ? t.success : t.warn,
                      mono: true,
                    ),
                  ],
                ),
              ],
            ),
          );
        }
        final p = EditorialTheme.of(ctx);
        final t = LbTokens.of(ctx);
        final canOfferTrust = !r.download &&
            !r.unverifiedTrustClaim &&
            (r.peerIp.isNotEmpty || r.peerDeskId.isNotEmpty);
        final countLabel =
            '${r.files.length} ${r.files.length == 1 ? tr('stageFileSingular') : tr('stageFilePlural')}';
        return StatefulBuilder(
          builder: (ctx, setModalState) => Dialog(
            backgroundColor: t.glassStrong,
            surfaceTintColor: t.transparent,
            shape: lbSquircleShape(
              LbRadius.xl,
              side: BorderSide(color: t.hairlineStrong),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500, maxHeight: 620),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header: sender identity + transport security badge
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 18, 14),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: p.accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: p.accent.withValues(alpha: 0.36),
                            ),
                          ),
                          child: Icon(
                            r.download
                                ? Icons.link_rounded
                                : Icons.download_for_offline_rounded,
                            size: 24,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.download
                                    ? '${r.from} wants to download'
                                    : '${r.from} wants to send files',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  BridgeStatusBadge(
                                    label: '$countLabel • ${fmtSize(total)}',
                                    color: p.accent,
                                  ),
                                  BridgeStatusBadge(
                                    label: tr(
                                      r.encrypted
                                          ? 'transferEncryptedBadge'
                                          : 'transferDirectLanBadge',
                                    ),
                                    color: r.encrypted ? p.success : p.inkSecondary,
                                    icon: r.encrypted
                                        ? Icons.lock_rounded
                                        : Icons.lan_rounded,
                                  ),
                                  if (widget.settings.showIps &&
                                      r.peerIp.isNotEmpty)
                                    BridgeStatusBadge(
                                      label: r.peerIp,
                                      color: p.inkMuted,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.border),
                  if (r.unverifiedTrustClaim)
                    Container(
                      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: p.warning.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: p.warning, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('trustUnverifiedWarn'),
                              style: TextStyle(fontSize: 12, color: p.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // Detailed scrollable file manifest
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                        itemCount: r.files.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, idx) {
                          final f = r.files[idx];
                          final dotIdx = f.name.lastIndexOf('.');
                          final ext = (dotIdx > 0 && dotIdx < f.name.length - 1)
                              ? f.name.substring(dotIdx + 1).toUpperCase()
                              : '';
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: p.surfaceRecessed,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              children: [
                                LbFileTile(
                                  fileName: f.name,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        f.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.8,
                                          fontWeight: FontWeight.w700,
                                          color: p.ink,
                                        ),
                                      ),
                                      if (ext.isNotEmpty)
                                        Text(
                                          ext,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: p.accent,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  fmtSize(f.size),
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    fontSize: 11.8,
                                    fontWeight: FontWeight.w600,
                                    color: p.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  // Destination folder & conflict safety details (zero surprises!)
                  if (!r.download)
                    Container(
                      margin: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: p.surfaceRecessed,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.folder_outlined,
                                  size: 15, color: p.accent),
                              const SizedBox(width: 7),
                              Text(
                                '${tr('transferSaveFolder')}: ',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.inkSecondary,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  finalSavePath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                widget.settings.overwrite
                                    ? Icons.warning_amber_rounded
                                    : Icons.verified_user_outlined,
                                size: 14.5,
                                color: widget.settings.overwrite
                                    ? p.warning
                                    : p.success,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  tr(
                                    widget.settings.overwrite
                                        ? 'transferConflictOverwrite'
                                        : 'transferConflictSafe',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.2,
                                    color: widget.settings.overwrite
                                        ? p.warning
                                        : p.inkSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (canOfferTrust) ...[
                            const SizedBox(height: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setModalState(
                                () => trustAfterAccept = !trustAfterAccept,
                              ),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    LbCheckbox(
                                      value: trustAfterAccept,
                                      onChanged: (v) => setModalState(
                                        () => trustAfterAccept = v,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        tr('transferTrustSender'),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: p.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  Divider(height: 1, color: p.border),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        BridgeButton(
                          label: tr('transferDecline'),
                          variant: BridgeButtonVariant.subtle,
                          compact: true,
                          onTap: () =>
                              Navigator.of(ctx, rootNavigator: true).pop(false),
                        ),
                        const SizedBox(width: 10),
                        BridgeButton(
                          label: r.download
                              ? tr('qrApproveBtn')
                              : '${tr('transferAcceptSave')} ($countLabel)',
                          icon: Icons.check_rounded,
                          compact: true,
                          onTap: () =>
                              Navigator.of(ctx, rootNavigator: true).pop(true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    _dialogOpen = false;
    final accepted = ok ?? false;
    if (accepted && trustAfterAccept && !r.unverifiedTrustClaim) {
      final peerDevice = Device(
        r.from,
        r.peerIp,
        '',
        deskId: r.peerDeskId,
        certFingerprint: r.peerFingerprint,
      );
      if (!widget.settings.isDeviceTrusted(peerDevice)) {
        widget.settings.toggleTrustedDevice(peerDevice);
      }
    }
    svc.resolve(r, accepted);
  }

  Future<bool> _pickFilesIntoStaging() async {
    try {
      return await _stagePickedFiles(await FilePicker.pickFiles());
    } catch (_) {
      _showPickerError();
      return false;
    }
  }

  void _showPickerError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.settings.tr('stageProviderError'))),
    );
  }

  Future<void> _recoverAndroidPick() async {
    try {
      if (FilePickerPlatform.instance case final FilePickerAndroid picker) {
        final result = await picker.retrieveLostData();
        if (result == null || !mounted) return;
        if (result.exception != null) {
          _showPickerError();
        } else if (await _stagePickedFiles(result.files) && mounted) {
          await _openStagingModal();
        }
      }
    } catch (_) {
      _showPickerError();
    }
  }

  Future<bool> _stagePickedFiles(List<PlatformFile> files) async {
      if (!mounted || files.isEmpty) return false;
      final items = <StagedFileItem>[];
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        int? len;
        try {
          len = f.lengthSync() ?? await f.length();
        } catch (_) {}
        if (len == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${widget.settings.tr('stageProviderError')} (${f.name})')),
            );
          }
          continue;
        }
        items.add(
          StagedFileItem(
            id: f.path != null && f.path!.isNotEmpty
                ? 'path:${f.path}'
                : 'pf:${DateTime.now().microsecondsSinceEpoch}:$i:${f.name}',
            name: f.name,
            size: len,
            path: f.path,
            streamFactory: () => f.readAsByteStream(),
          ),
        );
      }
      return mounted && staging.addFiles(items) > 0;
  }

  Future<bool> _pickFolderIntoStaging() async {
    try {
      final dirPath = await FilePicker.getDirectoryPath();
      if (dirPath == null || dirPath.isEmpty || !mounted) return false;
      final dir = Directory(dirPath);
      if (!await dir.exists()) return false;
      final paths = <String>[];
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (paths.length >= 400) break;
        if (entity is File) paths.add(entity.path);
      }
      if (paths.isEmpty || !mounted) return false;
      return (await staging.addLocalPaths(paths)) > 0;
    } catch (_) {
      _showPickerError();
      return false;
    }
  }

  Future<void> _handOffStagedToQr() async {
    if (staging.items.isNotEmpty) {
      await svc.stageItemsToQrDraft(staging.items);
    }
    if (mounted) _selectTab(3);
  }

  Future<void> _shareStagedOrPickLink() async {
    if (!svc.online) return;
    if (staging.items.isNotEmpty) {
      final started = await svc.startShareFromStaged(staging.items);
      final s = widget.settings;
      if (started && s.autoCopyLink && svc.shareUrls.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: svc.shareUrls.first));
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(s.tr('linkCopied'))));
        }
      }
      if (mounted && started) {
        _selectTab(3);
        return;
      }
    }
    await _pickAndShare();
  }

  Future<void> _stageClipboardSnippet() async {
    if (staging.isTransferring) return;
    final tr = widget.settings.tr;
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clip?.text?.trim() ?? '';
      if (text.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('transferClipboardEmpty'))),
          );
        }
        return;
      }
      final now = DateTime.now();
      final stamp =
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final name = 'clipboard-$stamp.txt';
      final bytes = Uint8List.fromList(utf8.encode(text));
      staging.addFiles([
        StagedFileItem(
          id: 'clip:${now.microsecondsSinceEpoch}',
          name: name,
          size: bytes.length,
          bytes: bytes,
        ),
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('transferClipboardStaged').replaceAll('{name}', name),
            ),
          ),
        );
      }
    } catch (_) {}
  }

  Future<bool> _confirmSendIfNeeded(String destinationLabel) async {
    if (!widget.settings.confirmSend || !mounted) return true;
    final p = EditorialTheme.of(context);
    final tr = widget.settings.tr;
    final count = staging.totalCount;
    final size = fmtSize(staging.totalBytes);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(tr('confirmSend'),
            style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
        content: Text(
          '$destinationLabel · $count ${count == 1 ? tr('stageFileSingular') : tr('stageFilePlural')} ($size)',
          style: TextStyle(color: p.inkSecondary),
        ),
        actions: [
          BridgeButton(
            label: tr('cancel'),
            variant: BridgeButtonVariant.subtle,
            compact: true,
            onTap: () => Navigator.pop(ctx, false),
          ),
          BridgeButton(
            label: tr('send'),
            icon: Icons.send_rounded,
            compact: true,
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _executeInlineStagedSend() async {
    if (staging.isTransferring) return;
    if (staging.isEmpty) {
      staging.failTransfer(widget.settings.tr('stageTransferFailed'));
      return;
    }
    if (widget.settings.wifiOnlyGuard && svc.myIps.isEmpty) {
      staging.failTransfer(widget.settings.tr('wifiGuardBlocked'));
      return;
    }

    if (staging.isBroadcast) {
      final targets = svc.sortedDevices();
      if (targets.isEmpty) {
        staging.failTransfer(widget.settings.tr('stageTransferFailed'));
        return;
      }
      if (!await _confirmSendIfNeeded(
        widget.settings
            .tr('transferBroadcastAll')
            .replaceAll('{n}', '${targets.length}'),
      )) {
        return;
      }
      staging.beginTransfer();
      var allOk = true;
      for (final target in targets) {
        final ok = await svc.sendStagedFiles(
          target,
          staging.items,
          onProgress: (idx, sentCount) {
            if (!mounted) return;
            staging.updateProgress(
              currentFileIndex: idx,
              sentFilesCount: sentCount,
            );
          },
        );
        if (!mounted) return;
        if (!ok) {
          allOk = false;
          if (svc._sendCancelled) break;
        }
      }
      if (!mounted) return;
      if (allOk) {
        staging.completeTransferSuccess();
      } else {
        staging.failTransfer(
          svc.status.isNotEmpty
              ? svc.status
              : widget.settings.tr('stageTransferFailed'),
          cancelled: svc._sendCancelled,
        );
      }
      return;
    }

    final targetKey = staging.targetKey;
    final current = targetKey != null ? svc.connectedDevice(targetKey) : null;
    if (current == null) {
      staging.failTransfer(widget.settings.tr('stageTransferFailed'));
      return;
    }
    if (!await _confirmSendIfNeeded(current.alias)) return;
    staging.beginTransfer();
    final ok = await svc.sendStagedFiles(
      current,
      staging.items,
      onProgress: (idx, sentCount) {
        if (!mounted) return;
        staging.updateProgress(currentFileIndex: idx, sentFilesCount: sentCount);
      },
    );
    if (!mounted) return;
    if (ok) {
      staging.completeTransferSuccess();
    } else {
      staging.discardAcknowledgedFiles();
      staging.failTransfer(
        svc.status.isNotEmpty
            ? svc.status
            : widget.settings.tr('stageTransferFailed'),
        cancelled: svc._sendCancelled,
      );
    }
  }

  Future<void> _onFilesDropped(List<String> paths) async {
    if(widget.settings.screenLocked)return;
    if (staging.isTransferring) return;
    final added = await staging.addLocalPaths(paths);
    if (added <= 0 || !mounted) return;
    if (staging.targetKey == null) {
      final devs = svc.sortedDevices();
      if (devs.length == 1) {
        final first = devs.single;
        staging.setTarget(
          key: svc.addressOf(first),
          alias: first.alias,
          ip: widget.settings.showIps ? first.ip : '',
        );
      }
    }
    // If user is already inside the inline Sharing or Global Transfer workspace,
    // files appear directly in the staged queue without interrupting with a modal.
    if (!_stagingModalOpen && _tab != 2 && _tab != 5) {
      await _openStagingModal();
    }
  }

  List<StagedTargetOption> _buildTargetOptions() {
    final devs = svc.sortedDevices();
    final showIp = widget.settings.showIps;
    return [
      for (final d in devs)
        StagedTargetOption(
          key: svc.addressOf(d),
          alias: d.alias,
          subtitle: showIp ? d.ip : '',
          isTrusted: widget.settings.isDeviceTrusted(d),
        ),
    ];
  }

  Future<void> _executeStagedSend(BuildContext modalContext) async {
    final targetKey = staging.targetKey;
    final current = targetKey != null ? svc.connectedDevice(targetKey) : null;
    if (staging.isTransferring) return;
    if (current == null || staging.isEmpty) {
      staging.failTransfer(widget.settings.tr('stageTransferFailed'));
      return;
    }
    if (widget.settings.wifiOnlyGuard && svc.myIps.isEmpty) {
      staging.failTransfer(widget.settings.tr('wifiGuardBlocked'));
      return;
    }
    if (!await _confirmSendIfNeeded(current.alias)) return;
    staging.beginTransfer();
    final ok = await svc.sendStagedFiles(
      current,
      staging.items,
      onProgress: (idx, sentCount) {
        if (!mounted) return;
        staging.updateProgress(currentFileIndex: idx, sentFilesCount: sentCount);
      },
    );
    if (!mounted) return;
    if (ok) {
      staging.completeTransferSuccess();
      if (modalContext.mounted && Navigator.of(modalContext).canPop()) {
        Navigator.of(modalContext).pop(true);
      }
    } else {
      staging.discardAcknowledgedFiles();
      staging.failTransfer(
        svc.status.isNotEmpty
            ? svc.status
            : widget.settings.tr('stageTransferFailed'),
        cancelled: svc._sendCancelled,
      );
    }
  }

  Future<void> _openStagingModal() async {
    if (!mounted || _stagingModalOpen) return;
    _stagingModalOpen = true;
    final isWide = !Platform.isAndroid && !Platform.isIOS &&
        MediaQuery.sizeOf(context).width >= kWideBreakpoint;
    try {
      if (isWide) {
        await showLbDialog<bool>(
          context: context,
          barrierDismissible: !staging.isTransferring,
          builder: (ctx) => Dialog(
            key: const ValueKey('staging-dialog'),
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.all(8),
            child: ListenableBuilder(
              listenable: svc,
              builder: (context, _) {
                final outgoing = svc.activeTransfers
                    .where((t) => t.direction == TransferDirection.send)
                    .firstOrNull;
                return FileStagingModal(
                  controller: staging,
                  targetOptions: _buildTargetOptions(),
                  tr: widget.settings.tr,
                  formatBytes: fmtSize,
                  onAddMoreFiles: () async {
                    await _pickFilesIntoStaging();
                  },
                  onStartSend: () => _executeStagedSend(ctx),
                  onCancelTransfer: svc.cancelOutgoingTransfer,
                  onPauseToggle: svc.togglePauseOutgoingTransfer,
                  activeTransfer: outgoing,
                  transferProgress: svc.progress,
                  isDesktopLayout: true,
                );
              },
            ),
          ),
        );
      } else {
        final p = EditorialTheme.of(context);
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: p.card,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            side: BorderSide(color: p.borderStrong),
          ),
          builder: (ctx) => ListenableBuilder(
            listenable: svc,
            builder: (context, _) {
              final outgoing = svc.activeTransfers
                  .where((t) => t.direction == TransferDirection.send)
                  .firstOrNull;
              return FileStagingModal(
                controller: staging,
                targetOptions: _buildTargetOptions(),
                tr: widget.settings.tr,
                formatBytes: fmtSize,
                onAddMoreFiles: () async {
                  await _pickFilesIntoStaging();
                },
                onStartSend: () => _executeStagedSend(ctx),
                onCancelTransfer: svc.cancelOutgoingTransfer,
                onPauseToggle: svc.togglePauseOutgoingTransfer,
                activeTransfer: outgoing,
                transferProgress: svc.progress,
                isDesktopLayout: false,
              );
            },
          ),
        );
      }
    } finally {
      _stagingModalOpen = false;
    }
  }

  Future<void> _pickAndSend(Device d) async {
    if (!svc.online || svc.connectedDevice(svc.addressOf(d)) == null) return;
    staging.setTarget(
      key: svc.addressOf(d),
      alias: d.alias,
      ip: widget.settings.showIps ? d.ip : '',
    );
    if (staging.isEmpty) {
      final picked = await _pickFilesIntoStaging();
      if (!picked && staging.isEmpty) return;
    }
    if (!mounted) return;
    await _openStagingModal();
  }

  Future<void> _pickAndStageAny() async {
    if (!svc.online) return;
    if (staging.targetKey == null) {
      final devs = svc.sortedDevices();
      if (devs.isNotEmpty) {
        final first = devs.first;
        staging.setTarget(
          key: svc.addressOf(first),
          alias: first.alias,
          ip: widget.settings.showIps ? first.ip : '',
        );
      }
    }
    if (staging.isEmpty) {
      final picked = await _pickFilesIntoStaging();
      if (!picked && staging.isEmpty) return;
    }
    if (!mounted) return;
    await _openStagingModal();
  }

  void _openChat(Device device) => _openChatAddress(svc.addressOf(device));

  void _openChatAddress(String address) {
    if (!mounted) return;
    setState(() {
      _selectChat(address);
      _tab = 6;
    });
  }

  void _showConnectionActions(Device device) {
    if (!mounted) return;
    final tr = widget.settings.tr;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.link_rounded),
        title: Text(tr('deskConnected').replaceAll('{name}', device.alias)),
        content: Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.forum_rounded),
              label: Text(tr('bridgeChat')),
              onPressed: () {
                Navigator.pop(context);
                _openChat(device);
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.attach_file_rounded),
              label: Text(tr('send')),
              onPressed: () {
                Navigator.pop(context);
                _pickAndSend(device);
              },
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel')))],
      ),
    );
  }

  Future<void> _pickAndShare() async {
    if (!svc.online) return;
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    await svc.startShare(files);
    final s = widget.settings;
    if (s.autoCopyLink && svc.shareUrls.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: svc.shareUrls.first));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.tr('linkCopied'))));
      }
    }
    if (mounted && svc.share != null) {
      _selectTab(3);
    }
  }

  void _showMobileShareSheet(List<(IconData, IconData, String)> navItems) {
    final t = LbTokens.of(context);
    final tr = widget.settings.tr;
    final shareItems = [
      (
        idx: 2,
        icon: PhosphorIconsRegular.shareNetwork,
        activeIcon: PhosphorIconsDuotone.shareNetwork,
        title: tr('navSharing'),
        sub: tr('stageDropSubtitle'),
        badge: 0,
      ),
      (
        idx: 3,
        icon: PhosphorIconsRegular.qrCode,
        activeIcon: PhosphorIconsDuotone.qrCode,
        title: tr('navQrShare'),
        sub: tr('qrPageSubtitle'),
        badge: svc.pendingQrApprovalCount,
      ),
      (
        idx: 5,
        icon: PhosphorIconsRegular.arrowsLeftRight,
        activeIcon: PhosphorIconsDuotone.arrowsLeftRight,
        title: tr('navTransferCenter'),
        sub: svc.activeTransfers.isEmpty
            ? tr('noActiveTransfers')
            : '${svc.activeTransfers.length} ${tr('active').toLowerCase()}',
        badge: svc.activeTransfers.length,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: t.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final st = LbTokens.of(ctx);
        return Container(
          decoration: ShapeDecoration(
            color: st.isAmoled ? st.sidebar : st.glassStrong,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(LbRadius.xl),
              ),
              side: BorderSide(color: st.hairlineStrong),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: st.rim,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(tr('navSharing').toUpperCase(), style: st.labelCaps),
                      const Spacer(),
                      LbChip(
                        label: (svc.online ? tr('statusOnline') : tr('statusOffline')).toUpperCase(),
                        color: svc.online ? st.success : st.inkFaint,
                        showLed: true,
                        mono: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < shareItems.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _MobileGlassSheetRow(
                      icon: shareItems[i].icon,
                      activeIcon: shareItems[i].activeIcon,
                      title: shareItems[i].title,
                      subtitle: shareItems[i].sub,
                      active: _tab == shareItems[i].idx,
                      badge: shareItems[i].badge,
                      onTap: () {
                        Navigator.pop(ctx);
                        _selectTab(shareItems[i].idx);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showMobileMoreSheet(List<(IconData, IconData, String)> navItems) {
    final t = LbTokens.of(context);
    final tr = widget.settings.tr;
    final ipLine = svc.cfg.showIps && svc.myIps.isNotEmpty
        ? '${svc.myIps.first}:${svc.cfg.port}'
        : ':${svc.cfg.port}';
    final gridItems = [
      (
        idx: 6,
        icon: PhosphorIconsRegular.chatCircle,
        activeIcon: PhosphorIconsDuotone.chatCircle,
        title: tr('navMessages'),
        badge: _unreadChats.length,
        tag: null as String?,
      ),
      (
        idx: 4,
        icon: PhosphorIconsRegular.globeHemisphereWest,
        activeIcon: PhosphorIconsDuotone.globeHemisphereWest,
        title: tr('navGlobalConnect'),
        badge: 0,
        tag: tr('expShort') as String?,
      ),
      (
        idx: 5,
        icon: PhosphorIconsRegular.arrowsLeftRight,
        activeIcon: PhosphorIconsDuotone.arrowsLeftRight,
        title: tr('navTransferCenter'),
        badge: svc.activeTransfers.length,
        tag: null as String?,
      ),
      (
        idx: 7,
        icon: PhosphorIconsRegular.clockCounterClockwise,
        activeIcon: PhosphorIconsDuotone.clockCounterClockwise,
        title: tr('navHistory'),
        badge: 0,
        tag: null as String?,
      ),
      (
        idx: 2,
        icon: PhosphorIconsRegular.shareNetwork,
        activeIcon: PhosphorIconsDuotone.shareNetwork,
        title: tr('navSharing'),
        badge: 0,
        tag: null as String?,
      ),
      (
        idx: 8,
        icon: PhosphorIconsRegular.gearSix,
        activeIcon: PhosphorIconsDuotone.gearSix,
        title: tr('navSettings'),
        badge: 0,
        tag: null as String?,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: t.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final st = LbTokens.of(ctx);
        return Container(
          decoration: ShapeDecoration(
            color: st.isAmoled ? st.sidebar : st.glassStrong,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(LbRadius.xl),
              ),
              side: BorderSide(color: st.hairlineStrong),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: st.rim,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Glass Station Header Card (consistent with Desktop sidebar, zero ugly power icon)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: ShapeDecoration(
                      color: st.raised.withValues(alpha: st.isLight ? 0.80 : 0.60),
                      shape: lbSquircleShape(
                        LbRadius.md,
                        side: BorderSide(
                          color: svc.online
                              ? st.accent.withValues(alpha: 0.28)
                              : st.hairline,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        LbBridgeMark.app(size: 32, offline: !svc.online),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                svc.alias,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: st.section.copyWith(fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ipLine,
                                style: st.monoS.copyWith(
                                  fontSize: 11.2,
                                  color: st.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        LbButton(
                          label: svc.online ? tr('powerOn') : tr('powerOff'),
                          variant: svc.online
                              ? LbButtonVariant.secondary
                              : LbButtonVariant.primary,
                          compact: true,
                          onTap: () {
                            svc.setOnline(!svc.online);
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(tr('mobileQuickHub').toUpperCase(), style: st.labelCaps),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (_, box) {
                      final tileW = (box.maxWidth - 10) / 2;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final item in gridItems)
                            SizedBox(
                              width: tileW,
                              child: _MobileGlassHubTile(
                                icon: item.icon,
                                activeIcon: item.activeIcon,
                                title: item.title,
                                active: _tab == item.idx,
                                badge: item.badge,
                                tag: item.tag,
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _selectTab(item.idx);
                                },
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'LocalBridge v$kVersionBadge · 5ratis & unqale',
                    textAlign: TextAlign.center,
                    style: st.monoS.copyWith(fontSize: 10.5, color: st.inkFaint),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildActivePage() => _buildPageForTab(_tab);

  Widget _buildPageForTab(int tab) {
    switch (tab) {
      case 0:
      case 1:
        return HomeDashboardPage(
          key: const ValueKey('page-0'),
          svc: svc,
          unreadChats: _unreadChats.length,
          onSendFiles: _pickAndStageAny,
          onSendToDevice: _pickAndSend,
          onOpenQrShare: _handOffStagedToQr,
          onCreateLink: _shareStagedOrPickLink,
          onAddDevice: () => _selectTab(4),
          onOpenChat: _openChat,
          onOpenHistory: () => _selectTab(7),
          onOpenSettings: () => _selectTab(8),
          onOpenDevices: () => _selectTab(0),
        );
      case 2:
        return SharingHubPage(
          key: const ValueKey('page-2'),
          svc: svc,
          staging: staging,
          onStageAndSend: _pickAndStageAny,
          onAddFiles: _pickFilesIntoStaging,
          onAddFolder: _pickFolderIntoStaging,
          onExecuteStagedSend: _executeInlineStagedSend,
          onSendToDevice: _pickAndSend,
          onOpenQrShare: _handOffStagedToQr,
          onQuickLinkShare: _shareStagedOrPickLink,
        );
      case 3:
        return QrSharePage(key: const ValueKey('page-3'), svc: svc);
      case 4:
        return GlobalConnectPage(
          key: const ValueKey('page-4'),
          svc: svc,
          onSend: _pickAndSend,
          onOpenChat: _openChat,
          onConnect: _showConnectionActions,
        );
      case 5:
        return GlobalTransferPage(
          key: const ValueKey('page-5'),
          svc: svc,
          staging: staging,
          onSend: _pickAndSend,
          onExecuteStagedSend: _executeInlineStagedSend,
          onAddFiles: _pickFilesIntoStaging,
          onAddFolder: _pickFolderIntoStaging,
          onStageClipboard: _stageClipboardSnippet,
          onShare: _shareStagedOrPickLink,
          onOpenGlobalConnect: () => _selectTab(4),
          onOpenQrShare: _handOffStagedToQr,
          buildAdvancedRules: (ctx) => _sharingSections(ctx, svc.cfg),
        );
      case 6:
        return BridgeChatPage(
          key: const ValueKey('page-6'),
          svc: svc,
          address: _chatAddress,
          onTargetChanged: (address) => setState(() => _selectChat(address)),
          onSendFiles: _pickAndSend,
          onOpenDevices: () => _selectTab(0),
        );
      case 7:
        return HistoryPage(
          key: const ValueKey('page-7'),
          svc: svc,
          onRetry: (item) async {
            final path = item.path;
            if (path == null || path.isEmpty) return;
            await staging.addLocalPaths([path]);
            final match = svc.sortedDevices().where((d) => d.alias == item.peer).firstOrNull;
            if (match != null) {
              staging.setTarget(
                key: svc.addressOf(match),
                alias: match.alias,
                ip: widget.settings.showIps ? match.ip : '',
              );
            }
            if (mounted) _selectTab(5);
          },
        );
      default:
        return SettingsPage(
          key: const ValueKey('page-8'),
          settings: widget.settings,
          svc: svc,
          onThemeWave: _triggerThemeWave,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final navItems = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home_rounded, s.tr('navHome')),
      (Icons.devices_outlined, Icons.devices_rounded, s.tr('navDevices')),
      (Icons.ios_share_outlined, Icons.ios_share_rounded, s.tr('navSharing')),
      (Icons.qr_code_2_outlined, Icons.qr_code_2_rounded, s.tr('navQrShare')),
      (Icons.public_outlined, Icons.public_rounded, s.tr('navGlobalConnect')),
      (Icons.swap_horiz_rounded, Icons.swap_horizontal_circle_rounded, s.tr('navTransferCenter')),
      (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, s.tr('navMessages')),
      (Icons.history_outlined, Icons.history_rounded, s.tr('navHistory')),
      (Icons.settings_outlined, Icons.settings_rounded, s.tr('navSettings')),
    ];
    final disableMotion = reducedMotion || s.liteMode;
    final activePage = TickerMode(
      enabled: !svc._appBackgrounded,
      child: LbPageTransition(
        tabIndex: _tab,
        previousTabIndex: _prevTab,
        child: _buildActivePage(),
      ),
    );
    final floatingToasts = _toasts.isEmpty
        ? null
        : Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: IgnorePointer(
              ignoring: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (final toast in _toasts.take(3)) ...[
                    const SizedBox(height: 8),
                    LbToastBanner(
                      message: '${toast.title}: ${toast.body}',
                      kind: toast.chatAddress != null
                          ? LbToastKind.info
                          : LbToastKind.success,
                      actionLabel: toast.chatAddress != null
                          ? s.tr('bridgeChat')
                          : s.tr('history'),
                      onAction: () {
                        _dismissToast(toast.id);
                        if (toast.chatAddress != null) {
                          _openChatAddress(toast.chatAddress!);
                        } else {
                          _selectTab(7);
                        }
                      },
                      onDismiss: () => _dismissToast(toast.id),
                    ),
                  ],
                ],
              ),
            ),
          );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _goBack,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _goBack,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            _toggleSidebarCollapsed,
        const SingleActivator(LogicalKeyboardKey.f5): () {
          if (svc.online && !svc.scanning) svc.rescan();
        },
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _selectTab(0),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _selectTab(4),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _selectTab(2),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _selectTab(3),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
            _selectTab(4),
        const SingleActivator(LogicalKeyboardKey.digit6, control: true): () =>
            _selectTab(5),
        const SingleActivator(LogicalKeyboardKey.digit7, control: true): () =>
            _selectTab(6),
        const SingleActivator(LogicalKeyboardKey.digit8, control: true): () =>
            _selectTab(7),
        const SingleActivator(LogicalKeyboardKey.digit9, control: true): () =>
            _selectTab(8),
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: _tab == 0 && _tabHistory.isEmpty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _goBack();
          },
          child: LayoutBuilder(
            builder: (context, box) {
              final useSidebar = box.maxWidth >= 720;
              final railMode = s.sidebarCollapsed || box.maxWidth < 1000;
              final ipPort = s.showIps && svc.myIps.isNotEmpty
                  ? '${svc.myIps.first}:${s.port}'
                  : ':${s.port}';
              final sentCount = svc._sentFiles +
                  svc.history.where((h) => h.sent && h.status == 'completed').length;
              final recvCount = svc._receivedFiles +
                  svc.history.where((h) => !h.sent && h.status == 'completed').length;

              if (useSidebar) {
                final t = LbTokens.of(context);
                return Scaffold(
                  body: Stack(
                    fit: StackFit.expand,
                    children: [
                      LbAuroraBackdrop(
                    studio: s.studio, showAurora: s.animateThemes,
                        child: SafeArea(
                          child: Column(
                            children: [
                              if (Platform.isWindows)
                                _CustomTitleBar(
                                  svc: svc,
                                  onGlobalConnect: () => _selectTab(4),
                                  onOpenTransfer: () => _selectTab(5),
                                  onFilesDropped: _onFilesDropped,
                                  sidebarCollapsed: s.sidebarCollapsed,
                                  onToggleSidebar: _toggleSidebarCollapsed,
                                  onThemeWave: _triggerThemeWave,
                                ),
                              Expanded(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    LbSidebar(
                                      activeTab: _tab,
                                      onSelectTab: _selectTab,
                                      deviceAlias: svc.alias,
                                      localIpPort: ipPort,
                                      online: svc.online,
                                      onTogglePower: () =>
                                          svc.setOnline(!svc.online),
                                      railMode: railMode,
                                      showStats: s.showRailStats,
                                      nearbyCount: svc.devices.length,
                                      sentCount: sentCount,
                                      receivedCount: recvCount,
                                      unreadChats: _unreadChats.length,
                                      pendingQrApprovals:
                                          svc.pendingQrApprovalCount,
                                      tr: s.tr,
                                      onOpenAbout: () => _selectTab(8),
                                    ),
                                    Expanded(
                                      child: Stack(
                                        children: [
                                          Align(
                                            alignment: Alignment.topCenter,
                                            child: ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth:
                                                    _tab == 8 ? 1160 : 1280,
                                              ),
                                              child: activePage,
                                            ),
                                          ),
                                          ?floatingToasts,
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (s.showStatusBar)
                                _StatusBar(
                                  svc: svc,
                                  onOpenSettings: () => _selectTab(8),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: LbThemeWaveOverlay(
                          triggerId: _themeWaveId,
                          origin: _themeWaveOrigin,
                          waveColor: t.canvas,
                          accentColor: t.accent,
                        ),
                      ),
                    ],
                  ),
                );
              }
          // Native adaptive mobile navigation with live 1:1 parallax depth swipe PageView
          final isPrimaryMobileTab = _kMobileSwipeTabs.contains(_tab);
          final Widget mobileBody = isPrimaryMobileTab
              ? PageView.builder(
                  key: const ValueKey('mobile-swipe-pager'),
                  controller: _mobilePageController,
                  physics: s.swipeNavigation
                      ? const BouncingScrollPhysics(
                          parent: PageScrollPhysics(),
                        )
                      : const NeverScrollableScrollPhysics(),
                  allowImplicitScrolling: false,
                  itemCount: _kMobileSwipeTabs.length,
                  onPageChanged: (pageIdx) {
                    if (_programmaticPageJump) return;
                    final nextTab = _kMobileSwipeTabs[pageIdx];
                    if (_tab != nextTab) {
                      if (s.haptics) HapticFeedback.selectionClick();
                      setState(() {
                        _prevTab = _tab;
                        _tab = nextTab;
                        _lastPrimaryTab = nextTab;
                        if (nextTab == 6) _selectChat(_chatAddress);
                      });
                    }
                  },
                  itemBuilder: (ctx, i) {
                    final pageTab = _kMobileSwipeTabs[i];
                    final pageChild = TickerMode(
                      enabled: !svc._appBackgrounded && _tab == pageTab,
                      child: _buildPageForTab(pageTab),
                    );
                    return AnimatedBuilder(
                      animation: _mobilePageController,
                      child: pageChild,
                      builder: (context, child) {
                        double delta = 0.0;
                        if (!disableMotion) {
                          double pageVal = _kMobileSwipeTabs
                              .indexOf(_tab)
                              .clamp(0, _kMobileSwipeTabs.length - 1)
                              .toDouble();
                          if (_mobilePageController.hasClients &&
                              _mobilePageController.position.haveDimensions) {
                            pageVal = _mobilePageController.page ?? pageVal;
                          }
                          delta = (i - pageVal).abs().clamp(0.0, 1.0);
                        }
                        final scale = 1.0 - (delta * 0.045);
                        final opacity = (1.0 - (delta * 0.30)).clamp(0.0, 1.0);
                        final liftY = delta * 8.0;
                        return Opacity(
                          opacity: opacity,
                          child: Transform.translate(
                            offset: Offset(0, liftY),
                            child: Transform.scale(
                              scale: scale,
                              child: child,
                            ),
                          ),
                        );
                      },
                    );
                  },
                )
              : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (details) {
                    if (disableMotion) return;
                    if (details.delta.dx > 0 || _moreDragX > 0) {
                      setState(() {
                        _moreDragX = (_moreDragX + details.delta.dx).clamp(0.0, 140.0);
                      });
                    }
                  },
                  onHorizontalDragCancel: () {
                    if (_moreDragX != 0) setState(() => _moreDragX = 0.0);
                  },
                  onHorizontalDragEnd: (details) {
                    final v = details.primaryVelocity ?? 0;
                    final shouldPop = v > 380 || _moreDragX > 76;
                    if (shouldPop) {
                      if (s.haptics) HapticFeedback.selectionClick();
                      _selectTab(_lastPrimaryTab);
                    } else if (_moreDragX != 0) {
                      setState(() => _moreDragX = 0.0);
                    }
                  },
                  child: Stack(
                    children: [
                      AnimatedContainer(
                        duration: _moreDragX > 0 || disableMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        transform: Matrix4.translationValues(_moreDragX, 0, 0),
                        child: Opacity(
                          opacity: (1.0 - (_moreDragX / 360.0)).clamp(0.62, 1.0),
                          child: activePage,
                        ),
                      ),
                      if (_moreDragX > 14 && !disableMotion)
                        Positioned(
                          left: 10,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: Opacity(
                              opacity: ((_moreDragX - 14) / 60.0).clamp(0.0, 1.0),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: EditorialTheme.of(context)
                                      .accent
                                      .withValues(alpha: 0.22),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: EditorialTheme.of(context)
                                        .accent
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                                child: Icon(
                                  Icons.chevron_left_rounded,
                                  size: 22,
                                  color: EditorialTheme.of(context).accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
          final mobileTokens = LbTokens.of(context);
          final activeTransferProg = svc.activeTransfers.isNotEmpty
              ? svc.activeTransfers.first.progress
              : null;
          final mobileDark = !mobileTokens.isLight;
          final overlayStyle = SystemUiOverlayStyle(
            statusBarColor: mobileTokens.transparent,
            statusBarIconBrightness:
                mobileDark ? Brightness.light : Brightness.dark,
            statusBarBrightness:
                mobileDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: mobileTokens.transparent,
            systemNavigationBarIconBrightness:
                mobileDark ? Brightness.light : Brightness.dark,
          );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: LbAuroraBackdrop(
              studio: s.studio,
              showAurora: s.animateThemes,
              child: Scaffold(
              backgroundColor: mobileTokens.transparent,
              extendBody: s.floatingMobileDock,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  SafeArea(
                      bottom: false,
                      child: Stack(
                        children: [
                          Column(
                            children: [
                              if (Platform.isWindows)
                                _CustomTitleBar(
                                  svc: svc,
                                  onGlobalConnect: () => _selectTab(4),
                                  onOpenTransfer: () => _selectTab(5),
                                  onFilesDropped: _onFilesDropped,
                                  onThemeWave: _triggerThemeWave,
                                ),
                              LbMobileTopBar(
                                alias: svc.alias,
                                ipPort: ipPort,
                                online: svc.online,
                                isDark: mobileDark,
                                activeTab: _tab,
                                unreadChats: _unreadChats.length,
                                activeTransferProgress: activeTransferProg,
                                onTogglePower: () =>
                                    svc.setOnline(!svc.online),
                                onOpenChat: () => _selectTab(6),
                                onToggleThemeWithOrigin: (origin) {
                                  _triggerThemeWave(origin);
                                  s.update(() {
                                    s.studio = null;
                                    s.themeMode = mobileDark
                                        ? ThemeMode.light
                                        : ThemeMode.dark;
                                    if (!mobileDark) s.amoled = false;
                                  });
                                },
                                onOpenSettings: () => _selectTab(8),
                                tr: s.tr,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    bottom: s.floatingMobileDock ? 84 : 0,
                                  ),
                                  child: mobileBody,
                                ),
                              ),
                            ],
                          ),
                          ?floatingToasts,
                        ],
                      ),
                  ),
                  Positioned.fill(
                    child: LbThemeWaveOverlay(
                      triggerId: _themeWaveId,
                      origin: _themeWaveOrigin,
                      waveColor: mobileTokens.canvas,
                      accentColor: mobileTokens.accent,
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: LbMobileDeckBar(
                activeTab: _tab,
                onSelectTab: _selectTab,
                onSendTap: _pickAndStageAny,
                onOpenShareSheet: () => _showMobileShareSheet(navItems),
                onOpenMoreSheet: () => _showMobileMoreSheet(navItems),
                unreadChats: _unreadChats.length,
                pendingApprovals: svc.pendingQrApprovalCount,
                floating: s.floatingMobileDock,
                activeTransferProgress: activeTransferProg,
                onHaptic: s.haptics && s.hapticStrength > 0
                    ? () {
                        if (s.hapticStrength >= 2) {
                          HapticFeedback.mediumImpact();
                        } else {
                          HapticFeedback.selectionClick();
                        }
                      }
                    : null,
                tr: s.tr,
              ),
              ),
            ),
          );
        },
      ),
    ),
    ),
    );
  }
}

/// Bespoke top-right studio notification toast overlay for incoming Bridge Chat
/// messages and received files (hover pauses auto-dismiss, click opens chat/history).
/// (CPU %, live Working Set RAM, transfer throughput, port, 1-click Lite/Potato mode, and security).
class _StatusBar extends StatelessWidget {
  final DropService svc;
  final VoidCallback onOpenSettings;
  const _StatusBar({required this.svc, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final s = svc.cfg;
    final tr = s.tr;
    final ramMb = (ProcessInfo.currentRss / (1024 * 1024)).round();

    return LbStatusBar(
      online: svc.online,
      serverUp: svc.serverUp,
      ramText: '$ramMb MB',
      downText: fmtSpeed(svc.throughput.currentRxBytesPerSec),
      upText: fmtSpeed(svc.throughput.currentTxBytesPerSec),
      port: s.port,
      version: 'v$kVersionBadge',
      liteMode: s.liteMode,
      protectedMode: svc.cfg.protectMode,
      receiveLabel: svc.receiveLabel,
      onOpenDiagnostics: () => showDialog<void>(
        context: context,
        builder: (_) => _DiagnosticsDialog(svc: svc),
      ),
      onToggleLiteMode: () {
        s.setLiteMode(!s.liteMode);
        svc.reschedule();
      },
      onOpenSecuritySettings: onOpenSettings,
      tr: tr,
    );
  }
}

/// (PINs, remote keys, session tokens) before copying reports.
class _DiagnosticsDialog extends StatefulWidget {
  final DropService svc;
  const _DiagnosticsDialog({required this.svc});

  @override
  State<_DiagnosticsDialog> createState() => _DiagnosticsDialogState();
}

class _DiagnosticsDialogState extends State<_DiagnosticsDialog> {
  static const _ch = MethodChannel('localbridge/window');
  Timer? _timer;
  double? _cpuPercent;
  int _ramMb = (ProcessInfo.currentRss / (1024 * 1024)).round();
  int? _privateRamMb;

  @override
  void initState() {
    super.initState();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_sample());
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (mounted) unawaited(_sample());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sample() async {
    double? nextCpu = _cpuPercent;
    int nextRamMb = (ProcessInfo.currentRss / (1024 * 1024)).round();
    int? nextPrivateMb = _privateRamMb;
    if (Platform.isWindows) {
      try {
        final res = await _ch.invokeMapMethod<String, dynamic>('getPerfStats');
        if (res != null) {
          final ws = res['workingSetBytes'];
          if (ws is num && ws > 0) nextRamMb = (ws / (1024 * 1024)).round();
          final priv = res['privateBytes'];
          if (priv is num && priv > 0) nextPrivateMb = (priv / (1024 * 1024)).round();
          final cpu = res['cpuPercent'];
          if (cpu is num) nextCpu = cpu.toDouble().clamp(0.0, 100.0);
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _cpuPercent = nextCpu;
      _ramMb = nextRamMb;
      _privateRamMb = nextPrivateMb;
    });
  }

  String _buildScrubbedReport() {
    final s = widget.svc;
    final lines = <String>[
      '$kAppName v$kVersion (${Platform.operatingSystem})',
      'Protocol: v$kLocalBridgeProtocolVersion (compat v$kLocalBridgeMinProtocolVersion+)',
      'Online: ${s.online} | HTTP Server: ${s.serverUp} (:${s.cfg.port}) | TLS: ${s.tlsActive ? "active (:${s.tlsPort})" : "inactive"}',
      'Peers discovered: ${s.devices.length} | Active transfers: ${s.activeTransfers.length}',
      'Queue jobs: ${s.transferQueue.jobs.length} (interrupted: ${s.transferQueue.interruptedJobs.length})',
      'Active QR share: ${s.share != null ? "yes (${s.share!.items.length} items, pin=${(s.share!.pin ?? "").isNotEmpty}, approval=${s.share!.requireApproval})" : "no"}',
      'Lite mode: ${s.cfg.liteMode} | Bandwidth limit: ${s.cfg.bandwidthLimitKBps > 0 ? "${s.cfg.bandwidthLimitKBps} KB/s" : "unlimited"}',
      'Working Set RAM: $_ramMb MB | Private Commit RAM: ${_privateRamMb != null ? "$_privateRamMb MB" : "n/a"} | CPU: ${_cpuPercent?.toStringAsFixed(1) ?? "n/a"}%',
      'Secrets/PINs/Tokens: [REDACTED]',
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    final tr = widget.svc.cfg.tr;
    final s = widget.svc;

    Widget row(String label, String value, {Color? valueColor}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12.5, color: p.inkSecondary),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: valueColor ?? p.ink,
                ),
              ),
            ],
          ),
        );

    return AlertDialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.borderStrong),
      ),
      title: Row(
        children: [
          Icon(Icons.monitor_heart_outlined, size: 19, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('diagnosticsTitle'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
                ),
                Text(
                  tr('diagnosticsSub'),
                  style: TextStyle(fontSize: 11.5, color: p.inkMuted, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(tr('diagAppRam'), '$_ramMb MB'),
            row(tr('diagPrivateMem'), _privateRamMb != null ? '$_privateRamMb MB' : '—'),
            row(tr('diagAppCpu'), _cpuPercent != null ? '${_cpuPercent!.toStringAsFixed(1)}%' : '—'),
            Divider(color: p.border, height: 14),
            row(tr('diagProtocol'), 'v$kLocalBridgeProtocolVersion (v$kLocalBridgeMinProtocolVersion+)'),
            row(tr('diagPorts'), ':${s.cfg.port} / ${s.tlsActive ? ":${s.tlsPort}" : tr('off')}'),
            row(tr('diagPeers'), '${s.devices.length}'),
            row(tr('diagJobs'),
                '${s.activeTransfers.length} / ${s.transferQueue.interruptedJobs.length}',
                valueColor: s.transferQueue.hasInterrupted ? p.warning : p.ink),
            row(tr('liteModeShort'), s.cfg.liteMode ? tr('enabled') : tr('disabled')),
          ],
        ),
      ),
      actions: [
        BridgeButton(
          label: tr('diagnosticsCopySummary'),
          icon: Icons.copy_rounded,
          variant: BridgeButtonVariant.secondary,
          compact: true,
          onTap: () {
            Clipboard.setData(ClipboardData(text: _buildScrubbedReport()));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr('diagnosticsCopied'))),
            );
          },
        ),
        BridgeButton(
          label: tr('inspectorClose'),
          compact: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Legacy status bar perf widget kept for test compatibility (no longer mounted
/// perpetually in the main shell to guarantee 0% idle CPU polling).
class _StatusPerfMetrics extends StatefulWidget {
  final bool isTurkish;
  final String cpuPrefix;
  final String ramLabel;
  final String tooltip;
  final bool liteMode;
  const _StatusPerfMetrics({
    required this.isTurkish,
    required this.cpuPrefix,
    required this.ramLabel,
    required this.tooltip,
    required this.liteMode,
  });

  @override
  State<_StatusPerfMetrics> createState() => _StatusPerfMetricsState();
}

class _StatusPerfMetricsState extends State<_StatusPerfMetrics>
    with WidgetsBindingObserver {
  static const _ch = MethodChannel('localbridge/window');
  Timer? _timer;
  double? _cpuPercent;
  int _ramMb = (ProcessInfo.currentRss / (1024 * 1024)).round();
  int _lastProcTicks = -1;
  int _lastWallMs = 0;

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final interval = Duration(seconds: widget.liteMode ? 8 : 3);
    _timer = Timer.periodic(interval, (_) {
      if (mounted) unawaited(_sample());
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_sample());
      _restartTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(_sample());
        _restartTimer();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void didUpdateWidget(covariant _StatusPerfMetrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liteMode != widget.liteMode) {
      _restartTimer();
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted) unawaited(_sample());
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sample() async {
    double? nextCpu = _cpuPercent;
    int nextRamMb = (ProcessInfo.currentRss / (1024 * 1024)).round();
    if (Platform.isWindows) {
      try {
        final res = await _ch.invokeMapMethod<String, dynamic>('getPerfStats');
        if (res != null) {
          final ws = res['workingSetBytes'];
          if (ws is num && ws > 0) {
            nextRamMb = (ws / (1024 * 1024)).round();
          }
          final cpu = res['cpuPercent'];
          if (cpu is num) {
            nextCpu = cpu.toDouble().clamp(0.0, 100.0);
          }
        }
      } catch (_) {}
    } else if (Platform.isAndroid || Platform.isLinux) {
      try {
        final raw = await File('/proc/self/stat').readAsString();
        final rp = raw.lastIndexOf(')');
        if (rp > 0 && rp + 2 < raw.length) {
          final fields = raw.substring(rp + 2).trim().split(RegExp(r'\s+'));
          if (fields.length > 13) {
            final ticks = (int.tryParse(fields[11]) ?? 0) +
                (int.tryParse(fields[12]) ?? 0);
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (_lastProcTicks >= 0 && nowMs > _lastWallMs && ticks >= _lastProcTicks) {
              final dtSec = (nowMs - _lastWallMs) / 1000.0;
              final cores = Platform.numberOfProcessors.clamp(1, 128);
              nextCpu = (((ticks - _lastProcTicks) / 100.0) / (dtSec * cores) * 100.0)
                  .clamp(0.0, 100.0);
            }
            _lastProcTicks = ticks;
            _lastWallMs = nowMs;
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    if (nextRamMb != _ramMb || nextCpu != _cpuPercent) {
      setState(() {
        _ramMb = nextRamMb;
        _cpuPercent = nextCpu;
      });
    }
  }

  Future<void> _trimNow() async {
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
    if (Platform.isWindows) {
      try {
        await _ch.invokeMethod<void>('trimMemory');
      } catch (_) {}
    }
    await _sample();
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    final cpuVal = _cpuPercent ?? 0.0;
    final cpuText = cpuVal < 10.0
        ? cpuVal.toStringAsFixed(1)
        : cpuVal.round().toString();
    final cpuLabel = widget.isTurkish
        ? '${widget.cpuPrefix} %$cpuText'
        : '${widget.cpuPrefix} $cpuText%';
    final ramText = '${widget.ramLabel} $_ramMb MB';

    return Tooltip(
      message: widget.tooltip,
      child: InkWell(
        key: const ValueKey('status-perf-metrics'),
        borderRadius: BorderRadius.circular(7),
        onTap: _trimNow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.developer_board_rounded, size: 13.5, color: p.inkMuted),
              const SizedBox(width: 4),
              Text(
                cpuLabel,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: cpuVal >= 25.0 ? p.warning : p.inkSecondary,
                ),
              ),
              const SizedBox(width: 11),
              Icon(Icons.memory_rounded, size: 13.5, color: p.inkMuted),
              const SizedBox(width: 4),
              Text(
                ramText,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showRemoteDialog(
  BuildContext context,
  DropService svc, {
  void Function(Device)? onConnect,
  String initialAddress = '',
  String initialKey = '',
  bool forChat = false,
}) async {
  await showLbDialog<void>(
    context: context,
    builder: (_) => _RemoteConnectDialog(
      svc: svc,
      onConnect: onConnect,
      initialAddress: initialAddress,
      initialKey: initialKey,
      forChat: forChat,
    ),
  );
}

class _RemoteConnectDialog extends StatefulWidget {
  final DropService svc;
  final void Function(Device)? onConnect;
  final String initialAddress;
  final String initialKey;
  final bool forChat;

  const _RemoteConnectDialog({
    required this.svc,
    required this.onConnect,
    required this.initialAddress,
    required this.initialKey,
    required this.forChat,
  });

  @override
  State<_RemoteConnectDialog> createState() => _RemoteConnectDialogState();
}

class _RemoteConnectDialogState extends State<_RemoteConnectDialog> {
  late final TextEditingController _addr =
      TextEditingController(text: widget.initialAddress);
  late final TextEditingController _key =
      TextEditingController(text: widget.initialKey);
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _addr.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.svc.cfg;
    final p = EditorialTheme.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.borderStrong),
      ),
      title: Text(
        s.tr(widget.forChat ? 'globalChatConnect' : 'remoteConnect'),
        style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
      ),
      content: SizedBox(
        width: 390,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.tr(widget.forChat ? 'globalChatHelp' : 'remoteConnectHelp'),
              style: TextStyle(color: p.inkSecondary, fontSize: 13, height: 1.45),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _addr,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: s.tr('remoteAddrHint'),
                prefixIcon: const Icon(Icons.public_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _key,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: s.tr('remoteKeyHint'),
                prefixIcon: const Icon(Icons.vpn_key_outlined),
              ),
              obscureText: true,
            ),
            if (_err != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _err!,
                  style: TextStyle(color: p.danger, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.tr('cancel')),
        ),
        _GradButton(
          label: _busy ? '...' : s.tr('remoteConnectBtn'),
          icon: Icons.link_rounded,
          compact: true,
          onTap: () async {
            if (_busy) return;
            setState(() {
              _busy = true;
              _err = null;
            });
            final result = await widget.svc.connectDesk(_addr.text, _key.text);
            if (!mounted) return;
            if (result.device case final device?) {
              if (context.mounted) Navigator.pop(context);
              widget.onConnect?.call(device);
              return;
            }
            setState(() {
              _busy = false;
              _err = s.tr(result.error!);
            });
          },
        ),
      ],
    );
  }
}

Future<void> openGithub(BuildContext context, [String url = 'https://github.com/unqale']) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the browser, link copied')),
    );
  }
}

class _AdaptiveColumns extends StatelessWidget {
  final List<Widget> children;
  final int maxColumns;
  const _AdaptiveColumns({
    required this.children,
    this.maxColumns = 2,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        var cols = box.maxWidth >= 960 ? 3 : (box.maxWidth >= kTwoColWidth - 32 ? 2 : 1);
        cols = min(cols, maxColumns);
        if (cols == 1 || children.length < 2) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        }
        final buckets = List.generate(cols, (_) => <Widget>[]);
        for (var i = 0; i < children.length; i++) {
          buckets[i % cols].add(children[i]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < cols; c++) ...[
              if (c > 0) const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: buckets[c],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}


class _GradButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool compact;
  const _GradButton({required this.label, this.icon, this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return BridgeButton(
      label: label,
      icon: icon,
      onTap: onTap,
      compact: compact,
      variant: BridgeButtonVariant.primary,
    );
  }
}

IconData _toSpanIcon(IconData icon) {
  if (icon.fontFamily == 'PhosphorRegular' || icon.fontFamily == 'PhosphorFill') {
    return icon;
  }
  final code = icon.codePoint;
  if (code == Icons.tune_rounded.codePoint) return PhosphorIconsRegular.slidersHorizontal;
  if (code == Icons.badge_outlined.codePoint) return PhosphorIconsRegular.user;
  if (code == Icons.translate_rounded.codePoint) return PhosphorIconsRegular.globe;
  if (code == Icons.power_settings_new_rounded.codePoint) return PhosphorIconsRegular.power;
  if (code == Icons.schedule_rounded.codePoint || code == Icons.timer_outlined.codePoint) return PhosphorIconsRegular.clock;
  if (code == Icons.sort_rounded.codePoint || code == Icons.format_list_numbered_rounded.codePoint) return PhosphorIconsRegular.rows;
  if (code == Icons.restart_alt_rounded.codePoint || code == Icons.refresh_rounded.codePoint || code == Icons.update_rounded.codePoint) return PhosphorIconsRegular.arrowCounterClockwise;
  if (code == Icons.palette_outlined.codePoint) return PhosphorIconsRegular.palette;
  if (code == Icons.bolt_rounded.codePoint) return PhosphorIconsRegular.lightning;
  if (code == Icons.radar_rounded.codePoint || code == Icons.podcasts_rounded.codePoint || code == Icons.wifi_tethering_rounded.codePoint) return PhosphorIconsRegular.broadcast;
  if (code == Icons.view_compact_rounded.codePoint || code == Icons.call_to_action_outlined.codePoint || code == Icons.dock_rounded.codePoint) return PhosphorIconsRegular.squaresFour;
  if (code == Icons.wb_sunny_outlined.codePoint) return PhosphorIconsRegular.sun;
  if (code == Icons.swipe_rounded.codePoint) return PhosphorIconsRegular.arrowsLeftRight;
  if (code == Icons.show_chart_rounded.codePoint) return PhosphorIconsRegular.gauge;
  if (code == Icons.wifi_lock_rounded.codePoint) return PhosphorIconsRegular.shieldCheck;
  if (code == Icons.content_copy_rounded.codePoint) return PhosphorIconsRegular.copy;
  if (code == Icons.touch_app_outlined.codePoint) return PhosphorIconsRegular.sparkle;
  if (code == Icons.slow_motion_video_rounded.codePoint || code == Icons.blur_on_rounded.codePoint) return PhosphorIconsRegular.sparkle;
  if (code == Icons.bar_chart_rounded.codePoint || code == Icons.speed_rounded.codePoint) return PhosphorIconsRegular.gauge;
  if (code == Icons.ads_click_rounded.codePoint || code == Icons.mouse_outlined.codePoint) return PhosphorIconsRegular.compass;
  if (code == Icons.format_size_rounded.codePoint) return PhosphorIconsRegular.fileText;
  if (code == Icons.download_rounded.codePoint) return PhosphorIconsRegular.downloadSimple;
  if (code == Icons.star_outline_rounded.codePoint) return PhosphorIconsRegular.star;
  if (code == Icons.data_usage_rounded.codePoint) return PhosphorIconsRegular.hardDrive;
  if (code == Icons.folder_outlined.codePoint || code == Icons.folder_open_rounded.codePoint || code == Icons.folder_open_outlined.codePoint || code == Icons.folder_copy_outlined.codePoint) return PhosphorIconsRegular.folder;
  if (code == Icons.file_copy_outlined.codePoint || code == Icons.content_copy_outlined.codePoint || code == Icons.copy_rounded.codePoint) return PhosphorIconsRegular.copy;
  if (code == Icons.send_outlined.codePoint) return PhosphorIconsRegular.paperPlaneTilt;
  if (code == Icons.task_alt_rounded.codePoint) return PhosphorIconsRegular.checkCircle;
  if (code == Icons.link_rounded.codePoint || code == Icons.add_link_rounded.codePoint) return PhosphorIconsRegular.link;
  if (code == Icons.wifi_rounded.codePoint || code == Icons.lan_outlined.codePoint) return PhosphorIconsRegular.wifiHigh;
  if (code == Icons.vpn_lock_rounded.codePoint || code == Icons.lock_outline_rounded.codePoint || code == Icons.pin_outlined.codePoint) return PhosphorIconsRegular.lock;
  if (code == Icons.public_rounded.codePoint || code == Icons.travel_explore_rounded.codePoint) return PhosphorIconsRegular.globeHemisphereWest;
  if (code == Icons.vpn_key_outlined.codePoint) return PhosphorIconsRegular.key;
  if (code == Icons.dns_rounded.codePoint) return PhosphorIconsRegular.hardDrives;
  if (code == Icons.delete_outline_rounded.codePoint || code == Icons.clear_all_rounded.codePoint) return PhosphorIconsRegular.trash;
  if (code == Icons.warning_amber_rounded.codePoint) return PhosphorIconsRegular.warning;
  if (code == Icons.verified_user_outlined.codePoint) return PhosphorIconsRegular.shieldCheck;
  if (code == Icons.shield_outlined.codePoint) return PhosphorIconsRegular.shield;
  if (code == Icons.devices_other_rounded.codePoint) return PhosphorIconsRegular.devices;
  if (code == Icons.visibility_off_outlined.codePoint) return PhosphorIconsRegular.eyeSlash;
  if (code == Icons.notifications_none_rounded.codePoint || code == Icons.volume_up_outlined.codePoint) return PhosphorIconsRegular.bell;
  if (code == Icons.vibration_rounded.codePoint) return PhosphorIconsRegular.deviceMobile;
  if (code == Icons.history_rounded.codePoint) return PhosphorIconsRegular.clockCounterClockwise;
  if (code == Icons.help_outline_rounded.codePoint || code == Icons.info_outline_rounded.codePoint) return PhosphorIconsRegular.info;
  if (code == Icons.code_rounded.codePoint) return PhosphorIconsRegular.code;
  if (code == Icons.edit_outlined.codePoint) return PhosphorIconsRegular.pencilSimple;
  if (code == Icons.open_in_new_rounded.codePoint) return PhosphorIconsRegular.arrowUpRight;
  if (code == Icons.search_rounded.codePoint) return PhosphorIconsRegular.magnifyingGlass;
  if (code == Icons.close_rounded.codePoint) return PhosphorIconsRegular.x;
  if (code == Icons.chevron_right_rounded.codePoint) return PhosphorIconsRegular.caretRight;
  if (code == Icons.qr_code_2_rounded.codePoint) return PhosphorIconsRegular.qrCode;
  if (code == Icons.message_outlined.codePoint || code == Icons.chat_bubble_outline_rounded.codePoint) return PhosphorIconsRegular.chatCircle;
  return PhosphorIconsRegular.gearSix;
}

class _Ic extends StatelessWidget {
  final IconData icon;
  const _Ic(this.icon);

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Icon(_toSpanIcon(icon), size: 18, color: t.inkFaint);
  }
}

// ------------------------------------------------------------ Devices page

class DevicesPage extends StatelessWidget {
  final DropService svc;
  final void Function(Device) onSend;
  final VoidCallback onShare;
  final void Function(Device) onChat;
  final void Function(Device) onConnect;

  const DevicesPage({
    super.key,
    required this.svc,
    required this.onSend,
    required this.onShare,
    required this.onChat,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    return DevicesStudioPage(
      svc: svc,
      onSend: onSend,
      onShare: onShare,
      onChat: onChat,
      onConnect: onConnect,
    );
  }
}

// ------------------------------------------------------------ AnyDesk-style Quick Desk card

class _DeskCodeCard extends StatefulWidget {
  final DropService svc;
  final void Function(Device) onConnect;

  const _DeskCodeCard({
    required this.svc,
    required this.onConnect,
  });

  bool get showOwnCode => true;

  @override
  State<_DeskCodeCard> createState() => _DeskCodeCardState();
}

class _DeskCodeCardState extends State<_DeskCodeCard> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String _stage = 'globalStateIdle';
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _stage = 'globalStateSearching';
    });
    final waitTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _busy) {
        setState(() => _stage = 'globalStateWaitingApproval');
      }
    });
    final result = await widget.svc.connectDesk(code);
    waitTimer.cancel();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
      _stage = result.device != null
          ? 'globalStateConnected'
          : 'globalStateFailed';
    });
    if (result.device case final device?) {
      _codeCtrl.clear();
      widget.onConnect(device);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    final svc = widget.svc;
    final tr = svc.cfg.tr;
    final cs = Theme.of(context).colorScheme;
    final code = svc.deskCode;
    final available = svc.online && svc.serverUp;

    final deskInputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: p.borderStrong),
    );
    final deskInputFocus = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: p.accent, width: 1.3),
    );

    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.borderStrong,
          width: 1,
        ),
        boxShadow: p.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, box) {
            final horizontalInput = box.maxWidth >= 420;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: p.surfaceRecessed,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: p.borderStrong,
                            ),
                          ),
                          child: Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 19,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: max(120.0, box.maxWidth - 210),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('deskTitle'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tr(available ? 'deskHelp' : 'deskOffline'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (widget.showOwnCode)
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      decoration: BoxDecoration(
                        color: p.surfaceRecessed,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: p.borderStrong,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tr('deskOwnCode'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: p.inkMuted,
                                ),
                              ),
                              SelectableText(
                                code.isEmpty ? '—' : code,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  fontSize: 14.5,
                                  color: p.ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 4),
                          BridgeIconButton(
                            tooltip: tr('copyLink'),
                            icon: Icons.copy_rounded,
                            size: 30,
                            iconSize: 16,
                            color: p.inkSecondary,
                            onTap: code.isEmpty
                                ? null
                                : () {
                                    Clipboard.setData(ClipboardData(text: code));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(tr('copied'))),
                                    );
                                  },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                if (horizontalInput)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          enabled: available && !_busy,
                          textCapitalization: TextCapitalization.characters,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontFeatures: const [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: p.ink,
                          ),
                          decoration: InputDecoration(
                            labelText: tr('deskTitle'),
                            hintText: 'ABCD-EFGH',
                            prefixIcon: const Icon(Icons.link_rounded, size: 19),
                            isDense: true,
                            filled: true,
                            fillColor: p.surfaceRecessed,
                            border: deskInputBorder,
                            enabledBorder: deskInputBorder,
                            focusedBorder: deskInputFocus,
                          ),
                          onSubmitted: (_) => _connect(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 156,
                        child: BridgeButton(
                          label: _busy ? '…' : tr('remoteConnectBtn'),
                          icon: Icons.link_rounded,
                          busy: _busy,
                          onTap: available && !_busy ? _connect : null,
                        ),
                      ),
                    ],
                  )
                else ...[
                  TextField(
                    controller: _codeCtrl,
                    enabled: available && !_busy,
                    textCapitalization: TextCapitalization.characters,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: p.ink,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('deskTitle'),
                      hintText: 'ABCD-EFGH',
                      prefixIcon: const Icon(Icons.link_rounded, size: 19),
                      isDense: true,
                      filled: true,
                      fillColor: p.surfaceRecessed,
                      border: deskInputBorder,
                      enabledBorder: deskInputBorder,
                      focusedBorder: deskInputFocus,
                    ),
                    onSubmitted: (_) => _connect(),
                  ),
                  const SizedBox(height: 10),
                  BridgeButton(
                    label: _busy ? '…' : tr('remoteConnectBtn'),
                    icon: Icons.link_rounded,
                    busy: _busy,
                    fullWidth: true,
                    onTap: available && !_busy ? _connect : null,
                  ),
                ],
                  if (_busy || _stage == 'globalStateConnected') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        BridgeStatusBadge(
                          label: tr(_stage),
                          color: _stage == 'globalStateConnected'
                              ? p.success
                              : p.warning,
                          showDot: true,
                        ),
                      ],
                    ),
                  ],
                  if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  Text(
                    tr(error),
                    style: TextStyle(
                      color: cs.error,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Global Connect page

Future<String?> _askText(BuildContext context, Settings settings, String title, String initial,
    {String? hint, TextInputType? type, int? maxLength}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AskTextDialog(
      settings: settings,
      title: title,
      initial: initial,
      hint: hint,
      type: type,
      maxLength: maxLength,
    ),
  );
}

class _AskTextDialog extends StatefulWidget {
  final Settings settings;
  final String title;
  final String initial;
  final String? hint;
  final TextInputType? type;
  final int? maxLength;

  const _AskTextDialog({
    required this.settings,
    required this.title,
    required this.initial,
    this.hint,
    this.type,
    this.maxLength,
  });

  @override
  State<_AskTextDialog> createState() => _AskTextDialogState();
}

class _AskTextDialogState extends State<_AskTextDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    return AlertDialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.borderStrong),
      ),
      title: Text(
        widget.title,
        style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
      ),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: widget.type,
        maxLength: widget.maxLength,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.settings.tr('cancel')),
        ),
        _GradButton(
          label: widget.settings.tr('save'),
          compact: true,
          onTap: () => Navigator.pop(context, _ctrl.text.trim()),
        ),
      ],
    );
  }
}

// ignore: unused_element
Widget _quickSettings(Settings settings) {
  final tr = settings.tr;
  final desktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  String sizeLabel(int n) {
    if (n == 0) return tr('unlimited');
    if (n >= 1024) return '${n ~/ 1024} GB';
    return '$n MB';
  }

  return _Section(
    title: tr('quickSettings'),
    icon: Icons.bolt_rounded,
    children: [
      SwitchListTile(
        secondary: const _Ic(Icons.bolt_rounded),
        title: Text(tr('autoAcceptTitle')),
        subtitle: Text(tr('autoAcceptSub')),
        value: settings.allowAuto,
        onChanged: settings.protectMode ? null : (v) => settings.update(() => settings.autoAccept = v),
      ),
      SwitchListTile(
        secondary: const _Ic(Icons.verified_user_outlined),
        title: Text(tr('trustedOnly')),
        subtitle: Text(tr('trustedOnlyDesc')),
        value: settings.trustedOnly,
        onChanged: (v) => settings.update(() => settings.trustedOnly = v),
      ),
      ListTile(
        leading: const _Ic(Icons.data_usage_rounded),
        title: Text(tr('maxReceive')),
        subtitle: Text(tr('maxReceiveDesc')),
        trailing: BridgeDropdown<int>(
          compact: true,
          value: settings.maxReceiveMb,
          options: [
            for (final n in const [0, 50, 100, 500, 1024, 5120])
              BridgeDropdownOption(value: n, label: sizeLabel(n)),
          ],
          onChanged: (v) => settings.update(() => settings.maxReceiveMb = v),
        ),
      ),
      if (desktop)
        SwitchListTile(
          secondary: const _Ic(Icons.folder_open_rounded),
          title: Text(tr('openAfter')),
          subtitle: Text(tr('openAfterDesc')),
          value: settings.openAfterReceive,
          onChanged: (v) => settings.update(() => settings.openAfterReceive = v),
        ),
      SwitchListTile(
        secondary: const _Ic(Icons.podcasts_rounded),
        title: Text(tr('visibleToDevices')),
        subtitle: Text(tr('visibleToDevicesDesc')),
        value: settings.discoverable,
        onChanged: (v) => settings.update(() => settings.discoverable = v),
      ),
    ],
  );
}

List<_Section> _sharingSections(BuildContext context, Settings settings) {
  final tr = settings.tr;
  return [
    _Section(
      title: tr('linkSharingOptions'),
      icon: Icons.link_rounded,
      children: [
        SwitchListTile(
          secondary: const _Ic(Icons.looks_one_rounded),
          title: Text(tr('oneTimeDownload')),
          subtitle: Text(tr('oneTimeDownloadDesc')),
          value: settings.oneTimeDownload,
          onChanged: (v) => settings.update(() => settings.oneTimeDownload = v),
        ),
        ListTile(
          enabled: !settings.oneTimeDownload,
          leading: const _Ic(Icons.download_done_rounded),
          title: Text(tr('maxDownloads')),
          subtitle: Text(
            settings.oneTimeDownload
                ? tr('settingsControlledByOneTime')
                : tr('maxDownloadsDesc'),
          ),
          trailing: BridgeDropdown<int>(
            compact: true,
            enabled: !settings.oneTimeDownload,
            value: settings.oneTimeDownload ? 1 : settings.maxDownloads,
            options: [
              for (final n in const [0, 1, 3, 5, 10, 25, 50])
                BridgeDropdownOption(
                  value: n,
                  label: n == 0 ? tr('unlimited') : '$n',
                ),
            ],
            onChanged: settings.oneTimeDownload
                ? null
                : (v) => settings.update(() => settings.maxDownloads = v),
          ),
        ),
        ListTile(
          leading: const _Ic(Icons.filter_list_rounded),
          title: Text(tr('allowedExtensions')),
          subtitle: Text(settings.allowedExtensionFilter.isEmpty
              ? tr('allowedExtensionsDesc')
              : settings.allowedExtensionFilter),
          trailing: settings.allowedExtensionFilter.isEmpty
              ? const Icon(Icons.edit_outlined, size: 20)
              : IconButton(
                  tooltip: tr('clearFilter'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => settings.update(() => settings.allowedExtensionFilter = ''),
                ),
          onTap: () async {
            final v = await _askText(context, settings, tr('allowedExtensions'),
                settings.allowedExtensionFilter,
                hint: 'png, jpg, pdf, zip');
            if (v != null) settings.update(() => settings.allowedExtensionFilter = v);
          },
        ),
        SwitchListTile(
          secondary: const _Ic(Icons.how_to_reg_outlined),
          title: Text(tr('askBeforeDownload')),
          subtitle: Text(tr('askBeforeDownloadDesc')),
          value: settings.askShare,
          onChanged: (v) => settings.update(() => settings.askShare = v),
        ),
      ],
    ),
    _Section(
      title: tr('security'),
      icon: Icons.shield_outlined,
      children: [
        ListTile(
          leading: const _Ic(Icons.pin_outlined),
          title: Text(tr('pin')),
          subtitle: Text(settings.sharePin.isEmpty
              ? tr('pinOffNewShares')
              : tr('pinOnNewShares')),
          trailing: settings.sharePin.isEmpty
              ? const Icon(Icons.edit_outlined, size: 20)
              : IconButton(
                  tooltip: tr('removePin'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => settings.update(() => settings.sharePin = ''),
                ),
          onTap: () async {
            final v = await _askText(context, settings, tr('pin'), settings.sharePin,
                hint: tr('leaveEmptyToDisable'), type: TextInputType.number);
            if (v != null) settings.update(() => settings.sharePin = v);
          },
        ),
        ListTile(
          enabled: settings.sharePin.trim().isNotEmpty,
          leading: const _Ic(Icons.gpp_maybe_outlined),
          title: Text(tr('pinAttempts')),
          subtitle: Text(tr('pinAttemptsDesc')),
          trailing: BridgeDropdown<int>(
            compact: true,
            enabled: settings.sharePin.trim().isNotEmpty,
            value: settings.pinAttempts,
            options: [
              for (final n in const [0, 3, 5, 10])
                BridgeDropdownOption(
                  value: n,
                  label: n == 0 ? tr('off') : '$n',
                ),
            ],
            onChanged: settings.sharePin.trim().isEmpty
                ? null
                : (v) => settings.update(() => settings.pinAttempts = v),
          ),
        ),
        ListTile(
          leading: const _Ic(Icons.timer_off_outlined),
          title: Text(tr('autoStopSharing')),
          subtitle: Text(settings.shareMinutes == 0
              ? tr('neverNewShares')
              : tr('afterMinNewShares').replaceAll('{m}', '${settings.shareMinutes}')),
          trailing: BridgeDropdown<int>(
            compact: true,
            value: settings.shareMinutes,
            options: [
              for (final m in const [0, 5, 15, 30, 60, 180])
                BridgeDropdownOption(
                  value: m,
                  label: m == 0
                      ? tr('never')
                      : tr('minutesShort').replaceAll('{m}', '$m'),
                ),
            ],
            onChanged: (v) => settings.update(() => settings.shareMinutes = v),
          ),
        ),
      ],
    ),
    _Section(
      title: tr('sharePage'),
      icon: Icons.web_rounded,
      children: [
        ListTile(
          leading: const _Ic(Icons.chat_bubble_outline_rounded),
          title: Text(tr('shareMessage')),
          subtitle: Text(
            settings.shareMessage.isEmpty ? tr('shareMessageDesc') : settings.shareMessage,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: settings.shareMessage.isEmpty
              ? const Icon(Icons.edit_outlined, size: 20)
              : IconButton(
                  tooltip: tr('clearMessage'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => settings.update(() => settings.shareMessage = ''),
                ),
          onTap: () async {
            final v = await _askText(
                context, settings, tr('shareMessage'), settings.shareMessage,
                hint: tr('shareMessageHint'), maxLength: 140);
            if (v != null) settings.update(() => settings.shareMessage = v);
          },
        ),
        SwitchListTile(
          secondary: const _Ic(Icons.qr_code_2_rounded),
          title: Text(tr('showQrTitle')),
          subtitle: Text(tr('showQrDesc')),
          value: settings.showQr,
          onChanged: (v) => settings.update(() => settings.showQr = v),
        ),
        SwitchListTile(
          secondary: const _Ic(Icons.content_copy_rounded),
          title: Text(tr('autoCopy')),
          subtitle: Text(tr('autoCopyDesc')),
          value: settings.autoCopyLink,
          onChanged: (v) => settings.update(() => settings.autoCopyLink = v),
        ),
      ],
    ),
  ];
}

class SharingSettingsPage extends StatelessWidget {
  final Settings settings;
  const SharingSettingsPage({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(settings.tr('sharingSettings'),
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _AdaptiveColumns(maxColumns: 3, children: _sharingSections(context, settings)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Settings page

class SettingsPage extends StatefulWidget {
  final Settings settings;
  final DropService svc;
  final ValueChanged<Offset>? onThemeWave;
  const SettingsPage({
    super.key,
    required this.settings,
    required this.svc,
    this.onThemeWave,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Settings get s => widget.settings;
  String _defaultDir = '';
  String? _pubIp;
  bool _fetchingIp = false;
  int _cat = 0;
  String _q = '';
  final TextEditingController _search = TextEditingController();

  static const Map<AppLang, String> _langCodes = {
    AppLang.english: 'EN',
    AppLang.turkish: 'TR',
    AppLang.russian: 'RU',
    AppLang.german: 'DE',
    AppLang.spanish: 'ES',
    AppLang.french: 'FR',
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    widget.svc.defaultSaveDir().then((d) {
      if (mounted) setState(() => _defaultDir = d.path);
    });
  }

  Future<void> _openSaveFolder() async {
    try {
      final d = s.saveDir.trim().isNotEmpty
          ? Directory(s.saveDir.trim())
          : await widget.svc.defaultSaveDir();
      await d.create(recursive: true);
      if (Platform.isWindows) {
        await Process.run('explorer', [d.path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [d.path]);
      } else {
        await Process.run('xdg-open', [d.path]);
      }
    } catch (_) {}
  }

  Future<String?> _ask(String title, String initial,
      {String? hint, TextInputType? type}) {
    return _askText(context, s, title, initial, hint: hint, type: type);
  }

  Future<void> _editName() async {
    final v = await _ask(s.tr('deviceName'), s.deviceName);
    if (v != null && v.isNotEmpty) s.update(() => s.deviceName = v);
  }

  Future<void> _openGithub([String url = 'https://github.com/unqale']) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      Clipboard.setData(ClipboardData(text: url));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.tr('browserOpenFailedCopied'))),
      );
    }
  }

  Future<void> _showCustomAccentPicker(BuildContext context, Settings s) async {
    final picked = await showLbCustomAccentDialog(
      context: context,
      initialColor: s.resolvedAccent,
      tr: s.tr,
    );
    if (picked != null && mounted) {
      s.update(() => s.customAccent = picked.toARGB32() | 0xFF000000);
    }
  }

  Future<void> _confirmReset() async {
    final ok = await showLbResetSettingsDialog(context: context, tr: s.tr);
    if (ok == true) s.reset();
  }

  String _textsOf(Widget? w) {
    if (w == null) return '';
    if (w is Text) return w.data ?? '';
    if (w is SelectableText) return w.data ?? '';
    if (w is Tooltip) return '${w.message ?? ''} ${_textsOf(w.child)}';
    if (w is BridgeChoiceChip) return w.label;
    if (w is BridgeButton) return w.label;
    if (w is SwitchListTile) return '${_textsOf(w.title)} ${_textsOf(w.subtitle)}';
    if (w is ListTile) return '${_textsOf(w.title)} ${_textsOf(w.subtitle)}';
    if (w is Padding) return _textsOf(w.child);
    if (w is Opacity) return _textsOf(w.child);
    if (w is AbsorbPointer) return _textsOf(w.child);
    if (w is IgnorePointer) return _textsOf(w.child);
    if (w is Container) return _textsOf(w.child);
    if (w is Column) return w.children.map(_textsOf).join(' ');
    if (w is Row) return w.children.map(_textsOf).join(' ');
    if (w is Wrap) return w.children.map(_textsOf).join(' ');
    if (w is Expanded) return _textsOf(w.child);
    if (w is Flexible) return _textsOf(w.child);
    if (w is InkWell) return _textsOf(w.child);
    if (w is Material) return _textsOf(w.child);
    return '';
  }

  Widget _catTile(int i, _Section sec, bool selected) {
    return _SettingsCatTile(
      tileKey: ValueKey('settings-cat-$i'),
      title: sec.title,
      icon: _toSpanIcon(sec.icon ?? PhosphorIconsRegular.gearSix),
      selected: selected,
      onTap: () => setState(() {
        _cat = i;
        _q = '';
        _search.clear();
      }),
    );
  }

  Widget _twoPane(List<_Section> secs, List<String> subs) {
    final p = EditorialTheme.of(context);
    final cs = Theme.of(context).colorScheme;
    final disableMotion = p.liteMode || MediaQuery.disableAnimationsOf(context);
    final q = _q.trim().toLowerCase();
    if (_cat >= secs.length) _cat = 0;

    final Widget rightPane;
    if (q.isEmpty) {
      final sec = secs[_cat];
      rightPane = AnimatedSwitcher(
        duration:
            disableMotion ? Duration.zero : const Duration(milliseconds: 220),
        switchInCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey('settings-pane-$_cat'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              sec.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _cat < subs.length ? subs[_cat] : '',
              style: TextStyle(fontSize: 12.8, color: p.inkSecondary),
            ),
            const SizedBox(height: 16),
            _Section(
              title: sec.title,
              icon: sec.icon,
              header: false,
              children: sec.children,
            ),
          ],
        ),
      );
    } else {
      final hits = <Widget>[];
      for (var i = 0; i < secs.length; i++) {
        final sec = secs[i];
        final catHit = sec.title.toLowerCase().contains(q) ||
            (i < subs.length && subs[i].toLowerCase().contains(q));
        final rows = catHit
            ? sec.children
            : [
                for (final c in sec.children)
                  if (_textsOf(c).toLowerCase().contains(q)) c,
              ];
        if (rows.isEmpty) continue;
        final targetIdx = i;
        hits.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(_toSpanIcon(sec.icon ?? PhosphorIconsRegular.gearSix),
                      size: 16, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sec.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ),
                  BridgeButton(
                    label: s
                        .tr('settingsJumpTo')
                        .replaceAll('{cat}', sec.title),
                    icon: Icons.arrow_forward_rounded,
                    iconTrailing: true,
                    variant: BridgeButtonVariant.subtle,
                    compact: true,
                    onTap: () => setState(() {
                      _cat = targetIdx;
                      _q = '';
                      _search.clear();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _Section(
                title: sec.title,
                icon: sec.icon,
                header: false,
                children: rows,
              ),
            ],
          ),
        );
      }
      rightPane = hits.isEmpty
          ? BridgeEmptyState(
              icon: Icons.search_off_rounded,
              title: s.tr('noResults'),
              actions: [
                BridgeButton(
                  label: s.tr('clear'),
                  variant: BridgeButtonVariant.secondary,
                  compact: true,
                  onTap: () {
                    _search.clear();
                    setState(() => _q = '');
                  },
                ),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hits);
    }

    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c),
        );

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('settings-search-field'),
          controller: _search,
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: s.tr('searchSettings'),
            prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 17),
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(PhosphorIconsRegular.x, size: 15),
                    onPressed: () {
                      _search.clear();
                      setState(() => _q = '');
                    },
                  ),
            filled: true,
            fillColor: p.card,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: border(p.border),
            enabledBorder: border(p.border),
            focusedBorder: border(cs.primary),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < secs.length; i++)
          _catTile(i, secs[i], q.isEmpty && i == _cat),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 248, child: left),
        const SizedBox(width: 24),
        Expanded(child: rightPane),
      ],
    );
  }

  Widget _mobileSettingsPane(List<_Section> secs, List<String> subs) {
    final t = LbTokens.of(context);
    final p = EditorialTheme.of(context);
    final cs = Theme.of(context).colorScheme;
    final disableMotion = t.disableEffects;
    final q = _q.trim().toLowerCase();
    if (_cat >= secs.length) _cat = 0;

    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c),
        );

    Widget content;
    if (q.isEmpty) {
      final sec = secs[_cat];
      content = AnimatedSwitcher(
        duration:
            disableMotion ? Duration.zero : const Duration(milliseconds: 220),
        switchInCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey('mobile-settings-pane-$_cat'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_cat < subs.length && subs[_cat].isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  subs[_cat],
                  style: t.body.copyWith(fontSize: 12.6, color: t.inkMuted),
                ),
              ),
            _Section(
              title: sec.title,
              icon: sec.icon,
              header: false,
              children: sec.children,
            ),
          ],
        ),
      );
    } else {
      final hits = <Widget>[];
      for (var i = 0; i < secs.length; i++) {
        final sec = secs[i];
        final catHit = sec.title.toLowerCase().contains(q) ||
            (i < subs.length && subs[i].toLowerCase().contains(q));
        final rows = catHit
            ? sec.children
            : [
                for (final c in sec.children)
                  if (_textsOf(c).toLowerCase().contains(q)) c,
              ];
        if (rows.isEmpty) continue;
        final targetIdx = i;
        hits.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(_toSpanIcon(sec.icon ?? PhosphorIconsRegular.gearSix),
                      size: 16, color: t.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(sec.title, style: t.section),
                  ),
                  LbButton(
                    label: s
                        .tr('settingsJumpTo')
                        .replaceAll('{cat}', sec.title),
                    variant: LbButtonVariant.ghost,
                    compact: true,
                    onTap: () => setState(() {
                      _cat = targetIdx;
                      _q = '';
                      _search.clear();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _Section(
                title: sec.title,
                icon: sec.icon,
                header: false,
                children: rows,
              ),
            ],
          ),
        );
      }
      content = hits.isEmpty
          ? BridgeEmptyState(
              icon: Icons.search_off_rounded,
              title: s.tr('noResults'),
              actions: [
                BridgeButton(
                  label: s.tr('clear'),
                  variant: BridgeButtonVariant.secondary,
                  compact: true,
                  onTap: () {
                    _search.clear();
                    setState(() => _q = '');
                  },
                ),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hits);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('settings-search-field'),
          controller: _search,
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: s.tr('searchSettings'),
            prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 17),
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(PhosphorIconsRegular.x, size: 15),
                    onPressed: () {
                      _search.clear();
                      setState(() => _q = '');
                    },
                  ),
            filled: true,
            fillColor: p.card,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: border(p.border),
            enabledBorder: border(p.border),
            focusedBorder: border(cs.primary),
          ),
        ),
        const SizedBox(height: 12),
        if (q.isEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (var i = 0; i < secs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  GestureDetector(
                    key: ValueKey('settings-cat-$i'),
                    onTap: () => setState(() => _cat = i),
                    child: AnimatedContainer(
                      duration: t.dur(const Duration(milliseconds: 200)),
                      curve: LbMotion.ease,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: ShapeDecoration(
                        color: _cat == i
                            ? t.accent.withValues(
                                alpha: t.isLight ? 0.16 : 0.22,
                              )
                            : t.raised.withValues(alpha: 0.72),
                        shape: lbSquircleShape(
                          LbRadius.sm,
                          side: BorderSide(
                            color: _cat == i
                                ? t.accent.withValues(alpha: 0.65)
                                : t.hairline,
                            width: _cat == i
                                ? 1.25
                                : lbHairlineWidth(context),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _toSpanIcon(
                              secs[i].icon ?? PhosphorIconsRegular.gearSix,
                            ),
                            size: 15.5,
                            color: _cat == i ? t.accent : t.inkMuted,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            secs[i].title,
                            style: t.caption.copyWith(
                              fontSize: 12.2,
                              fontWeight: _cat == i
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _cat == i ? t.accent : t.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        content,
      ],
    );
  }

  Widget _languageGrid(EditorialPalette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 520 ? 3 : 2;
          const gap = 8.0;
          final tileW = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final language in AppLang.values)
                SizedBox(
                  width: tileW,
                  child: _LbLanguageTile(
                    code: _langCodes[language] ?? 'EN',
                    label: language.label,
                    selected: s.language == language,
                    onTap: () => s.update(() => s.language = language),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String _sizeLabel(int n) {
    if (n == 0) return s.tr('unlimited');
    if (n >= 1024) return '${n ~/ 1024} GB';
    return '$n MB';
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    final isDesktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    final isMobile = Platform.isAndroid || Platform.isIOS;

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _PageScroll(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
            sliver: SliverToBoxAdapter(
              child: LayoutBuilder(builder: (context, box) {
                // Device identity is edited in General (no repeating 110px profile header card)

                final sharingRows = <Widget>[
                  for (final sec in _sharingSections(context, s)) ...sec.children,
                ];

                final secs = <_Section>[
                  // 0. General
                  _Section(
                    title: s.tr('settingsCatGeneral'),
                    icon: Icons.tune_rounded,
                    children: [
                      ListTile(
                        leading: const _Ic(Icons.badge_outlined),
                        title: Text(s.tr('deviceName')),
                        subtitle: Text(s.deviceName),
                        trailing: const Icon(PhosphorIconsRegular.pencilSimple, size: 17),
                        onTap: _editName,
                      ),
                      ListTile(
                        leading: const _Ic(Icons.translate_rounded),
                        title: Text(s.tr('language')),
                        subtitle: Text(s.tr('subLanguage')),
                      ),
                      _languageGrid(p),
                      SwitchListTile(
                        secondary: const _Ic(Icons.power_settings_new_rounded),
                        title: Text(s.tr('startOnline')),
                        subtitle: Text(s.tr('startOnlineDesc')),
                        value: s.startOnline,
                        onChanged: (v) => s.update(() => s.startOnline = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.wb_sunny_outlined),
                        title: Text(s.tr('keepScreenAwake')),
                        subtitle: Text(s.tr('keepScreenAwakeDesc')),
                        value: s.keepScreenAwake,
                        onChanged: (v) {
                          s.update(() => s.keepScreenAwake = v);
                          if (!v) {
                            unawaited(PlatformBridge.setAndroidKeepScreenOn(false));
                          }
                        },
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.swipe_rounded),
                        title: Text(s.tr('swipeNavigation')),
                        subtitle: Text(s.tr('swipeNavigationDesc')),
                        value: s.swipeNavigation,
                        onChanged: (v) => s.update(() => s.swipeNavigation = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.schedule_rounded),
                        title: Text(s.tr('use24h')),
                        subtitle: Text(s.tr('use24hDesc')),
                        value: s.use24h,
                        onChanged: (v) => s.update(() => s.use24h = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.sort_rounded),
                        title: Text(s.tr('sortDevices')),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          value: s.sortDevices.clamp(0, 2),
                          options: [
                            BridgeDropdownOption(value: 0, label: s.tr('sortName')),
                            BridgeDropdownOption(value: 1, label: s.tr('sortIp')),
                            BridgeDropdownOption(value: 2, label: s.tr('sortFound')),
                          ],
                          onChanged: (v) => s.update(() => s.sortDevices = v),
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.restart_alt_rounded),
                        title: Text(s.tr('resetPrefs')),
                        subtitle: Text(s.tr('settingsResetDetails')),
                        trailing: BridgeButton(
                          label: s.tr('reset'),
                          variant: BridgeButtonVariant.danger,
                          compact: true,
                          onTap: _confirmReset,
                        ),
                      ),
                    ],
                  ),
                  // 1. Appearance (§14: 4 Accent-Tinted Theme Cards + Animated Squircle Swatches)
                  _Section(
                    title: s.tr('appearance'),
                    icon: Icons.palette_outlined,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Builder(
                          builder: (ctx) {
                            final t = LbTokens.of(ctx);
                            final darkPrev = t.themePreviewPalette(LbThemeKind.dark);
                            final lightPrev = t.themePreviewPalette(LbThemeKind.light);
                            final amoledPrev = t.themePreviewPalette(LbThemeKind.amoled);
                            return LbThemePreviewRow(
                              options: [
                                LbThemePreviewOption(
                                  label: s.tr('themeCharcoalDark'),
                                  selected: s.studio == null && s.themeMode == ThemeMode.dark && !s.amoled,
                                  canvas: darkPrev.canvas,
                                  sidebar: darkPrev.sidebar,
                                  plate: darkPrev.plate,
                                  accent: t.accent,
                                  onTapWithOrigin: widget.onThemeWave,
                                  onTap: () => s.update(() {
                                    s.studio = null;
                                    s.themeMode = ThemeMode.dark;
                                    s.amoled = false;
                                  }),
                                ),
                                LbThemePreviewOption(
                                  label: s.tr('themeSlateLight'),
                                  selected: s.studio == null && s.themeMode == ThemeMode.light,
                                  canvas: lightPrev.canvas,
                                  sidebar: lightPrev.sidebar,
                                  plate: lightPrev.plate,
                                  accent: t.accent,
                                  onTapWithOrigin: widget.onThemeWave,
                                  onTap: () => s.update(() {
                                    s.studio = null;
                                    s.themeMode = ThemeMode.light;
                                    s.amoled = false;
                                  }),
                                ),
                                LbThemePreviewOption(
                                  label: s.tr('themeAmoled'),
                                  selected: s.studio == null && s.themeMode == ThemeMode.dark && s.amoled,
                                  canvas: amoledPrev.canvas,
                                  sidebar: amoledPrev.sidebar,
                                  plate: amoledPrev.plate,
                                  accent: t.accent,
                                  onTapWithOrigin: widget.onThemeWave,
                                  onTap: () => s.update(() {
                                    s.studio = null;
                                    s.themeMode = ThemeMode.dark;
                                    s.amoled = true;
                                  }),
                                ),
                                LbThemePreviewOption(
                                  label: s.tr('themeSystem'),
                                  selected: s.studio == null && s.themeMode == ThemeMode.system,
                                  canvas: darkPrev.canvas,
                                  sidebar: darkPrev.sidebar,
                                  plate: darkPrev.plate,
                                  accent: t.accent,
                                  splitSystem: true,
                                  onTapWithOrigin: widget.onThemeWave,
                                  onTap: () => s.update(() { s.selectStudio(null); s.themeMode = ThemeMode.system; }),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      ThemeDesigner(
                        seed:s.studio??Studio.classic,
                        turkish:s.language==AppLang.turkish,
                        saved:s.customThemes,
                        onDelete: () => s.update(() {
                          s.customThemes.remove(s.studio);
                          s.selectStudio(Studio.classic);
                        }),
                        onSave:(theme)=>s.update((){
                          s.customThemes.removeWhere((v)=>v.name==theme.name);
                          s.customThemes.insert(0,theme);
                          s.selectStudio(theme);
                        }),
                      ),
                      Material(type: MaterialType.transparency, child: StudioPicker(
                        custom:s.customThemes,
                        selected: s.studio,
                        turkish: s.language == AppLang.turkish,
                        animate: s.animateThemes,
                        opacity: s.glassOpacity,
                        onSelect: (v) => s.update(() => s.selectStudio(v)),
                        onAnimate: (v) => s.update(() => s.animateThemes = v),
                        onOpacity: (v) => s.update(() => s.glassOpacity = v, debounce: true),
                      )),
                      if (s.studio == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Builder(
                          builder: (ctx) {
                            final t = LbTokens.of(ctx);
                            final accentName = s.customAccent != null
                                ? s.tr('accentCustom')
                                : s.tr('accent${s.accent.clamp(0, kAccents.length - 1)}');
                            return Container(
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              decoration: ShapeDecoration(
                                color: t.canvas.withValues(
                                  alpha: t.isLight ? 0.55 : 0.34,
                                ),
                                shape: lbSquircleShape(
                                  LbRadius.md,
                                  side: BorderSide(
                                    color: t.hairline,
                                    width: lbHairlineWidth(ctx),
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: t.accent,
                                          border: Border.all(
                                            color: t.ink.withValues(alpha: 0.16),
                                            width: 0.8,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          accentName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.body.copyWith(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.0,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: ShapeDecoration(
                                          color: t.raised.withValues(alpha: 0.7),
                                          shape: lbSquircleShape(
                                            LbRadius.chip,
                                            side: BorderSide(
                                              color: t.hairline,
                                              width: lbHairlineWidth(ctx),
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          s.resolvedAccentHex,
                                          style: t.monoS.copyWith(
                                            fontSize: 11.0,
                                            color: t.inkMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (var i = 0; i < kAccents.length; i++)
                                        LbAccentSwatchTile(
                                          color: kAccents[i],
                                          tooltip:
                                              '${s.tr('accent$i')} · ${lbColorToHex(kAccents[i])}',
                                          selected: s.customAccent == null &&
                                              s.accent == i,
                                          onTap: () => s.update(() {
                                            s.customAccent = null;
                                            s.accent = i;
                                          }),
                                        ),
                                      LbAccentSwatchTile(
                                        key: const ValueKey(
                                          'accent-custom-picker',
                                        ),
                                        color: s.customAccent != null
                                            ? s.resolvedAccent
                                            : t.raised,
                                        tooltip: s.tr('accentCustom'),
                                        selected: s.customAccent != null,
                                        customIcon: PhosphorIconsRegular.plus,
                                        onTap: () =>
                                            _showCustomAccentPicker(ctx, s),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.bolt_rounded),
                        title: Text(s.tr('liteMode')),
                        subtitle: Text(s.tr('liteModeDesc')),
                        value: s.liteMode,
                        onChanged: (v) {
                          s.setLiteMode(v);
                          widget.svc.reschedule();
                        },
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.radar_rounded),
                        title: Text(s.tr('radarTitle')),
                        subtitle: Text(s.tr('radarSub')),
                        value: s.showRadar,
                        onChanged: (v) => s.update(() => s.showRadar = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.view_compact_rounded),
                        title: Text(s.tr('compactTitle')),
                        subtitle: Text(s.tr('compactSub')),
                        value: s.compactHeader,
                        onChanged: (v) => s.update(() => s.compactHeader = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.dock_rounded),
                        title: Text(s.tr('floatingMobileDock')),
                        subtitle: Text(s.tr('floatingMobileDockDesc')),
                        value: s.floatingMobileDock,
                        onChanged: (v) => s.update(() => s.floatingMobileDock = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.show_chart_rounded),
                        title: Text(s.tr('showSpeedGraph')),
                        subtitle: Text(s.tr('showSpeedGraphDesc')),
                        value: s.showSpeedGraph,
                        onChanged: (v) => s.update(() => s.showSpeedGraph = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.slow_motion_video_rounded),
                        title: Text(s.tr('bootAnim')),
                        subtitle: Text(s.tr('bootAnimDesc')),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          value: s.bootAnim.clamp(0, 2),
                          options: [
                            BridgeDropdownOption(value: 0, label: s.tr('bootOff')),
                            BridgeDropdownOption(value: 1, label: s.tr('bootQuick')),
                            BridgeDropdownOption(value: 2, label: s.tr('bootFull')),
                          ],
                          onChanged: (v) => s.update(() => s.bootAnim = v),
                        ),
                      ),
                      if (isDesktop) ...[
                        SwitchListTile(
                          secondary: const _Ic(Icons.call_to_action_outlined),
                          title: Text(s.tr('statusBar')),
                          subtitle: Text(s.tr('statusBarDesc')),
                          value: s.showStatusBar,
                          onChanged: (v) => s.update(() => s.showStatusBar = v),
                        ),
                        SwitchListTile(
                          secondary: const _Ic(Icons.bar_chart_rounded),
                          title: Text(s.tr('railStats')),
                          subtitle: Text(
                            s.liteMode
                                ? s.tr('settingsPausedInLite')
                                : s.tr('railStatsDesc'),
                          ),
                          value: s.showRailStats,
                          onChanged: s.liteMode
                              ? null
                              : (v) => s.update(() => s.showRailStats = v),
                        ),
                        SwitchListTile(
                          secondary: const _Ic(Icons.ads_click_rounded),
                          title: Text(s.tr('hoverFx')),
                          subtitle: Text(
                            s.liteMode
                                ? s.tr('settingsPausedInLite')
                                : s.tr('hoverFxDesc'),
                          ),
                          value: s.hoverFx,
                          onChanged: s.liteMode
                              ? null
                              : (v) => s.update(() => s.hoverFx = v),
                        ),
                        SwitchListTile(
                          secondary: const _Ic(Icons.mouse_outlined),
                          title: Text(s.tr('mouseGlow')),
                          subtitle: Text(
                            s.liteMode
                                ? s.tr('settingsPausedInLite')
                                : s.tr('mouseGlowDesc'),
                          ),
                          value: s.mouseGlow,
                          onChanged: s.liteMode
                              ? null
                              : (v) => s.update(() => s.mouseGlow = v),
                        ),
                        Opacity(
                          opacity: s.mouseGlow && !s.liteMode ? 1.0 : 0.45,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  const _Ic(Icons.blur_on_rounded),
                                  const SizedBox(width: 16),
                                  Expanded(
                                      child: Text(
                                          '${s.tr('glowLevel')}: ${s.glowLevel}%')),
                                ]),
                                LbSlider(
                                  min: 0,
                                  max: 200,
                                  divisions: 20,
                                  value: s.glowLevel
                                      .toDouble()
                                      .clamp(0.0, 200.0),
                                  valueLabel: (v) => '${v.round()}%',
                                  onChanged: s.mouseGlow && !s.liteMode
                                      ? (v) => s.update(() =>
                                          s.glowLevel = (v / 10).round() * 10)
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              const _Ic(Icons.format_size_rounded),
                              const SizedBox(width: 16),
                              Expanded(
                                  child: Text(
                                      '${s.tr('textSize')}: ${(s.textScale * 100).round()}%')),
                            ]),
                            LbSlider(
                              min: 0.8,
                              max: 1.4,
                              divisions: 12,
                              value: s.textScale.clamp(0.8, 1.4).toDouble(),
                              valueLabel: (v) => '${(v * 100).round()}%',
                              onChanged: (v) => s.update(() => s.textScale =
                                  double.parse(v.toStringAsFixed(2))),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // 2. Transfers
                  _Section(
                    title: s.tr('receive'),
                    icon: Icons.download_rounded,
                    children: [
                      SwitchListTile(
                        secondary: const _Ic(Icons.bolt_rounded),
                        title: Text(s.tr('autoAcceptTitle')),
                        subtitle: Text(s.tr('autoAcceptSub')),
                        value: s.allowAuto,
                        onChanged: s.protectMode ? null : (v) => s.update(() => s.autoAccept = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.star_outline_rounded),
                        title: Text(s.tr('trustedAuto')),
                        subtitle: Text(s.tr('trustedAutoSub')),
                        value: s.allowTrustedAuto,
                        onChanged: s.protectMode ? null : (v) =>
                            s.update(() => s.autoAcceptTrusted = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.data_usage_rounded),
                        title: Text(s.tr('maxReceive')),
                        subtitle: Text(s.tr('maxReceiveDesc')),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          value: s.maxReceiveMb,
                          options: [
                            for (final n in const [0, 50, 100, 500, 1024, 5120])
                              BridgeDropdownOption(
                                  value: n, label: _sizeLabel(n)),
                          ],
                          onChanged: (v) =>
                              s.update(() => s.maxReceiveMb = v),
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.folder_outlined),
                        title: Text(s.tr('saveFolder')),
                        subtitle: Text(s.saveDir.isEmpty
                            ? (_defaultDir.isEmpty
                                ? s.tr('defaultLabel')
                                : '${s.tr('defaultLabel')}: $_defaultDir')
                            : s.saveDir),
                        trailing: s.saveDir.isEmpty
                            ? const Icon(Icons.edit_outlined, size: 20)
                            : IconButton(
                                tooltip: s.tr('resetToDefault'),
                                icon: const Icon(Icons.restart_alt_rounded),
                                onPressed: () =>
                                    s.update(() => s.saveDir = ''),
                              ),
                        onTap: () async {
                          final v = await _ask(s.tr('saveFolder'), s.saveDir,
                              hint: Platform.isAndroid
                                  ? '/storage/emulated/0/Download/MyFiles'
                                  : r'C:\Users\you\Downloads\MyFiles');
                          if (v != null) s.update(() => s.saveDir = v);
                        },
                      ),
                      if (isDesktop) ...[
                        ListTile(
                          leading: const _Ic(Icons.folder_open_rounded),
                          title: Text(s.tr('openFolder')),
                          trailing:
                              const Icon(Icons.open_in_new_rounded, size: 18),
                          onTap: _openSaveFolder,
                        ),
                        SwitchListTile(
                          secondary: const _Ic(Icons.folder_open_outlined),
                          title: Text(s.tr('openAfter')),
                          subtitle: Text(s.tr('openAfterDesc')),
                          value: s.openAfterReceive,
                          onChanged: (v) =>
                              s.update(() => s.openAfterReceive = v),
                        ),
                      ],
                      SwitchListTile(
                        secondary: const _Ic(Icons.folder_copy_outlined),
                        title: Text(s.tr('groupBySender')),
                        subtitle: Text(s.tr('groupBySenderSub')),
                        value: s.groupBySender,
                        onChanged: (v) => s.update(() => s.groupBySender = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.file_copy_outlined),
                        title: Text(s.tr('overwrite')),
                        subtitle: Text(s.tr('overwriteSub')),
                        value: s.overwrite,
                        onChanged: (v) => s.update(() => s.overwrite = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.send_outlined),
                        title: Text(s.tr('confirmSend')),
                        subtitle: Text(s.tr('confirmSendDesc')),
                        value: s.confirmSend,
                        onChanged: (v) => s.update(() => s.confirmSend = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.speed_rounded),
                        title: Text(s.tr('inspectorBandwidthLimit')),
                        subtitle: Text(
                          s.bandwidthLimitKBps <= 0
                              ? s.tr('unlimited')
                              : '${(s.bandwidthLimitKBps / 1024).toStringAsFixed(0)} MB/s',
                        ),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          value: const [0, 5120, 10240, 25600, 51200]
                                  .contains(s.bandwidthLimitKBps)
                              ? s.bandwidthLimitKBps
                              : 0,
                          options: [
                            BridgeDropdownOption(value: 0, label: s.tr('unlimited')),
                            const BridgeDropdownOption(value: 5120, label: '5 MB/s'),
                            const BridgeDropdownOption(value: 10240, label: '10 MB/s'),
                            const BridgeDropdownOption(value: 25600, label: '25 MB/s'),
                            const BridgeDropdownOption(value: 51200, label: '50 MB/s'),
                          ],
                          onChanged: (v) {
                            s.update(() => s.bandwidthLimitKBps = v);
                            widget.svc.transferQueue.setLimits(bandwidthKBps: v);
                          },
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.content_copy_outlined),
                        title: Text(s.tr('inspectorConflictPolicy')),
                        trailing: BridgeDropdown<TransferConflictPolicy>(
                          compact: true,
                          value: s.conflictPolicy,
                          options: [
                            BridgeDropdownOption(
                              value: TransferConflictPolicy.rename,
                              label: s.tr('conflictRename'),
                            ),
                            BridgeDropdownOption(
                              value: TransferConflictPolicy.overwrite,
                              label: s.tr('conflictOverwrite'),
                            ),
                            BridgeDropdownOption(
                              value: TransferConflictPolicy.skip,
                              label: s.tr('conflictSkip'),
                            ),
                          ],
                          onChanged: (v) => s.update(() {
                            s.conflictPolicy = v;
                            s.overwrite = v == TransferConflictPolicy.overwrite;
                          }),
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.task_alt_rounded),
                        title: Text(s.tr('inspectorPostAction')),
                        trailing: BridgeDropdown<TransferPostAction>(
                          compact: true,
                          value: s.postTransferAction,
                          options: [
                            BridgeDropdownOption(
                              value: TransferPostAction.none,
                              label: s.tr('postActionNone'),
                            ),
                            BridgeDropdownOption(
                              value: TransferPostAction.notifyOnly,
                              label: s.tr('postActionNotify'),
                            ),
                            BridgeDropdownOption(
                              value: TransferPostAction.openFolder,
                              label: s.tr('postActionOpenFolder'),
                            ),
                          ],
                          onChanged: (v) => s.update(() {
                            s.postTransferAction = v;
                            s.openAfterReceive = v == TransferPostAction.openFolder;
                          }),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              const _Ic(Icons.timer_outlined),
                              const SizedBox(width: 16),
                              Expanded(
                                  child: Text(
                                      '${s.tr('timeout')}: ${s.requestTimeout} s')),
                            ]),
                            LbSlider(
                              min: 15,
                              max: 120,
                              divisions: 21,
                              value: s.requestTimeout
                                  .toDouble()
                                  .clamp(15.0, 120.0),
                              valueLabel: (v) => '${v.round()} s',
                              onChanged: (v) => s.update(() =>
                                  s.requestTimeout = (v / 5).round() * 5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // 3. Sharing (all link & QR defaults inline!)
                  _Section(
                    title: s.tr('navSharing'),
                    icon: Icons.link_rounded,
                    children: sharingRows,
                  ),
                  // 4. Network
                  _Section(
                    title: s.tr('network'),
                    icon: Icons.wifi_rounded,
                    children: [
                      SwitchListTile(
                        secondary: const _Ic(Icons.podcasts_rounded),
                        title: Text(s.tr('visibleToDevices')),
                        subtitle: Text(s.tr('visibleToDevicesDesc')),
                        value: s.discoverable,
                        onChanged: (v) => s.update(() => s.discoverable = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.wifi_tethering_rounded),
                        title: Text(s.tr('autoScan')),
                        subtitle: Text(s.tr('autoScanDesc')),
                        value: s.autoScan,
                        onChanged: (v) => s.update(() => s.autoScan = v),
                      ),
                      Opacity(
                        opacity: s.autoScan ? 1.0 : 0.45,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                const _Ic(Icons.update_rounded),
                                const SizedBox(width: 16),
                                Expanded(
                                    child: Text(
                                        '${s.tr('scanInterval')}: ${s.scanSeconds} s')),
                              ]),
                              LbSlider(
                                min: 3,
                                max: 60,
                                divisions: 57,
                                value: s.scanSeconds
                                    .toDouble()
                                    .clamp(3.0, 60.0),
                                valueLabel: (v) => '${v.round()} s',
                                onChanged: s.autoScan
                                    ? (v) => s.update(
                                        () => s.scanSeconds = v.round())
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.speed_rounded),
                        title: Text(s.tr('scanSpeed')),
                        subtitle: Text(s.tr('scanSpeedDesc')),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          value: s.scanSpeed.clamp(0, 2),
                          options: [
                            BridgeDropdownOption(
                                value: 0, label: s.tr('scanBalanced')),
                            BridgeDropdownOption(
                                value: 1, label: s.tr('scanFast')),
                            BridgeDropdownOption(
                                value: 2, label: s.tr('scanTurbo')),
                          ],
                          onChanged: (v) => s.update(() => s.scanSpeed = v),
                        ),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.vpn_lock_rounded),
                        title: Text(s.tr('scanVirtual')),
                        subtitle: Text(s.tr('scanVirtualDesc')),
                        value: s.scanVirtual,
                        onChanged: (v) => s.update(() => s.scanVirtual = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.wifi_lock_rounded),
                        title: Text(s.tr('wifiOnlyGuard')),
                        subtitle: Text(s.tr('wifiOnlyGuardDesc')),
                        value: s.wifiOnlyGuard,
                        onChanged: (v) => s.update(() => s.wifiOnlyGuard = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.lan_outlined),
                        title: Text(s.tr('port')),
                        subtitle: Text(
                          s.tr('portMustMatch').replaceAll('{port}', '${s.port}'),
                        ),
                        trailing: const Icon(Icons.edit_outlined, size: 20),
                        onTap: () async {
                          final v = await _ask(s.tr('port'), '${s.port}',
                              type: TextInputType.number);
                          final n = int.tryParse(v ?? '');
                          if (n != null && n >= 1024 && n <= 65535) {
                            s.update(() => s.port = n);
                          } else if (v != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(s.tr('portRangeError')),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  // 5. Remote Access
                  _Section(
                    title: s.tr('remoteTitle'),
                    icon: Icons.public_rounded,
                    children: [
                      SwitchListTile(
                        secondary: const _Ic(Icons.public_rounded),
                        title: Text(s.tr('remoteAllow')),
                        subtitle: Text(s.tr('remoteAllowDesc')),
                        value: s.remoteEnabled,
                        onChanged: (v) => s.update(() => s.remoteEnabled = v),
                      ),
                      Opacity(
                        opacity: s.remoteEnabled ? 1.0 : 0.55,
                        child: ListTile(
                          leading: const _Ic(Icons.vpn_key_outlined),
                          title: Text(s.tr('remoteKey')),
                          subtitle: SelectableText(
                            s.remoteKey,
                            style: TextStyle(
                              fontFamily: 'Consolas',
                              fontFamilyFallback: const [
                                'Inter',
                                'Roboto',
                                'monospace',
                              ],
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                              color: p.inkSecondary,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: s.tr('copyLink'),
                                icon: const Icon(Icons.copy_rounded, size: 19),
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: s.remoteKey));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(s.tr('copied'))),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: s.tr('remoteNewKey'),
                                icon:
                                    const Icon(Icons.refresh_rounded, size: 20),
                                onPressed: () => s.update(
                                    () => s.remoteKey = Settings.newRemoteKey()),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.travel_explore_rounded),
                        title: Text(s.tr('remoteAddress')),
                        subtitle: Text(
                          _pubIp == null
                              ? s.tr('remoteAddressDesc')
                              : '$_pubIp:${s.port}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_pubIp != null)
                              IconButton(
                                tooltip: s.tr('copyLink'),
                                icon: const Icon(Icons.copy_rounded, size: 19),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(
                                      text: '$_pubIp:${s.port}'));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(s.tr('copied'))),
                                  );
                                },
                              ),
                            IconButton(
                              tooltip: s.tr('remoteAddress'),
                              icon: _fetchingIp
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.search_rounded),
                              onPressed: _fetchingIp
                                  ? null
                                  : () async {
                                      setState(() => _fetchingIp = true);
                                      final ip =
                                          await widget.svc.fetchPublicIp();
                                      if (!mounted) return;
                                      setState(() {
                                        _fetchingIp = false;
                                        _pubIp = ip;
                                      });
                                    },
                            ),
                          ],
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.add_link_rounded),
                        title: Text(s.tr('remoteConnect')),
                        subtitle: Text(s.tr('remoteConnectDesc')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showRemoteDialog(context, widget.svc),
                      ),
                      for (final r in s.remotes)
                        ListTile(
                          leading: const _Ic(Icons.dns_rounded),
                          title: Text('${r['alias'] ?? r['host']}'),
                          subtitle: Text('${r['host']}:${r['port']}'),
                          trailing: IconButton(
                            icon: Icon(Icons.delete_outline_rounded,
                                color: p.danger),
                            onPressed: () => widget.svc.removeRemote(
                              '${r['host']}',
                              (r['port'] as int?) ?? s.port,
                            ),
                          ),
                        ),
                      ListTile(
                        leading: const _Ic(Icons.warning_amber_rounded),
                        title: Text(s.tr('remoteWarnTitle')),
                        subtitle: Text(s.tr('remoteWarn')),
                      ),
                    ],
                  ),
                  // 6. Security & Privacy
                  _Section(
                    title: s.tr('settingsCatSecurity'),
                    icon: Icons.verified_user_outlined,
                    children: [
                      Material(type: MaterialType.transparency, child: SecurityCenter(service: widget.svc)),
                      _SecurityTools(settings:s),
                      ProtectModeTile(settings: s),
                      SwitchListTile(
                        secondary: const _Ic(Icons.file_present_outlined),
                        title: Text(s.language == AppLang.turkish ? 'Riskli uzantıları engelle' : 'Block risky extensions'),
                        subtitle: Text(s.language == AppLang.turkish
                            ? 'EXE, APK, betik ve kısayol dosyalarını reddeder. İçerik taraması yapmaz.'
                            : 'Reject EXE, APK, scripts and shortcuts by file name. Does not scan contents.'),
                        value: s.filterRisky,
                        onChanged: s.protectMode ? null : (v) => s.update(() => s.blockRiskyFiles = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.lock_outline),
                        title: Text(s.language == AppLang.turkish
                            ? 'Gelen isteklerde TLS zorunlu' : 'Require TLS for incoming requests'),
                        subtitle: Text(s.language == AppLang.turkish
                            ? 'Yeni uygulama isteklerini şifreli bağlantılarla sınırlar. QR, cihaz bilgisi ve açık oturumlar etkilenmez.'
                            : 'Applies to new app requests. QR, device info and existing sessions are excluded.'),
                        value: s.incomingTlsOnly,
                        onChanged: s.protectMode ? null : (v) => s.update(() => s.requireIncomingTls = v),
                      ),
                      ProtocolPanel(service: widget.svc),
                      SwitchListTile(
                        secondary: const _Ic(Icons.verified_user_outlined),
                        title: Text(s.tr('trustedOnly')),
                        subtitle: Text(s.tr('trustedOnlyDesc')),
                        value: s.trustedOnly,
                        onChanged: (v) => s.update(() => s.trustedOnly = v),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.devices_other_rounded),
                        title: Text(s.tr('trustedDevs')),
                        subtitle: Text(
                          s.trusted.isEmpty
                              ? s.tr('noneYet')
                              : s.trusted
                                  .map(Settings.formatTrustedEntry)
                                  .join(', '),
                        ),
                        trailing: s.trusted.isEmpty
                            ? null
                            : IconButton(
                                tooltip: s.tr('clearTrustedDevices'),
                                icon: const Icon(Icons.clear_all_rounded),
                                onPressed: () =>
                                    s.update(() => s.trusted.clear()),
                              ),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.visibility_off_outlined),
                        title: Text(s.tr('ipTitle')),
                        subtitle: Text(s.tr('ipSub')),
                        value: s.showIps,
                        onChanged: (v) => s.update(() => s.showIps = v),
                      ),
                    ],
                  ),
                  // 7. Notifications
                  _Section(
                    title: s.tr('settingsCatNotifications'),
                    icon: Icons.notifications_none_rounded,
                    children: [
                      SwitchListTile(
                        secondary: const _Ic(Icons.volume_up_outlined),
                        title: Text(s.tr('soundDone')),
                        subtitle: Text(s.tr('soundDoneDesc')),
                        value: s.soundOnDone,
                        onChanged: (v) => s.update(() => s.soundOnDone = v),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.content_copy_rounded),
                        title: Text(s.tr('autoCopyReceivedText')),
                        subtitle: Text(s.tr('autoCopyReceivedTextDesc')),
                        value: s.autoCopyReceivedText,
                        onChanged: (v) =>
                            s.update(() => s.autoCopyReceivedText = v),
                      ),
                      if (isMobile) ...[
                        SwitchListTile(
                          secondary: const _Ic(Icons.vibration_rounded),
                          title: Text(s.tr('hapticTitle')),
                          subtitle: Text(s.tr('hapticSub')),
                          value: s.haptics,
                          onChanged: (v) => s.update(() {
                            s.haptics = v;
                            if (v && s.hapticStrength == 0) {
                              s.hapticStrength = 1;
                            }
                          }),
                        ),
                        ListTile(
                          leading: const _Ic(Icons.touch_app_outlined),
                          title: Text(s.tr('hapticStrength')),
                          subtitle: Text(s.tr('hapticStrengthDesc')),
                          trailing: BridgeDropdown<int>(
                            compact: true,
                            value: s.haptics ? s.hapticStrength.clamp(0, 2) : 0,
                            options: [
                              BridgeDropdownOption(
                                  value: 0, label: s.tr('hapticOff')),
                              BridgeDropdownOption(
                                  value: 1, label: s.tr('hapticLight')),
                              BridgeDropdownOption(
                                  value: 2, label: s.tr('hapticCrisp')),
                            ],
                            onChanged: (v) => s.update(() {
                              s.hapticStrength = v;
                              s.haptics = v > 0;
                            }),
                          ),
                        ),
                      ],
                    ],
                  ),
                  // 8. History
                  _Section(
                    title: s.tr('history'),
                    icon: Icons.history_rounded,
                    children: [
                      SwitchListTile(
                        secondary: const _Ic(Icons.history_rounded),
                        title: Text(s.tr('saveHistory')),
                        value: s.keepHistory,
                        onChanged: (v) => s.update(() => s.keepHistory = v),
                      ),
                      ListTile(
                        enabled: s.keepHistory,
                        leading: const _Ic(Icons.format_list_numbered_rounded),
                        title: Text(s.tr('historySize')),
                        subtitle: Text(
                          s.tr('keepLastTransfers')
                              .replaceAll('{n}', '${s.historyLimit}'),
                        ),
                        trailing: BridgeDropdown<int>(
                          compact: true,
                          enabled: s.keepHistory,
                          value: s.historyLimit,
                          options: [
                            for (final n in const [50, 100, 200, 500])
                              BridgeDropdownOption(value: n, label: '$n'),
                          ],
                          onChanged: s.keepHistory
                              ? (v) => s.update(() => s.historyLimit = v)
                              : null,
                        ),
                      ),
                      SwitchListTile(
                        secondary: const _Ic(Icons.help_outline_rounded),
                        title: Text(s.tr('confirmClear')),
                        subtitle: Text(s.tr('confirmClearDesc')),
                        value: s.confirmClear,
                        onChanged: s.keepHistory
                            ? (v) => s.update(() => s.confirmClear = v)
                            : null,
                      ),
                      ListTile(
                        leading: const _Ic(Icons.delete_outline_rounded),
                        title: Text(s.tr('clearHistory')),
                        subtitle: Text(s.tr('historyRemoveRecordNote')),
                        onTap: () async {
                          if (s.confirmClear) {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: p.card,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    side: BorderSide(color: p.borderStrong)),
                                title: Text('${s.tr('clearHistory')}?'),
                                content:
                                    Text(s.tr('historyRemoveRecordNote')),
                                actions: [
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: Text(s.tr('cancel'))),
                                  BridgeButton(
                                    label: s.tr('clearHistory'),
                                    variant: BridgeButtonVariant.danger,
                                    compact: true,
                                    onTap: () => Navigator.pop(ctx, true),
                                  ),
                                ],
                              ),
                            );
                            if (ok != true) return;
                          }
                          widget.svc.clearHistory();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.tr('historyCleared'))));
                        },
                      ),
                    ],
                  ),
                  // 9. About (§2, §3, §13)
                  _Section(
                    title: s.tr('about'),
                    icon: Icons.info_outline_rounded,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Row(
                          children: [
                            const LbAppLogo(size: 56),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    kAppName,
                                    style: LbTokens.of(context).displayL.copyWith(fontSize: 18),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    s.tr('licenseBadge').replaceAll('{v}', kVersion),
                                    style: LbTokens.of(context).monoS,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Text(
                          s.tr('createdBy'),
                          style: LbTokens.of(context).labelCaps,
                        ),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.code_rounded),
                        title: const Text('5ratis',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('https://github.com/5ratis'),
                        trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                        onTap: () => _openGithub('https://github.com/5ratis'),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.code_rounded),
                        title: const Text('unqale',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('https://github.com/unqale'),
                        trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                        onTap: () => _openGithub('https://github.com/unqale'),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.new_releases_outlined),
                        title: Text(s.tr('whatsNew')),
                        subtitle: Text(
                            '${s.tr('update')} $kVersion — ${kChangelog.first.title(s.language)}'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showChangelog(context, s),
                      ),
                      ListTile(
                        leading: const _Ic(Icons.restore_rounded),
                        title: Text(s.tr('resetSettings')),
                        subtitle: Text(s.tr('settingsResetDetails')),
                        onTap: _confirmReset,
                      ),
                    ],
                  ),
                ];

                final subs = <String>[
                  s.tr('settingsSubGeneral'),
                  s.tr('subAppearance'),
                  s.tr('subReceive'),
                  s.tr('subLink'),
                  s.tr('subNetwork'),
                  s.tr('subRemote'),
                  s.tr('settingsSubSecurity'),
                  s.tr('settingsSubNotifications'),
                  s.tr('subHistory'),
                  s.tr('subAbout'),
                ];

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(s.tr('settings'), style: LbTokens.of(context).title),
                    const SizedBox(height: 16),
                    if (box.maxWidth >= 820)
                      _twoPane(secs, subs)
                    else
                      _mobileSettingsPane(secs, subs),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecurityTools extends StatelessWidget {
  const _SecurityTools({required this.settings});
  final Settings settings;
  @override Widget build(BuildContext context){
    final s=settings;
    final tr=s.language==AppLang.turkish;
    return Material(type:MaterialType.transparency,child:Column(children:[
      if(Platform.isLinux)SwitchListTile(
        secondary:const Icon(Icons.security_outlined),
        title:const Text('ClamAV'),
        subtitle:Text(tr?'Gelen uygulama dosyalarını kaydetmeden tara. clamscan ve güncel imzalar gerekir. Tarama başarısız olursa aktarım reddedilir.'
          :'Scan incoming app files before saving. Requires clamscan and current signatures. Failed scans reject the transfer.'),
        value:s.clamScan,onChanged:(v)=>s.update(()=>s.clamScan=v)),
      if(Platform.isWindows)SwitchListTile(
        secondary:const Icon(Icons.security_outlined),
        title:const Text('Microsoft Defender'),
        subtitle:Text(tr?'Gelen uygulama dosyalarını kaydetmeden tara. Tarama başarısız olursa reddet. Tarayıcı indirmelerini kapsamaz.'
          :'Scan incoming app files before saving. Reject if the scan fails. Browser downloads are excluded.'),
        value:s.defenderScan,onChanged:(v)=>s.update(()=>s.defenderScan=v)),
      if(!Platform.isLinux)ListTile(leading:const Icon(Icons.lock_clock_outlined),
        title:Text(tr?'Otomatik kilit':'Auto Lock'),
        subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr?'Açılışta ve boşta kaldığında cihaz doğrulaması ister. Aktarımlar devam eder.':
          'Require device verification on launch and after inactivity. Transfers continue.'),
          Wrap(spacing:10,crossAxisAlignment:WrapCrossAlignment.center,children:[
          DropdownButton<int>(value:s.lockMinutes,items:[
            for(final m in Settings.lockChoices)DropdownMenuItem(value:m,child:Text(m==0?s.tr('off'):'$m ${tr?'dk':'min'}'))
          ],onChanged:(v)async{
            if(v==null||v==s.lockMinutes)return;
            final ok=await verifyOwner(tr);
            if(!context.mounted||s.screenLocked)return;
            if(ok){s.update(()=>s.lockMinutes=v);}
            else{ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr?'Cihaz doğrulaması yapılamadı. Ayar değiştirilmedi.':'Device verification unavailable or cancelled. Setting unchanged.')));}
          }),
          if(s.lockMinutes>0)TextButton(onPressed:()=>context.findAncestorStateOfType<AutoLockState>()?.lock(),child:Text(tr?'Şimdi kilitle':'Lock now'))
          ])
        ])),
    ]));
  }
}

class SecurityCenter extends StatelessWidget {
  const SecurityCenter({super.key,required this.service});
  final DropService service;
  @override
  Widget build(BuildContext context){
    final s=service.cfg;
    final tr=s.language==AppLang.turkish;
    final t=LbTokens.of(context);
    return ListenableBuilder(listenable:Listenable.merge([s,service]),builder:(context,_){
      final events=service.audit;
      final alerts=<String>[
        if(service.online&&!service.tlsActive) tr?'TLS kullanılamıyor':'TLS unavailable',
        if(service.online&&!s.incomingTlsOnly) tr?'Yerel HTTP açık':'Local HTTP allowed',
        if(service.share!=null) tr?'QR paylaşımı açık':'QR sharing active',
        if(service.plainChatCount>0) tr?'Şifresiz sohbet açık':'Unencrypted chat open',
        if(s.remoteEnabled) tr?'Uzak erişim açık':'Remote access enabled',
        if(s.allowAuto) tr?'Otomatik kabul açık':'Auto-accept enabled',
      ];
      return Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr?'Güvenlik Merkezi':'Security Center',style:t.section),
        const SizedBox(height:8),
        Wrap(spacing:8,runSpacing:6,children:[
          for(final label in [
            '${tr?'Oturum':'Sessions'} · ${service.activeSessionCount}',
            '${tr?'Güvenilen':'Trusted'} · ${s.trusted.length}',
            'TLS · ${service.tlsActive?'ON':'OFF'}',
          ]) DecoratedBox(decoration:BoxDecoration(color:t.accentSoft,borderRadius:BorderRadius.circular(7)),child:Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),child:Text(label,style:t.caption))),
        ]),
        for(final alert in alerts)Padding(padding:const EdgeInsets.only(top:8),child:Row(children:[Icon(Icons.info_outline,size:16,color:t.warn),const SizedBox(width:8),Expanded(child:Text(alert,style:t.bodyS))])),
        const SizedBox(height:8),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:Text(tr?'Güvenlik günlüğü':'Security log'),
          subtitle:Text(tr?'Son 60 olay · Yalnızca bellekte':'Last 60 events · Memory only',style:t.caption),
          children:[
            if(events.isEmpty)Text(tr?'Henüz olay yok':'No events yet'),
            for(final e in events)Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[
              Text(fmtTime(e.time),style:t.monoS),const SizedBox(width:10),
              Expanded(child:Text(tr?e.event.tr:e.event.en,style:t.bodyS)),
              if(e.count>1)Text('×${e.count}',style:t.caption)
            ])),
            if(events.isNotEmpty)TextButton(onPressed:service.clearAudit,child:Text(tr?'Günlüğü temizle':'Clear log')),
          ]),
        Wrap(spacing:8,runSpacing:4,children:[
          if(service.share!=null)OutlinedButton(onPressed:()=>service.stopShare(),child:Text(tr?'QR paylaşımını durdur':'Stop QR sharing')),
          if(service.online)OutlinedButton.icon(icon:const Icon(Icons.power_settings_new,size:16),label:Text(tr?'Çevrimdışı ol':'Go offline'),onPressed:()async{
            final stop=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
              title:Text(tr?'Bağlantıları kapat?':'Close connections?'),
              content:Text(tr?'Uygulama aktarımları ve QR paylaşımı durur. Tarayıcıdaki WebRTC oturumunu ayrıca kapat.':'Stops app transfers and QR sharing. Close browser WebRTC sessions separately.'),
              actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(s.tr('cancel'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr?'Durdur':'Stop'))]));
            if(stop==true&&context.mounted)await service.setOnline(false);
          }),
        ])
      ]));
    });
  }
}

class ProtocolPanel extends StatelessWidget {
  const ProtocolPanel({super.key, required this.service});
  final DropService service;

  @override
  Widget build(BuildContext context) {
    final s = service.cfg;
    final t = LbTokens.of(context);
    String tr(String turkish, String english) =>
        s.language == AppLang.turkish ? turkish : english;
    return ListenableBuilder(
      listenable: Listenable.merge([service, s]),
      builder: (context, _) {
        final tls = service.online && service.tlsActive;
        final http = service.httpPort;
        final udp = service.discoveryPort;
        final qr = http != null && service.share?.isExpired == false;
        final off = s.tr('off');
        Widget row(IconData icon, String name, String value, String detail,
            {bool warning = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: warning ? t.warn : t.inkMuted),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(name, style: TextStyle(fontWeight: FontWeight.w600, color: t.ink)),
                Text(value, style: TextStyle(fontSize: 12, color: warning ? t.warn : t.inkMuted)),
              ]),
              const SizedBox(height: 3),
              Text(detail, style: TextStyle(fontSize: 12, color: t.inkMuted)),
            ])),
          ]),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Bağlantı protokolleri', 'Connection protocols'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.ink)),
            const SizedBox(height: 6),
            row(Icons.lock_outline, 'HTTPS / TLS', tls ? 'TCP · ${service.tlsPort}' : off,
                !tls && s.incomingTlsOnly && service.online
                  ? tr('TLS kullanılamıyor. Yeni uygulama istekleri engellenir.', 'TLS unavailable. New app requests are blocked.')
                  : "${s.tr('receive')} · ${service.receiveLabel}",
                warning: !tls && s.incomingTlsOnly && service.online),
            row(Icons.language, 'HTTP', http == null ? off : 'TCP · $http',
                s.incomingTlsOnly
                  ? tr('Cihaz bilgisi ve QR için açık kalabilir.', 'Available for device info and QR sharing.')
                  : tr('Yerel ağdaki uygulama istekleri şifresiz olabilir.', 'Local app requests may be unencrypted.')),
            row(Icons.qr_code, 'QR / HTTP', qr ? s.tr('activeLabel') : off,
                "${tr('QR bağlantısı şifresizdir. İndirme onayı', 'QR links are unencrypted. Download approval')} · ${(service.share?.requireApproval ?? s.askShare) ? s.tr('powerOn') : off}", warning: qr),
            if (s.allowedExtensionFilter.trim().isNotEmpty)
              Text(s.tr('sharingExtFilterActive').replaceAll('{ext}', s.allowedExtensionFilter.trim())),
            row(Icons.chat_bubble_outline, 'WebSocket',
                'WSS · ${service.secureChatCount}    WS · ${service.plainChatCount}',
                tr('Açık sohbetler. WSS şifreli, WS şifresizdir.', 'Open chats. WSS is encrypted, WS is unencrypted.'),
                warning: service.plainChatCount > 0),
            row(Icons.wifi_tethering_rounded, tr('Cihaz keşfi', 'Device discovery'),
                udp == null ? off : 'UDP · $udp',
                udp == null ? tr('Dinleyici kapalı.', 'Listener inactive.')
                  : s.discoverable ? tr('Yerel keşif isteklerine yanıt verilir.', 'Responds to local discovery requests.')
                  : tr('Gizli. Keşif isteklerine yanıt verilmez.', 'Hidden. Discovery requests are ignored.')),
          ]),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData? icon;
  final List<Widget> children;
  final bool header;
  const _Section(
      {required this.title, required this.children, this.icon, this.header = true});

  Widget _enhanceChild(Widget child) {
    if (child is SwitchListTile) {
      return _KineticSwitchTileRow(tile: child);
    }
    if (child is ListTile) {
      return _KineticListTileRow(tile: child);
    }
    if (child is Opacity && child.child != null) {
      return Opacity(
        key: child.key,
        opacity: child.opacity,
        child: _enhanceChild(child.child!),
      );
    }
    if (child is AbsorbPointer && child.child != null) {
      return AbsorbPointer(
        key: child.key,
        absorbing: child.absorbing,
        child: _enhanceChild(child.child!),
      );
    }
    if (child is IgnorePointer && child.child != null) {
      return IgnorePointer(
        key: child.key,
        ignoring: child.ignoring,
        child: _enhanceChild(child.child!),
      );
    }
    if (child is Tooltip && child.child != null) {
      return Tooltip(
        key: child.key,
        message: child.message ?? '',
        child: _enhanceChild(child.child!),
      );
    }
    return child;
  }

  @override
  Widget build(BuildContext context) {
    final p = EditorialTheme.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, thickness: 1, color: p.border));
      rows.add(_enhanceChild(children[i]));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: p.accent),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          LbPlate(
            tier: LbSurfaceTier.plate,
            padding: EdgeInsets.zero,
            child: Column(children: rows),
          ),
        ],
      ),
    );
  }
}

/// Sculpted kinetic Settings toggle row replacing flat Material `SwitchListTile`
/// with cursor-tracking glow, specular sheen sweep, click shockwave, icon pop,
/// and our liquid-stretch [BridgeSwitch].
class _KineticSwitchTileRow extends StatelessWidget {
  final SwitchListTile tile;
  const _KineticSwitchTileRow({required this.tile});

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = tile.onChanged != null;
    final active = tile.value;

    return InkWell(
      onTap: enabled ? () => tile.onChanged?.call(!active) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.48,
          child: Row(
            children: [
              if (tile.secondary != null) ...[
                IconTheme.merge(
                  data: IconThemeData(size: 18, color: active ? t.accent : t.inkFaint),
                  child: tile.secondary!,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tile.title != null)
                      DefaultTextStyle.merge(
                        style: t.bodyMedium,
                        child: tile.title!,
                      ),
                    if (tile.subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: t.caption,
                        child: tile.subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              LbSwitch(value: active, onChanged: tile.onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

class _KineticListTileRow extends StatefulWidget {
  final ListTile tile;
  const _KineticListTileRow({required this.tile});

  @override
  State<_KineticListTileRow> createState() => _KineticListTileRowState();
}

class _KineticListTileRowState extends State<_KineticListTileRow> {
  @override
  Widget build(BuildContext context) {
    final tile = widget.tile;
    final t = LbTokens.of(context);
    final enabled = tile.enabled;

    return InkWell(
      onTap: enabled ? tile.onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.48,
          child: Row(
            children: [
              if (tile.leading != null) ...[
                IconTheme.merge(
                  data: IconThemeData(size: 18, color: t.inkFaint),
                  child: tile.leading!,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tile.title != null)
                      DefaultTextStyle.merge(
                        style: t.bodyMedium,
                        child: tile.title!,
                      ),
                    if (tile.subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: t.caption,
                        child: tile.subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              if (tile.trailing != null) ...[
                const SizedBox(width: 12),
                tile.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

void showChangelog(BuildContext context, Settings s) {
  showLbWhatsNewDialog(
    context: context,
    tr: s.tr,
    entries: [
      for (var i = 0; i < kChangelog.length; i++)
        LbReleaseNoteEntry(
          version: 'v${kChangelog[i].version}',
          title: kChangelog[i].title(s.language),
          bullets: kChangelog[i].lines(s.language),
          isCurrent: i == 0,
        ),
    ],
  );
}

class _SettingsCatTile extends StatefulWidget {
  final Key tileKey;
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SettingsCatTile({
    required this.tileKey,
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SettingsCatTile> createState() => _SettingsCatTileState();
}

class _SettingsCatTileState extends State<_SettingsCatTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _pointer.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.975,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final sel = widget.selected;
    final shape = lbSquircleShape(LbRadius.sm);

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) {
          _pointer.value = null;
          setState(() => _hovered = false);
        },
        onHover: !t.disableEffects ? (e) => _pointer.value = e.localPosition : null,
        child: GestureDetector(
          key: widget.tileKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressDown(t),
          onTapUp: (_) => _pressUp(t),
          onTapCancel: () => _pressUp(t),
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _scaleCtrl,
            builder: (_, child) => Transform.scale(
              scale: _scaleCtrl.value.clamp(0.95, 1.02),
              child: child,
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: shape),
              child: Container(
                height: 38,
                decoration: ShapeDecoration(
                  color: sel
                      ? t.accent.withValues(alpha: t.isLight ? 0.13 : 0.14)
                      : t.transparent,
                  shape: lbSquircleShape(
                    LbRadius.sm,
                    side: sel
                        ? BorderSide(
                            color: t.hairlineStrong,
                            width: lbHairlineWidth(context),
                          )
                        : BorderSide.none,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(
                        widget.icon,
                        size: 16.5,
                        color: sel
                            ? t.accent
                            : (_hovered ? t.ink : t.inkMuted),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodyS.copyWith(
                            color: sel || _hovered ? t.ink : t.inkMuted,
                            fontWeight:
                                sel ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LbLanguageTile extends StatefulWidget {
  final String code;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LbLanguageTile({
    required this.code,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_LbLanguageTile> createState() => _LbLanguageTileState();
}

class _LbLanguageTileState extends State<_LbLanguageTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _pointer.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.965,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final sel = widget.selected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        _pointer.value = null;
        setState(() => _hovered = false);
      },
      onHover: !t.disableEffects ? (e) => _pointer.value = e.localPosition : null,
      child: GestureDetector(
        onTapDown: (_) => _pressDown(t),
        onTapUp: (_) => _pressUp(t),
        onTapCancel: () => _pressUp(t),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.94, 1.03),
            child: child,
          ),
          child: AnimatedContainer(
            duration: t.dur(const Duration(milliseconds: 180)),
            curve: LbMotion.ease,
            transform: Matrix4.translationValues(
              0.0,
              _hovered && !t.disableEffects ? -1.5 : 0.0,
              0.0,
            ),
            height: 42,
            decoration: ShapeDecoration(
              color: sel
                  ? t.accentSoft
                  : (_hovered ? t.glassHoverFill : t.raised),
              shape: lbSquircleShape(
                LbRadius.sm,
                side: BorderSide(
                  color: sel
                      ? t.accent
                      : (_hovered ? t.hairlineStrong : t.hairline),
                  width: sel ? 1.25 : lbHairlineWidth(context),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(
                    widget.code,
                    style: t.monoS.copyWith(
                      fontWeight: FontWeight.w600,
                      color: sel
                          ? t.accent
                          : (_hovered ? t.inkMuted : t.inkFaint),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyS.copyWith(
                        fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                        color: sel || _hovered ? t.ink : t.inkMuted,
                      ),
                    ),
                  ),
                  if (sel)
                    Icon(
                      PhosphorIconsRegular.check,
                      size: 14.5,
                      color: t.accent,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileGlassSheetRow extends StatefulWidget {
  final IconData icon;
  final IconData activeIcon;
  final String title;
  final String subtitle;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _MobileGlassSheetRow({
    required this.icon,
    required this.activeIcon,
    required this.title,
    required this.subtitle,
    required this.active,
    this.badge = 0,
    required this.onTap,
  });

  @override
  State<_MobileGlassSheetRow> createState() => _MobileGlassSheetRowState();
}

class _MobileGlassSheetRowState extends State<_MobileGlassSheetRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed && !t.disableEffects ? 0.97 : 1.0,
        duration: t.dur(const Duration(milliseconds: 100)),
        curve: LbMotion.ease,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: ShapeDecoration(
            color: widget.active
                ? t.accent.withValues(alpha: t.isLight ? 0.14 : 0.18)
                : t.raised.withValues(alpha: t.isLight ? 0.80 : 0.60),
            shape: lbSquircleShape(
              LbRadius.md - 4,
              side: BorderSide(
                color: widget.active
                    ? t.accent.withValues(alpha: 0.55)
                    : t.hairline,
                width: widget.active ? 1.2 : lbHairlineWidth(context),
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: ShapeDecoration(
                  color: widget.active
                      ? t.accent.withValues(alpha: 0.18)
                      : t.canvas.withValues(alpha: t.isLight ? 0.55 : 0.42),
                  shape: lbSquircleShape(LbRadius.sm),
                ),
                child: Center(
                  child: widget.active
                      ? LbDuotoneIcon(
                          regular: widget.icon,
                          fill: widget.activeIcon,
                          color: t.accent,
                          size: 19,
                        )
                      : Icon(widget.icon, size: 19, color: t.ink),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: widget.active ? t.accent : t.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.caption.copyWith(
                        fontSize: 11.5,
                        color: t.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.badge > 0) ...[
                const SizedBox(width: 8),
                LbChip(label: '${widget.badge}', color: t.warn, mono: true),
              ],
              const SizedBox(width: 6),
              Icon(
                PhosphorIconsRegular.caretRight,
                size: 15,
                color: widget.active ? t.accent : t.inkFaint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileGlassHubTile extends StatefulWidget {
  final IconData icon;
  final IconData activeIcon;
  final String title;
  final bool active;
  final int badge;
  final String? tag;
  final VoidCallback onTap;

  const _MobileGlassHubTile({
    required this.icon,
    required this.activeIcon,
    required this.title,
    required this.active,
    this.badge = 0,
    this.tag,
    required this.onTap,
  });

  @override
  State<_MobileGlassHubTile> createState() => _MobileGlassHubTileState();
}

class _MobileGlassHubTileState extends State<_MobileGlassHubTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed && !t.disableEffects ? 0.96 : 1.0,
        duration: t.dur(const Duration(milliseconds: 100)),
        curve: LbMotion.ease,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: ShapeDecoration(
            color: widget.active
                ? t.accent.withValues(alpha: t.isLight ? 0.14 : 0.18)
                : t.raised.withValues(alpha: t.isLight ? 0.78 : 0.56),
            shape: lbSquircleShape(
              LbRadius.sm + 2,
              side: BorderSide(
                color: widget.active
                    ? t.accent.withValues(alpha: 0.55)
                    : t.hairline,
                width: widget.active ? 1.2 : lbHairlineWidth(context),
              ),
            ),
          ),
          child: Row(
            children: [
              widget.active
                  ? LbDuotoneIcon(
                      regular: widget.icon,
                      fill: widget.activeIcon,
                      color: t.accent,
                      size: 18,
                    )
                  : Icon(widget.icon, size: 18, color: t.inkMuted),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: widget.active ? t.accent : t.ink,
                  ),
                ),
              ),
              if (widget.badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: ShapeDecoration(
                    color: t.warn,
                    shape: lbSquircleShape(6),
                  ),
                  child: Text(
                    '${widget.badge}',
                    style: t.monoS.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: t.pureBlack,
                    ),
                  ),
                )
              else if (widget.tag != null)
                Text(
                  widget.tag!,
                  style: t.monoS.copyWith(fontSize: 9.5, color: t.inkFaint),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

