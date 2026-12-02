# Fare — Dört Ada / Living Archipelago
Ayrı oyun dalı. Kaynak tabanı P1 59950dec; native motor ikilisi, K5 doğrulanmış telefon paketinden (46912420267). P1 ve K3/K4 tek materyal shader'ı bu 6 materyalli araziye uygulanmaz; doğruluğu koruyan genel Terrain3D materyali seçilir. Deney kaynakları ve eski test sahneleri korunur, yeni paket main sahnesi archipelago/world.tscn olur.

- 512x512 m, 16 region, RF32, 25 cm, dört ayrı kara kütlesi; kuzeydoğu dağ, güneydoğu çamlık dağ, batı daha alçak.
- İki nehir, denize azalan su kotu, oyulmuş yatak, UV yönlü akış, dalgalı deniz, kıyı köpüğü. Shader tabanlı su: akışkan simülasyonu, gerçek hidrodinamik veya ekran yansıması değildir.
- TerraForge 46286816525 materyal arşivindeki altı orijinal 1K mip zinciri: çim, orman, kum, kaya, dere çakılı, toprak. Terrain3D control map ile gerçek taban/overlay boyaması, 25 cm yükseklik korunur. AO ve özel parallax eşdeğerliği iddia edilmez.
- Eski Fare deposundaki düzeltmeli GLB, 49 kemik kontrolü, üçüncü şahıs kamera, fizik, yüzme yaklaşımı, dokunmatik ve klavye kontrolü.
- Poly Haven CC0 pine_tree_01, island_tree_03, boulder_01 gerçek üç boyutlu modelleri; 32m sektör MultiMesh, basit collider. Kaynak ağacın yüksek poligonlu LOD'u otomatik olarak performanslı kabul edilmez.
- CI: varlık edinimi ve doğrulama, dünya bake, Vulkan import, gerçek ray testi, spawn ve genel görünüm PNG, paket. Harita kaynakları CI'da üretilir, paket hazır olmadan çalıştığı iddia edilmez.
- Editör ve runtime terrain verileri ayrıdır. Bu ilk tam dünya entegrasyonu, kalıcı streaming/LOD, mobil performans ve görsel sanat yönetimi için ayrıca gerçek cihaz doğrulaması gerekir. Oynanıştaki yüzme modeli yaklaşık, akış taşıması yoktur.

## CI isolation
The software Vulkan runner advances physics with automatic rendering disabled, then uses independent spawn and overview processes with two explicit draw/readbacks at a test-only 480x270 window. The actual phone project retains its normal resolution and continuous rendering. Physics must prove ground height and on-floor state, visual checks require nonblank captures, and phase logs identify a stall before a package can pass. Model source triangle totals are reported separately; not a measured device FPS claim.
