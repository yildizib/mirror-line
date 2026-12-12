# MirrorLine Ürün Dokümanı

**Dil / Language:** [Türkçe](#turkce) | [English](#english)

<a id="turkce"></a>

## Onaylanmış hedef ürün

Mobil ürün kapsamı Android ve iOS ile sınırlıdır; Android önceliklidir. Aşağıda
açıklanan çağrı, SMS ve bildirim yakalama hedefi Android'e odaklanır; iOS'ta
eşdeğer özelliklerin mevcut olduğu anlamına gelmez. Web iskeleti desteklenen
ürün hedefi değildir.

MirrorLine, iki Android telefon arasındaki çağrı olaylarını, SMS'leri ve
seçili uygulama bildirimlerini **sunucu aracılı uçtan uca şifreli** olarak
eşitler. SIM kartın bulunduğu telefon **Kaynak (Source)**, kullanıcının günlük
kullandığı telefon **Ana (Main)** rolündedir. Ana ve Kaynak farklı ağlarda
olabilir; hedef üründe LAN, VPN, IP adresi, UDP beacon, subnet taraması veya
doğrudan cihaz soketi gerekmez.

Sunucu hesap, cihaz, eşleştirme, anahtar meta verisi, şifreli posta kutusu ve
güvenlik denetimini yönetir. Sunucu çağrı/SMS/bildirim içeriğini veya uçtan uca
özel anahtarları görmez ya da saklamaz.

## Amaç ve roller

MirrorLine, kullanıcının SIM kartlı telefonu yanında değilken iletişim
olaylarını Ana Telefonda güvenle takip etmesini ve uygun uzaktan eylemleri
yapmasını sağlar.

- **Ana Telefon:** Birleştirilmiş akışı gösterir, Kaynakları yönetir, geçerli
  çağrı reddetme ve SMS gönderme eylemlerini başlatır.
- **Kaynak Telefon:** SIM çağrı/SMS olaylarını ve seçili uygulama
  bildirimlerini yakalar; geçerli komutları uygular.
- Her hesapta en fazla **bir Ana**, en fazla **beş Kaynak** vardır.
- Sunucu `userId` ve `deviceId` değerlerini UUIDv4 olarak üretir; cihazın
  kanonik kimliği `(userId, deviceId)` çiftidir.

## Eşleştirme ve cihaz yönetimi

Eşleştirme sunucunun yönettiği bir işlemdir. Ana Telefon beş dakika geçerli,
yalnızca bir kez kullanılabilen bir QR/kısa kod açar; Kaynak kodu sunucu
üzerinden kullanır. İki cihaz kendi Ed25519 anahtarlarıyla aynı işlem kaydını
imzalar ve her iki ekranda görünen karşılaştırma değerini onaylar. Kanıtlar ve
onaylar tamamlanmadan eşleştirme kaydı oluşmaz.

Kodlar işlem sonrası, süre dolduğunda veya iptal edildiğinde yeniden kullanılamaz.
QR/kısa kod özel anahtar, ortak AES anahtarı, IP, port ya da doğrudan bağlanma
gizlisi taşımaz. Ana değişimi eski Ana oturumunu ve mevcut Kaynak eşleşmelerini
geçersiz kılar; cihaz güvenliği ekranları bu sonucu açıkça gösterir.

## Şifreleme, relay ve replay koruması

Her cihaz Ed25519 imzalama ve X25519 anahtar anlaşması özel anahtarlarını
yalnızca cihazda saklar. Sunucuya yalnızca açık anahtarlar, sürümleri ve gizli
olmayan yaşam döngüsü meta verisi gider.

- X25519 + HKDF-SHA256 her zarf için anahtar üretir; HKDF bilgisi yönü,
  gönderici/alıcı kullanıcı ve cihaz kimliklerini, `senderKeyVersion`,
  `recipientKeyVersion` ve `messageId` değerini kapsar.
- AES-256-GCM içerik şifrelemesini sağlar.
- RFC 8785 canonical JSON, imzalanan yapılandırılmış alanları sabitler.
- Ed25519 imzası RFC 8785 canonical JSON ile `protocolVersion`, `messageId`,
  `messageType`, `createdAt`, gönderici/alıcı kullanıcı ve cihaz kimlikleri,
  `senderKeyVersion`, `recipientKeyVersion`, nonce ve şifreli metni doğrudan
  kapsar; ayrı bir şifreli metin özeti gerekmez.
- Alıcı, imza/kimlik/sürüm ve GCM doğrulamasından önce içerik işlemez.
- Cihazlar gönderici-kapsamlı `messageId` ve kalıcı digest/tombstone replay
  kayıtlarını sekiz gün tutar; `createdAt` imzalı meta veridir, ancak çevrimdışı
  veya sıra dışı teslimi tek başına reddetmez.

Sunucu kabul ettiği şifreli zarfı yalnızca kendi `acceptedAt + 7 gün` süresince
saklar; istemci imzalı bir son kullanma alanı bu süreyi belirleyemez veya
uzatamaz. Push bildirimi içerik taşımaz; sadece senkronizasyon gerektiğini
uyandıran opak bir sinyaldir.

## Anahtar yaşam döngüsü

Anahtar döndürme 90 günde bir planlanır; kullanıcı manuel veya acil döndürme
başlatabilir. Ed25519 ve X25519 açık anahtarları tek bir `keyVersion` altında
birlikte döner. Yeni sürüm eski ve yeni Ed25519 anahtarlarıyla bağlılık kanıtı
sunar. Eşlerden ACK alınır; tüm ACK'ler geldiğinde ya da en geç 24 saatte yeni
sürüm etkinleşir. Eski/yeni doğrulama 14 gün örtüşür. Özel anahtarların
sunucuya yüklenmesi veya bulut yedeği yoktur.

## Geçmiş, oturum ve güvenlik denetimi

Yerel geçmiş için 7, 30, 90 veya 180 gün seçilir; varsayılan 30 gündür.
Sunucu posta kutusu süresi yedi gün, cihaz replay kaydı süresi sekiz gündür.

Başarılı giriş cihaz-bağlı bir oturum yaratır. Oturum çıkış, süre dolumu,
güvenlik geçersizleştirmesi veya cihaz iptaliyle biter. Son giriş; en son
başarılı oturum oluşturmayı gösterir, başarısız giriş bunu değiştirmez.

Güvenlik denetimi; giriş, oturum, cihaz, eşleştirme, anahtar yaşam döngüsü ve
relay güvenlik kararları için eklemeli kayıttır. Parola, token, özel anahtar,
eşleştirme kodu, düz metin, şifreli metin, mesaj içeriği ve ham IP kaydı
tutulmaz. Denetim olayları bir yıl saklanır, sonra silinir veya geri döndürülemez
biçimde anonimleştirilir.

## Kullanıcı deneyimi

Ana Telefon; birleşik gelen kutusu, çağrı ayrıntıları, SMS konuşmaları,
bildirim ayrıntıları ve Kaynak yönetimi sunar. Kaynak Telefon; koruma/izin
durumunu, paylaşım seçimlerini ve Ana bağlantısı bilgisini sunar.
Uygulama Türkçe ve İngilizce çalışır. Canlı çağrı sesi aktarılmaz; yalnızca çağrı
olayları ve geçerli kontrol komutları eşitlenir. MMS/RCS ve varsayılan SMS
uygulaması olma kapsam dışıdır.

## Teknik ve uygulama durumu

Mobil kod `base -> facade -> ui_service -> ui` sınırını korur; UI ve UI service
katmanları taban servislerine doğrudan erişmez. Hedef ürün API'leri `/v1`
altında kimlik/oturum, cihaz, eşleştirme, anahtar yaşam döngüsü, posta kutusu,
güvenlik denetimi ve iç push gruplarına ayrılır; istemciler metin yerine sabit
hata kodlarını kullanır. Sunucu kalıcılığı Flyway + `JdbcTemplate` ile açık SQL,
service/facade transaction sınırları ve PostgreSQL constraint'leri kullanır;
posta kutusu, audit, anahtar yaşam döngüsü ve kota kuralları SQL/concurrency
yoğun olduğu için JPA kullanılmaz.

Yerel veritabanı şema sürümü `19`'dur; `offline_queue.dedupe_key`
tekrarları ayırt etmek için saklanır. Saklanan eş kayıtları ile çalışma
zamanındaki tek etkin eş aynı kavram değildir.

**Uygulama durumu (29 Kasım 2026):** Sunucu aracılı hesap, cihaz kaydı,
eşleştirme, anahtar yaşam döngüsü, şifreli posta kutusu, oturum ve güvenlik
denetimi için yazılım temelleri birleştirilmiştir. Mobilde hesap ve eşleştirme
akışları, güvenlik/geçmiş ekranları ve belirli ayar ve erişilebilirlik
iyileştirmeleri otomatik testlerle doğrulanmıştır.

Ön plandaki sabit sentetik ileti testi, gerçek iletişim olaylarının genel
eşitlenmesini veya arka plan teslimini doğrulamaz. 96 ekranın tamamının
üretim akışında erişilebilirliği, bağımsız ağlarda fiziksel cihaz kabulü ve
üretim ortamında işletim/kurtarma kanıtı henüz tamamlanmamıştır. Geçişteki
eski LAN/VPN mekanizmaları eşdeğerlik ve migrasyon kanıtına kadar kalır.

Son doğrulanan yazılım temeli: [PR #176](https://github.com/yildizib/mirror-line/pull/176),
[CI](https://github.com/yildizib/mirror-line/actions/runs/46255382550):
8/8 kontrol, 932 mobil test, sıfır atlanan test ve %86,38 mobil kapsam.
Bu sonuç sürüm veya fiziksel kabul onayı değildir. Ayrıntılar
[güncel görevler](tasks.md),
[UI kanıtları](../apps/mobile/test/acceptance/STATE_EVIDENCE.md) ve
[kabul görevi #138](https://github.com/yildizib/mirror-line/issues/138)
altında izlenir.

---

<a id="english"></a>

# MirrorLine Product Document

## Approved target product

The mobile product targets Android and iOS only, with Android first. The call,
SMS, and notification capture described below focuses on Android and does not
claim equivalent capabilities on iOS. The web scaffold is not a supported
product target.

MirrorLine synchronizes phone-call events, SMS messages, and selected app
notifications between two Android phones through a **server-mediated,
end-to-end encrypted** service. The SIM-holding phone is the **Source**; the
day-to-day phone is the **Main**. Main and Source may use independent networks:
the target product requires no LAN, VPN, IP address, UDP beacon, subnet scan,
or direct device socket.

The service coordinates accounts, devices, pairing, public-key metadata,
encrypted mailboxes, and security audit. It neither sees nor retains call/SMS/
notification content or end-to-end private keys.

## Purpose and roles

MirrorLine lets a user safely follow communication events, and perform valid
remote actions, from Main while the SIM phone is elsewhere.

- **Main:** Shows the combined feed, manages Sources, and initiates valid
  call-rejection and SMS-send actions.
- **Source:** Captures SIM call/SMS events and selected app notifications, and
  performs valid commands.
- An account has at most **one Main** and **five Sources**.
- The service generates UUIDv4 `userId` and `deviceId`; `(userId, deviceId)`
  is the canonical device identity.

## Pairing and device management

Pairing is a server-managed transaction. Main opens a one-use QR/short code
valid for five minutes; Source redeems it through the service. Both devices
sign the same transaction with their Ed25519 keys and confirm a human-comparable
value shown on both screens. No pairing membership exists until both proofs and
confirmations pass.

Codes cannot be reused after redemption, expiry, cancellation, or failure. A
QR/short code carries no private key, shared AES key, IP, port, or direct
connection secret. Replacing Main invalidates the old Main session and current
Source pairings; device-security screens make that consequence explicit.

## Encryption, relay, and replay protection

Each device keeps its Ed25519 signing and X25519 key-agreement private keys
locally. The service receives only public keys, versions, and non-secret
lifecycle metadata.

- X25519 plus HKDF-SHA256 derives an envelope key; HKDF info includes direction,
  sender/recipient users and devices, `senderKeyVersion`,
  `recipientKeyVersion`, and `messageId`.
- AES-256-GCM encrypts content.
- RFC 8785 canonical JSON fixes the signed structured representation.
- The Ed25519 signature directly covers RFC 8785 canonical JSON containing
  `protocolVersion`, `messageId`, `messageType`, `createdAt`, sender/recipient
  users/devices, `senderKeyVersion`, `recipientKeyVersion`, nonce, and
  ciphertext; no separate ciphertext digest is needed in the signed envelope.
- A recipient verifies signature, identity, version, and GCM authentication
  before dispatching content.
- Devices retain sender-scoped `messageId` plus persisted digest/tombstone replay
  records for eight days. `createdAt` is signed metadata, but does not by itself
  reject legitimate offline or out-of-order delivery.

The service retains an accepted opaque encrypted mailbox envelope only until
its server-assigned `acceptedAt + 7 days`; no client-signed expiry controls that
retention. Push has no product content; it is only an opaque wake signal that
sync is required.

## Key lifecycle

Key rotation is scheduled every 90 days and also supports manual and emergency
paths. Ed25519 and X25519 public keys rotate together under one `keyVersion`.
A new version provides a continuity proof signed by both old and new Ed25519
keys. Peers acknowledge it; the new version activates at all ACKs or after at
most 24 hours. Old/new verification overlaps for 14 days. Private keys are
never uploaded or cloud-backed up.

## History, sessions, and security audit

Local history choices are 7, 30, 90, or 180 days, with 30 days by default.
Server mailbox retention is seven days and device replay-record retention is
eight days.

A successful login creates a device-bound session. A session ends through
sign-out, expiry, security invalidation, or device revocation. Last login is
the most recent successful session creation; a failed attempt never replaces it.

Security audit is append-only for authentication, sessions, devices, pairing,
key lifecycle, and relay-security decisions. It never stores passwords, tokens,
private keys, pairing codes, plaintext, ciphertext, message content, or raw IP
addresses. Audit events are retained for one year, then deleted or irreversibly
anonymized.

## User experience

Main provides a combined inbox, call details, SMS conversations, notification
details, and Source management. Source provides protection/permission status,
sharing choices and Main-connection information. The app is
available in Turkish and English. Live call audio is not transported; only call
events and valid control commands are synchronized. MMS/RCS and becoming the
default SMS app are out of scope.

## Technical and implementation status

Mobile code preserves the `base -> facade -> ui_service -> ui` boundary; UI
and UI services do not access base services directly. Target APIs live under
`/v1` in authentication/session, device, pairing, key lifecycle, mailbox,
security-audit, and internal-push groups; clients use stable error codes rather
than response text. Server persistence uses Flyway plus `JdbcTemplate` explicit
SQL, service/facade transaction boundaries, and PostgreSQL constraints. JPA is
intentionally not used because mailbox, audit, key-lifecycle, and quota rules
are SQL- and concurrency-heavy.

**Implementation status (29 November 2026):** Software foundations for
server-mediated accounts, device registration, pairing, key lifecycle,
encrypted mailboxes, sessions, and security audit have been merged. Mobile
account and pairing journeys, security/history screens, and selected settings
and accessibility improvements have automated test evidence.

The fixed foreground synthetic-message test does not establish general
synchronization of real communication events or background delivery. Full
production reachability of all 96 current screens, physical acceptance across
independent networks, and production operations/recovery evidence are still
incomplete. Transitional legacy LAN/VPN mechanisms remain until parity and
migration evidence exists.

The local database schema version is `19`; `offline_queue.dedupe_key` is
stored to distinguish duplicates. Stored peers and the single active runtime
peer are distinct concepts.

Latest verified software baseline: [PR #176](https://github.com/yildizib/mirror-line/pull/176),
[CI](https://github.com/yildizib/mirror-line/actions/runs/46255382550):
8/8 checks, 932 mobile tests, zero skips and 86.38% mobile coverage.
These results do not constitute release or physical acceptance approval.
See the [current work records](tasks.md),
[UI evidence](../apps/mobile/test/acceptance/STATE_EVIDENCE.md) and
[acceptance issue #138](https://github.com/yildizib/mirror-line/issues/138).
