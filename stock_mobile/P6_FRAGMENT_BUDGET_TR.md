# P6: tam çözünürlükte PBR piksel maliyeti

P5'in küçük pencere / tam ekran teşhisini ve bağımsız aday kabulünü korur. Üretim ve varsayılan shader değişmez; adaylar yalnız ölçülür, otomatik seçilmez. PBR haritaları, parallax formülü, görüş mesafesi, ölçek, arazi geometrisi ve fizik değiştirilmez.

- p6_math: iki ayrı vektör normu yerine ucuz karelerini karşılaştır, uzakta parallax zaten sıfırken karekök alma. Yakında eski fade ve aydınlatma işlemleri korunur.
- p6_height_r8: yakındaki parallax yüksekliği için tüm mip seviyelerinden aynı 8 bit alpha'yı ayrı R8 dokusuna kopyala. Örnekleme ayarı ve UV aynı; her texel 4 yerine 1 bayt kaynak veri; bu sayı ölçülmüş dış bellek trafiği veya FPS değildir. Ek ~1,33 MiB doku. R8 desteği ya da geçerli kaynak yoksa atlanır.
- p6_surface_filter: yalnız paketli normal/AO/roughness dokusunda trilinear karşılaştırması. Anizotropi değişikliği görüntüyü etkileyebilir; aynı sıkı görüntü eşiğinden geçmeyen seçenek zamanlamaya alınmaz ve üretime uygulanmaz.

K4 ve combined, aynı poz ve çözünürlükte karşılaştırma kontrolleri. Önceki viewport GPU getter değerleri benzersiz GPU karesine bağlanmamıştır; JSON bunu açıkça gösterir. Tam ekranda aynı koşullarda ve ölçek 1,00 ile iki tekrarlı ölçüm; küçük pencereyle çözünürlük/çizim yükü bağı ancak eşleşen pozlarda yorumlanır. 40 FPS yaklaşık 25 ms; 60 FPS en fazla 16,67 ms, kaba örnekle yaklaşık 8,33 ms fark. Kalıcı performans iddiası için Redmi'de ısınmış hareket rotası ve kare kuyruğu ölçümü şart.
