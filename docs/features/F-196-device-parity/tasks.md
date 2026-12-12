# F-196 görevleri

[Plan](plan.md) · [Teslim kaydı](teslim-kaydi.md)

| Kimlik | Kriter | Bağımlılık | Kalan iş | Durum |
|---|---|---|---|---|
| F-196/T1 | K1 | F-195/T1, F-198/T1 | İki cihaz ve bağımsız ağ ortamını hazırlayıp iki eşleştirme yolunu gözlemle. | PENDING |
| F-196/T2 | K2 | F-196/T1 | İletim, hata, tekrar ve rıza senaryolarını protokole göre çalıştır. | PENDING |
| F-196/T3 | K3 | F-196/T1 | Anahtar yaşam döngüsü ve içeriksiz uyandırma senaryolarını gözlemle. | PENDING |
| F-196/T4 | K4 | F-196/T2, F-196/T3, F-196/T5 | Erişilebilirlik senaryolarını, sonuçları ve bağımsız değerlendirmeyi kaydet. | PENDING |
| F-196/T5 | K5 | F-198/T1 | Sunucu ve mobil entegrasyon kapsamını ayrı ayrı tamamla ve aynı adayın sonuçlarını kaydet. Bağımsız ağ kanıtı T1'de kalır. | PENDING |

[Eski monorepo smoke kaynağı](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/openspec/changes/restructure-monorepo-mobile-architecture/tasks.md)
ile [eski T5.3 ve T17.2](https://github.com/yildizib/mirror-line/blob/708392774d0a77d3face05610b595c94e5d175bb/openspec/changes/add-server-backed-e2e-sync/tasks.md)
bu kayda bağlanır. Gerçek FCM ve üretim kanıtı eski #197 kapsamındadır.
