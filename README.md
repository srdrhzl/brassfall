# Brassfall

[Geliştirme defteri](docs/GELISTIRME_DEFTERI.md) · İstekler, sorunlar, çözümler ve açık işler.

Godot 4.7.2 ve GDScript ile geliştirilen, yukarıdan kameralı tek oyunculu hayatta kalma oyunu. Godot editöründe `project.godot` dosyasını açıp **F5** ile ana menüden başlatın.

- **Hikâye** dört perdede 20 bölüm içerir. Bir bölüm bitince sıradaki açılır. Açık bölümler cihazda kaydedilir. Dönüşmüş özel harekâtçı yalnızca yakından saldırır ve otomatik tüfeğini düşürür.
- **Survival** tek arenada sınırsız dalga sunar. Düşman sayısı ve yaklaşma hızı artar. Düşman düşürmek ve dalga tamamlamak puan kazandırır. Yenilgi veya duraklatma menüsünden koşuyu bitirme sonrasında en yüksek 10 sonuç cihazda saklanır.

| Eylem | Klavye / fare | Kumanda (Xbox düzeni) |
|---|---|---|
| Hareket | WASD / yön tuşları | Sol çubuk |
| Koşu | Shift'i basılı tut | LB'yi basılı tut |
| Nişan ve ateş | Fare, sol tık | Sağ çubuk, sağ tetik |
| Başa nişan al | Fareyi yüze getir | RB basılıyken sağ çubuk |
| Bacağa nişan al | Fareyi baldıra getir | LT basılıyken sağ çubuk |
| Silahı al / görev hedefini kullan | F | A |
| Doldur | R | X |
| Silah değiştir | Tab | Y |
| Duraklat | Esc | Menü |

Açılış sahnesi için özel hazırlanmış sabit açılı çevre görseli, gerçek zamanlı oynanış ve efektlerle birleştirilir. Hikâyedeki her konum ayrı bir çevre görseli kullanır. Yedek çevreler prosedürel 3D olarak oluşturulur. Grafikler ve bölüm dengesi geliştirme aşamasındadır.

## Mermi izi ve çatışma ışığı · v0.4.6

İnce altın sarısı iz, atış anındaki namlu ucundan merminin o anki konumuna uzanır. Sekmede yüzeyden yeni bir iz başlar. Seri ateşte mermi uçlarının ve isabetlerin sıcak ışığı zeminde üst üste biner.

## Atış efektleri · v0.4.5

Pompalı ve otomatik tüfeğin farklı namlu alevleri atış anında zemini kısaca aydınlatır. Namlu dumanı atıştan sonra yayılır. Silik sarı Retro PSX izi merminin oyun içinde hesaplanan yolunu gösterir. Otomatik tüfek kovanını atışta, pompalı ise pompa hareketinde atar. Kovanlar döner, zemine çarpar ve durur.

Zombi isabetinde doku efekti kullanılır. Sert yüzeye sığ açıyla gelen mermi kıvılcım çıkararak bir kez sekebilir. Yumuşak toprağa isabet toz kaldırır.

## Namlu ve atış doğrultusu · v0.4.4

Otomatik tüfek ve pompalıda atışın başlangıç noktası görünen namlu ucudur. Silah hedefin yüksekliğine döner ve mermi namlu ekseninde ilerler. Pompalının saçmaları da aynı çizgiyi izler. Namlu alevi yüzde 35 büyütüldü. Her atışta uçtan kısa süreli duman çıkar.

## Hareket ve temas · v0.4.3

Oyuncu yürüyüşten koşuya geçerken hızlanır ve dururken yavaşlar. Zombiler yakın saldırıya dönerek girer. El temasları saldırı kaydındaki uzanma hareketine göre değerlendirilir. Özel harekâtçının üzerindeki tüfek bulunduğu konumdan düşer ve zemine oturur.

Windows paketinde Pixel Dreamer Studio'nun Gun VFX efektleri kullanılır. İzler simüle edilen merminin yolunu takip eder. Bir hedefe denk gelmeyen fare atışları işaret edilen zemine yönelir. Kendi lisanslı kopyanızla geliştirmek için paketteki `addons/pd_gun_vfx` klasörünü proje kökünün altındaki `addons` klasörüne yerleştirin. Paket bulunamadığında yerleşik atış efektleri kullanılır.

## Zombi yürüyüşü · v0.4.2

Normal zombinin yaklaşma hızı, yürüyüş kaydında ayağın yerde kaldığı süreye göre ayarlandı. İlk bölümdeki standart yürüyüş önceki sürümde kaydın yaklaşık üç katı hızda oynuyordu. Oyuncuya yaklaşan zombi daha kararlı adımlara geçiyor.

## İsabet ve kan · v0.4.1

Mermi yolunun önce kestiği bölge hasarı alır. Kafa, gövde, önkol ve baldırların isabet alanları zombi hareket ettikçe pozuyla birlikte değişir. Öldürücü baş isabeti başı parçalar. Bacak isabetiyle canlı sürünme davranışı korunur.

Kan damlaları hızlarına ve yerçekimine göre ilerler. Zemine çarptıklarında geliş yönüne göre yayılan izler bırakır. Pompalı ve otomatik tüfeğin seslerinde birden fazla üretilmiş atış örneği kullanılır.

## Zombiler · v0.4.0

Yürüyenler uzaktan ağır adımlarla yaklaşır. Oyuncu yakındayken açlıkları artar ve kovalamaya geçerler. Hikâyenin ilerleyen bölümlerinde ve Survival'ın ileri dalgalarında daha uzaktan hızlanır, saldırılar arasında daha kısa dinlenir ve sahaya daha sık girerler. Yakın saldırı oyuncunun yanında başlar. Hasar, saldırı hareketindeki elin oyuncuya temas ettiği anda uygulanır.

Baldıra yeterli hasar alan ve hâlâ canlı olan zombi bacağını kaybeder. Yere düşüp kollarıyla ilerler ve oyuncuya uzanır. Dönüşmüş özel harekâtçının da puanı ve tüfeği son vuruşta verilir.

Projede yerel olarak açılmış Zombie Starter paketinden iki özel modeli oluşturmak için aşağıdaki komutları çalıştırın.

```sh
blender --background --python tools/build_zombie_mocap.py -- \
  --source "/path/to/FBX_Zombie_27_Starter" --output-dir game/art
godot --headless --editor --import
```

## Kahraman ve atış

Yedek karakter çizimleri sekiz yöne döner. Her yönde sekiz yürüyüş pozu ve ayrı bir bekleme pozu kullanılır. Kat edilen mesafe, ayak basışı ve adım sesleri birlikte ilerler. Geri yürürken döngü tersine işler.

Mermi izi ve isabet testi görünen namlu ucundan aynı doğru boyunca ilerler. Ölümlerde dizler bükülür, kalça ve omuzlar zemine iner. Bazı öldürücü isabetlerde önkol veya alt bacak ayrılarak bağımsız yere düşer. Sahnede en fazla 16 ceset görünür.

Hasar mesafesi için bir kare bir oyun birimidir. İlk iki karede tam isabet sıradan bir yürüyeni tek atışta düşürür. İki ile beş kare arasında hasar kademeli azalır. Beş kare ve ötesinde tam isabet yaklaşık üçte iki can götürür. Pompalıda toplam hasar saçmalar arasında bölünür. Zırhlı özel harekâtçı daha dayanıklıdır.

## 3B kahraman

Lisanslı karakter paketi, özel dağıtımda kahramanın bekleme, yürüme, koşma ve ateş animasyonlarını 3B iskelet üzerinde oynatır. Animasyon hızı, karakterin zeminde kat ettiği mesafeyi izler. `game/art/hero_mocap.glb` bulunmadığında oyun önceki karakter görselleriyle açılır. Bu varlık kaynak deposuna dahil edilmez.

Yerel FBX paketinden kahraman modelini yeniden oluşturmak için paketi proje dışında açın. Projenin kök klasöründe Blender 4.3 ile çalıştırın.

```sh
blender --background --python tools/build_hero_mocap.py -- \
  --source "/path/to/FBX_Rifle_Starter_27A2" --output game/art/hero_mocap.glb
godot --headless --editor --import
```

## Windows paketi

Godot 4.7.2 dışa aktarma şablonları kurulu bir bilgisayarda proje kökünde aşağıdaki komutu çalıştırmadan önce `exports` klasörünü oluşturun.

```sh
godot --headless --export-release "Windows Desktop" exports/Brassfall.exe
```

Önceki [tarayıcı prototipi](prototype/index.html) indirildikten sonra tarayıcıda açılabilir. Önceki 2D ağ denemesi `arena.tscn` içinde bulunur.

## Görsel inceleme

| Alan | Gözlem |
|---|---|
| Bölüm çevreleri | Yirmi konum ayrı sabit resim kullanıyor. Örneğin Sis İstasyonu'ndaki merdiven arka plana çizilmiş. Basamak yüksekliği ve önünden geçen bir karakteri örtecek derinlik bilgisi eksik. |
| Işık ve atmosfer | Karakter ışığı çizimlere işlenmiş. Bölümler aynı güneş düzenini kullanıyor. Gece Vardiyası gün ışığında görünüyor. |
| Karakterler | Temas, yürüyüş ve ölüm hareketleri oyun içinde hesaplanıyor. Sekiz yönlü çizimler arasında dönüş ve birbirine benzeyen sürü üyeleri hâlâ görülebiliyor. |
| Sunum ve yedek sahne | Brifing ve skor ekranları düz arka plan kullanıyor. Bölüm görseli yüklenemezse prosedürel 3D sahne ve basit karakter modelleri devreye giriyor. |
| Prototipler | Eski HTML ve ağ arenası ayrı giriş noktaları. Windows paketinin başlangıç sahnesi game/main.tscn. |

Referans görsele yaklaşmak için sıradaki öncelik, ilk bölümde araç ve kayalara derinlik, örtüşme ve çarpışma eklemek. İlk sahnede oyuncunun aracın arkasından geçişi ve aracın atışı kesmesi doğrulandıktan sonra bu yöntem diğer bölümlere uygulanabilir.
