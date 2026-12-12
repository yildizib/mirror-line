# F-285 teslim kaydı

## Güncel devir notu

2026-12-12 — 1/14 uç görev tamamlandı. [#285](https://github.com/yildizib/mirror-line/issues/285), `chore/sdlc-migration-285`, `.worktrees/sdlc-migration-285`; taban `708392774`. Belge göçü ile mobil, sunucu, altyapı ve yerel QA giriş noktası ayrı worktree'lerde. Birleşik aday ve PR henüz yok.

## T1 — Mimar teslimi

Sabit tabanda 62 dosya, dokuz açık ürün maddesi ve bir açık monorepo smoke maddesi tespit edildi. Altı eski açık iş için bire bir ardıl eşlemesi ADR'de. Yerel Compose doğrulaması Mimar'ın ortamında ayrı `docker-compose` CLI ile geçti; üretim ve cihaz kabulü bekliyor. Mimar, Flutter 3.47.1, Java 21, mevcut CI işleri ve kapsam yöntemi için repo kaynaklarını doğruladı. Developer ve Tester kanıtı aday commit'te ayrıca gerekli.

Yeniden açılan T1, [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ile kapandı. Sekiz kontrol ve Android sürüm provası yerel karşılıklara eşlendi. Docker Compose için standalone CLI mevcut; mobil kapsam toplama aracı doğrudan `lcov.info` okuyor. Bu tasarım tesliminde derleme veya test yapılmadı.

## T2 — Kısmi teslim

Altı ardıl işin 18 plan/görev/teslim belgesi hazır. Developer sabit tabandaki 62 yolun 62 envanter satırıyla eşleştiğini, kayıt doğrulayıcısının 15 regresyonunun geçtiğini ve çalışma ağacında 119/133 satır kapsamı bildirdi. Fiziksel ve üretim kabulü bekliyor. Canlı sözleşmelerin bazı karşılıkları hâlâ tamamlanıyor; OpenSpec kaynakları ve kısmi düzenlemeler korundu. Sabit commit yok.

## T10 — Kısmi teslim

`5a8d9794b6605793dbd987491a2d6aa6193aab59` yalnız aday ve checkout ön denetimi sağlıyor. Developer dört hedefli test ve Python derleme kontrolü bildirdi. Sekiz yerel kontrol, kanıt manifesti ve Android provası bu iskelette eksik; Actions dosyaları henüz kaldırılmadı. Birleşik aday için doğrulama bekliyor.

T12 kısmi mobil analiz kanıtı worktree’de `.qa-mobile-t12-evidence/analyze.log`. Bildirilen kısa SHA hatalıydı; dalda doğrulanan tam SHA `46c57d864169e710e6b41d03f0c1e3d58c36d15f`. T13 `38beaf8d5181c09955a447c29ad4a2e53183c4de`: hedefli kabuk kontrolleri geçti; geliştiriciye göre commit öncesi Java koşusunda Docker erişimi nedeniyle 33 testten 7'si başarısız oldu. Docker CLI, Colima'nın ayrı kullanıcı socket'ine ulaşıyor; Developer bunu koşu kapsamına uyarlıyor. Bu kısmi kanıtlar birleşik aday için kabul oluşturmaz.

T14 `0d38f1b391c6ef1bbb92c94bdfdc3e29c3e82bcf`: 13 mock testi ve Python derleme kontrolü geçti. Developer hedefli kapsamı %87, iskelet tabanına göre değişen satır kapsamını 130/130 olarak bildirdi. Ana komut kontrol çıkışlarını ve artefakt özetlerini kaydediyor; ayrıntılı güvenli kanıt kontrol yardımcılarına bağlı. Gerçek yardımcılar, sürüm provası, birleşik aday ve Actions kaldırma henüz doğrulanmadı.

## Son kabul

Bekliyor.
