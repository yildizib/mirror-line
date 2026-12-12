# F-285 teslim kaydı

## Güncel devir notu

2026-12-12 — 1/15 uç görev tamamlandı. [#285](https://github.com/yildizib/mirror-line/issues/285), `chore/sdlc-migration-285`, `.worktrees/sdlc-migration-285`; taban `708392774`. Belge göçü `0269b96` entegrasyona hazır; yerel QA kaynakları ve ortam kanıtları tamamlanıyor. Birleşik aday ve PR henüz yok.

## T1 — Mimar teslimi

Sabit tabanda 62 dosya, dokuz açık ürün maddesi ve bir açık monorepo smoke maddesi tespit edildi. Altı eski açık iş için bire bir ardıl eşlemesi ADR'de. Yerel Compose doğrulaması Mimar'ın ortamında ayrı `docker-compose` CLI ile geçti; üretim ve cihaz kabulü bekliyor. Mimar, Flutter 3.47.1, Java 21, mevcut CI işleri ve kapsam yöntemi için repo kaynaklarını doğruladı. Developer ve Tester kanıtı aday commit'te ayrıca gerekli.

Yeniden açılan T1, [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ile kapandı. Sekiz kontrol ve Android sürüm provası yerel karşılıklara eşlendi. Docker Compose için standalone CLI mevcut; mobil kapsam toplama aracı doğrudan `lcov.info` okuyor. Bu tasarım tesliminde derleme veya test yapılmadı.

## T2 — Kaynak teslimi

Altı ardıl işin 18 plan/görev/teslim belgesi hazır. `0269b96fa1e4e4571d15dc7fbc0d50b70bef73bb` canlı sözleşmeleri taşıdı, 62 OpenSpec yolunun kaydını tuttu ve bu yolları güncel ağaçtan kaldırdı. Geliştirici, yalıtılmış commit'te 15 kayıt regresyonu ve kayıt doğrulamasının geçtiğini; aynı doğrulayıcı içeriğinde 119/133 satır kapsamı bildirdi. Üç ADR satırında biçim kontrolü başarısız; Mimar düzeltmekle görevli. Python lint çalıştırılmadı. Fiziksel ve üretim kabulü bekliyor; birleşik yerel koşu henüz yok.

## T10 — Kısmi teslim

`5a8d9794b6605793dbd987491a2d6aa6193aab59` yalnız aday ve checkout ön denetimi sağlıyor. Developer dört hedefli test ve Python derleme kontrolü bildirdi. Sekiz yerel kontrol, kanıt manifesti ve Android provası bu iskelette eksik; Actions dosyaları henüz kaldırılmadı. Birleşik aday için doğrulama bekliyor.

T12 kısmi mobil analiz kanıtı worktree’de `.qa-mobile-t12-evidence/analyze.log`. Bildirilen kısa SHA hatalıydı; dalda doğrulanan tam SHA `46c57d864169e710e6b41d03f0c1e3d58c36d15f`. T13 `38beaf8d5181c09955a447c29ad4a2e53183c4de`: hedefli kabuk kontrolleri geçti; geliştiriciye göre commit öncesi Java koşusunda Docker erişimi nedeniyle 33 testten 7'si başarısız oldu. Docker CLI, Colima'nın ayrı kullanıcı socket'ine ulaşıyor; Developer bunu koşu kapsamına uyarlıyor. Bu kısmi kanıtlar birleşik aday için kabul oluşturmaz.

T14 `0d38f1b391c6ef1bbb92c94bdfdc3e29c3e82bcf`: 13 mock testi ve Python derleme kontrolü geçti. Developer hedefli kapsamı %87, iskelet tabanına göre değişen satır kapsamını 130/130 olarak bildirdi. Ana komut kontrol çıkışlarını ve artefakt özetlerini kaydediyor; ayrıntılı güvenli kanıt kontrol yardımcılarına bağlı. Gerçek yardımcılar, sürüm provası, birleşik aday ve Actions kaldırma henüz doğrulanmadı.

T12 `575eeb9c276c16912e30247b6590ece7d3f0aeff`: mobil yardımcı ve Dart collector kontrolleri geçti. Developer, commit öncesi çalıştırmada 1.944 test, sıfır atlama, %91,65 uygulama ve %92,36 araç kapsamı bildirdi; kanıtın aday alanı önceki SHA, dolayısıyla birleşik adayda yeniden üretilecek. APK/JVM ve sürüm provası Java/Android SDK ortamı nedeniyle tamamlanmadı; wireframe koşusu Node 22.18.0 bekliyor.

T15 `529c3883450af34a358846ef35b8fd16ec0ab1b5`: kabuk, yapı betiği ve yedek/geri yükleme hedefli kontrolleri geçti. Önceki gerçek koşunun Gradle indirme zaman aşımı `.qa-infrastructure-evidence/run.log` dosyasında. Son commit'te cleanup ve gerçek cold/warm/refresh doğrulaması bekliyor.

Aynı T15 commit'indeki `.qa-infrastructure-evidence/final-529c388/run.log`: iki Compose yapılandırması, beş builder testi ve yedek/geri yükleme testi geçti. Gradle dağıtımı bu turda indirildi; cold build aşamasında daemon beklenmedik biçimde kayboldu. Warm, refresh ve JAR adımları çalışmadı. Kök neden henüz doğrulanmadı.

T13 `23a578814d41985c2be71595c1357c2fb6850e40`: Colima socket yönlendirmesiyle tam sunucu derlemesi, Testcontainers dahil 129 test, ktlint ve JaCoCo geçti. Non-root imaj ve gerçek smoke yolu kaynakta var; commit öncesi imaj yapımı 300 saniyede kesildi. Sabit source için yeniden doğrulama sürüyor.

T13 devam `e7f7a80a5af1c90aadb750ea2add95abcab30281`: yedi hedefli regresyon geçti; değişen Python satırları 34/42 (%81). Aynı commit'te no-cache container koşusu `.qa-server-t13-evidence/container-long/run.log` altında sürüyor; gerçek DB/Mailpit, üretim smoke ve recovery sonuçları henüz yok.

## Son kabul

Bekliyor.

## GitHub otomasyon envanteri

GitHub API, CI (`329915634`) ve Android Release (`329905542`) tanımlarının `main` ve `develop` üzerinde bulunduğunu; site yayımlama (`426786650`) tanımının `gh-pages` üzerinde ayrı olduğunu gösterdi. Kullanıcı site dalı ve yayımının kapsam dışında olduğunu ve üç korunan dala doğrudan commit/push yapılmayacağını belirtti. Bu kayıtta GitHub ayarı değiştirilmedi.
