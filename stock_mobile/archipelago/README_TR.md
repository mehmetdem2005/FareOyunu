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

## Mobile v2 correction
The phone reported 17,182,252 triangles for one pine and 3,379,710,272 unreduced world triangles. All scan meshes removed, replaced by original textured 3D branching geometry and alpha-masked foliage, not photogrammetric replicas. Independent near/middle/far meshes, 24/65/160m distances measured conservatively to the sector edge, hysteresis and one active LOD; distant overview uses far geometry. Runtime triangle caps (600k all-near upper bound), <5MB nature GLBs and <450MB assembled project limit. Original mouse and six TerraForge 1K PBR chains preserved. Continuous 120-frame gameplay test added to prior physics/visual tests. CI remains software, not Android FPS evidence. Old unrelated test scenes and caches removed before import; native addon retained. No automatic game resolution reduction.

## Mobile v3: controls and performance
The exact v2 model assets, placement and terrain textures are preserved. Visible floating joystick, explicit jump, separately owned movement/look/jump touch IDs, focus/resize reset and a matching camera yaw basis. CI injects multitouch sequences before movement. Sea patches share one mesh, 32 subdivisions per axis (4m vs 2m spacing), fragment water motion unchanged; lower vertex wave sampling is a deliberate tradeoff. Idle vegetation LOD recalculation is skipped. In-game FPS diagnostics compare baseline, water/nature/shadow/terrain hidden, scale 0.75, and baseline return; all settings restored, no automatic game quality drop. Software CI is not device performance proof.

## Mobile v4 — measured bottleneck isolation
V3 crashed from scene-tree access after a render-thread signal. Scene mutations resume via process_frame; frame callback is deferred. Native mode 3 exact transform reuse + conservative finite-world region culling enabled; no tight bounds assumption. Nine diagnostic cases include mouse and native-off, GPU/CPU/physics timing and primitives, all settings restored. Software diagnostic gate runs separately. Models and terrain PBR untouched. No claim of device FPS gain until physical device measurements.
