# F-285 — MirrorLine çalışma düzenine geçiş

[GitHub #285](https://github.com/yildizib/mirror-line/issues/285) · [Ürün yol haritası](../../plan.md) · [Kalite profili](../../quality-profile.md) · [Görevler](tasks.md)

**Amaç:** MirrorLine bakımı yapan ekip, ürün durumunu ve kabul kanıtını repo içindeki yol haritası, ana işler, bunların alt görevleri ve ilgili GitHub issue’ları üzerinden takip edebilmeli. OpenSpec, repo düzeyindeki Graphify entegrasyonu ve GitHub Actions CI/CD otomasyonu kaldırılır. Issue ve PR takibi GitHub'da kalır; push ve PR için aynı adayın yerel doğrulamaları önce geçmelidir. Uygulama davranışı, makine genelindeki kurulumlar ve sürüm yayımlama kapsam dışıdır.

| Kriter | Beklenen sonuç ve hata koşulu | Kanıt, sorumlu ve ortam |
|---|---|---|
| K1 | Onaylı ürün/sözleşme bilgileri, eski kayıtlar ve tamamlanmamış işler izlenebilir biçimde taşınır. Fiziksel veya üretim PENDING sonuçları PASS olarak aktarılmaz; karşılığı bulunamayan kayıt geçişi engeller. | Mimar eşleme tasarımı; Developer göç envanteri; Tester aday ile sabit eski commit'i karşılaştırır. |
| K2 | Ürün yol haritası → ana görev → iş planı/alt görev → teslim kaydı ve kullanıldığı yerde GitHub issue zinciri çalışır; tekil kimlikler ve göreli bağlantılar çözülür. | Tester sabit adayda geçerli kayıt ve eksik/kırık bağlantı örneği; yeni yerel kayıt doğrulaması geçer. |
| K3 | OpenSpec ve Graphify'ın proje entegrasyonları çıkarılır. Kayıt doğrulaması yerelde çalışır ve bozuk bağları yakalar. | Reviewer sabit adayda Mimar görüşü; Tester temiz aday checkout'unda sonuçlar. |
| K4 | Eski altı açık issue’nun her biri için izlenebilir yeni issue bulunur; geçmiş issue ve PR kayıtları silinmez. Karşılığı oluşturulamayan eski issue açık kalır. | PO, PR kabulünden sonra GitHub bağlantıları ve kapanış kayıtlarını doğrular. Tester, adayın eşleme planını önceden doğrular. |
| K5 | GitHub Actions CI ve Android sürüm otomasyonu kaldırılır. Önceden otomatik yapılan kontrollerin eşdeğerleri yerelde çalışır. Zorunlu bir kontrol başarısızsa ya da ortam eksikse aday push edilmez ve PR açılmaz. Doğrulama bir sürümü yayımlamaz. | Developer tam derleme ve komut/ortam dökümü sunar; Tester aynı sabit adayda yerel kontrol sonuçlarını doğrular; QA, PR öncesi kanıt zincirini kontrol eder. |
| K6 | Uygulamanın eski CI ve Android Release workflow'ları kapatılır. `main`, `develop` ve `gh-pages` dallarına doğrudan commit/push yapılmaz; uygulama PR'ı `develop` hedeflidir. `gh-pages` yalnız site içindir; site yayımı bu göçün kapsamı dışındadır. | PO birleşimden sonra iki uygulama workflow'unun durumunu ve PR hedefini doğrular. |

**Sıra:** Envanter ve Mimar görüşü → geçişi uygula → sabit aday → Reviewer/Mimar → bağımsız Tester → tam yerel doğrulama → QA → ürün kabulü → push ve PR → merge → GitHub issue devri → iş dalı/worktree temizliği.

**Mimari karar:** [ADR-0001](../../architecture/adr/0001-repo-ici-is-kayitlari.md) kapsamındaki belge taşıma yaklaşımı geçerli. 62 dosyanın eşlemesi ve açık kabul maddelerinin yeni hedefleri doğrulanmadan kaldırma tamamlanmış sayılmaz. [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) yerel doğrulama ve Android sürüm provası için kabul edildi: temiz sabit adayda sekiz kontrolü çalıştıran tek repo komutu, koşu bazında izole ortam ve kayıtlı kanıt. Sürüm provası yükleme veya yayımlama yapmaz.
