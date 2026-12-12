# MirrorLine kalite profili

- Kapsam: `yildizib/mirror-line`; Android öncelikli Android/iOS, Kotlin/Spring sunucu, VPS ve yerel Compose.
- Kaynaklar: [AGENTS.md](../AGENTS.md), [ADR-0002](architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ve [son kabul F-199](features/F-199-final-acceptance/plan.md).
- Aynı sabit adayda etkilenen alanların `tools/qa/verify --area ... --reason ...` ile doğrulanması, QA ve ürün kabulü olmadan push/PR yok. Aday SHA, tam taban ve kanıt dizini açıkça verilir; alan seçimi plan kriterleriyle gerekçelendirilir. Sürüm derlemesi yalnız ilgili sürüm QA'sında gerekir.

| Zorunlu kontrol | Komut / ortam | Beklenen kanıt |
|---|---|---|
| Mobil format, analiz ve test | `apps/mobile` altında Flutter `3.47.1`: `dart format --set-exit-if-changed lib/ test/`, `dart analyze --fatal-infos`, `flutter analyze`, `flutter test` | Format ve analiz temiz; uygulanabilir testler geçer, başarısız/atlanan test yok |
| Android derleme | `apps/mobile` altında `flutter build apk --debug`; JVM testi veya release derlemesi ilgili davranış/sürüm QA'sında | Sabit commit için uygulanabilir derleme kaydı; canlı cihaz kabulü ayrı |
| Sunucu derleme ve entegrasyon | `apps/server` altında Java 21 ve Docker ile `./gradlew clean build --no-build-cache` | JAR, statik kontroller, birim testleri ve PostgreSQL/Flyway Testcontainers |
| Sunucu imajı | Yerel imaj build, non-root kullanıcı ve okunur JAR smoke | Non-root imaj ve runtime kontrolü; ilgili akışlarda ek entegrasyon kanıtı |
| Altyapı | VPS Compose yapılandırma doğrulaması; ek kurtarma kontrolleri ilgili kriterlerde | Yapılandırma çıktısı; üretim kanıtı için [F-197](features/F-197-production/plan.md) |
| Kayıt ve tasarım manifesti | `python3 tools/qa/validate_records.py`, `python3 -m unittest discover -s tools/qa -p 'test_validate_records.py'` ve wireframe build/validate/test | Ağsız kayıt, bağlantı ve regresyon doğrulaması; manifest ve wireframe sonuçları |
| Yerel kapı | `tools/qa/verify --candidate <tam-SHA> --base <tam-SHA> --evidence <yol> --area <alan> --reason <gerekçe>`; her uygulanabilir alan için `--area` tekrarlanır | Aynı aday ve tabana bağlı seçili kontroller; gerekçesi ve sonuçları manifestte |
| Ürün kabulü ve sürüm | [#195](https://github.com/yildizib/mirror-line/issues/195), [iki Android protokolü](ANDROID_TWO_DEVICE_ACCEPTANCE_196.md), [#197](https://github.com/yildizib/mirror-line/issues/197) ve [#199](https://github.com/yildizib/mirror-line/issues/199) | Android/iOS platform kapsamı, iki bağımsız ağda gerçek cihaz kanıtı, TR/EN ve erişilebilirlik, üretim, geri dönüş, veri koruma, Reviewer/Mimar, Tester ve QA kayıtları |

F-285 için önerilen seçim: `--area qa --area records --reason "QA araçları ve
iş kayıtları değişti; mobil/sunucu runtime ve altyapı değişmedi"`. İlgili
alanın veya kriterin ek kontrol gerektirdiğine Reviewer/Tester karar verirse
seçim genişletilir. Ölçülemeyen değişen satırlar kapsam kanıtında `UNKNOWN`
kalır; başarılı komut sonucu bu kanıtı veya bağımsız kabulü karşılamaz.

Güvenlik ve geri dönüş kontrolleri uygulanabilir işin kabul kriterlerinde izlenir. Repo kaynaklarında bağımsız sayısal performans eşiği tanımlı değil.

## Kapsam ölçümü

Yerel kapının sahip olunan paketler için uyguladığı %80 eşiğini, değişen dosya kontrollerini ve rol akışının değişen çalıştırılabilir üretim satırı için %80 kanıtını ayrı raporla. Sabit aday ve karşılaştırma tabanını kaydet; değişen çalıştırılabilir satırları LCOV/JaCoCo ile eşleştirip kapsanan/toplam sayısını yaz. Rapor dışı üretim kodunu sessizce hariç bırakma. Payda sıfırsa gerekçesini; uygulanabilir ölçüm yoksa eksik kanıtı kaydet.

## Araçlar ve model

- OpenCode: Context Mode ve RTK ana kopyada ve `.worktrees/sdlc-migration-285` içinde doğrulandı; `ccusage opencode daily --offline --json` çalıştı.
- Serena ana proje kökünü doğru etkinleştirdi. Ayrı worktree oturumu çağrısı zaman aşımına uğradı. Paylaşılan Serena sürecine ve diğer proje oturumlarına dokunulmaz; yeni Serena oturumunda mutlak worktree yolu kullanılır. Erişim yoksa belge/iş akışı envanteri repo aramasıyla yürütülür.
- Ana kopya ve F-285 worktree'sinde yerel araç yolları `git check-ignore --no-index` ile doğrulandı. Beads ana kopyada yerel Dolt deposu olarak başlatıldı; eşleme ana kopyadan yürütülür.
- Basic Memory: `main`, `Projects/yildizib/mirror-line/`. Okuma ve kapsamlı arama çalışıyor; bu repo ve istemciye ait onaylı model notu bulunmadı.
- Model onayı: 12 Aralık 2026, `yildizib/mirror-line` / OpenCode. Basic Memory: `main/Projects/yildizib/mirror-line/model-secimi.md`. Ana oturumun modeli Sol; oturumun reasoning seviyesi doğrulanamadı.

| Rol | Model | Reasoning effort |
|---|---|---|
| PO | GPT-6.2 Sol | `medium` |
| Mimar | GPT-6.2 Sol | `medium` |
| Developer | GPT-6.1 Terra | `low` |
| Reviewer | GPT-6.1 Terra | `low` |
| Tester | GPT-6.1 Terra | `low` |
| QA | GPT-6.1 Terra | `low` |
