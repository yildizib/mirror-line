# F-196 — İki Android cihazda parite

Eski takip kaydı: [#196](https://github.com/yildizib/mirror-line/issues/196).
Yeni GitHub issue henüz atanmadı; repo kimliği sabittir.
[Görevler](tasks.md) · [Teslim kaydı](teslim-kaydi.md)

## Kabul kriterleri

- **K1:** İki fiziksel Android, ortak LAN/VPN olmadan bağımsız ağlarda aynı
  test sunucusuna bağlanır; gerçek kamera QR ve ayrı manuel eşleştirme
  döngülerinde iki tarafta karşılaştırma ve onay gözlemlenir.
- **K2:** Desteklenen bildirim iletimi, çevrimdışı kuyruk, tekrar, replay,
  süre dolumu, ACK, yeniden başlatma ve açık rızanın geri alınması protokole
  göre doğrulanır. Protokolün desteklemediği T17.2 senaryoları ayrıca planlanır
  ve gerçek cihazda gözlemlenmeden başarılı sayılmaz.
- **K3:** Anahtar rotasyonu, iptal ve toparlanma ile içeriksiz uyandırma
  gözlemlenir; simüle push gerçek FCM kanıtı sayılmaz.
- **K4:** Her uygulanabilir protokol satırının ve erişilebilirlik akışlarının
  aday, ortam ve redakte kanıtı bağımsız gözlemle kaydedilir; eksik gözlem
  başarılı sayılmaz.
- **K5:** Sunucu ve mobil istemcinin sunucu aracılı eşleştirme akışı için ayrı
  entegrasyon kapsamı aynı adayda doğrulanır. Bu testlerin kanıtı K1'deki
  bağımsız ağ ve fiziksel cihaz kanıtından ayrı kaydedilir.

[İki cihaz protokolü](../../ANDROID_TWO_DEVICE_ACCEPTANCE_196.md) ayrıntılı
işlem ve gizlilik kurallarının tek kaynağıdır. Eski monorepo işindeki açık
iki-Android smoke da bu protokol altında izlenir; bu kayıt fiziksel kabulü
kendiliğinden tamamlamaz.
