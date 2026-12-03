# Dört adalı fare hayatta kalma dünyası — ana tasarım planı
Tarih: 3 Aralık 2026
Durum: Kullanıcı genel tasarımı beğendi ve saklanmasını istedi. Bu belge tasarım referansıdır; burada anlatılan oyun mekanikleri henüz uygulanmış değildir. Sayısal dağılımlar, yerleşim ve mekanikler aksi belirtilmedikçe tasarım önerisidir.

## 1. Değişmez kapsam ve temel
- FareOyunu, P18 Terrain3D altyapısı, Godot 4.8 RC1 Mobile Renderer. Korunan referans commit: c44b551a5ca0171719d7d668b00730bccff6c0a6 (reference/p18-60fps).
- P18'in 594 dosyası ve orijinal ZIP'i SHA-256 ile doğrulanmıştır. Kullanıcının gerçek Redmi Note 8 Pro / Mali-G76 MC4 ölçümü 59,8556 FPS, 45 saniye, %75 3D render ölçeği; yeni dünyanın performans garantisi değildir.
- Yeni dünya ayrı dalda geliştirilir. P18 referansına dokunulmaz. P18_verified/project.godot doğrulanmış proje köküdür; miras alınan P7 dosyalarıyla karıştırılmaz.
- Kullanıcı istemedikçe aydınlatma, gölge, su veya ek grafik sistemi eklenmez. Mevcut aşamada yalnız terrain geometrisi.
- AI PBR yerine hazır kaliteli dokular (öncelikle Poly Haven) seçilecek; doğal geçişler için uygun materyaller ve PBR kanalları gerektiğinde tutarlı biçimde harmanlanacak. Doku seçimi coğrafya sonrasında.
- Kullanıcı yalnız normal Godot oynanışıyla FPS'yi değerlendirmek istiyor; geliştirici doğrulamaları kullanıcıya yüklenmez. 60 FPS hedefi, düşük güç tüketimi, yakın kalite ve tam fizik önceliklidir.
- Gelecekte çok oyunculu dünya değişikliklerinin saklanmasına zıt mimari kurulmaz. Kamera dışında NPC zemini kaybolmaz; görünürlük fizik yaşam döngüsünden ayrıdır.

## 2. Ölçek ve kara alanı
- Tam dört büyük ada. Toplam kara 4 km² = 4.000.000 m²; deniz ve boğazlar bu alana dahil değil. Toplam dünya dış sınırları ayrıca belirlenecek.
- Ölçek anlatımı: yaklaşık 10 cm gerçek fare = 1 m oyun referansı; çevre boyutları yaklaşık 10 kat. Fareye göre gerçekçi oran, kesin fare model boyutu veya hareket hızı henüz kararlaştırılmadı.
- Örnek oyun boyutları: 15 cm çimen → 1,5 m; 40 cm uzun çimen → 4 m; 25 cm çiçek → 2,5 m; 1 m çalı → 10 m; 30 cm kaya → 3 m; 2 m kaya → 20 m; 3–5 m ağaç → 30–50 m; 20 m çam → 200 m. Dere 8–60 m, nehir 60–180 m genişlik önerisi. Su birikintisi gibi görünmemeli.
- Önerilen kara dağılımı: KB 0,95 km², KD 1,10 km², GB 0,85 km², GD 1,10 km². Toplam 4 km².
- Tepeler 20–200 m, dağlık alanlar 200–400 m; öneri olarak dar boğaz 30–80 m, açık deniz geçişleri 150–600 m. Yalnız bazı ada çiftleri yakın; her ada diğerlerine doğrudan bağlı değil. Dar boğaz karadan geçiş garantisi değildir.

## 3. Dört adanın kimliği
### Kuzeybatı — Medeniyetin kıyısı / ılıman vadi adası
Üç bağlantılı büyük vadi, geniş çayırlar, asimetrik yumuşak tepeler, denize inen kanyon, aşınmış kireç taşı, kapalı havzalar ve korunaklı körfez. Gelecekte çiftlik, tahıl ambarı, köy, tarla ve balıkçı limanı. Yiyecek bol; kedi, köpek, insan ve kapan tehlikesi. İlk yuva ve depolama, tekne rotalarını keşfetme için uygun başlangıç.
### Kuzeydoğu — Taş ve ölüm / kayalık dağ adası
Ana dağ silsilesi, yan sırtlar, derin boğazlar, sarp vadiler, heyelan birikintileri, gizli platolar, mağara girişlerine uygun yüzeyler, dev deniz uçurumları. Gelecekte taş ocakları, terk edilmiş tesis, mağara ve yük limanı. Kıt yiyecek, kartal ve yılan, düşme ve hava koşulları riski; mağaralar güvenli barınak fırsatı, açık alanlar tehlikeli.
### Güneybatı — Suların hâkimiyeti / alüvyon ve sulak alan
Geniş delta, menderesler, terk edilmiş akarsu yatakları, taşkın düzlükleri, bataklık çanakları, kumullar, kıyı setleri, alçak tepeler ve havzalar. Gelecekte sazlık, balıkçı kulübesi ve iskele. Balıkçıl kuşlar, su yılanları, ani su yükselmesi, boğulma. Bazı yollar su çekilince açılır, yükselince kapanır; zamanlama önem kazanır.
### Güneydoğu — Vahşi doğa / çam ormanı adası
Derin dar vadiler, dağ etekleri, kaya duvarları, şelaleye uygun kırılmalar, sarp güney yarımadası, korunaklı iç vadiler. Gelecekte dev çamlar, devrilmiş gövdeler, kökler, orman dereleri ve uzak kereste limanı. Tilki, baykuş, sansar ve bölgeci hayvanlar. İnsanlardan uzak olmak güvenli olmak değildir.

## 4. Coğrafya üretimi
- Makro 100–1000 m: ada şekilleri, dağ silsileleri, havzalar, ana vadiler ve kıyılar.
- Orta 5–100 m: kanyonlar, yamaçlar, sırtlar, erozyon kanalları, doğal teraslar, geçitler.
- Mikro 0,25–5 m: küçük çukurlar, toprak setleri, engebeler ve fare ölçeğinde engeller.
- Kıyı çeşitleri: dik uçurum, kayalık koy, yumuşak kumlu kıyı, nehir ağzı, dar boğaz, yarımada. Her kıyı erişilebilir olmayacak.
- Hidrolik/termal erozyon, su toplama havzaları, drenaj ve sırt hatları, alüvyon birikimi, akarsu terasları, kıyı erozyonu, denizaltı topografyası. Rastgele noise tek başına yeterli değil.
- Keşif: görüşü kesen tepeler, gizli vadiler, dolambaçlı doğal güzergâhlar. Görünmez duvar yerine coğrafi engeller.
- Terrain aşamasında liman körfezleri ve derinlikleri, köy düzlükleri, tarla alanları, mağara giriş bölgeleri, yuva yapılabilir toprak setleri, avcı koridorları, taşkın havzaları, şelale kırılmaları, kereste tesisi düzlüğü ve gizli geçitler ayrılır. Mağara/tünel geometrisi veya mekanikleri bu aşamada uygulanmış sayılmaz.

## 5. Deniz ulaşımı ve limanlar (gelecek)
Deniz ilerleme engelidir; her adadan her adaya doğrudan geçiş yok. Amaç limana ulaşmak ve teknelere sızarak diğer adalara geçmek.
Önerilen bağlantılar: KB tahıl/balıkçı limanı ↔ KD yük limanı; KB ↔ GB balıkçı iskelesi; GB ↔ GD kereste limanı. KB ile KD arasında dar deniz boğazı olabilir. Kesin rotalar coğrafya ile birlikte netleşecek.
- Tekne taşımacılığı ışınlanma değil: limanda insan hareketini gözlemle, çuval/sandık/ağ aralarından ilerle, tekneye gizlice bin, yol boyunca saklan, güvenli karaya çıkış anını bekle.
- Yanlış tekne başka adaya götürebilir. Düzenli ve nadir seferler. Yolculukta yiyecek ve saklanma ihtiyacı.
- Limanlar yalnızca dekor değil, ilerleme mekanizması ve tehlike/ödül alanı.

## 6. Doğal hayatta kalma korkusu ve amaçlar (gelecek)
Ana duygu: dünya fare için yaratılmamıştır; fare besin zincirinin alt sıralarında yaşar. Jumpscare yerine ihtiyaç, kırılganlık, gözlem, belirsizlik ve gerçek risk.
- Gökyüzü tehdidi: baykuş, gündüz yırtıcı kuşları; açık arazide avlanma riski, uzun çimen koridorları.
- İz süren avcılar: tilki ve memeliler ses/koku/görüş ile takip edebilir; yuva bile keşfedilebilir.
- Güvenli görünen boşluklar: kaya arası, kütük veya terk edilmiş yuva başka hayvan barındırabilir.
- Doğa: yağmurla su basan yuva, akıntı, soğuk, açlık, susuzluk, korunaksız kalma.
- İnsan çevresi: tahıl ve diğer yiyecek fırsatı, kediler/köpekler/insan/kapan tehdidi. Kaynak çalmak hayatta kalma riski taşır.
Uzun vadeli amaç döngüsü: hayatta kal (yiyecek, su, barınak) → yuvanı geliştir (tünel, kaçış çıkışı, depo) → avcı bölgelerini ve güvenli yolları öğren → ev/çiftlik/ambarlara sız → liman ve tekne rotalarını keşfet → diğer adalarda yeni güvenli yuvalar ve kaynak ağları oluştur.

## 7. Uygulama sırası — kesin
1. Yalnız terrain geometrisi: dört ada, doğal kıyı, topoğrafya, nehir/dere yatakları, deniz boşlukları ve bölgesel yükleme altyapısı. Bu aşamada henüz su, PBR boyama, asset, liman, tekne, NPC, ışık/gölge yok.
2. Terrain boyama: hazır PBR dokular, doğal materyal geçişleri.
3. Su: deniz, dere, nehir, göl, kıyı ve akıntı sistemleri.
4. Asset dizimi: çimen, çiçek, çalı, ağaç, taş, kök vb. Fare ölçeği.
İleride liman, yerleşim, tekneler, hayvanlar, NPC ve hayatta kalma mekanikleri ayrıca planlanır; mevcut aşamanın kapsamı değildir.

## 8. Performans ve doğrulama
P18 örnek aralığı 0,25 m korunursa 4 km² kara teorik olarak ~64 milyon yükseklik örneği, ~244 MiB ham RF32; deniz, region sınır dolguları, kontrol haritaları, fizik ve diğer bellek maliyetleri hariç. Tüm adalar aynı anda ayrıntılı belleğe alınmamalı. P18 mimarisi temel alınır; bölgesel yükleme, LOD, bellek ve fizik bağımsızlığı ayrıca doğrulanır. Yakın detaylar korunur. 59,86 FPS eski cihaz ölçümü yeni harita için garanti değildir. Kamera hareketinde önceki testte görülen yükseklik basamaklanması tekrar oluşturulmamalı; interpolasyon çözümü ayrı deneydeydi, P18'e dahil olduğu varsayılmaz.
## 9. Açık kararlar
Kesin koordinatlar, ada sınırları, gerçek kara alanı toleransı, deniz dış sınırı, yükseklik profilleri, akarsu rotaları, doğal liman noktaları, bölgesel veri bütçeleri ve kesin tekne sefer ağı. Kullanıcı onayı veya sonraki tasarım kararı olmadan kesinleşmiş gibi sunulmaz.
