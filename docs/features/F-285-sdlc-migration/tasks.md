# F-285 görevleri

| Kimlik | Sorumlu | Kriter | Bağımlılık | Bitiş ölçütü | Durum |
|---|---|---|---|---|---|
| F-285/T1 | Mimar | K1–K5 | — | Geçiş envanteri, kayıt sınırları, kanıt korunması ve yerel doğrulama tasarımı | Tamamlandı — [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md), Beads `mirror-line-o1n` |
| F-285/T2 | Developer | K1–K3 | T1 | Belge geçişi, OpenSpec/Graphify kaldırma ve kayıt doğrulaması | Entegrasyona hazır — `0269b96`, ADR boşluk düzeltmesi ve birleşik kanıt bekliyor; `.worktrees/sdlc-migration-285`, Beads `mirror-line-i6d` |
| F-285/T3 | Reviewer | K1–K3, K5 | T11 | Aynı adayda Mimar görüşü ve engelleyici bulguların kapanması | Bekliyor |
| F-285/T4 | Tester | K1–K5 | T3 | Aynı adayda kriter bazlı bağımsız doğrulama | Bekliyor |
| F-285/T5 | Tester | K2–K3, K5 | T4 | Aday commit'te tam yerel kontrol sonuçları; eksik kanıtta PR bekler | Bekliyor |
| F-285/T6 | QA | K1–K3, K5 | T5 | Sabit aday için kalite değerlendirmesi | Bekliyor |
| F-285/T7 | PO | K1–K3, K5 | T6 | Kabul kararını, push/PR ve birleşim kanıtını kaydet | Bekliyor |
| F-285/T8 | PO | K4 | T7 | Yeni işlerin bağlantıları doğrulandı; eşlenen eski açık kayıtlar kapandı | Bekliyor |
| F-285/T9 | Developer | K4 | T8 | Birleşen dal/worktree güvenle temizlendi; kalıcı kanıt bağlantıları korundu | Bekliyor |
| F-285/T10 | Developer | K5 | T1 | Sekiz yerel kontrol, Android sürüm provası ve Actions tanımlarının kaldırılması | Sürüyor — T12–T15, Beads `mirror-line-q38` |
| F-285/T11 | Developer | K1–K3, K5 | T2, T10 | Belge ve yerel doğrulama çıktıları tek issue dalında; sabit aday, tam derleme ve kanıt | Bekliyor — Beads `mirror-line-t6k` |
| F-285/T12 | Developer (mobil) | K5 | T1 | Mobil analiz, test/kapsam, JVM, APK, wireframe ve yerel Android sürüm provası | Engelli — `575eeb9`; Java/SDK lisansı ve Node ortamı inceleniyor, `.worktrees/sdlc-local-mobile-285`, Beads `mirror-line-q38.1` |
| F-285/T13 | Developer (sunucu) | K5 | T1 | Sunucu, non-root imaj ve izole yerel smoke | Sürüyor — `e7f7a80` kaynakta 7 hedefli test PASS; Docker imajı ve smoke koşusu sürüyor (önceki `23a5788`: 129 sunucu testi PASS) |
| F-285/T14 | Developer (giriş noktası) | K5 | T1 | Adaya bağlı orkestrasyon, kanıt/başarısızlık kaydı ve Actions dosyalarının kaldırılması | Engelli — `0d38f1b`, gerçek yardımcılar ve ayrıntılı güvenli kanıt birleşik koşuda doğrulanmalı; `.worktrees/sdlc-local-qa-285`, Beads `mirror-line-q38.3` |
| F-285/T15 | Developer (altyapı) | K5 | T1 | Yerel Compose, doğrulama ve yedek/derleme senaryoları | Bekliyor — `529c388`; T13 ağır Docker koşusu bitince mevcut tek-worker/JVM ayarlarıyla bir tekrar, Beads `mirror-line-q38.4` |
| F-285/T16 | PO | K6 | T7 | Uygulamanın CI ve Android Release workflow'larını kapat; site dalına ve Pages akışına dokunma | Bekliyor |

2026-12-12 — F-285/T1, hosted CI/CD yerine yerel doğrulama seçilince yeniden açıldı; [ADR-0002](../../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md) ile kapandı. [ADR-0001](../../architecture/adr/0001-repo-ici-is-kayitlari.md) belge göçü kanıtı korunur.

2026-12-12 — F-285/T10, `5a8d979` iskeletinde engellendi: ön denetim ve 4 test var, sekiz kontrolün yürütülmesi ve release provası yok. Kapsam T12–T14'e ayrıldı; eksik kontroller birleşik aday için hâlâ zorunlu.

2026-12-12 — F-285/T12, `46c57d864169e710e6b41d03f0c1e3d58c36d15f`: mobil analiz geçti; test eşdeğeri eksik ve Node sürümü uyuşmuyor. Aynı sorumlu tamamlamaya devam ediyor.

2026-12-12 — F-285/T13, `38beaf8d5181c09955a447c29ad4a2e53183c4de`: sunucu derleme adımı kısmi, Docker tabanlı testler başarısız ve smoke eksik. Aynı sorumlu container smoke'u ve Docker bağlantısını sürdürüyor; altyapı yardımcı komutu T15'e ayrıldı.

2026-12-12 — F-285/T2, commit yokken canlı sözleşme eşlemeleri kaldırmayı engelledi. `0269b96fa1e4e4571d15dc7fbc0d50b70bef73bb` kaynak eşlemesini ve kaldırmayı tamamladı; aynı kaynakta 15 kayıt testi ve kayıt doğrulaması geçti.

2026-12-12 — F-285/T15, `529c3883450af34a358846ef35b8fd16ec0ab1b5`: hedefli altyapı testleri geçti; önceki deneme container içinde Gradle dağıtımı indirirken zaman aşımına uğradı. Son değişiklikte cleanup ve cold/warm/refresh henüz doğrulanmadı.
