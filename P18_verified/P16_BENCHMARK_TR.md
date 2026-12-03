# P16 — Benchmark düzeltmesi (kaynak: gönderilen P18)

Bu P16, önceki planın ilk adımıdır; mevcut P18 dağıtım numarasını değiştirmez. Harita, PBR shader'ları, yerel kütüphaneler, gölgesiz güneş, Full/Game fizik, 32 ışın varsayılanı ve proje ayarları aynıdır.

Godot 4.8 RC1: project.godot aç, F5, Gelişmiş ayarlar > Örtülme A/B · 18 tur. Otomatik rota; hareket gerekmez. Her tur arasında ilerleme yazısı görünür, ölçüm boyunca gizlenir. Test uzun sürebilir. Oyun odağını kaybederse veya pencere boyutu değişirse ölçüm geçersiz sayılır. Sonuç: JSON kopyala veya `user://Terrain3D_P16_Route.json`. Varsayılan VSync, çözünürlük, FPS sınırı değiştirilmez. Cihazda VSync açıkken kare süreleri gözlenen sunum süreleridir, GPU rezervi değildir.

* Altı permütasyon, 18 koşu (6/mod), her konum aynı sayıda; eşit rota adımları.
* Koşu başına en az 5 s sabit ısınma + 120 karelik aynı rota ısınması + 300 ölçüm karesi. Ölçüm süresi FPS'e bağlıdır; eşit geometrik iş için örnek sayısı sabittir.
* Önce dört konumda piksel eşitliği ve art arda iki karenin kararlılığı; başarısızsa zamanlama engellenir. Hareketli rotada tam piksel eşitliği bu dört kontrolle kanıtlanmış olmaz.
* Frame-post-draw aralıkları; ham CPU render, GPU ve fizik okumaları ayrı; p50/p95/p99 ve maksimum. GPU okumasının yeni kareye ait olduğu doğrulanmamıştır.
* Aynı koşu içi ve koşular arası ayar karşılaştırması; gerçek örtülme etkin kare sayısı. Tekrarlar arası tam yayılım veya %3 eşiğinden büyüğü gürültü korumasıdır, istatistiksel güven aralığı değildir. Tüm eşleştirilmiş kazançlar aynı yönü göstermeli ve p95 kötüleşmemeli. Yazılım GPU, kısa CI ve sunum sınırı kapatılmamış koşullar aday kararına uygun değildir. Hiçbir sonuç otomatik profil seçmez. Isı ve compositor sınırlaması ayrıca doğrulanmalıdır.
* Eski DERİN GPU TESTİ: dört dengeli Williams sırası, cihazda en az 5 s / 120 ölçüm karesi, en az 5 s / 45 ısınma karesi, ham okumalar ve p99. CI kısa kalır; yeni şema terrain3d-p7-device-v2. Eski teşhis shader'ları üretim profili değildir.

CLI (motor mevcutsa, grafik oturumunda): `godot --path . --script res://p18_route.gd res://pbr_integrated_walk.tscn` (kısa duman testi için STOCK_ROUTE_QUICK=1). Saf GDScript birim testi: `godot --headless --path . --script res://p16_route_benchmark_test.gd`. Motor burada mevcut değildi; bu komutlar çalıştırılmadı. Tarihî P18_DOGRULAMA.json eski kanıttır, yeni çalıştırma sonucu değildir.

Geri yükleme: rota testi önceki kamera, örtülme seçimi ve paneli geri yükler; ışın bütçesi proje ayarındaki başlangıç değerine döner (Godot runtime getter yok; harici çağrılarla değiştirilmiş değer bilinemez). Gerçek cihaz testi ve Godot parser/runtime doğrulaması bekliyor.
