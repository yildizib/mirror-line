# Ana görev listesi

Öncelikler 12 Aralık 2026 plan taslağına aittir. GitHub issue kimlikleri ve mevcut detay kayıtları korunur. Birleştirilmiş PR, ana işin kabul edildiği anlamına gelmez.

| İş | Öncelik | Faz | Zorunlu | Durum | Plan / detay |
|---|---|---|---|---|---|
| F-285 — [#285](https://github.com/yildizib/mirror-line/issues/285) Çalışma düzenine geçiş | P0 | 0 | Evet | Tamamlandı | [Plan](features/F-285-sdlc-migration/plan.md) · [Görevler](features/F-285-sdlc-migration/tasks.md) · [Teslim](features/F-285-sdlc-migration/teslim-kaydi.md) |
| F-198 — [#198](https://github.com/yildizib/mirror-line/issues/198) Sunucu geçişi | P1 | 2 → 4 | Evet | Sürüyor | [Plan](features/F-198-server-cutover/plan.md) · [Görevler](features/F-198-server-cutover/tasks.md) · [Teslim](features/F-198-server-cutover/teslim-kaydi.md) |
| F-195 — [#195](https://github.com/yildizib/mirror-line/issues/195) Ürün UI ve platform uyumu | P1 | 2 | Evet | Sürüyor | [Plan](features/F-195-product-ui/plan.md) · [Görevler](features/F-195-product-ui/tasks.md) · [Teslim](features/F-195-product-ui/teslim-kaydi.md) |
| F-196 — [#196](https://github.com/yildizib/mirror-line/issues/196) Bağımsız ağlarda parite | P1 | 3 | Evet | Bekliyor | [Plan](features/F-196-device-parity/plan.md) · [Görevler](features/F-196-device-parity/tasks.md) · [Teslim](features/F-196-device-parity/teslim-kaydi.md) |
| F-197 — [#197](https://github.com/yildizib/mirror-line/issues/197) Üretim ve sağlayıcılar | P1 | 3 | Evet | Bekliyor | [Plan](features/F-197-production/plan.md) · [Görevler](features/F-197-production/tasks.md) · [Teslim](features/F-197-production/teslim-kaydi.md) |
| F-253 — [#253](https://github.com/yildizib/mirror-line/issues/253) Tüm uygulamada beş katman | P2 | 4 | Mimari hedef için evet; sürüm kapsamı açık | Sürüyor | [Plan](features/F-253-mobile-layers/plan.md) · [Görevler](features/F-253-mobile-layers/tasks.md) · [Teslim](features/F-253-mobile-layers/teslim-kaydi.md) |
| F-199 — [#199](https://github.com/yildizib/mirror-line/issues/199) Son kabul ve sürüm hazırlığı | P2 | 5 | Evet | Bekliyor | [Plan](features/F-199-final-acceptance/plan.md) · [Görevler](features/F-199-final-acceptance/tasks.md) · [Teslim](features/F-199-final-acceptance/teslim-kaydi.md) |

## 0. Çalışma düzenine geçiş

#285 tamamlandı: [PR #286](https://github.com/yildizib/mirror-line/pull/286) `develop`'a birleşti, altı ardıl issue (#287–#292) doğrulandı ve #285 kapandı. Kabul ve devir kaydı: [issue yorumu](https://github.com/yildizib/mirror-line/issues/285#issuecomment-7653895087). Sonrasındaki kayıt uzlaştırması [#293](https://github.com/yildizib/mirror-line/issues/293).

## 1. Entegrasyon dalı

`develop` için önce aynı commit'te Android JVM ve APK doğrulaması. Son baz: `708392774`. Son başarılı CI: [`2659a909`](https://github.com/yildizib/mirror-line/actions/runs/47292941331).

## 2. Ürün ve sunucu geçişi

#198'de sıradaki önerilen dilim B5/B7: Source çağrı durumu ve arayan bilgisini mevcut Main alma/geçmiş akışına bağlama. Ön plan çalma dilimi [#284](https://github.com/yildizib/mirror-line/pull/284) ile birleşmiş durumda. #195 için önce gerçek rotalar üzerinden kalan ekran ve durumları teyit et; kapsamdaki kabul boşluklarını bu listeyle eşle.

## 3. Fiziksel ve üretim kabulü

#196 fiziksel koşusu ertelendi; iki Android, bağımsız ağ ve aday sunucu hazır olduğunda tarih belirlenir. #197 için hedef ortama ve sağlayıcılara erişim ile tanımlı imza kimlikleri gerekir. Üretim kanıtı iş kaydında henüz doğrulanmış değil.

## 4. LAN kaldırma ve mimari

#198 son silme dilimi #195 değişim kabulüne ve #196 pariteye bağlı. #253'te birleşen hazırlıkların üzerine tam bağımlılık kuralı ve regresyon teslimi gelir; tam kapanış #198 sonrasıdır.

## 5. Son kabul

#199, #195–#198'in kabul kanıtlarına bağlı. Son adayda sıralama: entegrasyon → Reviewer/Mimar → bağımsız Tester → tam yerel kapı → QA → ürün kabulü → push/PR.
