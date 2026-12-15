# MirrorLine yol haritası

Durum kesiti: 15 Aralık 2026. `develop` ve `origin/develop` `7e56863`'te (F-285 birleşimi, PR #286). Açık PR yok; altı açık ürün issue'su var (#287–#292). Faz 0 (F-285) tamamlandı. Son yayımlanan sürüm [v0.4.0](https://github.com/yildizib/mirror-line/releases/tag/v0.4.0). [Sabit tarihsel listede](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/openspec/changes/add-server-backed-e2e-sync/tasks.md) 34/43 madde işaretli; bu sayı fiziksel kabul veya sürüm hazırlığı anlamına gelmez.

Ürün kapsamı Android öncelikli, Android/iOS ile sınırlı. Mevcut [mobil refactor planı](refactor/plan.md), [detay görevleri](refactor/tasks.md) ve [teslim kaydı](refactor/teslim-kaydi.md) kendi yerlerinde devam eder. Doğrulama koşulları: [kalite profili](quality-profile.md).

## 0. Çalışma düzenine geç

- **Hedef:** Yol haritası, ana/alt görevler ve teslim kayıtlarını kalıcı çalışma düzeni yapmak; OpenSpec ve Graphify entegrasyonlarını kaldırmak; GitHub Actions CI/CD kapsamını yerel doğrulamaya taşımak.
- **Bitiş ölçütü:** Sözleşmeler ve geçmiş kanıtlar taşınmış, eski otomasyonun eşdeğer kontrolleri aynı adayda yerelde başarılı, devam eden işlerin GitHub karşılıkları bağlantılanmış olmalı. Push ve PR yerel kabulden sonra gelir. [Plan](features/F-285-sdlc-migration/plan.md) · [Görevler](tasks.md#0-çalışma-düzenine-geçiş)

## 1. Entegrasyon dalını doğrula

- **Hedef:** Birleştirilmiş `develop` commit'inde Android derlemesini ve JVM testlerini doğrulamak.
- **Durum:** [#284](https://github.com/yildizib/mirror-line/pull/284) ve [#283](https://github.com/yildizib/mirror-line/pull/283) PR commit'lerinde 8/8 kontrol geçti. Birleştirme sonrası son [CI](https://github.com/yildizib/mirror-line/actions/runs/47299485841) APK derlerken Maven Central HTTP 429 aldı. [Önceki CI](https://github.com/yildizib/mirror-line/actions/runs/47297198779) üç Android JVM testinde Robolectric bağımlılığı indirilemediği için başarısız oldu.
- **Bitiş ölçütü:** Önce aynı `develop` commit'inde uygulanabilir doğrulamayı yeniden çalıştır. Hata tekrarlanırsa bağımlılık indirme hatasını veya gerçek test regresyonunu ayır ve çöz. Baz alınacak commit için etkilenen alanların zorunlu kontrolleri geçmeli. [Görevler](tasks.md#1-entegrasyon-dalı)

## 2. Sunucu geçişini ve ürün akışlarını tamamla

- **Hedef:** [#198](https://github.com/yildizib/mirror-line/issues/198) B5–B8 ve [#195](https://github.com/yildizib/mirror-line/issues/195) kapsamındaki eksik davranışları tamamlamak. #284 ile Source ön planda gelen aramanın çalması sunucu yoluna taşındı; arayan bilgisi ve çağrı durumu devam olayları, arka plan/yeniden başlatma ve fiziksel parite hâlâ açık. SMS ve bildirim için de kalan teslim, tekrar, ACK ve toparlanma senaryoları mevcut kayıttan izlenir.
- **Bitiş ölçütü:** Desteklenen sunucu akışları ve bunların hata/toparlanma davranışları sabit bir adayda doğrulanmış, ilgili üretim UI rotaları Android/iOS yeteneklerine uygun ve TR/EN kabulüne hazır olmalı. Açık cihaz kabulü üçüncü fazın kanıtına bağlanır. [Görevler](tasks.md#2-ürün-ve-sunucu-geçişi)

## 3. Fiziksel pariteyi ve üretim hazırlığını kanıtla

- **Hedef:** [#196](https://github.com/yildizib/mirror-line/issues/196) için iki fiziksel Android'i bağımsız ağlarda doğrulamak; [#197](https://github.com/yildizib/mirror-line/issues/197) için üretim altyapısı ve sağlayıcıları doğrulamak. Hazırlıklar paralel ilerleyebilir. #196 fiziksel koşusu ertelenmiş durumda; [protokol sonuçları](ANDROID_TWO_DEVICE_ACCEPTANCE_196.md) `PENDING`.
- **Bitiş ölçütü:** #196 için gerçek QR/manuel eşleştirme, desteklenen eşitleme ve toparlanma yolları ile içeriksiz test uyandırması kanıtlanmalı. #197 için hedef ortamda HTTPS, SMTP, gerçek FCM, imzalı native bağlantılar ve yedekten geri dönüş kanıtları kaydedilmeli. [Görevler](tasks.md#3-fiziksel-ve-üretim-kabulü)

## 4. LAN/VPN'i kaldır ve mobil katmanları tamamla

- **Hedef:** #196 paritesi ve #195 yerine geçen arayüzün kabulünden sonra [#198](https://github.com/yildizib/mirror-line/issues/198) kapsamında artık kullanılmayan taşıma yollarını kaldırmak. [#253](https://github.com/yildizib/mirror-line/issues/253) kapsamında tema, SMS/Calls geçmişi, Home ve envanter dilimleri birleşti; bütün uygulama için katman kuralı henüz doğrulanmadı.
- **Bitiş ölçütü:** Yalnızca kullanımı sona eren LAN/VPN yolları ve bağımlılıkları kaldırılmış, yeni kurulum ve mevcut hesap/kimlik/anahtar/geçmiş korunmuş olmalı. #253'ün tam kabulünde beş katman kuralı doğrudan ve geçişli import/export'lar için yerel doğrulamada uygulanmalı. [Görevler](tasks.md#4-lan-kaldırma-ve-mimari)

## 5. Son kabul ve sürüm hazırlığı

- **Hedef:** [#199](https://github.com/yildizib/mirror-line/issues/199) için ürün ve operasyon belgelerini gerçek davranışla eşlemek ve tek sabit adayın kanıtlarını toplamak.
- **Bitiş ölçütü:** #195–#198 kabul kayıtları, uygulanabilir sabit-commit kontrolleri, bağımsız Tester ve Reviewer/Mimar kanıtı, QA kararı ve ürün son kabulü kaydedilmeli. #253'ü sürüm adayı kapsamına alma kararı açık; #199 issue metni doğrudan #195–#198'i bağlıyor. Sürüm yayımlama ayrı yetkiye bağlı. [Görevler](tasks.md#5-son-kabul)
