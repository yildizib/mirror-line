# F-285 teslim kaydı

## Güncel devir notu

2026-12-15 — 18/18 uç görev tamamlandı. [#285](https://github.com/yildizib/mirror-line/issues/285) kapalı; [PR #286](https://github.com/yildizib/mirror-line/pull/286) `develop`'a birleşti (`7e56863`, kabul edilen aday `64df65a`). Açık PR yok; kalan iş yok. Sıradaki adım: yeni iş açılışında [docs/tasks.md](../../tasks.md) satırını kontrol et. Kayıt uzlaştırması [#293](https://github.com/yildizib/mirror-line/issues/293).

## T1 — Mimar teslimi

Sabit tabanda 62 dosya, dokuz açık ürün maddesi ve bir açık monorepo smoke maddesi tespit edildi. Altı eski açık iş için bire bir ardıl eşlemesi ADR'de. Yerel Compose doğrulaması Mimar'ın ortamında ayrı `docker-compose` CLI ile geçti; üretim ve cihaz kabulü bekliyor. Mimar, Flutter 3.47.1, Java 21, mevcut CI işleri ve kapsam yöntemi için repo kaynaklarını doğruladı. Developer ve Tester kanıtı aday commit'te ayrıca gerekli.

Yeniden açılan T1, [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ile kapandı. Sekiz kontrol ve Android sürüm provası yerel karşılıklara eşlendi. Docker Compose için standalone CLI mevcut; mobil kapsam toplama aracı doğrudan `lcov.info` okuyor. Bu tasarım tesliminde derleme veya test yapılmadı.

## T2 — Kaynak teslimi

Altı ardıl işin 18 plan/görev/teslim belgesi hazır. `0269b96fa1e4e4571d15dc7fbc0d50b70bef73bb` canlı sözleşmeleri taşıdı, 62 OpenSpec yolunun kaydını tuttu ve bu yolları güncel ağaçtan kaldırdı. Geliştirici, yalıtılmış commit'te 15 kayıt regresyonu ve kayıt doğrulamasının geçtiğini; aynı doğrulayıcı içeriğinde 119/133 satır kapsamı bildirdi. Üç ADR satırında biçim kontrolü başarısız; Mimar düzeltmekle görevli. Python lint çalıştırılmadı. Fiziksel ve üretim kabulü bekliyor; birleşik yerel koşu henüz yok.

`c00c9cfb9218ac5f50495f644dfec303c7f62579`, ADR biçim ve kapsam düzeltmelerini içeriyor. Taban farkında `git diff --check`, yalıtılmış kayıtta 15 test ve doğrulayıcı geçti. Birleşik aday beklerken yalnız belge/sözleşme göçü için bağımsız Reviewer ön incelemesi açıldı.

Reviewer aynı kaynak commit'te 62 envanter yolunun eksiksiz ve tekil olduğunu, altı işin fiziksel/üretim kabulünün açık kaldığını doğruladı. Normatif metnin anlamsal karşılığı ve dokuz sync maddesiyle bir smoke maddesinin madde bazında aktarımı ilk incelemede tam doğrulanmadı. Maddelerin çapraz doğrulaması sürüyor; bu rapor birleşik aday değerlendirmesi değil.

Reviewer ikinci turda on açık maddenin dokuzunun aktarımını doğruladı. Eski T5.3'teki sunucu ve mobil entegrasyon kapsamı belirsizdi; karşılığı [F-196/K5](../F-196-device-parity/plan.md#kabul-kriterleri) ve [F-196/T5](../F-196-device-parity/tasks.md) olarak açık kaydedildi. Yeni adayda yeniden doğrulanacak.

## T10 — Kısmi teslim

`5a8d9794b6605793dbd987491a2d6aa6193aab59` yalnız aday ve checkout ön denetimi sağlıyor. Developer dört hedefli test ve Python derleme kontrolü bildirdi. Sekiz yerel kontrol, kanıt manifesti ve Android provası bu iskelette eksik; Actions dosyaları henüz kaldırılmadı. Birleşik aday için doğrulama bekliyor.

T12 kısmi mobil analiz kanıtı worktree’de `.qa-mobile-t12-evidence/analyze.log`. Bildirilen kısa SHA hatalıydı; dalda doğrulanan tam SHA `46c57d864169e710e6b41d03f0c1e3d58c36d15f`. T13 `38beaf8d5181c09955a447c29ad4a2e53183c4de`: hedefli kabuk kontrolleri geçti; geliştiriciye göre commit öncesi Java koşusunda Docker erişimi nedeniyle 33 testten 7'si başarısız oldu. Docker CLI, Colima'nın ayrı kullanıcı socket'ine ulaşıyor; Developer bunu koşu kapsamına uyarlıyor. Bu kısmi kanıtlar birleşik aday için kabul oluşturmaz.

T14 `0d38f1b391c6ef1bbb92c94bdfdc3e29c3e82bcf`: 13 mock testi ve Python derleme kontrolü geçti. Developer hedefli kapsamı %87, iskelet tabanına göre değişen satır kapsamını 130/130 olarak bildirdi. Ana komut kontrol çıkışlarını ve artefakt özetlerini kaydediyor; ayrıntılı güvenli kanıt kontrol yardımcılarına bağlı. Gerçek yardımcılar, sürüm provası, birleşik aday ve Actions kaldırma henüz doğrulanmadı.

T12 `575eeb9c276c16912e30247b6590ece7d3f0aeff`: mobil yardımcı ve Dart collector kontrolleri geçti. Developer, commit öncesi çalıştırmada 1.944 test, sıfır atlama, %91,65 uygulama ve %92,36 araç kapsamı bildirdi; kanıtın aday alanı önceki SHA, dolayısıyla birleşik adayda yeniden üretilecek. APK/JVM ve sürüm provası Java/Android SDK ortamı nedeniyle tamamlanmadı; wireframe koşusu Node 22.18.0 bekliyor.

T12 `c7a9d67731128149be56a3e551ae6e0f20c0092e`, izole araç zinciriyle debug ve release APK, 19 JVM testi, sekiz wireframe testi ve yayınsız `v0.4.0+5` provası geçti. Kanıt: `.qa-mobile-t12-evidence/isolated/{build-c7a9d67.log,wireframe-c7a9d67.log,release-c7a9d67/}`. Prova APK'sı debug anahtarıyla imzalıdır. Kabul edilmemiş bir SDK lisansı bu derlemelerde engel olmadı; otomatik kabul yapılmadı.

T15 `529c3883450af34a358846ef35b8fd16ec0ab1b5`: kabuk, yapı betiği ve yedek/geri yükleme hedefli kontrolleri geçti. Önceki gerçek koşunun Gradle indirme zaman aşımı `.qa-infrastructure-evidence/run.log` dosyasında. Son commit'te cleanup ve gerçek cold/warm/refresh doğrulaması bekliyor.

Aynı T15 commit'indeki `.qa-infrastructure-evidence/final-529c388/run.log`: iki Compose yapılandırması, beş builder testi ve yedek/geri yükleme testi geçti. Gradle dağıtımı bu turda indirildi; cold build aşamasında daemon beklenmedik biçimde kayboldu. Warm, refresh ve JAR adımları çalışmadı. Kök neden henüz doğrulanmadı.

Aynı commit'teki `.qa-infrastructure-evidence/retry-529c388/`: bir worker, `-Xmx512m` ve `MaxMetaspaceSize=256m` ile Compose, builder ve yedek/geri yükleme testleri, cold/warm/refresh, imaj yeniden kullanımı ve okunabilir JAR kontrolleri geçti. Önceki daemon kaybının kök nedeni kanıtlanmadı. Değişen satır kapsamı ölçülmedi; birleşik aday doğrulaması bekliyor.

T13 `23a578814d41985c2be71595c1357c2fb6850e40`: Colima socket yönlendirmesiyle tam sunucu derlemesi, Testcontainers dahil 129 test, ktlint ve JaCoCo geçti. Non-root imaj ve gerçek smoke yolu kaynakta var; commit öncesi imaj yapımı 300 saniyede kesildi. Sabit source için yeniden doğrulama sürüyor.

T13 devam `e7f7a80a5af1c90aadb750ea2add95abcab30281`: yedi hedefli regresyon geçti; değişen Python satırları 34/42 (%81). Aynı commit'te no-cache imaj derlendi, non-root çalışma, gerçek PostgreSQL/Mailpit, üretim smoke provası ve recovery geçti. Kanıt: `.qa-server-t13-evidence/container-long/run.log` ve `container-results.txt`. 129 Gradle testi önceki kaynak commit'te; birleşik adayda yeniden doğrulanacak.

## Son kabul

- **Kabul edilen aday:** `64df65a59f0107f481221049a2f769dea90d037c`; taban `708392774d0a77d3face05610b595c94e5d175bb`; birleşim `7e5686351e21820dd2a386d3fd71f34b8e6e028c` (ağaç adayla aynı).
- **K1–K3:** Reviewer ve Mimar onayı; bağımsız Tester 62 yolluk envanteri ve on açık maddenin aktarımını doğruladı.
- **K4:** Altı eski issue için ardıl #287–#292 doğrulandı; eski issue'lar kapatıldı, fiziksel/üretim kabulü açık kaldı.
- **K5:** Tester ön onayı 14:26:16Z, `qa` ve `records` PASS, QA onayı 14:31:16Z. Python değişen satır kapsamı 615/665; bağımsız Bash+inline 138/139. Ham kabuk kapsamı ana araçta ölçülmedi (UNKNOWN). Fiziksel cihaz, üretim, dal veya dağıtım kanıtı değildir.
- **K6:** Uygulamanın CI ve Android Release workflow'ları birleşimden sonra kapatıldı; Pages etkin kaldı. Sürüm veya dağıtım yapılmadı.
- **Temizlik:** Birleşen dal ve sekiz temiz worktree kaldırıldı; yerel değişiklikler ve kanıt korundu.
- **Kaynak:** [Kabul ve devir kaydı](https://github.com/yildizib/mirror-line/issues/285#issuecomment-7653895087). Bu bölüm [#293](https://github.com/yildizib/mirror-line/issues/293) ile bu kanıttan aktarıldı.

## T11 — Birleşik aday

`bc67ea17848ea440f5857fce63cff2401d3a297d`: belge ve yerel doğrulama kaynakları birleştirildi; uygulamanın iki Actions tanımı adaydan çıkarıldı. Developer hedefli Python regresyonları, kabuk sözdizimi ve taban farkı kontrolü bildirdi. Tam yerel koşu kanıtı `.qa-t11-gate-bc67/manifest.json` olarak bekleniyor; aynı SHA'da yayınsız sürüm provası ayrı çalışacak. Reviewer ve Mimar kaynak adayını ayrı temiz checkout'ta inceliyor. Bağımsız Tester kanıtı ve son kabul henüz yok.

Reviewer K2/K3 bulgusu: `tools/qa/validate_records.py:90-92` geçersiz görev ID'sini sessizce atlıyor. `F-199/T3` yerine `F-199/TX` ve `K999` ile yapılan bellekteki bağımsız deney hatasız döndü. T5.3 aktarım düzeltmesi aynı adayda doğrulandı. Bu SHA kabul adayı değil; düzeltme ve regresyon yeni SHA'ya taşınacak.

Mimar aynı SHA için **sapma var** bildirdi: ana iş kaydında plan/görev/teslim bağlantıları yokken doğrulayıcı geçebiliyor; Docker yerellik denetimi tüm sunucu yollarında ortak değil; yerel gate tanısal özetleri ve aday–taban değişen satır kapsamını yeterince belgelemiyor. Kodun temizlik sonucunu kabul şartına katması da son kullanıcı talimatıyla uyumsuz. Repo göç sınırı, Pages'in kapsam dışı kalması, uygulamaya ait iki workflow silmesi ve ayrı yayınsız prova akışı kaynakta doğrulandı.

Reviewer, önceki dokuz açık madde eşlemesinin ilgili dosya içerikleri bakımından `bc67ea1` üzerinde geçerli kaldığını ve T5.3'ün de açık olarak taşındığını doğruladı. Sürüm biçimi için üç geçersiz önsürüm girdisinin erken doğrulamadan geçtiğini gördü; T18 mevcut prova kapsamındaki bu boşluğu düzeltmekle görevli. Bu rapor K1'in tüm normatif kapsamı veya gerçek yerel koşu kabulü değildir.

`750de4de0a5c91970c4894424ca09e1786ce9dae`, geçersiz görev kimliğini reddediyor ve ana iş satırının kendi plan/görev/teslim bağlantılarını zorunlu kılıyor. Developer, aynı commit'in yalıtılmış arşivinde 22 testin ve doğrulayıcının geçtiğini, değişen doğrulayıcı satırlarında 50/50 kapsam ölçtüğünü bildirdi. Bağımsız dar yeniden inceleme açıldı. Docker ve kanıt düzeltmeleri yeni birleşik aday için bekliyor.

Reviewer aynı kaynak sürümünde hatalı kimlik ve `K999` için iki ayrı hata, eksik/başka işe giden üç bağlantının altı örneği için doğru hata ve gerçek kayıtlar için boş hata listesi gözlemledi. İki kayıt bulgusu kaynak düzeltmesinde kapanmış görünüyor; son aday kararı bekliyor.

T17 `9676d931b1e2e2b45d50e2f6abd76acb93c2880f`: Developer, üç Docker girişinin ortak yerel socket denetimine alındığını, 17 hedefli testin geçtiğini ve gerçek Colima bağlamının çözüldüğünü bildirdi. Yeni kaynakta Gradle/Testcontainers veya tam Docker koşusu henüz çalışmadı. Dar Mimar incelemesi başladı.

Mimar aynı T17 kaynakta CLI/Compose girişlerinin ortak yerel motora bağlandığını doğruladı. Testcontainers kullanıcı ayarındaki `tc.host` önceliği hâlâ sabitlenen motoru atlayabiliyor; paylaşılan ayar değiştirilmeden düzeltilecek. Genel koşu sonrası disk temizliği kabul şartından ayrılacak. Bu iki değişiklik nedeniyle T17 birleşime henüz geçmedi.

T17 düzeltmesi `b5a252dcd9761631e797cd15ad6d529b4f4e7cd1` Gradle ve test JVM'lerine ayrı Java home veriyor; mevcut Gradle önbelleği ve Docker seçimi korunuyor. Developer 18 hedefli test, kaçışlı `tc.host` örneği ve offline Gradle fixture bildirdi. Tam Testcontainers koşusu birleşik adaya bağlı; dar Mimar yeniden incelemesi sürüyor.

Mimar JVM kullanıcı dizini düzeltmesini doğruladı. Canlı Docker ağı veya container izolasyonu ile ilgisi olmayan bir imaj/volume kalıntısının başarılı smoke sonucunu hataya çevirdiği tek nokta kaldı; T17 bunu yalnız uyarı olacak şekilde düzeltiyor.

T17 son kaynak `cee4bc8d5f2365ec70a5c1cb9ce2ad923f57e074`: imaj/volume kalıntısı uyarı, çalışan container/network izolasyonu ihlali hata olarak kalıyor. Developer commit öncesi 20 hedefli testin geçtiğini bildirdi. Entegrasyon Developer'ına bu commit iletildi.

İkinci birleşik aday `cda871bc7a14f6b6602deae75697df78e2926d38`: Developer 45 ve 23 QA testinin, kayıt doğrulamasının, kabuk sözdizimi ve taban farkı kontrolünün geçtiğini bildirdi. Reviewer/Mimar için ayrı temiz checkout `.worktrees/sdlc-migration-review-cda-285`. Tam yerel koşu ve yayınsız prova henüz yapılmadı; kabuk kapsam kanıtı açık.

Mimar ikinci adayda önceki kayıt, yerel Docker/JVM ve kapsam raporlama bulgularının kaynakta karşılandığını doğruladı. Standart giriş kendi Python bytecode çıktısından dolayı temiz checkout kontrolüne takılabilir; durmuş container canlı izolasyon ihlaliyle aynı sınıfta değerlendiriliyor. İkisi Developer'a döndü. Bu aday da kabul edilmedi.

Reviewer, yalnız imaj/volume/geçici dizin kalıntısı bulgusunu kullanıcı kapsamına göre geri çekti; gerçek canlı izolasyon ihlalleri denetim kapsamında. Shell kanıtı için doğrulanan Bash AST ayrıştırıcısı bazı geçerli dosyaları ayrıştıramadı ve çok satırlı pipeline satırlarını çalışma olaylarıyla doğru eşleyemedi. Bu çıktı kapsam paydası olarak kullanılmayacak.

Yerel kcov v44, doğrulanmış arm64 dağıtımıyla açıldı ancak ilk sentetik koşuda çalışan üç satırı da kaçırdı ve varsayılan çıktıda sentetik argüman işaretini sakladı. Bu çıktı kanıt değil. Makinede Bash 5.3.20 de bulundu; yalnız bu araç uyumu için son küçük sentetik deneme yapılıyor.

Kcov/Bash 5 denemesi de çıkış `255`, eksik çalışma işareti ve sentetik argüman sızıntısı nedeniyle reddedildi. İki yöntem de kabuk için kapsam kanıtı üretmedi; bu sonuç `UNKNOWN` olarak açık.

`39dc9b029edad31b72c338d243f712aead2c11f8`, temiz checkout'un kendi Python bytecode çıktısıyla bozulmasını önlüyor ve durmuş container'ı canlı izolasyon ihlalinden ayırıyor. Developer sabit commit'te 71 hedefli test, kayıt doğrulaması ve taban farkı kontrolü bildirdi; iki değişen Python dosyasında toplam 14/16 kapsam var. İlk `bc67ea1` koşusunun manifesti sekiz yerel kontrolün PASS olduğunu doğruladı; bu yeni adayın yerine kullanılmaz. Yeni SHA'da Reviewer/Mimar incelemesi `.worktrees/sdlc-migration-review-39d-285`, bağımsız Tester için temiz checkout `.worktrees/sdlc-migration-test-39d-285`.

Mimar aynı SHA için ADR-0001/0002 ile uyumlu dedi; temiz checkout ve durmuş container sapmaları kapandı. Reviewer da yeni kod engeli bulmadı ve bağımsız Tester çalışmasına geçilebilir dedi. Tester ön kontrolü bu SHA için başladı; ön kontrol PASS ise tam yerel kapı aynı SHA'da tek koşu olarak yürütülecek. Final K5, kapsam ve QA kabulü bekliyor.

Tester ön kontrolü `2026-12-12T13:16:33Z`: `39dc9b0` temiz ve sabit, 62 yol envanterde tam, 22 kayıt testi PASS. K1'in tüm canlı sözleşmeleriyle on açık maddenin bağımsız aktarım kanıtı eksik olduğundan ön onay `UNKNOWN`; tam koşu başlatılmadı. K1 karşılaştırması sunucu/açık işler, mobil ve legacy olarak paralel yürütülüyor.

`2026-12-12T13:23:11Z`: bağımsız Tester on açık maddenin tamamını doğruladı. Sunucuda başarısız eşleştirme kanıtının audit olayı ve başarılı kod kullanımı/manuel oturum ayrıntısı; legacy grubunda self-QR reddinde kayıt mutasyonu olmaması, QR/yanıtta güncel yerel kimlik alanları ve eksik kimlikte pairing'e geri düşmeme ayrıntısı aday metinde açık değildi. Developer yalnız belge karşılıklarını tamamlıyor; runtime hatası iddiası yok.

`2fe66f0` beş sözleşme düzeltmesini içeriyor; Reviewer ve Mimar kaynak anlamının korunduğunu doğruladı. Kullanıcı kaldırılan Actions workflow'larının yerelde yeniden kurulmasını istemiyor. Mimar, etkilenen alanın mevcut format/lint, analiz, test, derleme ve smoke kontrollerini yeterli buldu. Eski sekizli koşu ve ayrı sürüm provası bu adayda başlatılmadı; yeni K5 kapsamı ayrı sabit adayda doğrulanacak.

`9de47fcc8ad2ff253005b765ce5b0c90f50ac077` sabit kontrol kapsamını ve ayrı sürüm provasını kaldırıyor. Developer 57 hedefli test, kayıt doğrulaması, shell sözdizimi ve fark kontrolü bildirdi. Değişen Python satırları 44/53; shell satır kapsamı `UNKNOWN`. T5 ve QA bekliyor.

Mimar `9de47fc` için uygulama ve altyapı kaynaklarında fark olmadığını, `qa` ve `records` alanlarının yeterli olduğunu doğruladı. Mobil helper'ın mevcut LCOV denetimine ilettiği boş kaynak kanıtı eksikti; Compose helper'ın normal plugin/standalone çağrısı da fixture ile sınanacak. Bu bulgular sonraki adayda ilgili yardımcılar üzerinden doğrulanacak.

T18 `8c7cd83fe5c41a565285be83ff49c822a14675ce`: 48 hedefli test geçti. Records için güvenli özet, Python değişen satır kanıtı ve ortak SemVer doğrulaması var. Kabuk betikleri için geçerli satır ölçümü yok; bu alan UNKNOWN kaldığından tam kabul yok. Yöntem ve birleşik artefaktlarla gerçek doğrulama bekliyor.

Mimar T18 için çalışma sonucu ile inceleme kapsam kanıtını ayırdı: sekiz yerel kontrol ve mevcut uygulama kapsam kapıları sonuç üretir; ölçülemeyen kabuk satırları aday raporunda `UNKNOWN` kalır ve Reviewer/QA kararından çıkartılmaz. Genel `UNKNOWN` raporu tek başına çalışma sonucu `FAIL` yapmayacak. Düzeltme ve ayrı satır kanıtı bekliyor.

T18 `46e486c6bf41700d5f13308a65118993c51f31c3`: 48 test geçti. Fixture sekiz kontrol geçerken shell `UNKNOWN` bilgisinin manifeste korunduğunu ve sırf bu nedenle çalışma hatası üretilmediğini doğruladı. Gerçek kontrol ve kanıt hatalarının sonucu değişmedi. Yerel Bash fixture salt dosya/satır vuruşu toplayabildi; güvenilir çalıştırılabilir satır paydası henüz yok.

## GitHub otomasyon envanteri

GitHub API, CI (`329915634`) ve Android Release (`329905542`) tanımlarının `main` ve `develop` üzerinde bulunduğunu; site yayımlama (`426786650`) tanımının `gh-pages` üzerinde ayrı olduğunu gösterdi. Kullanıcı site dalı ve yayımının kapsam dışında olduğunu ve üç korunan dala doğrudan commit/push yapılmayacağını belirtti. Bu kayıtta GitHub ayarı değiştirilmedi.
