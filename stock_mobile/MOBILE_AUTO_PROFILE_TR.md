# Terrain3D: Yeni dünyalarda otomatik mobil profil (deney)

Bu ayrı paket, Mobile Renderer kullanan projelerde yeni Terrain3D sahnelerini hedefler. Boş bir Terrain3D seçilince gereksiz tekrar dönüşümlerini engelleyen native mod 1 atanır. Araçlar → Terrain3D: Arazi boyutu ile yeni sonlu dünya oluşturulunca, bölüm haritasına göre güvenli eleme de eklenir (mod 3). Profil sahne ile kaydolur; oyun açılışında düğme gerekmez. Native runtime, FLAT/NOISE arka planında veya tessellation açıkken eleme bölümünü devre dışı bırakır. Linux x86_64 ve Android arm64 için paketteki patched kütüphane gerekir; resmi veya değiştirilmemiş kütüphane metadata'yı dikkate almaz.

Mevcut dolu dünyalar otomatik değiştirilmez. Bilinçli native mod değişikliği korunur. Collision, mesh detay aralığı, PBR/shader kalitesi ve ekran çözünürlüğü bu profil tarafından düşürülmez. Hazırlanmış, doğrulanmış yükseklik sınırı gerektiren mod 7, tek materyalli K4/P6 shader'ları, P7 teşhis modları ve Ada V7 gölge ağı her dünyaya otomatik uygulanmaz. Gölge ağı dünya verisinden türetilmeli; güncel olmayan üretim yeni yamaca uygulanmamalıdır. Bu dal bunun altyapısını teslim ettiğini iddia etmez.

CI: yeni dünya oluşturma, sahnede profil kaydı, mevcut dünya korunması, Vulkan'da mod 3→1→3 runtime geçişi. CI telefon FPS iddiası değildir.
