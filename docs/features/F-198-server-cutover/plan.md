# F-198 — Sunucu geçişi ve LAN/VPN kaldırma

Eski takip kaydı: [#198](https://github.com/yildizib/mirror-line/issues/198).
Yeni GitHub issue henüz atanmadı; bu kimlik sabittir.
[Görevler](tasks.md) · [Teslim](teslim-kaydi.md)

## Kabul kriterleri

- **K1:** Sunucu üzerinden desteklenen çağrı, SMS ve bildirim akışları; teslim,
  tekrar, ACK ve toparlanma davranışıyla doğrulanır.
- **K2:** Eski taşıma ancak [F-195](../F-195-product-ui/plan.md) ürün akışları
  ve [F-196](../F-196-device-parity/plan.md) fiziksel paritesi kabul edildikten
  sonra kaldırılır; sessiz LAN geri dönüşü kalmaz.
- **K3:** Geçiş hesap, cihaz kimliği, anahtarlar, eşleştirme, rıza ve geçmişi
  korur; yalnız artık kullanılmayan izinler ve bağımlılıklar kaldırılır.
  Eski LAN kayıtları için göç planlanmaz; artık kullanılmayan kayıtların
  emekliliği veri koruması ve regresyon kanıtıyla ele alınır.

Ayrıntıların mevcut tek kaynağı [B planı](../../refactor/plan.md#b--server-cutover-and-lan-retirement-198)
ve [B1–B12 görevleridir](../../refactor/tasks.md#b--server-cutover-and-lan-retirement-198).
Kaynak: sabit tabandaki [T15](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/openspec/changes/add-server-backed-e2e-sync/tasks.md#t15-legacy-lanvpn-removal).
