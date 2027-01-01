# LocalBridge Internet

Uygulamadan Global Connect → İnternet → Tarayıcıda aç yolunu izle. İki kişi de uygulamadan açabilir. Alternatif olarak iki kişi de aynı güvenilir `bridge/index.html` dosyasını güncel Chrome veya Edge ile açabilir. Uygulama dosyayı yalnızca kendi cihazındaki tarayıcıya sunar. Yerel 127.0.0.1 bağlantısını karşı tarafa göndermeyin.

1. Gönderen bir davet oluştursun ve kodu alıcıya özel bir kanaldan iletsin.
2. Alıcı “Davetim var” seçeneğiyle kodu girsin ve üretilen yanıtı gönderene geri iletsin.
3. Gönderen yanıtı girsin. Ekranlardaki numarayı telefonla karşılaştırın. Eşleşmiyorsa iki tarafta da sıfırlayın.
4. İkiniz de onaylayın. Gönderen bir dosya seçsin. Alıcı kabul ettikten sonra aktarım başlar. Bittiğinde alıcı “Dosyayı kaydet” seçeneğine dokunsun.
5. Yeni dosya için iki tarafta da sıfırlayın. Sekmeleri açık tutun. Telefonda tarayıcıyı ön planda tutun.

Her oturum bir dosya taşır. Alıcı dosyayı bellekte biriktirdiğinden sınır 64 MiB. Bağlantı kesilince devam etme desteği yok. Uygulamadaki Protect Mode ayarları ve indirme klasörü tarayıcıya aktarılmaz. Tarayıcıda her dosya için ayrı onay ve sabit bir uzantı filtresi vardır. İçerik taraması yapılmaz.

Kodlar ağ bilgileri içerebilir. Varsayılan Google STUN hizmeti genel adres keşfi içindir. Ağ seçeneklerinden kapatılabilir. Doğrudan bağlantıya izin vermeyen ağlarda iki kişi de bağlantıyı başlatmadan önce kendi TURN adresini ve geçici kimlik bilgilerini girmelidir. TURN hizmeti bu projeye dahil değildir. Parolaları site kaynaklarına yazmayın.

## Gelecekte siteye ekleme

Bu klasör mevcut siteyi değiştirmez. Yayımlama kararı verildiğinde yalnızca `bridge/index.html` dosyasını mevcut sitenin statik çıktı dizinindeki `bridge/index.html` yoluna eklemek yeterlidir. Sitenin diğer dosyaları korunmalıdır. Hedef adres https://unqale.pages.dev/bridge/ olacaktır. Sayfa bağımsız çalışır ve harici JS paketi gerektirmez. Uygulama ile site aynı HTML dosyasını kullanır.

## Test

`tool/bridge_test.cjs` iki ayrı tarayıcı bağlamında yerel WebRTC oturumu açar. Node.js ortamında playwright-core kurulu ve CHROME değişkeni tarayıcı yoluna ayarlı olmalıdır. STUN kapalıdır. Bu test internet üzerindeki NAT ve TURN geçişlerini doğrulamaz.


## Global Relay

İki kullanıcı da Global Connect → Global Relay seçeneğini açar. Güvenilir bir TURN hizmetinden alınan sunucu adresini ve geçici kimlik bilgilerini girer. Her kullanıcı kendi bilgilerini kullanır. Davet ve yanıt kodları normal akışla paylaşılır. Relay modunda tarayıcı doğrudan bağlantıya geri dönmez. Aktarım öncesinde iki tarafta da Global Relay · TURN yazısını kontrol edin ve doğrulama numaralarını karşılaştırın. Genel kullanıma açık TURN hesabı uygulamaya dahil değildir.

Yerel deneme için playwright-core yanında node-turn 0.0.6 paketini yalnız test ortamında yükleyin. TEST_RELAY=1 ile tool/bridge_test.cjs çalıştırıldığında 127.0.0.1 üzerinde rastgele parola kullanan geçici TURN sunucusu açılır. Bu test sunucusunu internete açmayın.
