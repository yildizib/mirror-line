# F-285 görevleri

| Kimlik | Sorumlu | Kriter | Bağımlılık | Bitiş ölçütü | Durum |
|---|---|---|---|---|---|
| F-285/T1 | Mimar | K1–K5 | — | Geçiş envanteri, kayıt sınırları, kanıt korunması ve yerel doğrulama tasarımı | Tamamlandı — [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ve mimari dizin güncellendi; Mimar'ın fark kontrolü PASS, T11 adayına alınacak |
| F-285/T2 | Developer | K1–K3 | T1 | Belge geçişi, OpenSpec/Graphify kaldırma ve kayıt doğrulaması | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T3 | Reviewer | K1–K3, K5 | T11 | Aynı adayda Mimar görüşü ve engelleyici bulguların kapanması | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T4 | Tester | K1–K5 | T3 | Aynı adayda kriter bazlı bağımsız doğrulama | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T5 | Tester | K2–K3, K5 | T4 | Aday commit'te tam yerel kontrol sonuçları; eksik kanıtta PR bekler | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T6 | QA | K1–K3, K5 | T5 | Sabit aday için kalite değerlendirmesi | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T7 | PO | K1–K3, K5 | T6 | Kabul kararını, push/PR ve birleşim kanıtını kaydet | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T8 | PO | K4 | T7 | Yeni işlerin bağlantıları doğrulandı; eşlenen eski açık kayıtlar kapandı | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T9 | Developer | K4 | T8 | Birleşen dal/worktree güvenle temizlendi; kalıcı kanıt bağlantıları korundu | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T10 | Developer | K5 | T1 | Actions tanımlarını kaldır; etkilenen alanın mevcut QA kontrollerini uygula | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T11 | Developer (entegrasyon) | K1–K3, K5 | T2, T10, T17, T18 | Belge ve yerel doğrulama çıktıları tek issue dalında; sabit aday, uygulanabilir derleme ve kanıt | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T12 | Developer (mobil) | K5 | T1 | Mobil format, analiz, test ve debug APK; ek kontroller yalnız ilgili kapsamda | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T13 | Developer (sunucu) | K5 | T1 | Sunucu, non-root imaj ve izole yerel smoke | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T14 | Developer (giriş noktası) | K5 | T1 | İlgili QA kontrollerinin aday kimliği ve başarı/hata kanıtı | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T15 | Developer (altyapı) | K5 | T1 | Etkilenen altyapı için mevcut Compose doğrulaması | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T16 | PO | K6 | T7 | Uygulamanın CI ve Android Release workflow'larını kapat; site dalına ve Pages akışına dokunma | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T17 | Developer (sunucu) | K5 | T1 | Docker adımlarında tek yerel motor seçimi ve uzak motorun reddi | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |
| F-285/T18 | Developer (yerel kanıt) | K5 | T1 | Güvenli kontrol özetleri ve değişen satır kapsamı kanıtı | Tamamlandı — [PR #286](https://github.com/yildizib/mirror-line/pull/286), kabul edilen aday `64df65a` |

2026-12-12 — F-285/T1, hosted CI/CD yerine yerel doğrulama seçilince yeniden açıldı; [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ile kapandı. [ADR-0001](../../architecture/adr/0001-repo-ici-is-kayitlari.md) belge göçü kanıtı korunur.

2026-12-12 — F-285/T1/T3/T10–T12/T14–T15, `2fe66f0`: beş belge düzeltmesi Reviewer/Mimar incelemesinde geçti. Kullanıcı K5'i mevcut QA ile sınırladı; eski sabit workflow eşdeğerliği nedeniyle ilgili görevler yeniden açıldı. T5 önceki kapsamla çalıştırılmayacak. T1 yeni ADR ve mimari dizinle kapandı; değişiklikler T11 adayına alınacak.

2026-12-12 — F-285/T3/T11/T12/T15/T18, `9de47fc`: Mimar #285 için `qa` ve `records` alanlarını doğruladı. Mobil yardımcıda LCOV boş kaynak kanıtı çıkarıldığı için T3 bekliyor. Mobil ve Compose yardımcılarının hedefli regresyonları ile shell kapsam kanıtı ayrıca ele alınıyor; uygulama derlemeleri kapsama eklenmedi.

2026-12-12 — F-285/T10, `5a8d979` iskeletinde engellendi: ön denetim ve 4 test var, sekiz kontrolün yürütülmesi ve release provası yok. Kapsam T12–T14'e ayrıldı; eksik kontroller birleşik aday için hâlâ zorunlu.

2026-12-12 — F-285/T12, `46c57d864169e710e6b41d03f0c1e3d58c36d15f`: mobil analiz geçti; test eşdeğeri ve Node ortamı eksikti. `c7a9d67731128149be56a3e551ae6e0f20c0092e` ile izole Java/SDK/Node ortamında APK, JVM, wireframe ve sürüm provası geçti.

2026-12-12 — F-285/T13, `38beaf8d5181c09955a447c29ad4a2e53183c4de`: sunucu derleme adımı kısmi, Docker tabanlı testler başarısız ve smoke eksik. Aynı sorumlu container smoke'u ve Docker bağlantısını sürdürüyor; altyapı yardımcı komutu T15'e ayrıldı.

2026-12-12 — F-285/T2, commit yokken canlı sözleşme eşlemeleri kaldırmayı engelledi. `0269b96fa1e4e4571d15dc7fbc0d50b70bef73bb` kaynak eşlemesini ve kaldırmayı tamamladı; aynı kaynakta 15 kayıt testi ve kayıt doğrulaması geçti.

2026-12-12 — F-285/T15, `529c3883450af34a358846ef35b8fd16ec0ab1b5`: dağıtım indirme zaman aşımı ve cold build daemon kaybı sonrası aynı commit'te tek worker ile cold/warm/refresh ve JAR kontrolleri geçti.

2026-12-12 — F-285/T11/T3, `bc67ea17848ea440f5857fce63cff2401d3a297d`: görev satırında `F-199/T3` yerine `F-199/TX` ve `K999` kullanıldığında kayıt doğrulayıcısı hatasız çıkıyordu. `750de4d` kaynak düzeltmesini Reviewer aynı hatalı girdi ve altı bağlantı örneğiyle doğruladı; birleşik inceleme açık.

2026-12-12 — F-285/T11/T3, aynı adayda Mimar yerel Docker sınırı, ana işin zorunlu belge bağlantıları ve yerel kanıt yönteminde sapma buldu. Kayıt düzeltmesi T11'de; Docker ve kanıt düzeltmeleri T17/T18'de bağımsız çalışılıyor. T11 yeni aday için iki çıktıyı bekler.

2026-12-12 — F-285/T11/T3, `cda871bc7a14f6b6602deae75697df78e2926d38`: Mimar önceki kayıt ve yerel Docker/JVM sınırı bulgularını kaynakta kapattı. Standart çağrıda yerel Python importları checkout'u kirletebiliyor; durmuş container ise yanlışlıkla canlı kaynak hatası sayılıyor. İki dar düzeltme T11'de yapılır.

2026-12-12 — `39dc9b0` bu iki dar bulguyu hedefli regresyonlarla düzeltti; yeni adayda bağımsız inceleme bekliyor. `bc67ea1` üzerinde tamamlanan 8/8 yerel sonuç yalnız önceki adayın tanı kanıtıdır.

2026-12-15 — F-285/T2–T18: kayıtlar eski kalmıştı (`9de47fc`, 1/17). [#293](https://github.com/yildizib/mirror-line/issues/293) ile kabul edilen aday `64df65a`, PR #286 birleşimi (`7e56863`) ve [kabul yorumu](https://github.com/yildizib/mirror-line/issues/285#issuecomment-7653895087) kanıtına göre kapatıldı.
