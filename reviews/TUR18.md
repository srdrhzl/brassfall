# Brassfall · Tur 18 / v19.0

Temel sürüm Tur 17b, `cca5bd8321b77e1de75bcaaedcc375c48fd0721e`. Çalışma, bu sürümdeki 13 bulguyu, takılmaları ve görsel iyileştirmeleri kapsıyor. Kurulumda yerel lisanslı varlıklar gerekiyor.

## Öncelik sırası ve nasıl denenir

Akıcılık ve oynanış hataları ilk sırada. Görsel ve işitsel yenilikler aşağıdaki sırayla değerlendirilebilir.

| Sıra | Özellik | Oyunda nerede görülür |
|---|---|---|
| 1 | Işık, renk ve zemin | Yağmurlu Banliyö’de ıslak asfalt, su halkaları ve sokak lambaları. Haritaya özel tonlar ve karakterlerin altında yumuşak temas gölgeleri. |
| 2 | İkinci Nabız | Hayatta kalmada 10, 20 ve 30. dalga sonunda yakındaki uygun bedenlerden en fazla 3, 4 ve 5 tanesi iki kalp vuruşuyla yeniden kalkar. Uygun beden yoksa dalga beklemez. |
| 3 | Elektrik kesintisi | Yağmurlu Banliyö’de 3’ün katı olan dalgalarda 12. saniyeden itibaren 11 saniye. Açmak için jeneratöre 1,8 birim yaklaş ve etkileşim tuşunu kullan. Varsayılan F veya kumandada A. Erişilebilir bir yer yoksa olay atlanır. |
| 4 | Son düşman kamerası | Her üç dalgada bir son yakın hedefte 1,6 saniyelik çekim. Tuşla veya tıklayarak geçilir. Bekleyen hayvan grubu ve İkinci Nabız önceliklidir. |
| 5 | Hareketli çevre | Rüzgârla savrulan yaprak, toz, kar ve köz. Konteyner Limanı’nda geçen uçak gölgesi. Fiziksel yıkım bu sürümde yok. |
| 6 | İntikam | İsteğe bağlı. Doğrudan öldürücü darbeyi vuran enfekte, sonraki etkin koşuda %25 ek canla normal bir doğuşun yerini alır. Kazanılabilen son kartı veya 250 puanı geri verir. |
| 7 | Hayalet | İsteğe bağlı. Mermi zamanı bittiğinde kullanılmamış Son Nefes varsa 5 saniye içinde H tuşu, o dalgadaki hakkı harcayarak son 8 saniyeye kadar oyuncu rotasını tekrar oynatır. |
| 8 | Sürü taktikleri | İsteğe bağlı. Grubun bir bölümü yandan yaklaşır. Devler önlerindeki enfekteleri iterek geçer. |
| 9 | Müzik | Var olan müziğin vuruşlarına uyan sentetik ritim ve dalga geçişleri. Gerçek davul kaydı kullanılmadı. |

**Ayarlar** ekranında Dengeli varsayılan profildir. Performans, dinamik güneş gölgelerini, renk filtresini ve hava geçişlerini kapatır. Sinematik, 2× MSAA ve ek ayrıntı filtresini açar. Son üç isteğe bağlı oyun kuralı başlangıçta kapalıdır. Kamera, kesinti, İkinci Nabız, hava geçişleri ve ritim ayrı ayrı kapatılabilir.

## Ölçüm

Windows, Godot 4.7.2, OpenGL Compatibility, RTX 3070 Laptop, 1280×720, VSync kapalı, Dummy ses sürücüsü. Kaynak projenin iki ayrı test kopyasında aynı harita ve imleç konumu kullanıldı. Konteyner Limanı, 30. dalga, 70 yavaş hareket eden enfekte, sabit oyuncu, hasar katmanı kapalı. Her koşuda 80 ısınma karesinden sonra 600 kare ölçüldü. Aşağıdaki rakamlar üç koşunun ortancasıdır. Kare süresinin p95 değeri, karelerin %95’inin en çok kaç milisaniyede tamamlandığını gösterir.

| Sürüm | Üç koşuda FPS | Ortanca FPS | p95 ms | p99 ms | Kare başına çizim çağrısı |
|---|---|---:|---:|---:|---:|
| Tur 17b | 108,4 / 100,0 / 112,0 | 108,4 | 12,73 | 16,63 | 1.108 |
| Tur 18 Dengeli | 188,7 / 216,4 / 190,3 | 190,3 | 8,34 | 9,53 | 664 |
| Tur 18 Performans | 244,0 / 190,2 / 231,4 | 231,4 | 7,54 | 8,27 | 368 |

Dengeli profilde p95 kare süresi %34,5 azaldı. Karşılaştırma tek sahneye aittir. Yoğun çatışma, farklı haritalar, farklı bilgisayarlar, Sinematik profil ve uzun oturumlar için aynı hız beklenmemelidir. Windows paketinde 70 karakterin hareketi ayrıca görüntüsüz sınandı. Paket testi FPS verisi üretmez.

Kalabalıkta radar simgeleri yeniden kullanılır, gizli katmanlar çizilmez, uzak karakterlerin yürüyüş pozları seyrek güncellenir. Aynı anda fizik telafisi yapan kareler harita yükleme bütçesini paylaşır. Önceki ve sonraki üçer ölçümde bölge sınırındaki `follow()` çağrısının ortanca p95 süresi Liman’da 2,85 → 0,91 ms, Zeytinlik’te 11,93 → 2,96 ms oldu. Bunlar ayrı işlem süreleridir.

## Tur 17b raporundaki 13 bulgu

| No | Doğrulanan sonuç | Tekrar testi |
|---:|---|---|
| 1 | Kaynak ve Windows paketinde kare başına fizik sınırı 3. Ağır kare denemesinde 120 karede 360 fizik adımı. | project.godot, tests/opus/crowd_load17.gd, paket |
| 2 | Liman Kampı’na varil ve sandıklar oyuncu konumlandıktan sonra yerleştiriliyor. | waves |
| 3 | 70 düşman ve üç fizik adımında gizli hedef önizlemesinin ek kesişim taraması 210 → 0. Açık önizleme çalışıyor. | controls |
| 4 | Son doğuş ile aynı anda sırası gelen hayvan grubu kaybolmuyor. Yer yoksa boşluk bekliyor. | waves |
| 5 | Son hayvan da sayaca ve yön okuna dahil. Bekleyen dirilişler de sayılıyor. | waves, pulse |
| 6 | Kart ekranı yedi kere açılıp kapanınca seçim hakkına bağlı teklif değişmedi. | waves |
| 7 | Son Nefes iki saniye boyunca ateş dahil hasarı durduruyor. Sonrasında normal hasar işliyor. | waves, perks |
| 8 | Dört harita kenarında 400 bonus konumundan hiçbiri dışarıda kalmadı. Araç engeli denetlendi. | waves |
| 9 | Aynı 60 adımlık sanal testte 43 eylem, Seri Atış ile 85’e çıktı. | controls |
| 10 | Uzun hedef modunda 22 birimlik seçimin iniş hatası 0,15 birim. Kısa mod korunuyor. | controls |
| 11 | Birden fazla hedefe isabet eden tek eylem bir kez sayılıyor. Boş alanda artmıyor. | controls |
| 12 | Ağır çekimden menüye dönünce ses hızı 0,72’den 1,00’a dönüyor. | waves |
| 13 | Sonuç ekranından 0,1 saniyede ayrılınca puan animasyonu silinen etikete yazmıyor. | waves |

Ek doğrulamada sahneden silinmiş düşmanların yanma, zehir ve salgın kayıtları temizlendi. Eski güçlendirme testinde tekrarlayan 372 betik hatası, aynı senaryonun yeniden çalıştırılmasında görülmedi. Elektrik kesintisinde menüye çıkış sırasında artık sahneden ayrılmış ışıkların konumları sorgulanmıyor.

## Test kapsamı

- `tests/tur18` altındaki 12 sahnede 282 tekil kontrol ve iki haritalı yükleme senaryosu geçti. Sekiz haritanın her birinde ayrıca 640 kare yürüyüş sınandı.
- Mevcut genel doğrulamada 65, Zeytinlik’te 18, yeteneklerde 18, güçlendirmelerde 16 ve ağır kare testinde 9 kontrol geçti. Kurallar betiği de geçti.
- Lisanslı varlıkların yüklü olduğu Windows kopyasında menü ve 30. dalgada 70/70 karakterin hareketi doğrulandı. Hayvan FBX yüklemesinde kısa okuma uyarıları ve kapanışta kalan kaynak uyarıları var. Son Windows kalabalık testinin kapanışında 4 nesne ve 1 kaynak hâlâ kullanımdaydı. Uzun oturumda bellek büyümesi ölçülmedi. Ses testleri işitsel kaliteyi doğrulamaz.
- Windows paketinin SHA-256 değeri `9e0470ed05ac4574545a4bbba5708829274b44c94c5903034fb86820144acb96`.
- Görüntü karşılaştırması aynı tohumla sahnelenmiş gerçek motor görüntüleridir. Sinematik profilde dört haritayı ve İkinci Nabız olayını gösterir. Video sessizdir.

### Tekrar çalıştırma

Yerel varlıkları olan proje kökünde ayrı test profili kullanın. Ekranlı performans testinde son seçenek `perf`, `perf_low` veya `perf_ultra` olabilir. Her sahnenin bitiş iletisini, hata sayısını ve çıkış kodunu birlikte kontrol edin.

```powershell
$env:APPDATA = (New-Item -ItemType Directory -Force "$env:TEMP/BrassfallTur18Test").FullName
$env:BRASSFALL_TEST_OUTPUT = $env:APPDATA
Get-ChildItem tests/tur18 -Filter *.tscn | ForEach-Object {
    godot --headless --path . --audio-driver Dummy "res://tests/tur18/$($_.Name)"
    if ($LASTEXITCODE -ne 0) { throw $_.Name }
}
godot --path . --windowed --resolution 1280x720 --disable-vsync --audio-driver Dummy --script res://tests/tur18/benchmark.gd -- "$env:APPDATA" sample harbor perf
```

Karşılaştırmayı birebir kurarken yalnız test kopyalarında `run.gd` içindeki `random.randomize()` yerine `random.seed = 474884` kullanıldı. İmleç taramasının ilk parametresi iki kopyada da `get_viewport().get_visible_rect().size * Vector2(0.74, 0.36)` olarak sabitlendi. Normal sürümde harita rastgele oluşturulur ve gerçek imleç izlenir.
