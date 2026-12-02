# P4: Redmi'de iş süresi ve ekran ritmini ayırma

Bu dal shader, PBR kalitesi, geometri ve normal oyun ayarlarını değiştirmez. Derin testte her ölçüm grubunun başında/sonunda motorun bildirdiği V-Sync, FPS sınırı ve ekran yenileme hızı kaydedilir. Test sonunda önceki ayarlar geri yüklenir. Veri eksikse GPU süresi uydurulmaz.

- `gpu_timestamp_and_presentation`: tam GPU zaman damgası var. Ölçülen değer tüm viewport GPU süresidir; sadece terrain veya toplam kare iş yükü değildir.
- `presentation_only`: zaman damgası eksik ve FPS sınırı/V-Sync kapalı görünmüyor. 16,67 ms civarındaki kare aralığı tek başına kalan performans payını söylemez.
- `uncapped_requested_and_reported`: motor kendi sınırlarını kapalı bildiriyor; Android birleştiricisinin bekletmediğine dair garanti değil.
- `invalid`: ayarlar ölçüm içinde değişti veya örnek yok.

Redmi'de yatay **tam ekran**, aynı parlaklık ve güç ayarları, 3D ölçek 1,00 ile **Derin GPU Testi** çalıştır; kamera otomatik. Uygulama boyutu değişirse yeniden dene. JSON: `Terrain3D_P4_GPU.json`. Düşük 3D ölçek denemeleri yalnızca piksel maliyetini ayırmak içindir, üretim ayarı değildir. Gerçek 60 FPS kararı ayrıca eşleşen hareket rotasında ve ısındıktan sonra verilir.
