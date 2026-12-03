# V5.2 kontrol sözleşmesi
1. Her parmak basıldığı anda bir role sahip olur: hareket, bakış, buton veya yok. Sınırı geçince rol değişmez. Üçüncü parmak aktif rolleri çalamaz. İptal, odak kaybı ve ekran boyutu değişimi tüm ilgili durumları temizler.
2. Analog radyal deadzone .12, kalan aralık yeniden ölçeklenir. Kamera yaw dünya yatayında tek yetkili değişkendir. Joystick tutulurken otomatik yaw yok. Sağ sürükleme yaw/pitch değiştirir; fare yönü yalnız hareketten gelir. Manuel orbit kalıcı, KAMERA düğmesi yeniden takip başlatır. Otomatik takip sadece joystick bırakıldığında .35 s sonra.
3. Kamera yakın mesafe 1.35 m korunur; body up etkisi .55. Eğim normaline göre pitch/roll, yaw bağımsız. Çarpışma anında kol kısalır, açılırken yumuşar.
4. Dikey fizik kapsülü değişmez. Model ayak kemiklerinden 8 destek noktası, 4 gövde koruma noktası. İmzalı düzeltme hem yukarı hem aşağı; havadayken ayak yapıştırması yok. Bu tam ayak IK değildir.
5. CI: tüm scriptler TAB, gerçek Godot 4.8 RC1 parser, bağımsız kontrol testi. Tam ada entegrasyon testleri ayrıca yerelde. Android FPS veya ekran dokunma testi sayılmaz.
