# P7: Tam çözünürlükte doku ve PBR ışığı ayrımı

Godot 4.8 RC1 Mobile, mevcut tek materyalli Terrain3D test sahnesi. Ana dal, varsayılan PBR ve Living Archipelago değişmez. P7, P6'nın kazanç getirmeyen adaylarını tekrar ölçmez. K4 kalite kontrolünden geçince aynı geometri, kamera, çözünürlük ve VSync bağlamında 2×2 matris yürütür:

| Koşul | PBR aydınlatma | Materyal doku yolu |
|---|---|---|
| k4 | Açık | Albedo, paketli yüzey ve gerektiğinde parallax yüksekliği |
| p7_no_tex | Açık | Sabit yüzey değerleri, materyal doku örneklemesi yok |
| p7_unlit | Kapalı | Albedo/parallax korunur; paketli yüzeyden okunan her kanal teşhis rengine katkı yapar |
| p7_both | Kapalı | Sabit yüzey değerleri |

Karşılaştırma iki pozda ve ileri/geri sırada 16 ölçüm grubudur. Doku yolunu kaldırmak parallax işlemlerinin bir bölümünü de kaldırır; sayı saf bant genişliği değildir. Aydınlatma ile doku birbirini etkileyebilir; farklar toplanmaz. Üç teşhis shader'ı zamanlama öncesi ayrı ekran görüntüsü ve doğru binding ile doğrulanır. Bunların farklı görünmesi kasıtlıdır; üretim shader'ı olarak seçilmezler.

Android'de test VSync'i açık ister, ilk 8 sabit kareyi bekler, her ölçümün başını ve sonunu aynı bağlamla karşılaştırır, testten sonra eski ayarları geri yükler. 16,67 ms çevresindeki sonuç, VSync altında yalnızca ekran ritmidir; gerçek kalan bütçeyi vermez. GPU zaman damgaları bağımsız olarak doğrulanmadıkça raporda güvenilir kabul edilmez.

Telefon: ZIP'i aç, yatay tam ekran yap, **Derin GPU Testi**'ne bas ve bitince **JSON Kopyala** ile gönder. Ölçüm otomatik tam ölçek 1,00 kullanır. Kamerayı oynatma veya ekran boyutunu değiştirme. Rapor: Terrain3D_P7_GPU.json.
