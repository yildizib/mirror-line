# ADR-0002 — Yerel aday doğrulaması ve Android sürüm provası

**Durum:** Kabul edildi\
**İş:** [F-285/K5](../../features/F-285-sdlc-migration/plan.md)\
**İlişki:** [ADR-0001](0001-repo-ici-is-kayitlari.md) içindeki hosted CI bölümünün yerini alır; belge göçü, kayıt zinciri ve geçiş envanteri yürürlükte.

## Karar ve gerekçe

GitHub Actions CI ve Android release akışları kaldırılır. Adaya ait tam yerel PASS, QA ve ürün kabulünden sonra push/PR yapılır; GitHub issue/PR kaydı ve merge süreci kalır. GitHub'daki iki workflow dosyası, çağrıları ve eski zorunlu durum kontrolü referansları kaldırılır; boş bir hosted iş bırakılmaz. Yerel kapı GitHub tarafından uygulanmaz; PO, PR'da aday SHA ve QA kanıtını kontrol ederek uygular.

GitHub Pages ve `gh-pages` dalı kapsam dışıdır. `main`, `develop` ve `gh-pages` dallarına doğrudan commit veya push yapılmaz.

Önerilen en küçük giriş noktası, mevcut komut ve testleri çağıran sürümlü tek bir `tools/qa/verify` komutudur (önerilen yol). Kesin aday SHA, karşılaştırma tabanı ve kanıt dizini girdi olur. Varsayılan çağrı sekiz kontrolün tamamını, isteğe bağlı `release-dry-run` modu yalnız sürüm provasını çalıştırır. Tek tek çalıştırılan kontroller inceleme içindir, tam PASS üretemez. Eski workflow gömülü testleri (ör. Mailpit ve coverage raporlama) yerel testlere çıkarılır; ürün mantığı kopyalanmaz. Workflow'ları yerelde taklit etmek Actions bağımlılığını korur; el ile komut listesi ise eksik koşuları ve yanlış aday kanıtını ayırmayı zorlaştırır. Yerel yaklaşımın bedeli, tam araç zinciri ve uygun Docker kaynağı olan bir QA makinesi ile kanıt saklamadır.

## Sekiz kontrolün yerel karşılığı

Kaynak: [eski CI workflow'u](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/.github/workflows/ci.yml).

| Eski iş | Yerel komut/ortam | Adaya bağlı çıktı |
|---|---|---|
| Mobile / Analyze | `apps/mobile`: Flutter **3.47.1** ile `flutter pub get`, `dart format --set-exit-if-changed lib/ test/`, `dart analyze --fatal-infos`, ayrıca repo QA kuralındaki `flutter analyze`. | Format ve analiz çıkışları. |
| Mobile / Test | `apps/mobile`: Python QA araç birim testleri (`python3 -m unittest discover -s ../../tools/mobile-quality`), dört `server_config_test.dart` varyantı (localhost, Android emulator host, production config, explicit URL), ekran manifesti ile tüm lib/import ve boş kaynak envanteri üretimi. Host tarafında Dart FFI için uyumlu SQLite kitaplığı gerekir. Tam koşu eski `--no-pub --timeout 45s --coverage --machine` seçeneklerini ve randomize sırasını korur; rastgele seçilen seed kaydedilir. | JSONL, seed, LCOV, değişen kaynak ve boş kaynak envanterleri, `check_mobile_quality.py` raporu; sıfır başarısız/atlanan test. Mobil kaynak kapsamı, değişen dosya kontrolü ve Python trace + Dart VM kapsamıyla ayrı `tools/mobile-quality` ≥%80 kontrolü korunur. |
| Mobile / Build | Java **21**, Flutter 3.47.1, Android SDK/platform ve Flutter'ın beklediği NDK/SDK lisansları. `apps/mobile`: `flutter build apk --debug --dart-define-from-file=config/production.json` ve `flutter build apk --release --dart-define-from-file=config/production.json`; `apps/mobile/android`: `./gradlew :app:testDebugUnitTest`. | İki APK ve SHA-256, JVM test raporu, Flutter/JDK/SDK sürümleri ve derleme logları. |
| Server / Build | `apps/server`, Java **21** ve çalışan Docker ile `./gradlew clean build --no-build-cache`. Gerçek PostgreSQL/Flyway Testcontainers, ktlint ve JaCoCo denetimi çalışır. | Boot JAR ve SHA-256, Gradle/JUnit raporları (sıfır başarısız/atlanan test), JaCoCo XML/HTML ve mevcut ≥%80 satır kapısı. |
| Server / Container | `docker build --pull --no-cache --tag <koşuya-özel-imaj> apps/server`; imaj kullanıcısı `mirrorline`, container UID'si sıfırdan farklı, `/app/app.jar` okunabilir. Aynı imajla izole yerel Compose/PostgreSQL/Mailpit üzerinde readiness, kayıt, alınan e-posta ile doğrulama, parola sıfırlama ve login, DB-backed TR/EN koşulları. `sh infra/vps/tests/production-smoke.sh <imaj>` ve `RECOVERY_SERVER_IMAGE=<imaj> bash infra/vps/scripts/test-recovery-docker.sh`. | İmaj kimliği, redakte HTTP/mail assert sonuçları, sentetik TLS ve şifreli yedek/izole kurtarma raporu. |
| Infrastructure / Validate | Yalnız sentetik ayarlarla yerel ve VPS `docker compose ... config --quiet`. `python3 apps/server/scripts/test_docker_build_local.py`, `bash infra/vps/scripts/test-backup-restore.sh`; `apps/server/scripts/docker-build-local.sh` soğuk, sıcak ve `--refresh`. | Compose ve kurtarma sonuçları; benzersiz builder imajı/hacmi, builder yeniden kullanım kimliği, okunabilir JAR ve dosya sahipliği. |
| Wireframe / Validate and Test | `tools/mobile-wireframe`, Node **22.18.0**: `npm ci`; Playwright sabit Chromium ve host sistem bağımlılıkları (`npx playwright install --with-deps chromium` eski Linux ortamındaki hazırlıktı); `npm run build`, `npm run validate`, `npm test`. | `build/`, Playwright raporu, wireframe coverage ve manifest doğrulaması. |
| OpenSpec → Kayıt doğrulaması | Repo içi ağsız doğrulayıcı: kimlik/kriter tekilliği ve bağlantılar; geçerli kayıt, kırık bağlantı, yinelenen kimlik ve tanımsız kriter örnekleri. | Olumlu/olumsuz koşular, doğrulama çıktısı ve 62 kaynak yolunun devir envanteri. |

Boot JAR, test raporu ve wireframe çıktıları ayrı saklanır: örneğin builder'ın
ürettiği JAR, Gradle kanıtının daha önce kaydedilmiş JAR'ını ezmemelidir.
İlave Python/Bash, OpenSSL, Compose, Docker/Testcontainers ve tarayıcı
gereksinimleri kapı başlamadan doğrulanır. Docker bağlamı onaylı yerel
motor/VM olmalı; uzaktaki veya üretim motorunda smoke çalıştırılmaz. Mac/ARM'de
uyumlu yerel bağımlılıklar ve Linux container mimarisi kaydedilir; gerekiyorsa
yerel Linux VM kullanılır. Ağ/indirme, bellek, disk, port ve mimari
uyumsuzlukları kapıyı engeller. İlk kurulum ve bağımlılık indirme ağ
gerektirebilir; yerel koşu barındırılan bir doğrulama işi gerektirmez.

PO ön denetimi: macOS arm64, JDK 21.0.12.1, Docker 29.5.2
linux/aarch64; Android SDK yolu tanımlı, Python/Node/Flutter kurulu.
Compose seçiminde mevcut `production-smoke.sh` desenini kullan: sürüm
sorgusu geçiyorsa `docker compose`, yoksa `docker-compose`; bulunan
uygulama ve sürümü bir kez kaydet ve doğrulama ile başlatmada tutarlı
kullan. Bu makinede eklenti yok, standalone 5.8.1 mevcut. Başarısız bir
Compose işlemi diğer uygulamayla yeniden denenmez. Flutter'ın ürettiği
`lcov.info` dosyası `check_mobile_quality.py` tarafından doğrudan Python'da
ayrıştırılır; PATH'te `lcov` bulunması kapı önkoşulu değildir. Ön denetim
yalnız ortam bilgisidir; tam koşu kanıtı değildir.

## İzolasyon ve exact-head kanıtı

- Temiz ayrık checkout'ta HEAD'in aday SHA olduğunu, izlenen dosyalarda değişiklik olmadığını ve önceki koşudan girdi kalmadığını başta doğrula; sonunda izlenen ağacın değişmediğini kontrol et. Test verisi ve çıktılar ayrı, kısıtlı yerel kanıt dizinine gider. Aday SHA, base ve merge-base SHA, platform/sürüm, çözülmüş bağımlılık/lock kimlikleri, seed, her komut/çıkış kodu, varsa eksik kanıt ve çıktı özetleri tek manifestte kayıtlı olmalı. QA loglara ve artefaktlara PR'dan önce erişebilmeli.
- Coverage tabanı planlanan PR hedef dalının kaydedilmiş commit'idir; adayla `merge-base` üzerinden değişen dosya ve eklenen/değişen satır envanteri çıkarılır. Sessiz `HEAD^` ikamesi yapılmaz. Mobil LCOV, sunucu JaCoCo ve ilgili araç raporlarıyla satır kanıtı eşlenir; paket ve değişen dosya kapıları ile değişen çalıştırılabilir satır payı/paydasını ayrı raporla. Rapor dışı üretim kodu ve sıfır payda gerekçeli olmalı.
- QA/staging Compose, her koşuya özel proje, image tag, network, volume ve loopback portlarıyla temiz veri kullanır. Mevcut yerel modelin sabit HTTP `80` ve Mailpit `8025` eşlemeleri için QA override'ı ya da ayrılmış VM gerekir; readiness, Mailpit ve public URL aynı seçilen portları kullanır. Üretim modelinin sentetik TLS smoke'u mevcut izole scriptiyle çalışır. Gerçek staging/üretim volume veya `.env` dosyası bağlanmaz. Ayrı, geçici sentetik DB parolası, test hesabı ve anahtarlar kullanılır; token/parola içeren stdout veya ham mail kanıta alınmaz.
- Developer önce derlenebilir sabit adayı hazırlar. Aynı SHA için **Reviewer/Mimar → bağımsız Tester → tam katı yerel kapı → QA → ürün kabulü → push/PR → merge**. Bir zorunlu sonuç eksik/başarısızsa veya kanıt farklı SHA'ya aitse push/PR yapılmaz. PR başı kanıt SHA'sıyla eşleşmeli. Aday içeriği veya hedef taban değişirse güncel tabanla yeni aday kanıtlanır. GitHub squash/merge yeni SHA üretebilir; PR başına ait exact-head PASS o yeni SHA'nın koşusu olarak raporlanmaz ve birleştirilen ağacın kabul edilen adayla eşleştiği doğrulanır.

## Android release: prova, imza ve dağıtım

[Eski release işi](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/.github/workflows/android-release.yml), tag veya manuel sürümden sürüm ve önsürüm bayrağı çıkarıyor, `pubspec.yaml` ile karşılaştırıyor, APK oluşturup `mirrorline-v<sürüm>.apk` adıyla yayımlıyordu. Yerel kuru prova açıkça verilen sürümün biçimini, `pubspec.yaml` sürümü/build numarasını ve önsürüm sınıfını doğrular; Flutter 3.47.1 ile `flutter doctor -v`, bağımlılık ve release derlemesini çalıştırır. Dosya adı, aday SHA, APK özeti ve imza türü yalnız yerel kanıta yazılır. Mevcut Gradle release yapılandırması **debug anahtarı** kullanır; böyle bir APK dağıtıma uygun kabul edilmez.

Dağıtım imzası ve kayıtlı sertifika parmak izi, yetkili ayrı sürüm aşamasında
doğrulanır; anahtar ve parola repo, komut geçmişi veya kanıt dosyasına girmez.
Kuru prova tag, GitHub Release, yükleme, dağıtım veya üretimde değişiklik
yapmaz. Fiziksel Android/iOS ve imzalı native bağlantı kabulü, gerçek SMTP/FCM
ve üretim/geri dönüş kanıtı ilgili işlerde ayrı kalır; Linux/Android derlemesi,
izole Compose, simülatör veya fixture bu kanıtların yerine geçmez.
