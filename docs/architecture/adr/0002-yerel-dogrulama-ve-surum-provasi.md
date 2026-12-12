# ADR-0002 — Etki alanına göre yerel aday doğrulaması

**Durum:** Kabul edildi\
**İş:** [F-285/K5](../../features/F-285-sdlc-migration/plan.md)\
**İlişki:** [ADR-0001](0001-repo-ici-is-kayitlari.md) içindeki hosted CI bölümünün yerini alır; belge göçü, kayıt zinciri ve geçiş envanteri yürürlükte.

## Karar ve gerekçe

GitHub Actions CI ve Android release akışları kaldırılır. Yerel doğrulama kapsamını iş planı, değişikliğin etkilediği alanlar ve [kalite profilindeki](../../quality-profile.md) mevcut QA kriterleri belirler. Eski workflow işlerinin sayısı, adım sırası ve yardımcı otomasyonu yerelde kopyalanmaz. GitHub issue/PR ve merge süreci kalır; eski workflow çağrıları ve zorunlu durum kontrolü referansları kaldırılır. PO, push öncesinde aday ve kalite kanıtını, PR açıldığında da PR başının kabul edilen adayla eşleştiğini doğrular.

GitHub Pages ve `gh-pages` dalı kapsam dışıdır. `main`, `develop` ve `gh-pages` dallarına doğrudan commit veya push yapılmaz.

`tools/qa/verify`, mevcut komutları çağıran ve kanıtı aynı adaya bağlayan tek yerel giriş noktasıdır. Aday SHA, karşılaştırma tabanı, iş için belirlenen kontroller ve kanıt dizini koşuya bağlanır. Seçilen zorunlu kontrollerin tümü geçmeden kısmi koşu aday için PASS sayılmaz.

## Kontrol kapsamı

- **Mobil:** Mevcut format/lint, analiz, test ve derleme kontrolleri kullanılır. Android debug APK; JVM, platform ve yapılandırma kontrolleri işin etkilediği akışlara göre planlanır. Release derlemesi yalnız mevcut release QA gerektirdiğinde çalışır.
- **Sunucu ve altyapı:** İlgili Gradle kontrolleri ve PostgreSQL/Flyway entegrasyon testleri korunur. İmaj veya Compose etkileniyorsa non-root, okunur JAR ve ilgili model doğrulaması yapılır. Mailpit, sentetik TLS, yedek/geri dönüş veya builder smoke, iş ilgili davranışı değiştirdiğinde ya da kabul kriteri gerektirdiğinde çalışır.
- **Tasarım ve kayıtlar:** Wireframe ve manifest kontrolleri ilgili tasarım ya da araç değişikliklerinde uygulanır. F-285, 62 kaynak yolunun ve açık kabul maddelerinin izlenebilir aktarımını, geçerli/geçersiz kayıt örneklerini ve değişen QA araçlarının regresyonlarını ayrıca doğrular. Kayıt doğrulayıcısı sonraki kayıt değişikliklerinde de kullanılır.

Yalnız seçilen kontrollerin SDK, JDK, SQLite, tarayıcı ve Docker gereksinimleri
önceden doğrulanır; eksik zorunlu ortam koşulu kabulü engeller. Compose
gerektiğinde `docker compose` eklentisi, yoksa `docker-compose` kullanılır;
seçilen uygulama ve sürüm kayda girer. Mobil kapsam raporu `lcov.info` üzerinden
okunur; ayrı `lcov` komutu gerekmez.

## İzolasyon ve exact-head kanıtı

- Temiz ayrık checkout'ta HEAD'in aday SHA olduğunu ve önceki koşudan girdi kalmadığını başta, izlenen ağacın değişmediğini sonda doğrula. Ayrı yerel kanıt dizininde aday, taban ve merge-base SHA'larını, seçilen kontrolleri, platform ve araç sürümlerini, komutları, çıkış kodlarını ve çıktı özetlerini kaydet. İlgili bağımlılık kimlikleri, rastgele test tohumu ve eksik kanıt varsa kayda ekle. QA, push öncesi log ve artefaktlara erişebilmeli.
- Kapsam tabanı planlanan PR hedef dalının kaydedilmiş commit'idir; adayla `merge-base` üzerinden değişen satırlar belirlenir. Mevcut kapsam kontrolleri ile Reviewer'ın değişen çalıştırılabilir satır payı/paydasını ayrı raporla. Ölçülemeyen üretim satırları `UNKNOWN` kalır; yerel komutların başarılı olması bu kanıtı kapatmaz.
- Docker gereken koşularda doğrulanmış yerel motor/VM kullanılır. QA Compose benzersiz proje, imaj etiketi, ağ, hacim ve loopback portları ile sentetik veri ve kimlik bilgileri kullanır. Canlı staging/üretim hacmi veya `.env` bağlanmaz; parola, token ve ham mail kanıta alınmaz.
- Developer derlenebilir sabit adayı hazırlar. Aynı SHA için **Reviewer/Mimar → bağımsız Tester → seçilen zorunlu yerel kontroller → QA → ürün kabulü → push/PR → merge**. Zorunlu bir sonuç veya kanıt eksikse push/PR yapılmaz. Aday ya da hedef taban değişirse güncel aday yeniden doğrulanır. Squash/merge yeni SHA üretirse, birleştirilen ağacın kabul edilen adayla eşleştiği doğrulanır; önceki koşu yeni SHA'nın koşusu olarak raporlanmaz.

## Release ve ürün kabulü

Android release derlemesi mevcut release QA kapsamında çalıştırılır; ayrı
`release-dry-run` veya eski workflow'un sürüm/yayın otomasyonu yerelde
kurulmaz. İmzalama, tag, yayın ve dağıtım ayrı yetki gerektirir.

Fiziksel Android/iOS ve imzalı native bağlantı kabulü, gerçek SMTP/FCM ve
üretim/geri dönüş kanıtları ilgili işlerde ayrı izlenir. Yerel derleme,
izole smoke, simülatör veya fixture bu kanıtların yerine geçmez.
