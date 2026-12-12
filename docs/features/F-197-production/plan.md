# F-197 — Üretim dağıtımı ve sağlayıcılar

Eski takip kaydı: [#197](https://github.com/yildizib/mirror-line/issues/197).
Yeni GitHub issue henüz atanmadı; bu kimlik sabittir.
[Görevler](tasks.md) · [Teslim](teslim-kaydi.md)

## Kabul kriterleri

- **K1:** Hedef üretim ortamında DNS, sunucu imajı, Compose, HTTPS/TLS ve veritabanı
  işlemleri doğrulanır; sırlar kaynak koduna veya kanıtlara yazılmaz.
- **K2:** Gerçek SMTP, FCM ve imzalı native bağlantılar hedef sağlayıcılarla
  doğrulanır; simüle servis gerçek sağlayıcı kanıtı olarak sunulmaz.
- **K3:** İzleme, yedekleme ve geri yükleme hedef ortamda kanıtlanır.

Kaynak: sabit tabandaki [T16.2](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/openspec/changes/add-server-backed-e2e-sync/tasks.md#t16-operations-and-deployment).
Operasyon belgeleri [VPS](../../../infra/vps/) altındadır.
