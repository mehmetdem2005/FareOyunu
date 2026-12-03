# V3 — Oynanış odaklı dört ada
2026-12-03. P18 referansı korunmuştur. Bu belge yerel üretilen V3 tasarımının ölçümlerini kaydeder; V3 tam proje verisi henüz GitHub'a aktarılmamıştır.

## Tasarım kararı
Level Design skill: önce hedefler, güvenli dinlenme, gerilim ve alternatif rotalar; sonra geometry. Gamedev Procedural Gen: sabit seed, plain data, connectivity. Godot Procedural Generation: çevrimdışı üretim. Scenario Godot 3D World: hizalı Terrain3D bölgeleri ve binary .res. Scenario Godot Expert: gerçek motor açılış ve veri roundtrip. Upstream project installers kullanılmadı; P18'in Mobile renderer ve terrain-only kapsamı korundu.

## Dört ada ve amaç
- KB, 950000 m², 115 m zirve: balıkçı kıyısı → köy → çiftlik → yuva → kuzey vadisi → yük limanı. Gelecekte yiyecek/insan/kedi tehdidi.
- KD, 1100000 m², 175 m zirve: liman → kıyı düzlüğü → vadi → plato → taş ocağına ayrılan alan → gözetleme sırtı → liman. Dağlar doğuya toplandı. V2 medyan eğim 42.93°, V3 12.70°. %74.74 eğim <=25°, %68.24 kara 1 m yükseklik ve <=25° koşulunda en büyük bağlı alanda. 
- GB, 850000 m², 50 m zirve: kuzey iskele → kuru yuva → taşkın ovası → delta → güney kıyı seti → balıkçı. Gelecekte taşkın ve akıntı tehdidi.
- GD, 1100000 m², 125 m zirve: kereste limanı → orman vadisi → yuva → güney vadi → şelale için ayrılan bölge → orman geçidi → vadi. Gelecekte yırtıcı tehdidi.
- Tekne ağı önerisi KB↔KD, KB↔GB, GB↔GD. En kısa deniz açıklıkları sırasıyla 49, 567.9, 412.8 m. KD-GD 438 m olmasına rağmen doğrudan sefer önerilmiyor. Su ve limanlar uygulanmadı; yalnız yer rezervasyonları.

## Doğrulanan yerel sonuçlar
- 4 ayrı kara bileşeni; tam 4000000 m² 1 m grid hücresi hesabıyla; dış grid 3584×3584 m. RF32, 49 adet 512×512 region, 8 LOD inceleme için.
- 24 amaç noktası; 22 amaç bağlantısı 1 m gridde, 4 komşu, <=25° eğim ve >=1 m yükseklik koşuluyla bulundu. Bu gerçek kontrolcü, fizik ya da cihaz testi değil.
- Godot 4.8 RC1: 49/49 region yükseklik baytları kaydetme/yeniden açma sonrası birebir.
- Yerel ZIP: Dort_Adali_Dunya_P18_Terrain_V3.zip, 164650377 bytes, SHA256 76b2a0aaae0b5dab865c17d12885e3bb9ae12db6faff5654dce855568c8c4f1b. 616 P18 ZIP girdisi değişmedi; project.godot yeni inceleme sahnesini açıyor; 59 yeni girdi.
- Dort_Adali_Dunya.tscn, 5 kuşbakışı kamera. Fizik inceleme sahnesinde kapalı. 25 cm detay ve runtime streaming henüz yok; tam erozyon/hidroloji simülasyonu yapılmadı. Android görsel/FPS doğrulanmadı. Aydınlatma, gölge, su, PBR boyama, NPC, asset eklenmedi.
