# TerraForge Native Terrain3D — Aktif Ana Yol Haritası (TR)

Onay: 27 Kasım 2026, kullanıcı mevcut oynanabilir sürümü beğendi ve bu planın eski planlardan ayrı kaydedilmesini istedi.
Dal: `feat/terraforge-terrain3d-runtime`
Kararlı referans (kullanıcının oynadığı Dört Havza V2): `fdbf49b2b5c1e0133a050e2a5f5592011f1fbf2c`.
Durum: P1.5 native temel gerçek cihazda çalıştı; P1.6.1–7 paket/uygulama hedefleri tamamlandı (7/43); yeni runtime cihaz doğrulaması açık. P1.7.1–4 kaynak/uygulama ve paket hedefleri tamamlandı (11/43). P1.7.5–8 mevcut resident dünya için koşullu ertelendi, tamamlanmış sayılmadı; P1.7.9 paket doğrulandı (12/43). P1.7.10 paket başarılı; P1.8.1 kaynak analizi tamamlandı (14/43). P1.8.2–3 paket doğrulandı (16/43); P1.8.4 fizibilite tamamlandı (17/43), uygulama ertelendi; P1.8.5 paket doğrulandı (18/43). P1.8.6 paket doğrulandı (19/43). P1.8.7 paket doğrulandı (20/43). P1.8.8 paket doğrulandı (21/43); P1.9.1 paket ve temel doğruluk testi tamam (22/43); P1.9.2/3 çekirdek adayları doğruluk CI geçti, entegrasyon açık.
Bu belge bu dalın TEK aktif geliştirme planıdır. Eski `addons/terra_forge/` altındaki özel CPU mesh/worker mimarisi planları tarihsel referanstır; görev sırası, faz numaraları ve başarı ölçütleri buraya taşınmaz. Orijinal dal `feat/terraforge-mobile-addon` korunur.

## Ürün kapsamı — kullanıcı netleştirmesi (27 Kasım 2026, bağlayıcı)
**TerraForge, genel amaçlı terrain oluşturma ve düzenleme aracıdır. Dört Havza yalnızca değiştirilebilir test/önizleme sahnesidir; nihai oyun haritası değildir. Şu an oyun geliştirmiyoruz.** Fare karakteri, joystick, fizik ve dolaşım yalnızca araçtan çıkan arazinin çalışma zamanı doğrulamasına hizmet eder. 4096², 64 bölge, 25 cm, 850 m, 7 LOD ve Dört Havza biyomları referans profilidir; ürünün sabit sınırları veya kullanıcı projelerine zorunlu ayarlar değildir.
- Araç tasarımı farklı heightmap, dünya boyutu, çözünürlük, seed, bölge düzeni ve materyal setlerine uyarlanabilir olmalı; mevcut formatın desteklemediği seçenekler destekleniyor gibi gösterilmez.
- Editör ve runtime önizleme ayrı sorumluluklar; mevcut kararlı runtime korunarak import, oluşturma, şekillendirme, kaydetme/yükleme, geri al/yinele, dışa aktarma ve performanslı önizleme iş akışları planlanır. Bunlar henüz gerçekleştirilmiş özellikler değildir.
- P1.8 performans çalışmaları aracı ve ürettiği araziyi iyileştirmek içindir. P1.9 jeomorfoloji/mikrodetay/biome geçişleri, P2.0 materyal ve boya özellikleri tekrar kullanılabilir araçlar olarak ele alınır; nihai oyun adalarını tasarlama görevi kapsam dışıdır.
- Oyun hikayesi, yapay zeka, canlı simülasyonu, multiplayer ve oyun içeriği kapsam dışı. Obje/bitki yerleştirme yalnız genel arazi editörü özelliği olarak ileride kapsamı netleşirse değerlendirilir.
- Başarı yalnız test sahnesi FPS'i değildir: düzenleme etkileşim gecikmesi, fırça/önizleme akıcılığı, veri doğruluğu, farklı arazi girdileri, güvenli kaydetme ve export da ürün kriteridir. Önceki cihaz ölçümleri test referansı olarak geçerlidir.

## Başlangıç noktası ve kararlar
- Godot 4.7.2, upstream Terrain3D 1.1.0-stable native C++ çekirdeği, GL Compatibility; Vulkan yazılım renderer hareket testinde geçmiş çökme nedeniyle varsayılan değil.
- Dört Havza V2: 4096² Float32, 25 cm aralık, 1023,75 m kare, 64 adet 512×512 örnekli region; 7 clipmap LOD; kamera far 850 m; dört prosedürel 512px renk dokusu; ağaç/su/obje yok. Tüm region'lar başlangıçta resident; streaming henüz yok.
- Redmi Note 8 Pro kullanıcı raporu `TerraForge_1795786773_4172413.json`: 264,59 s, 15.566 kare, yaklaşık 2.128 m, FPS cap 60, yaklaşık 58,94 FPS tüm oturum, normal hareket yaklaşık 60 FPS, iki ciddi donma, ilk fiziksel zemin 6,71 s, 258 örnek zemin kontrolünde 1 başarısız kontrol, 0 düşme. Önceki sohbet analiz değerleri; ham rapor yeniden incelenmeden daha güçlü sonuç çıkarılmasın. Cihaz performans rezervi ve toplam RSS/GPU belleği bilinmiyor.
- Referans paket: https://github.com/mehmetdem2005/FareOyunu/actions/runs/46007864545/artifacts/15201923633
- Native görsel LOD, geomorphing, dinamik fizik korunacak. Eski CPU mesh fabrikası, özel worker/scheduler ve eski runtime geri getirilmeyecek.
- Gerçek cihaz paketi, joystick, FPS ve JSON kayıt korunur. Kullanıcı her küçük değişiklikte telefon testi yapmak istemiyor. Otomatik benchmark push devre dışı; paketleme ile performans doğrulaması ayrı. Başarı ancak ölçümle ilan edilir, CI PASS FPS sayılmaz.
- Her değişiklikte fayda, bedel, risk, geri dönüş ve açık işler yazılır. Bağımsız görevler paralel olabilir; doğrulanmamış deney ana sürüme taşınmaz. Kullanıcı onayı olmadan eski dalı değiştirme.
- Aktif görevler aşağıdaki sıradan izlenir. Her adımın durumunu ilerleme defterinde güncelle.

## P1.6 — Kararlılık ve açılış (7 adım)
- [x] 1.6.1 Çalışan sürümü güvenli GitHub dalında koruma.
- [x] 1.6.2 (paket dönüşümü doğrulandı; gerçek cihaz yüklemesi açık) Heightmap'i önceden native Terrain3D bölgelerine dönüştürme.
- [x] 1.6.3 (paket doğrulandı; cihaz ölçümü açık) Açılıştaki gereksiz veri kopyalarını kaldırma.
- [x] 1.6.4 (paket doğrulandı; cihaz ölçümü açık) İlk shader derlemesi gecikmelerini ölçme ve azaltma.
- [x] 1.6.5 (paket doğrulandı; cihaz davranışı açık) Fiziksel zemin hazır olmadan oyuncu hareketini engelleme.
- [x] 1.6.6 (paket doğrulandı; cihaz teşhisi açık) Ani donmaların kaynağını belirleyen teşhis sistemi.
- [x] 1.6.7 (paket doğrulandı; cihaz maliyeti açık) Düşük maliyetli performans kaydı.
Hedef: ilk fiziksel zemin 6,71 s bazına göre iyileşsin; saniyelik donmaların kök nedeni belirlenip azaltılsın. Mevcut dünya aynı kalsın.

## P1.7 — Profesyonel chunk ve bellek yönetimi (10 adım)
- [x] 1.7.1 Native bölge ekleme/kaldırma kaynak analizi (gerçek cihaz maliyeti açık).
- [x] 1.7.2 (paket doğrulandı; cihaz yüklemesi açık) Dünya bölge indeksi.
- [x] 1.7.3 (paket doğrulandı; cihaz güvenli limitleri ölçülmedi) Cihaz kapasitesine göre bellek bütçesi.
- [x] 1.7.4 (paket doğrulandı; gerçek cihaz thread davranışı açık) Asenkron disk okuma.
- [ ] 1.7.5 Hareket yönüne göre akıllı prefetch — mevcut tam resident dünya için gereksiz; büyük dünya streaming koşullu, uygulanmadı.
- [ ] 1.7.6 Bölge verisi önbelleği — native resident kaynaklar mevcut; ikinci cache reddedildi, büyük dünya koşullu.
- [ ] 1.7.7 Yükleme/boşaltma mesafelerinde histerezis — runtime eviction yok; streaming koşullu.
- [ ] 1.7.8 Kare başına yükleme bütçesi — runtime yükleme kuyruğu yok; streaming koşullu, başlangıç GPU upload ayrı.
- [x] 1.7.9 (paket doğrulandı; cihaz fizik davranışı açık) Fizik bölgelerini koruma: eksiksiz resident set ve mevcut fizik probe doğruluğu.
- [x] 1.7.10 (paket doğrulandı; görsel cihaz doğrulaması açık) Uzak arazinin kesintisiz görünmesini sağlama.
Native 1.1 aktif bölgeleri GPU belleğinde tutuyor. GPU texture array yeniden oluşturma maliyeti ölçülmeden streaming ana sürüme kabul edilmez. Görsel LOD Terrain3D'ye ait kalır; disk önbelleği ile fizik alanı ve görsel alan birbirinden ayrılır. Uzak siluet kaybolması ve fizik boşluğu kabul edilmez; çözüm fizibilitesi açık.

## P1.8 — Profesyonel LOD ve çizim optimizasyonu (8 adım)
- [x] 1.8.1 LOD profillerinin kaynak/topoloji maliyet analizi (cihaz ölçümü açık).
- [x] 1.8.2 (paket doğrulandı; opt-in adaptif cihaz davranışı açık) Cihaz performansına göre adaptif görüş mesafesi.
- [x] 1.8.3 (paket doğrulandı; cihaz görsel doğrulaması açık) LOD geçişlerinde titreşim ve şekil değişimi kontrolü.
- [x] 1.8.4 Horizon culling fizibilitesi (kaynak analizi; uygulama koşullu ertelendi).
- [x] 1.8.5 (paket doğrulandı; uzak doku örnekleme cihaz maliyeti açık) Mesafeye bağlı shader kalitesi.
- [x] 1.8.6 (paket doğrulandı; cihaz ölçek davranışı açık, otomatik düşürme reddedildi) Dinamik render çözünürlüğü.
- [x] 1.8.7 (paket doğrulandı; Android API davranışı açık, otomatik kalite değişimi yok) Isınma ve uzun süreli performans yönetimi.
- [x] 1.8.8 (paket doğrulandı; cihaz davranışı açık) FPS dalgalanmasını önleyen adaptif kalite denetimi.
Mevcut 7 LOD teorik örnek aralıkları 25 cm, 50 cm, 1 m, 2 m, 4 m, 8 m, 16 m. Yakın arazi kalitesi/fizik korunur. Adaptif kararlar kararlı ve histerezisli olmalı.

## P1.9 — Gerçekçi arazi geometrisi (8 adım)
**Entegrasyon kapısı (kullanıcı önceliği):** Orijinal kompakt TerraForge paneli pakette bulunmalı ve etkin olmalı. Legacy araçların davranışı korunarak native backend'e bağlanması ve yeni kernel entegrasyonu tamamlanmadan yeni bağımsız UI/araç geliştirmeye geçilmez. Paket düzeltmesi native bağlantı değildir.
- [x] 1.9.1 (paket ve temel deterministik doğruluk CI geçti; panel/cihaz entegrasyonu açık) Doğal sırt ve vadi şekillendirme.
- [x] 1.9.2 (temel yerel Thermal/Flow paneli Linux CI geçti; tam hidrolik simülasyon ve cihaz doğrulaması açık) Su aşındırması, tortu birikimi ve bağlantılı vadiler.
- [x] 1.9.3–1.9.4 Mikro arazi: native tepe, oyuk, döndürülebilir hendek, krater; CI 46251155543 ve 46252148241 PASS, üretime aktarıldı. Android gecikme doğrulaması açık.
- [ ] 1.9.5–1.9.6 Bölgesel geçişler: ova, dağ, dik kıyı, yumuşak sahil, doğal biyom sınırları.
- [ ] 1.9.7–1.9.8 Genel amaçlı arazi oluşturma: farklı harita boyutları ve biçimlerinde yeniden kullanılabilir üretim/şekillendirme iş akışı; dört ada yalnız isteğe bağlı doğrulama örneği.
Geometri fazı yalnız tekrar kullanılabilir terrain araçları içindir; boya ayrı faz. Test dünyası veya dört ada nihai içerik üretimi değildir.

## P2.0 — Profesyonel materyal ve boyama (10 adım)
- [x] 2.0.1 Gerçek 1K PBR materyalleri. (1K PBR 20 CC0 materials, 40 packed mip chains; Android validation open).
- [x] 2.0.2 Normal ve roughness haritaları. (Actual normal/roughness pixel proof 46304976990; single-step relief retained; Android validation open).
- [x] 2.0.3 Eğim/yükseklik tabanlı boyama. (46367606792 native rule-based brush, explicit height/slope ranges, shared paint undo, preserve manual default; physical Android validation open).
- [x] 2.0.4 Triplanar doku projeksiyonu. (Slope-gated default-off triplanar shader/UI 46310932899; Android validation open).
- [ ] 2.0.5 Height-based texture blending.
- [ ] 2.0.6 Doku tekrarının azaltılması.
- [ ] 2.0.7 Mikro ve makro doku katmanları.
- [x] 2.0.8 Uzakta sadeleştirilmiş materyaller. (46358283561 exact skip 6 pixel pairs and distant relief endpoint; Android GPU timing open).
- [ ] 2.0.9 Mobil doku sıkıştırması.
- [x] 2.0.10 Editörde arazi boyama araçları. (Native solid live paint, undo/redo, exact dirty control layers, persistence 46304877905; Android validation open).
Örnek materyaller: toprak, kaya, çam iğneleri, yosun, çakıl. 1K hedef; gerçek kaynak ve lisans kaydı korunur.

## P3.0 — Koşullu editör genişletmesi
Genel amaçlı bitki/obje yerleştirme aracı ancak kapsamı netleşince değerlendirilir. Oyun içeriği üretimi kapsam dışı.

## P4.0 — Önceki oyun planı (kapsam dışı)
Canlı simülasyonu, multiplayer ve oyun sistemleri entegrasyonu aktif TerraForge yol haritasından çıkarıldı. Terrain proje kaydı, veri bütünlüğü, export ve motor uyumluluğu araç kapsamındadır.

## Hedef ölçütler (gerçekleşmiş sonuç değil)
Redmi Note 8 Pro için normal gezinti 60 FPS, P99 ≤20 ms, 100 ms üzeri oyun içi donma 0, zeminden düşme 0, ilk oynanabilir zemin ≤2 sn, sınırlı ve istikrarlı bellek. FPS cap/VSync, iş yükü, rota, cihaz koşulları ve örneklenen ölçüm türü raporlanır. Normal FPS ile istisnai donmalar ayrı ve birlikte raporlanır.
Toplam P1.6–P2.0: 43 ana adım. P3.0 ve P4.0 bu sayıya dahil değil.

## Zorunlu karar protokolü
Her görev öncesi [ENGINEERING_DECISIONS_TR.md](ENGINEERING_DECISIONS_TR.md) okunur; alternatifler, bedeller ve gerekçe kaydedilir. CI başarı işareti kararın yerine geçmez.

## Kullanıcı önceliği — 27 Kasım 2026
Paket/ZIP boyutu optimizasyon hedefi değildir. En önemli hedef oyun içi takılma ve gecikmelerin azaltılması, istikrarlı kare süreleri ve hızlı açılıştır. Öncelik sırası: fizik ve veri doğruluğunu koru; uzun kareleri/donmaları azalt; sürdürülebilir FPS ve performans rezervi; hızlı açılış ve bölge erişimi; RAM/GPU belleğini cihaz bütçesinde tut. Disk alanı ve indirme boyutu yalnız uygulanabilirlik sınırı olarak değerlendirilir. Daha büyük dosya daha az CPU çözme maliyeti veya daha düşük I/O gecikmesi sağlıyorsa kabul edilebilir; sıkıştırılmamış veri her durumda daha hızlı varsayılmaz, disk okuma maliyeti de hesaba katılır. ZIP dağıtım sıkıştırması ile oyun içi resource sıkıştırması ayrı konulardır. P1.6.3'te native .res sıkıştırılmış/sıkıştırılmamış alternatiflerini, hash ve okuma geçişlerini, resource decode, kopyaları ve GPU aktarımını ayrı değerlendir; gereksiz yeniden oluşturma veya oyun sırasında senkron disk I/O yapma. P1.7'de fizik önceliği, asenkron hazırlık, bütçeli native aktarım ve histerezis; texture array toplu yeniden oluşturma maliyeti özellikle incelenecek. Ortalama FPS tek başına başarı değildir: p95/p99/p99.9, 33/50/100 ms üzeri kare sayısı, en uzun donma, art arda yavaş kareler, başlangıç ve uzun süreli termal davranış izlenir. Mevcut görsel kalite ve Float32 doğruluğu korunur; performans uğruna sessiz kalite kaybı yapılmaz. Yeni benchmark veya paket yalnız politika/istek kapsamında çalıştırılır.

## Yakın alan görsel kalite koruması — 27 Kasım 2026
Kullanıcı şartı: yakın grafik kalitesi bozulmadan akıcı FPS ve düşük gecikme hedeflenir. Fare ölçeğinde oyuncu/kamera çevresi birincil kalite alanıdır. Mevcut referans Dört Havza V2 (stable/native-terrain3d-dort-havza-v2): 25 cm yükseklik örnek aralığı, Float32, mevcut geometrik detay, dört doku, yedi clipmap LOD. Yakın LOD0 örnek aralığı, fizik doğruluğu, doku keskinliği/filtreleme, materyal ve siluet görünümü sırf FPS için düşürülmez; oyuncunun yakınında pop-in, doku bulanıklığı ve şekil değişimi kabul edilmez. İleride daha ayrıntılı mikro geometri ve 1K PBR hedefi korunur. Önce gereksiz CPU/GPU işi, görünmeyen geometri, uzak LOD ve uzak shader maliyeti, tekrarlanan texture fetch, kaynak kopyası, upload ve I/O optimizasyonu; sonra profil bazlı bütçe. Uzak kalite düşüşü de görünür geçiş ve siluet kaybı oluşturmamalı. Global dinamik çözünürlük (P1.8.6) yakın görüntüyü de etkilediğinden otomatik varsayılan değil; opt-in deney olarak değerlendirilir, yakın kalite koruması sağlanamıyorsa reddedilir veya kullanıcıya açık seçenek olarak sunulur. 60 FPS hedefi 16.67 ms toplam kare bütçesidir, gerçek GPU/CPU zamanları ve frame pacing ayrı ölçülür. Yeni materyal/obje özellikleri performans rezervi olmadan zorunlu açılmaz. Karşılaştırmalar aynı kamera, rota, görüş mesafesi, çözünürlük ve kalite ayarlarında yapılır; yakın görünüm referans kareleri ve ölçümleri saklanır. Görsel kalite ve kare süresi birlikte kabul kriteridir; donanım sınırında ikisi aynı anda sağlanamıyorsa bedel açıkça raporlanır, kullanıcıya danışmadan yakın kaliteyi düşürerek başarı ilan edilmez.

Arka plan iş yükü de maliyet sayılır: öncelik gereksiz işi tamamen kaldırmak ve offline hazırlamak; ölçülmemiş worker, agresif prefetch ve sınırsız kuyruk eklenmez.

P1.7.1 kararı: [NATIVE_RESIDENCY_AUDIT_TR.md](NATIVE_RESIDENCY_AUDIT_TR.md). Mevcut dünya resident kalır; naive add/remove streaming reddedildi. P1.7.4–8 gereklilik ve ölçüm koşullu; gereksiz worker/cache/prefetch oluşturma. 8/43.

P1.8.1 kararları: [NATIVE_LOD_COST_AUDIT_TR.md](NATIVE_LOD_COST_AUDIT_TR.md). 16/7/0.25 korunur, native snap gereksiz transform adayını ayrı incele, yürürken mesh rebuild yaptırma.


## P1.9.1–3 — 27 Kasım 2026, paralel doğruluk CI
Package 46026392317 success (64 regions / 16,777,216 exact height samples; native bake 2590 ms, not FPS). Candidate 84a7ed8fb2bf281c0095c0535dfdd8b6bd6dc21c correctness run 46026922437: ridge, flow, micro all passed (3/3). Promote inactive reusable kernels only to active development branch; no editor or runtime call sites changed, no performance/default-quality promotion. P1.9.1 package + basic deterministic test complete (22/43); P1.9.2/3 kernel-only partial, UI/cancel/undo/region integration and device latency open. Existing user panel Terrain toggle, Brush switch, collapsible tool controls, quality, save/undo must survive integration. Next: bounded interactive integration and regional micro details; preserve stable runtime and legacy branch. Details: [P1_9_FLOW_MICRO_CANDIDATE_TR.md](P1_9_FLOW_MICRO_CANDIDATE_TR.md).


## Kullanıcı düzeltmesi — sadece native backend, eski panel görünümü
9ba31d1 legacy addon packaging kararı geçersiz. Paket yalnız upstream native extension ve yeni addons/terraforge_native içerir; eski motor/eklenti dahil edilmez. Orijinal panel düzeni/toolbar kodu uyarlanır, backend native RF region. İlk aday: +New 1×512 region .25m, 7 LOD/mesh16, mevcut world shader/mips, Raise/Lower/Smooth/Flatten, bounded sparse stroke undo/redo (8), native partial height layer update; save unique RF region snapshot readback, scene separately. No duplicate legacy mesh worker. Per-dab calc_height_range and upload can be costly; no measured editor latency or Android validation. Existing advanced tools, layers, profile selection disabled explicitly until migrated; no claim full parity. Native region boundary/multi-region, robust save and source migration remain open. Previous runtime code/fixture unchanged. 22/43; integration gate priority.


## Native panel integration 2 — multi-region basics
CI 46031210136 package/editor import passed artifact 15215080064; no actual interactive device proof. New candidate removes one-region limit, 1/4/16 region creation via small +New confirmation (64 region read/edit cap, no 64-region default allocation). One native region array rebuild at creation. Basic brush global integer coordinates, floor region mapping including negative coords, no duplicated seam vertex. Smooth computes all changes before writes; neighboring region samples, native get_control_hole skip, no missing flat data. Per-dab source refs only, no persistent height copy. Conservative height bounds grow by changed values instead of full region scan, update_maps(TYPE_HEIGHT,false,false) once per dab, only touched layers marked edited; exact height range recalculated on manual save. Native snap invalidates collision target, not custom physics; runtime collision behavior needs device validation. Sparse history 8 strokes / 131072 distinct stroke samples across history, 65536 stroke, 16384 dab bounding cells; GDScript dictionary cost not measured. Large brush still restricted, no claim frame budget guarantee. Multi-region snapshot unique directory, ResourceSaver without native region path takeover, RF/control/color byte readback before directory switch; synchronous native reload and Android enumeration risk remain, verified files retained if reload fails. Advanced tools/layers not migrated. P1.6–8 runtime/shader unchanged; 22/43, integration gate. Next advanced path/stamp/thermal tools with bounded native edit transactions. No benchmark.


## Native edit input repair + streaming requirements (user 27 Nov 2026)
User reports finger sculpt not working after native panel migration. Screenshot Brush OFF but user reports no action; direct code inspection: plugin only _handles selected workspace and lacked set_input_event_forwarding_always_enabled. Candidate enables documented always-forward method; guards active native scene and Brush ON, auto-find only unique workspace on lost selection, hides popup on Brush ON, handles first touch index and mouse-emulation duplicate suppression, counts actual input/hit/edited samples, shows reason in Check/popup. No new picking loop/worker, native CPU intersection retained, no claim exact device root cause until touch verification. Package 46034200604 passed (artifact 15216575410); candidate pending. User also explicitly wants configurable editor view distance, distance-based region IO, memory-budget eviction, pin edited/near regions. Plan: view distance independent of native LOD, explicit editor camera setting first; true native residency separate, do not use destructive remove/save, preserve unsaved changes/history/collision and never synthesize missing data. Resident region policy unchanged pending safe native implementation. Legacy engine not restored. 22/43; edit usability gate before advanced tools.

## Native editör görüş kapsamı — aday (27 Kasım 2026)
Previous 4031eb1 CI 46040268915 package + actual native brush smoke passed, artifact 15219473636; 46040268834 isolated kernel 3/3 passed. Android touch not proven. User asked configurable editor view range and later streaming/eviction/pinning. Godot 4.7.2 source editor/scene/3d/node_3d_editor_plugin.cpp sets camera projection with get_zfar from editor state; repeatedly forcing Camera3D.far would fight editor. Reuse original Quality row as View: explicit native 5/6/7 LOD profiles. Nominal clipmap half-width formula (2*mesh_size+2)*spacing*2^(levels-1); current mesh16/.25 gives 136/272/544m. These are square coverage approximations, not guaranteed view distance; frustum, world bounds and snapping apply. Near LOD0 spacing and mesh size unchanged, no height/texture/data/collision settings altered. Native mesh_lods setter rebuilds clipmap once per explicit action; may stall on change; no automatic per-frame switching. User selection is undoable through Godot editor history and changes scene property (saved scene runtime LOD also affected); not temporary editor-only camera setting. Default new terrain 7 remains, existing custom levels untouched until selection. Brush is finished/disabled when changing profile. Runtime fixture unchanged. No claim FPS gain or RAM release: native all regions still resident. Future real distance-based region streaming requires safe fixed slots/native rebuild cost decision, clean/dirty/history pins, verified source, byte budget; no destructive eviction. 22/43 plus integration gate. Package pending; no new benchmark.

## Editor streaming S1 — isolated policy, no promotion
46043674834 Linux actual editor brush PASS changed=3205 height=3.0, artifact 15220518777; Android touch pending. Implement inactive experiments/native_residency/residency_policy.gd metadata-only candidate selection, rectangle distance, near/dirty/history/physics pins, hysteresis, caller-supplied byte/slot/staging budgets, fail closed unverified sources, one proposed action per call. No IO, no deletion, no native call, no worker, no package or active runtime changes. S2 verified sources/dirty identity; S3 native fixed slot transactional layer replacement; S4 opt-in integration after device validation. Detailed plan NATIVE_EDITOR_STREAMING_PLAN_TR.md. No CI/benchmarks triggered. 22/43 unchanged.

## Ana plana dönüş — P1.9.1 panel entegrasyonu adayı
Aktif kullanıcı geliştirme dalı fix/terraforge-rf-mobile-packed (eski native dalı atası, 5 ileri/0 geri ec0a525). Son paket 46057341699/15228165400, 16 bölge kayıt/reopen başarılı. P1.7.5–8 S1/S2 ve S3.1 ayrı deney experiment/terraforge-native-slot-swap, CI46060117071 son kontrolde aktif; production promotion yok, 4 görev açık. P1.9.1 Ridge/Valley: native_landform.gd eski max-nearest-segment influence, asimetrik sırt/vadi profili, world noise, .42 amplitude mantığı native RF global grid'e port; legacy backend yok. 128 point/256m/600k visit/131072 cell bounded, reject before write, no partial planned result; one synchronous release transaction, same native partial upload and undo. Popup, tool switch, scene switch, multitouch cancel path; release commits, missed ray cancels. Size/Power captured at start; path no live preview, no per-frame worker. Large release may stall; no measured Android latency. Actual editor package gate extends prior 16-region save/reopen with signed cross-region corridor and undo. 22/43 unchanged until integration verified; P1.9.2/3 kernels remain partial; next Weather/erosion and Stamp. Preserve packed shader/native, save, large basic brushes. Do not reset phases or count CI as FPS.

## P1.9.2 — Weather Thermal + Flow native integration candidate
CI46060711674 5/5 PASS, Ridge/Valley signed cross-region + undo, 16 region save/reopen, artifact15228298862. P1.7 S3.1 isolated native compile CI46060117071 PASS, no functional proof/promotion; pause streaming. P1.9.1 panel integration Linux verified, Android interaction remains open. 22/43 (P1.9.1 counted previously). Enable Weather index8 with contextual Thermal/Flow mode; tap and release one area action, no per-motion work. New native_weather.gd bounded packed buffers, 3 simultaneous 4-neighbor thermal talus passes, D8 closed-mask topological routing single-pass cut/deposit with corner blocking and strict downhill, no water solver. Current RF world coordinates and hole-aware source, tapered perimeter, missing/holes excluded, mass balance before RF rounding, reject whole result on excessive relief (closed basin deposition), one existing native partial edit/undo action. No old backend or whole world duplication. Synchronous release work and up to 85k footprint, no frame-time guarantee, device latency unknown. CI gates both modes on 16-region real editor seam peak, nonzero moved material, RF rounding error and undo. P1.9.2 not complete until verified; full hydraulic solver/depression routing remain open. P1.9.3–4 Stamp/micro next. No new benchmark. Previous native package remains available.

## P1.9.2 Linux doğrulaması ve Türkçe panel
46062182559 5/5 PASS; Thermal 69 değişen örnek, taşınan yükseklik toplamı 2.94548917, RF kütle hata -3.6135e-7; Flow 65 örnek, 3.716866, hata 1.4305e-6; undo ve 16-region reopen PASS; artifact15230080415. P1.9.2 temel kapalı alanlı native aşındırma aracının entegrasyon hedefi tamamlandı (23/43 teknik hedef; tam hidrolik solver/Android davranış açık). Kullanıcı panel Türkçe istedi. Türkçe düğme/araç/ayar isimleri, araç açıklamaları, kullanıcı durum mesajları; backend ham status ve tool ID korunur, Rampa/Damga disabled. Weather mode ID 0/1 unchanged. Popup ölçüleri değişmedi, Android dar ekranda metin sığması doğrulanmadı. CI only UI correctness and existing package gates, no benchmark. Next P1.9.3–4 micro/Stamp, then Ramp/remaining tool parity. S3.1 streaming isolated compile passed, no production merge.

## P1.9 quality incident — Smooth ineffective and tools stall (user report)
Base e81d532 Turkish mobile tool hints; P1.9.2 prior CI46062182559 PASS, 23/43 technical. User reports weak Smooth, other tools low quality and stalls. Existing four-neighbor .25m mean independent of brush radius; native call per sample and GDScript per-sample readback/upload bottleneck candidates (not device profiled). Add native_patch/brush_batch.py applied after pack_rf.py: bounded C++ plan basic 0..3, integer global grid, Smooth summed-area normalized neighborhood radius .35*brush radius (box filter, no detail cutoff beyond explicit edit), stronger blend power/6, no invalid/hole samples or writes; 180k halo table bound. C++ write batch validates all values before write, readback + rollback on mismatch, sparse actual results, changed layer upload and native snap preserved. Undo uses earliest values; no old worker, RF storage, collision/LOD unchanged. Native batch API required matching binaries. Ridge/Valley smooth broader shoulders + bounded 65k world-noise cache, Flow/Thermal global delta scaling rather than rejection on concentrated sediment (mass preserved subject RF rounding). All advanced calculation still synchronous GDScript; full layer upload and raycast may remain bottlenecks. No measured Android performance improvement; no 'all tools perfect' claim. CI gate visible broad-hill smooth delta >.25m, 24m brush halo >=8m, lower/flatten undo, prior ridge/weather and save/reopen. P1.9.3–4 paused until quality gate. P1.7 experimental branch not merged. No benchmark loop; limited function timings reported.

## 30 Kasım 2026 — güncel sayım
29/43 implementation/package goals, 14 open including 4 conditional streaming. Production Godot 4.8 RC1 Mobile Vulkan only supersedes historical Compatibility notes. Triplanar UI 46310932899 PASS, flat pixel delta0, slope .0122679859. Detile 46310999178 PASS effect .00356269765 but weak repeat metric .000549981; no promotion yet. Micro/macro 46311760139 fails near threshold .001 (actual .000259459), macro .00798061, far0. Height blending pixel PASS but intermittent engine mip error remains. Current device FPS unknown. Solid painting complete for bounded first release; soft blending UI, automatic slope/elevation and large strokes separate open work. Historical 43-step plan not expanded silently.

## 30 Kasım — P2.0.8 release candidate
30/43 implementation/package goals; 13 open including 4 conditional streaming. 46358283561 5/5 PASS, 6 full-image pairs exact including procedural path, far relief full fade exact against no-relief reference. Prior production 46358190823 PASS. Enable exact skip and subpixel distant relief fade by default in next production candidate; near relief unaffected, no geometry changes. Theoretical 6→2 reads in relevant default procedural/PBR subpath, not total shader reads or FPS. Dirty history 1835→873us across uncontrolled runs; no causal performance conclusion. Prior package 15350046034 retained until production retest; engine mip intermittent not closed. User can continue with previous verified package. 

## 30 Kasım — P2.0.3 rule paint release
31/43 implementation/package goals, 12 open including 4 conditional streaming. 46367606792 5/5 PASS, actual native planner and live pump release/undo rule snapshot; no mip error in package log. Single rule UI per stroke, up to 4m and 4096 cells, shared material history. Multi-rule planner exists but not exposed as a whole-world bake. Previous production 46362880823 5/5 PASS. Dirty history 885 vs1188us uncontrolled CI samples, no performance regression or gain inferred. No real Android FPS. Promote verified candidate, production retest required.
