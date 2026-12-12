# ADR-0001 — Repo içi iş kayıtları ve araç geçişi

**Durum:** Kabul edildi  
**İş:** [F-285, K1–K4](../../features/F-285-sdlc-migration/plan.md)

**K5 ilişkisi:** Hosted CI bölümünün yerini [ADR-0002](0002-yerel-dogrulama-ve-surum-provasi.md) aldı. Belge göçü ve iş eşlemesi yürürlükte.

## Bağlam ve seçenekler

OpenSpec ürün sözleşmelerini, geçiş tasarımlarını, tamamlanmış işleri ve açık kabul koşullarını aynı ağaçta tutuyor. Ağacı olduğu gibi arşivlemek keşfi kolaylaştırır, ancak metinleri çoğaltır ve hangi kopyanın geçerli olduğunu belirsiz bırakır. Yalnız Git geçmişine bağlamak basittir, fakat güncel sözleşmeleri ve açık işleri günlük akıştan çıkarır. Öneri: geçerli sözleşmeleri repo içindeki ilgili belgede tek kaynak olarak tut; yalnız tarihsel malzemeyi sabit commit'e bağla. Bedeli, silmeden önce tek seferlik dosya ve açık madde eşlemesidir. Kaynak commit dağıtılan repo geçmişinde erişilemez hale gelecekse tarihsel malzeme için bu seçenek yeterli olmaz.

## Koruma ve kaldırma sınırı

[Sabit taban: `708392774d0a77d3face05610b595c94e5d175bb`](https://github.com/yildizib/mirror-line/tree/708392774d0a77d3face05610b595c94e5d175bb/openspec). `git ls-tree -r --name-only <commit> -- openspec` **62** dosya verir: 27 `spec.md` (25 değişiklik deltası, 2 ana spec), 10'ar `proposal.md`, `design.md`, `tasks.md`, dört `.openspec.yaml` ve bir `config.yaml`.

| Kaynak kapsamı | Yeni kayıtta gereken karşılık |
|---|---|
| `add-server-backed-e2e-sync` | Ürün/rol, cihaz kimliği ve eşleştirme, sürümlü API ve hata davranışı, zarf/relay, oturum/audit, saklama, içeriksiz push ve anahtar yaşam döngüsü. [Mimari dizindeki](../README.md) geçerli belgeleri kullan; eksik normatif kuralı ilgili belgeye taşı. Açık T5.3, T14.1–2, T15.1–2, T16.2 ve T17.1–3 maddelerini aşağıdaki işlere bağla. |
| Ana Call/SMS spec'leri ve `fix-call-sms-ui-state`, `fix-deleted-paginated-items` | Call terminal durumu/reject, SMS teslim ve thread açma davranışı, yeni/eski sayfaların uzlaştırılması ve silinen öğe davranışları ürün/ekran sözleşmesinde yaşar. Ana spec ile delta tek karşılığa bağlanabilir. Tamamlanmış uygulama geçmişi sabit tabanda kalır. |
| `address-review-findings-105`, `refactor-critical-architecture-109`, `restructure-monorepo-mobile-architecture` | Kalıcı depolama güvenliği, abonelik sahipliği, doğrulama kapsamı, repo sınırları ve katman sözleşmesini mevcut mimari/refactor belgeleriyle karşılaştır. Artık geçerli olmayan başlangıç iskeleti ve önceki katman modeli tarihsel kalır. Açık monorepo iki Android smoke maddesini #196 ardılındaki fiziksel kanıta ve #199 ardılındaki son kapıya bağla. |
| `fix-pairing-runtime-discovery`, `fix-peer-identity-110`, `fix-server-socket-reconnect-guard`, `security-hardening` | Hâlen canlı LAN davranışını envanter/retirement işiyle; kimlik izolasyonu, güvenli eşleştirme, şifreli depolama ve veri koruma gibi geçiş sonrasında da geçerli kuralları ürün/güvenlik sözleşmeleriyle eşle. LAN'a özel davranışlar ancak parite sonrası kaldırma işinde emekli edilir. |
| Araç yapılandırması ve yalnız tarihsel metinler | Bir `config.yaml`, dört `.openspec.yaml` ve yürürlükte olmayan tasarım/teklif/teslim malzemesi sabit Git nesnesiyle izlenir. Güncel dalda ikinci bir OpenSpec ağacı tutulmaz. |

Developer her eski yol için tek bir envanter satırı üretir: kaynak yol, sınıf (canlı sözleşme, açık iş/kanıt, tarihsel, araç; gerekirse birden fazla), yeni belge/bölüm veya sabit geçmiş referansı ve gerekçe. Geçerli hedefte gerçekten karşılığı bulunmayan kural, açık iş veya kanıt silmeyi engeller. İşaretli 34/43, önceki uygulama durumudur. [İki cihaz protokolü](../../ANDROID_TWO_DEVICE_ACCEPTANCE_196.md) ve üretim sağlayıcı kabulü beklemede kalır. `docs/MIRRORLINE_PRODUCT.md`, `packages/contracts/README.md` ve yeni yol haritasındaki canlı kaynak bağlantıları aynı değişiklikte güncellenir.

## Yeni iş zinciri ve GitHub eşlemesi

`docs/plan.md` ürün fazlarını, `docs/tasks.md` kararlı ana iş kimliğini ve iş durumunu taşır. Yeni `docs/features/<F-kimlik>-<slug>/` veya `docs/fixes/<kararlı-fix-kimliği>-<slug>/` altında `plan.md` kabul kriterlerini (`K1…`), `tasks.md` alt görevleri (`T1…`), önkoşulları ve kriter bağlarını, `teslim-kaydi.md` sabit aday/ortam/komut/sonuç ve kanıt bağlantılarını taşır. Mevcut `docs/refactor/` alt kayıtları aynı kimlikle referans alınabilir. GitHub issue'su, kullanıldığı yerde ana işe ve repo planına bağlanır; belge kimliği issue numarasından bağımsız olarak sabit kalır. Kanıt hazırlanmamışsa kayıt `PENDING` olarak açılır.

| Eski kayıt → bir yeni ana iş | Kalan kapsam ve bağımlılık |
|---|---|
| [#195](https://github.com/yildizib/mirror-line/issues/195) → Üretim UI ve platform kabulü | T14.1–2; üretim rotaları, platform yetenekleri, TR/EN, erişilebilirlik ve hata davranışları. Birleşen Main Settings dilimini yeniden açma; kalan kapsama karşı doğrula. #198 ile ortak davranışları eşle; ilgili UI kabulü #198'in son silme kapısıdır. Üretim imzalı bağlantı kanıtı için #197 ile koordinasyon gerekir. |
| [#196](https://github.com/yildizib/mirror-line/issues/196) → İki fiziksel Android'de bağımsız ağ paritesi | T5.3, fiziksel T17.2 ve monorepo smoke. Gerçek QR/manuel karşılaştırma, senkronizasyon ve toparlanma, içeriksiz uyandırma. #198'in sunucu geçiş dilimleri ve ilgili #195 rotaları tam parite koşusundan önce hazır olmalı. Taklit sağlayıcıyla hazırlık yapılabilir; gerçek FCM #197 kanıtıdır. |
| [#197](https://github.com/yildizib/mirror-line/issues/197) → Üretim altyapısı ve yerel platform sağlayıcıları | T16.2 ve üretim T17.1/2 dilimleri: hedef ortam DNS/TLS, SMTP, gerçek FCM, imzalı Android/iOS bağlantıları, yedek/geri yükleme ve operasyon. #196 hazırlığıyla paralel; yerel Compose/Mailpit veya sentetik push üretim kanıtı değildir. |
| [#198](https://github.com/yildizib/mirror-line/issues/198) → Sunucuya geçiş ve eski LAN/VPN yollarını emekli etme | T15.1–2; önce canlı server cutover (B5–B8), sonra #195 ilgili UI ve #196 paritesiyle artık kullanılmayan yolları kaldır. Eski LAN kayıtları için göç planlanmaz; ilgisiz hesap, kimlik, anahtar, onay ve geçmiş korunur. |
| [#253](https://github.com/yildizib/mirror-line/issues/253) → Tüm mobilde beş katman kuralı | Refactor planı C1–C10; bütün feature'lar ve app shell'de doğrudan ve geçişli import/export, wiring-only composition root ve CI kuralı. Hazırlık paralel olabilir; tam kabul #198 sonrasıdır. Davranış korunur. |
| [#199](https://github.com/yildizib/mirror-line/issues/199) → Sabit adayda son kabul ve sürüm hazırlığı | T17.1–3; #195–#198 kabul kayıtları, fiziksel/üretim kanıtları, ürün ve operasyon belgeleri, bağımsız doğrulama, CI ve QA. #253 ancak açık ürün kararıyla sürüm kapsamına girer. Sürüm yayını ayrı yetkidir. |

Devir ancak F-285 kabulü ve birleşiminden sonra yapılır. Eşleme, eski issue ve ilgili PR'ları karşılıklı bağlayarak sürdürür. Tekil ardılı ve taşınan kanıtı doğrulanamayan eski issue açık kalır; devir ürün kabulü değildir.

## CI ve çalışma kopyası sınırı

- `OpenSpec` işi, CLI kurulumu ve `openspec validate` kaldırılır; yerini `Workflow / Validate Records` kontrolü alır (önerilen sabit ad). Mevcut push/PR kapsamı korunur. Kontrol temiz checkout'ta ana ve alt kimlik tekilliğini, kriter/önkoşul hedeflerini, gerekli kayıtları ve yönetilen belgelerdeki göreli dosya, bölüm ve kanıt bağlantılarını ağsız doğrular. Dış issue/CI bağlantılarının canlı doğrulaması PO devrinin parçasıdır. Geçmiş commit bağlantıları güncel checkout yolu sayılmaz.
- Kabul örneği: tekil iş ve `T1 → K1`, mevcut plan/teslim bağlantıları ve `PENDING` kanıt kaydı geçer. Aynı iş kimliği iki kere kullanılır, `T1 → K9` tanımsız kalır veya mevcut dosyanın bölümü silinirse kontrol, dosya ve hatalı hedefi göstererek başarısız olur. Developer doğrulayıcıyı ve bu regresyon örneklerini birlikte teslim eder; Tester bağımsız olarak sabit adayda koşar.
- `Mobile / Analyze`, `Mobile / Test`, `Mobile / Build`, `Server / Build`, `Server / Container`, `Infrastructure / Validate` ve `Wireframe / Validate and Test` korunur. Önce yeni kontrolün exact-head sonucu doğrulanır. İnceleme anında `develop` için GitHub'da etkin zorunlu kontrol bulunmadı; işlerin çalışması tek başına merge'i engellemez. F-285 K3 merge engeli gerektiriyorsa PO sekiz kontrolü GitHub kuralında yetkili şekilde etkinleştirir ve doğrular.
- Graphify için tabanda izlenen çıktı/ayar yok; `AGENTS.md` talimatı ve `.gitignore` içindeki Graphify yolları repo sınırındadır. Worktree'lerin ortak Git dizininde bu incelemede etkin Graphify hook'u görülmedi; entegrasyon adımı ortak hook ve `core.hooksPath` kapsamını yeniden doğrular. Bir repo hook'u bulursa yalnız Graphify bölümünü ayırır, diğer hook davranışını korur. Kullanıcı düzeyindeki kurulum, ajan ayarları, diğer repolar ve kullanıcı verisi kapsam dışıdır. Repo içi üretilmiş veri bulunursa sahipliği doğrulanmadan silinmez; Graphify yeniden çalıştırılmaz.

İş bölümü: Envanter ve ardıl belge eşlemesi ile CI doğrulayıcısı, dosya/bağlantı sözleşmesi sabitlendikten sonra paralel ilerleyebilir. OpenSpec kaldırma ve canlı bağlantı düzeltmeleri eşlemenin ardından birlikte birleşir. Sonra sabit adayda Reviewer/Mimar, bağımsız Tester, CI ve QA; GitHub devri en son. Makineye özel Dart/Docker çıktıları veya worktree dışı kullanıcı araç ayarları bu PR'a dahil edilmez.
