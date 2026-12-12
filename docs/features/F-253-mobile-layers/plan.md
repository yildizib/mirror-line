# F-253 — Tüm mobil uygulamada katman sınırları

Eski takip kaydı: [#253](https://github.com/yildizib/mirror-line/issues/253).
Yeni GitHub issue henüz atanmadı; bu kimlik sabittir.
[Görevler](tasks.md) · [Teslim](teslim-kaydi.md)

## Kabul kriterleri

- **K1:** Base, Facade, Service, UI service ve UI sınırları tüm mobil kaynak
  grafiğinde uygulanır; doğrudan ve geçişli import/export kaçakları yakalanır.
- **K2:** Taşıma ve katman değişiklikleri hesap, kimlik, anahtar, eşleştirme,
  rıza ve yerel geçmişi korur; davranış regresyonları doğrulanır.
- **K3:** F-198 kesimi sonrasında tam mobil doğrulama ve teslim kanıtı kaydedilir.
  F-199 sürüm kapsamına alınma kararı ayrıca verilir.

Mevcut [C planı](../../refactor/plan.md#c--whole-mobile-architecture-253)
ve [C1–C10 görevleri](../../refactor/tasks.md#c--whole-mobile-architecture-253)
ayrıntıların tek kaynağıdır.
