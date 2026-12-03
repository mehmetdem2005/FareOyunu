# P16.2 — P18 tabanlı benchmark v3 (3 Aralık 2026)

P18 haritası, shader, dokular, Terrain3D native kütüphaneleri, fizik ve LOD ayarları değiştirilmedi. Bu çalışma yalnızca rota benchmark'ı ve UI durum metnidir. DERİN GPU TESTİ önceki haliyle korunur.

## Cihaz kanıtı (v2)
- 18 koşu, 5400 kare. İlk dört tur yaklaşık 39 FPS; son tur tüm modlarda yaklaşık 25 FPS. 32 ışın koşusunda 79.944 ms tepe. GPU örneği yok. Sıcaklık/frekans ölçümü yok; termal kısıt olası ama doğrulanmadı.
- Kapalı 27.8874 ms, 32 28.1628 ms, 64 27.7845 ms; iki aday da inconclusive. 12/12 görsel kontrol. Cihazda FPS artışı kanıtlanmadı.

## v3
- Altı sıralama korunur. Her mod 150 sabit uzamsal örnek; 1.5 saniye sabit ısınma + 60 kare rota ısınması. Kısaltma, uzun testin kendi kendini ısıtma riskini azaltmak için deneysel tercihtir; yeni sonuçlar v2 ile doğrudan eşdeğer değildir.
- Her turun öncesi/sonrası aynı 60 karelik kapalı referans. İlk referans, tur başı ve tur sonu arasındaki farklardan herhangi biri %5'i aşarsa cihaz testi durur; ham veriler korunur, release onayı yok. Bu eşik deneysel, fiziksel sıcaklık ölçümü değildir. Quick/CI modu bu sapmada durmaz; gerçek cihaz kanıtı değildir.
- Ana ölçüm GPU zamanlama yakalama ve CPU/GPU/fizik/üçgen sayaç okumaları olmadan yapılır. 18 koşu bitip referanslar kararlıysa ayrı 60 karelik ABBA sayaç yükü deneyi (kapalı modda) ve 32/64 sayaç teşhisi yapılır. ABBA farkı gözlemseldir, nedensellik kanıtı değildir.
- Android sysfs sıcaklık ve CPU/GPU frekans verileri erişilebildiği ölçüde kayıt edilir. Sıcaklık ve GPU frekansının ham değerleri cihaz özelinde yorumlanmalıdır. Erişim yoksa boş, doğrulanmış kabul edilmez; root veya ek izin istenmez. CPU/GPU zaman damgası güncelliği henüz doğrulanmadı. Fizik monitör örnekleri bağımsız kabul edilmez.
- FPS limiti, VSync ve render ayarları korunur. Otomatik release ve performans adayı onayı kapalı. `observed_comparison_eligible` yalnızca tam, kararlı, yazılımsal olmayan ölçümü ifade eder; uncapped headroom kanıtı değildir.
- Yeni test butonu: Gelişmiş ayarlar > Örtülme A/B · stabilite kontrollü. Sapma olursa cihazı soğutun, yeniden çalıştırın. Otomatik soğutma ya da sınırsız yeniden deneme yok. JSON adı geriye uyum için aynı, şema v3.

## Doğrulama
- GitHub Actions #47083086113: motor ortamı SUCCESS. Artifact'teki motor SHA-256 doğrulandı ve yerel ortamda çalıştırıldı: 4.8.rc1.official.7c97c2977.
- Route unit 16/16, cost 10/10, fragment 8/8, pacing 10/10, quality 7/7. Ana sahne scripti ve CLI rota scripti check-only exit 0. Eski testteki typed Array atama hatası giderildi.
- Yerel Vulkan ICD yok: grafiksel rota, gerçek Mali GPU süreleri, Android sysfs erişimi ve yeni FPS ölçülmedi. P16.2 gerçek cihaz testi bekliyor. CI motor ortamı projenin tamamının testi değildir.

## Düzeltme P16.3
Android sysfs erişimi kaldırıldı; tüm sensörler doğrulanmamış olarak raporlanır. Demo başlangıcında örtülme kapalıdır; isteğe bağlı A/B veya düğme ile açılabilir. Derin GPU testi orijinal P18 kısa akışına geri döndü. Önceki doğrulamalar tarihsel kayıttır. FPS kazancı henüz ölçülmedi.
