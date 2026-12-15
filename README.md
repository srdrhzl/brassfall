# Brassfall v23.1 · Ejder Nefesi ve Ultra grafikler

Ejder Nefesi her atışta tek bir noktada açılır. Altın, beyaz ve kızıl kıvılcımlar dağılıp düşerken söner. Aynı atışın parçaları ortak bir görsel efekt kullanır.

**Ayarlar → Ultra** profilinde 4× MSAA, daha ayrıntılı uzak modeller ve iki haritada da yüzey netliği etkin. Yitik Muhafız ve Ayaz Surları'nda taş kabartıları, çatlaklar, yosun ve kar geçişleri mevcut dokularla yeniden işlendi.

Yeni profiller ve eski Dengeli ayarı Ultra ile başlar. Eski Performans seçimi korunur. Bu sürümde kaydettiğiniz grafik seçimi sonraki açılışlarda geçerlidir.

## Brassfall v23.0 · Zombi ödülleri ve Ejder Nefesi

Güçlendirmeler yalnızca ekranda görünen ve ulaşılabilen bir zombinin öldüğü yerde belirebilir. Dalga başında 3–6 saniye, düşüşler arasında 9–15 saniyelik rastgele bir bekleme vardır. Süre dolunca ilk uygun ölümde şans %24 olur. Her başarısız deneme şansı 7,5 puan artırır. Altıncı uygun ölüm ödülü garantiler. Ödülü almak için sekiz saniye içinde üzerinden geç.

Hayatta kalmada sekiz güçlendirme karışık sırayla çıkar. Hepsi görülmeden aynı tür tekrar düşmez. Yeni dalga sırayı sıfırlamaz. Şifa Dalgası sekiz saniyede en fazla 40 can verir. Çifte Puan 12 saniye boyunca zombi puanlarını ikiye katlar. Yetenek Kartı bir ek seçim kazandırır. **Q** veya oyun kolunda **Select** ile istediğin zaman seçebilirsin. Hikâye modunda kart düşmez.

20 yetenek ilk yedi seçimde görünür. Aynı oturumda tekrar başladığında ilk elde bir önceki açılışın kartları çıkmaz. Ejder Nefesi hareketli alev ve kıvılcımlar kullanır. Normal atışların görüntüsü korunur.

Ödül ve alev testlerini boş bir test profiliyle çalıştırın.

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/tur19/rewards23.gd
godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://tests/tur19/dragon23.gd
```

## Brassfall v22.1 · Yitik Muhafız ve Ayaz Surları

Harita seçiminde yalnızca Yitik Muhafız ve Ayaz Surları bulunur. Yeni oyuncular ve kaldırılan bir haritayı seçmiş oyuncular Yitik Muhafız ile başlar. Geçerli harita ve dalga tercihleri korunur. Hikâye bölümleri kendi sahne düzenlerini kullanır.

Harita seçimini boş bir test profiliyle kontrol etmek için `godot --headless --audio-driver Dummy --path . --script res://tests/tur19/map_selection.gd` çalıştırın. Windows paketindeki iki haritayı doğrulamak için `python tools/check_maps21.py build/Brassfall.exe build/checks all` kullanın.

[v22 sahne düzenlemeleri, geometri kontrolleri ve Windows karşılaştırma testleri](reviews/V22.md)

[Yeni harita, Ayaz Surları, görsel değişiklikler ve test sonuçları](reviews/V21.md)


Godot 4.7.2 için 3D hayatta kalma ve hikâye oyunu. Giriş sahnesi `game/main.tscn`.

[Tur 18 sürüm notları, performans ölçümleri ve doğrulama adımları](reviews/TUR18.md)

Dengeli profil varsayılan olarak açık. Ayarlar ekranından Performans veya Sinematik profilini seçebilir, özel olayları ve isteğe bağlı sürü davranışlarını değiştirebilirsiniz.

## Geliştirici kurulumu

Varlıkları kullanma hakkınız olan v16 Windows sürümü, Python 3.9+ ve FFmpeg ile proje kökünde çalıştırın. Araç, özel varlıkların SHA-256 özetlerini denetler ve v16 paketindeki içe aktarılmış zemin, karakter ve bölüm görsellerinden düzenlenebilir resimler oluşturur. JPEG görseller yeniden kodlanır. Ticari varlıklar kaynak deposunda dağıtılmıyor.

```powershell
python tools/restore_assets.py C:\Games\Brassfall_v16.exe
python tools/install_blood.py C:\Games\Vefects_Free_Blood_VFX_Godot_v1.0.3.zip
godot --headless --path . --import
godot --path .
```

Godot 4.7.2 Windows dışa aktarma şablonlarını kurduktan sonra aşağıdaki standart komutla kaynaklardan tek dosyalı Windows sürümü üretilebilir.

```powershell
mkdir build -Force
godot --headless --path . --export-release "Windows Desktop" build/Brassfall.exe
```

## Doğrulama

Varlıklardan bağımsız kurallar için `godot --headless --path . --script tests/rules.gd` çalıştırın. Tam entegrasyon testi yerel varlıkları, grafik aygıtını ve yazılabilir bir test çıktı dizinini gerektirir. Testi ayrı kullanıcı verileriyle çalıştırın.

```powershell
$env:APPDATA = (New-Item -ItemType Directory -Force "$env:TEMP/BrassfallTestData").FullName
$env:BRASSFALL_TEST_OUTPUT = (Resolve-Path .).Path
godot --path . res://tests/verify.tscn --audio-driver Dummy
godot --path . res://tests/crowd.tscn --audio-driver Dummy
godot --path . res://tests/wrist.tscn --audio-driver Dummy
```

Survival'da dalga başına zombi sayısı korunur. 72 düşman hayattaysa bekleyenler yer açıldığında sahneye girer. Çok dolu zemin hücrelerinde eski izler sırayla yenilenir. Pompalı ilk 15 karede tam hasar verir. Oyunda SPAS-12 ve AK-47 kullanılabilir. Tarihsel LAN ve tarayıcı prototipleri Windows sürümünün dışındadır.
