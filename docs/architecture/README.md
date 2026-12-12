# MirrorLine mimarisi

- **Mobil (`apps/mobile/`):** Flutter istemcisi Main ve Source rollerini sunar. Ürün Android ve iOS ile sınırlıdır; Android önceliklidir ve Android'e özgü arama, SMS ve bildirim yetenekleri iOS için varsayılmaz. Hedef bağımlılık yönü **UI → UI service → Service → Facade → Base**; uygulama bileşenlerinin bağlantısı composition root'ta kurulur. [Katman sözleşmesi ve geçiş planı](../refactor/plan.md) mevcut kapsamı ve açık işleri ayırır.
- **Sunucu (`apps/server/`):** Kotlin/Spring, hesap ve oturumları, cihaz üyeliğini, sunucu aracılı eşleştirmeyi ve şifreli relay posta kutusunu yönetir. PostgreSQL kalıcılık sağlar; şema Flyway ile sürümlenir. Source imzalı ve şifreli zarfı sunucuya gönderir, Main içeriği yetkili istekle alır ve teslimi onaylar. Özel cihaz anahtarları cihazda kalır; push yalnızca içeriksiz uyandırma sinyali taşır.
- **Altyapı (`infra/`):** Yerel ve VPS Compose ortamları sunucuyu ve PostgreSQL'i çalıştırır. [VPS çalışma kılavuzu](../../infra/vps/README.md) TLS, işletim ve kurtarma prosedürlerini taşır; prosedürlerin varlığı üretim doğrulaması sayılmaz.
- **Geçiş sınırı:** Hedef sunucu aracılı akıştır. [LAN/VPN envanterindeki](../LEGACY_TRANSPORT_INVENTORY.md) hâlâ kullanılan yollar, yerine geçen arayüz ile [gerçek cihaz paritesi](../ANDROID_TWO_DEVICE_ACCEPTANCE_196.md) kabul edilene kadar korunur. İlgisiz kimlik, anahtarlar, onay ve geçmiş korunur.

Kalıcı sözleşmeler: [ürün](../MIRRORLINE_PRODUCT.md), [ekranlar ve durum tasarımı](../stitch-wireframe/README.md), [anahtar yaşam döngüsü](../KEY_LIFECYCLE_V1.md), [relay posta kutusu](../RELAY_MAILBOX_V1.md), [güvenlik geçmişi ve oturumlar](../SECURITY_HISTORY_V1.md), [push ve saklama](../PUSH_RETENTION_V1.md). İş ve kabul durumları [yol haritası](../plan.md) ve [ana görevler](../tasks.md) üzerinden izlenir.

## Karar kayıtları

| No | Karar | Durum |
|---|---|---|
| ADR-0001 | [Repo içi iş kayıtları ve araç geçişi](adr/0001-repo-ici-is-kayitlari.md) | Kabul edildi; hosted CI bölümünün yerini ADR-0002 aldı |
| ADR-0002 | [Yerel aday doğrulaması ve Android sürüm provası](adr/0002-yerel-dogrulama-ve-surum-provasi.md) | Kabul edildi |
