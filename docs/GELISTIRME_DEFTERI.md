# Brassfall geliştirme defteri

**Son güncelleme 5 Aralık 2026 · Son Windows teslimi 0.4.13 · Kaynağı doğrulanan oyun sürümü 0.4.6**

Bu defter oyuncunun ne istediğini, oyunda neyin ters gittiğini, hangi değişikliğin yapıldığını ve sonucunun nasıl kontrol edildiğini sürümler arasında izler. Geçmiş kayıtların dayanağı proje görüşmeleri, Git geçmişi ve aşağıda belirtilen oyun kontrolleridir.

## Devam noktası · 5 Aralık 2026

Son teslim edilen Windows paketi `Brassfall_v0_4_13_Keskin_Hatlar_Windows_x64.zip`. 0.4.13 karşılaştırmasında otomatik tüfeğin üst kapağı yassılaştırıldı, yan yüz geçişi daraltıldı ve ahşap kundağın yanları düzleştirildi. Önceki teslimde `game/art/brassfall_ar.glb` modelinin bağlantısı da verildi.

Bu dalda doğrulanan son oyun kaynakları `4832434` (0.4.6). 0.4.13 kaynaklarının bu dala aktarıldığı henüz doğrulanmadı. Sıradaki iş son proje kopyasını veya paket içeriğini incelemek, 0.4.6’dan sonraki değişiklikleri belirlemek ve güncel kaynaklarla ilk bölümü açıp modelin oyun kamerasındaki görünümünü kontrol etmek. Yeni oynanış değişikliği için başlangıç sürümü bu kontrolden sonra belirlenebilir.

### Yeni sohbette nasıl devam edilir?

“Brassfall geliştirme defterini oku ve devam et” dendiğinde `srdrhzl/brassfall` deposunun `feature/story-survival` dalında bu dosyanın güncel halini aç. `main` dalında daha eski tarayıcı prototipi bulunuyor. Önce yukarıdaki devam noktasını ve sonrasında gelen yeni kayıtları oku.

1. 0.4.13 için düzenlenebilir Godot projesini veya adı yukarıda geçen ZIP’i bul. Son kontrolde 78.927.166 baytlık teslim kaydı bulundu. Aktarım sırasında DNS hatası alındığı için arşivin içeriği incelenemedi. Bilgisayarda görülen sürüm numarasız Windows ZIP’i farklı boyuttaydı. Eski sohbetin tamamı yerine erişilebilen mesajlar, teslim adları ve son karşılaştırma kullanıldı.
2. Paketi açınca Godot proje dosyası, betikler, sahneler, model ve dışa aktarılmış oyun dosyalarından hangilerinin bulunduğunu kaydet. Bulunan kaynakları `4832434` ile karşılaştır. Yalnızca oynanabilir paket varsa düzenlenebilir kaynakların hangilerinin eksik kaldığını belirt.
3. Kaynaklar eşleştiğinde ilk bölümü aç, otomatik tüfeği oyun kamerasında ve önceki teslimle aynı yakın planda karşılaştır. Denenen sürümü, sonucu ve sıradaki açık işi bu bölüme işle. Son oyuncu mesajı “devam et” idi. 0.4.13 sonrasında seçilmiş yeni bir özellik kaydı bulunamadı.

### Tasarım görüşmesinden korunan kararlar

- İngilizce oyun adı **Brassfall** seçildi. İlk isim görüşmesinde zombi teması dışarıda bırakılmıştı. Sonraki oynanış kayıtları hikâye ve Survival modlarında zombi düşmanları belgeliyor.
- Kontroller WASD ve fare. Tek oyunculu oyunun yanında multiplayer ve co-op hedeflendi. Menü görselinde Solo, Host co-op ve IP ile katılma seçenekleri bulunuyor. İki ayrı istemciyle oynanış testi henüz belgelenmedi.
- Tabanca, pompalı ve otomatik tüfeğin atışlarını ayrı sahnelerde gösterme isteği vardı. Pompalı için alevli bir görsel efekt, ayrıca roket ve füze fikirleri konuşuldu. Bunlar ilk tasarım istekleri. Gerçekleşen işler için aşağıdaki sürüm kayıtlarını kullan.

## Açık işler ve kararlar

| Konu | İstek veya gözlem | Durum ve kapanış ölçütü |
|---|---|---|
| Hücum yeleği | Oyuncu yeleği bulduğunda otomatik giyer. Yelek takılıyken şarjör ve silah değiştirme süreleri kısalır, taşınabilecek yedek mühimmatın üst sınırı artar. Mühimmat her iki durumda da sınırlıdır. Yelek önden gelen zombi darbelerinin hasarını az miktarda azaltır. | **Açık.** Yeleği alınca ek komut gerekmeden kuşanıldığını doğrula. Aynı silahlarla yelekli ve yeleksiz değiştirme sürelerini, mühimmat üst sınırlarını ve aynı zombinin önden vuruş hasarını karşılaştır. Yedek mühimmat bittiğinde şarjör doldurulamamalı. Süreler, kapasite ve hasar azaltma oranı oynanış testinde belirlenecek. |
| Steam ve pazarlama | Brassfall için Steam istek listesi (wishlist) oluşturmak, oyuncuları listeye yönlendirmek. | **Açık.** Mağaza sayfasını hazırlayıp yayınlamak ve oyuncunun oyunu istek listesine ekleyebildiğini kontrol etmek. |
| Platformlar | Windows sonrasında macOS, Xbox ve PS5 sürümleri. | **Hedef.** Her platformu kendi oynanabilir paketi, kontrolcü denemesi ve performans ölçümüyle ayrı takip et. |
| Sanat yönü | Referanstaki eğik kamera, sıcak arazi ışığı, okunaklı karakterler ve çatışma sırasında çevreye yayılan ışık. | **Devam ediyor.** İlk bölümde araç arkasından geçişi, sahne derinliğini ve engellerin mermi yolunu kesmesini oyun kamerasında değerlendir. |
| Silah konsept çizimleri | Siyah pompalı ve ahşap dipçikli, kavisli şarjörlü otomatik tüfek için referans görseller verildi. | 0.4.6 sırasında iki çizim denemesi sonuçlanmadı. Daha sonra pompalı için oyun içi ve 3B görseller, otomatik tüfek için 0.4.13 karşılaştırması ve GLB bağlantısı teslim edildi. Son modelin düzenlenebilir proje ile eşleşmesi açık. |
| Ses ve görsel paketleri | Doğal zombi ve tüfekli oyuncu hareketleri, kaliteli namlu, isabet ve kan efektleri, daha iyi tüfek sesleri. | **Kısmen uygulandı.** Rifle Starter ve Zombie Starter hareketleri ile Gun VFX efektleri özel pakette kullanılıyor. Kan zeminde oyun tarafından çiziliyor. Premium tüfek sesi ve ayrı kan paketi alımı için teyit yok. |
| İndirme | Önceki teslimlerden birinde indirme çalışmadı. | **Kullanıcı teyidi açık.** Arşiv bütünlüğü ve kullanıcının kendi cihazında dosyayı indirebilmesi ayrı kontroller. |
| İş paylaşımı | Geliştirme, görsel inceleme ve test işleri gerektiğinde ajanlara dağıtılsın. | **Çalışma tercihi.** Varsayılan GPT-6.2 Sol, orta akıl yürütme. Daha yüksek uzmanlık gerektiren işlerde Astra. |

### El bombası ve sis bombası · Açık görevler

**Ortak taşıma ve atış kontrolü.** İki türün toplam taşıma sınırı yeleksiz 2, hücum yeleğiyle 5 olarak yorumlandı. Örneğin yeleksizken 1 el bombası ve 1 sis bombası taşıyan oyuncu üçüncüsünü alamaz. Kapasite doluyken alınamayan bomba yerde kalır. Herhangi bir silahla ateş ederken ayrı bir tuşa tek basış, seçili türden bir bombayı imleçle işaretlenen oyun dünyası konumuna atar. Elde tutulan silah değişmez ve ateş kesilmez. Atış stoktan bir adet düşürür. Seçili tür tükenmişse atış gerçekleşmez. Tuş ataması açık.

- **El bombası.** Patlama anında parlak ve kısa bir alev çevreyi aydınlatır. Patlamanın başlangıcı oyun kamerasında ani görünür. Görsel parçacıklar ve şarapneller çevreye dağılır. Zombilerde isabet bölgeleri atıştan atışa değişebilir. Yakındaki zombide kopma etkisi parçanın isabet ettiği bölgede uygulanır. Alev sönünce katmanlı duman genişleyip seyrelir. Kontrolde normal oyun hızında ışık, alev ve dumanın sırası izlenir. Yakın zombide isabet bölgesi ile kopma efektinin konumu karşılaştırılır.
- **Sis bombası.** Yoğun beyaz duman kaynaktan çevreye kademeli yayılır. Yoğun sis zombi ile oyuncu arasındayken zombi oyuncuyu görerek tespit edemez veya konumunu görerek güncelleyemez. Oyuncu sisin arkasından çıktığında normal görüş kontrolü tekrar işler. Hedef, yaklaşık 30 saniyelik toplam etki süresinin son bölümünde sisin yavaşça seyrelip kaybolmasıdır. Kontrolde aynı zombiyle açık görüş, yoğun sis ve dağılma sonrası görüş karşılaştırılır. Görüş engelinin görsel dumanla birlikte kalktığı doğrulanır.

### Zemin tuzağı · Açık görev

Oyuncu zemine tuzak yerleştirebilir. Görsel referans, oyuncunun paylaştığı paslı, kare biçimli ve sivri metal çıkıntılı plakadır. Bir zombi tuzağa bastığında ayaklarını kaybeder, canlı kalır ve mevcut sürünme hareketine geçerek oyuncuya doğru ilerlemeye devam eder.

**Oynanış kontrolü.** Oyuncu tuzağı yerleştirir. Yanından geçen zombi yürümeyi sürdürür. Üzerine basan zombide ayak kaybı görünür, yürüme animasyonu sonlanır ve zombi oyuncuyu yerde sürünerek takip eder.

### Ödül sandıkları · Açık görev

Oyuncu bölümleri keşfederken açılabilir ikmal sandıkları bulabilir. Sandık ödülleri silah, cephane ve bombadır. Sandıktan alınan cephane ve bombalarda oyuncunun mevcut taşıma sınırları geçerlidir. Sandık başına ödül sayısı ve dağılımı henüz belirlenmedi.

**Görsel referans ve modeller.** Paylaşılan örnek, metal şeritleri ve tokaları olan uzun bir ahşap sandıktır. Serdar sandık ve diğer oyun nesnelerinin 3B modellerini ayrıca paylaşacak. Bu aşamada görseller tasarım referansıdır.

### Teslim alınan 3B model arşivi · 5 Aralık 2026

Serdar'ın hazırladığı 19 ZIP ve bir GLB, yerel çalışma klasöründe `Brassfall/ModelArsivi` altında toplandı. Dosya toplamı 1.076.258.719 bayt. Kaynak ve hedef SHA-256 değerleri eşleşti, 19 dış ZIP bütünlük kontrolünden geçti. Pakette silahlar, el bombası seti, hücum yeleği, iki ikmal sandığı, iki zemin tuzağı, sabit taret ve pikap var. Bazı modeller iç ZIP veya RAR dosyasında. Oyun sahnelerine aktarım ve model lisanslarının tek tek kontrolü açık. Model dosyaları yerel arşivde tutuluyor.

### Silah modeli önizlemeleri

Arşivdeki 12 ateşli silah ve taret modeli için ayrı ayrı 10 saniyelik sesli atış önizlemeleri hazırlandı. Teslimler `Brassfall_12_Silah.mp4` (2 dakika) ve `Brassfall_12_Klip.zip` (12 ayrı MP4). Oyuncu özgün model adlarını tercih ediyor. Negev NG7 etiketli arşivin içindeki dosya SAKIN MG38 adını taşıyor. Klipler model dosyalarının ayrı fonda canlandırılmasıyla hazırlandı. Godot sahnesinde deneme ve oyun içi entegrasyon açık.

### Silah denge denemesi · 5 Aralık 2026

0.4.6 kaynaklarından ayrı bir Windows deneme paketi üretildi. Hikâye ve Survival içinde F1–F12, sırasıyla SPAS-12, AK-47, MAC-10, PP-19, dürbünlü/susturuculu AR, SAKIN MG38, RPG-7, sabit taret, G18, Desert Eagle, çifte ve av tüfeğini seçer. Özel model arşivi olan paket bunların gerçek 3B modellerini kullanır. Model bulunmayan kaynak kurulumunda mevcut görsel kullanılır. 0.4.13 kaynaklarıyla birleştirme hâlâ açık.

Namlu alevinin doğrusal boyutları beş katına çıkarıldı ve her atışın dumanı belirginleştirildi. MAC-10 mikro hafif makineli sınıfını temsil eder. Atış sıklığı 3×, gövde hasarı 2/10. PP-19 için 2× ve 4/10, AR için 2× ve 6/10, MG için 6/10. Dürbünlü AR düz gider. Standart mermiler beş kareden sonra hafif sapar. Ağır pompalının tüm saçmaları isabet ettiğinde toplam gövde hasarı ilk iki karede 10/10 ve beş kareden itibaren 5/10 olur. Saçmalar yakın bölgeden sonra açılır. Puanlar bölümdeki sıradan zombinin tam canına göre hesaplanır. Roket nişan noktasında patlar, parlayan alev ve duman izi bırakır. Etki yarıçapı beş kare, oyuncuya aynı alan içinde mesafeyle azalan hasar uygulanır. Taret sabit konumda, 2× hızla 60 mermilik stoktan ateş eder. Her mermi en fazla beş zombiyi delebilir. 60 mermi, hasar eşikleri ve tabancalar için 5/10 ilk deneme değerleridir.

Windows Godot 4.7.2 üzerinde 50 otomatik kontrol geçti. Bunlar 12 modelin yüklenmesini, hasar bütçelerini, hız çarpanlarını, yakın ve uzak sapmayı, roket isabeti ve alan hasarını, taret mühimmatı ve delme sınırını içerir. Oyuncunun görsel ve denge değerlendirmesi açık. Deneme videoları ayrı fonda 12 × 10 saniyedir. Sesler geçicidir.

## Geliştirme geçmişi

| Sürüm veya kayıt | İstek / yaşanan sorun | Uygulanan çözüm ve dayanak |
|---|---|---|
| İlk prototip | Drone yerine çoğalan zombiler, pompalı tüfek ve yerden alınabilen ikinci silah. | Yakın dövüş yapan dönüşmüş özel harekâtçı, öldüğünde otomatik tüfeğini düşürüyor. Oyuncu tüfeği alıp kullanabiliyor. Git `8892581`. |
| Oyun temeli | Brassfall adıyla, ilk mod olarak 20 bölümlük hikâye ve sınırsız, giderek zorlaşan puanlı Survival. | Godot ve GDScript projesinde dört perdeli hikâye, bölüm kilitleri, Survival dalgaları ve cihazda saklanan ilk 10 skor. Git `85a62bb`. |
| Hareket ve kontroller | Karakter dört yöne bakıyor, yürümek yerine kayıyor; mermilerin hareketi ve isabeti zor okunuyor. | Yedek çizimlere sekiz yön ve adım pozları eklendi. Atışlar uçuş sırasında isabet arıyor. 3B kahramanın yürüme/koşma animasyon hızı kat edilen mesafeye bağlandı. Git `11a7592`, `94a0b2a`, `7c573fd`. |
| Hasar dengesi | İlk iki karede tek atış, beş kare sonrasında daha düşük hasar. | Sıradan yürüyende yakın tam isabet ölümcül. Beş kareden sonra tam isabet yaklaşık üçte iki can götürüyor. Özel harekâtçı daha dayanıklı. Ayrıntı [oyun notlarında](../README.md). |
| v0.3–0.4 | Zombiler ölünce yuvarlanıyor. Canlı kalan yaralı zombi sürünsün, yaklaşan zombi elleriyle saldırsın. | Diz, kalça ve omuz üzerinden yığılma, uzuv kaybı, canlı sürünme ve el temasıyla yakın saldırı eklendi. İlerleyen bölümlerde ve dalgalarda yaklaşma, saldırı ve doğma temposu artıyor. Git `94a0b2a`, `f6c15a6`. |
| v0.4.1 | Yüze isabet bacağı koparabiliyor; merminin giriş yeri ve kanın yere sıçraması görünmeli. | Hareketli isabet bölgeleriyle ilk kesilen bölgeye hasar, giriş izi, havada damlalar ve zeminde sıçrama izleri. Yedek yüz görselinin derinliği de düzeltildi. Git `81ac02d`, `38e062f`. |
| v0.4.2–0.4.3 | Zombiler kısa ve hızlı adımlar atıyor. Yerden alınan tüfek ve yakın temas inandırıcı görünmeli. | Ağır yürüyüşte animasyon ile ilerleme hızı eşleştirildi. Oyuncunun hızlanması, zombinin saldırıya dönüşü ve tüfeğin zemine oturması düzenlendi. Git `e87e3c8`, `a7d9fcd`. |
| v0.4.4 | Mermi bazen namlu ucundan aşağı düşüyor veya çapraza gidiyor. Alev büyüsün ve duman namludan çıksın. | Mermi, alev ve duman görünen namlu ucuna bağlandı. Silah hedef yüksekliğine dönüyor. Git `10ce631`. |
| v0.4.5 | Her silaha ayrı alev ve zemin ışığı, zamanlanmış duman, sekerek dağılan kovanlar ve yüzeye özel isabet efektleri. | Otomatik tüfek kovanı atışla, pompalı kovanı pompa hareketiyle çıkarıyor. Toprak toz kaldırıyor, sert yüzey uygun açıyla bir kez sektiriyor. Git `09d0e74`. |
| v0.4.6 | Mermi izi çok kısa. Kullanıcı ince, soluk sarı bir çizgi ve seri ateşte sahneyi aydınlatan sıcak mermi uçları istedi. | Çizgi sabit atış noktasından hareketli uca uzanıyor. Sekme yüzeyden yeni çizgi başlatıyor. Mermi ucu, zemin ışığı ve kısa isabet parlaması atış sıklığına göre kuvvetleniyor. Uçuş mantığı ve hasar hesabı korunuyor. |

## 0.4.6 sonrasındaki Windows teslimleri

Aşağıdaki konu adları kayıtlı Windows paketlerinden ve karşılaştırma görsellerinden geliyor. Bu sürümler için kaynak kodu karşılaştırması ve oyun testi henüz belgelenmedi.

| Sürüm | Teslim kaydındaki konu |
|---|---|
| 0.4.7 | Hızlı atış ve oynanış videosu |
| 0.4.8 | Pompalı modelinin 3B ve oyun içi görünümü |
| 0.4.9–0.4.10 | Otomatik tüfek ve model oranlarının karşılaştırılması |
| 0.4.11 | Otomatik tüfek şarjörünün karşılaştırılması |
| 0.4.12 | Otomatik tüfek gövdesinin karşılaştırılması |
| 0.4.13 | Üst kapak, metal panel ve ahşap kundak. Önceki modelle aynı kamera ve ışık altında karşılaştırma teslim edildi. |

## v0.4.6 kontrol kaydı

- Windows paketinin içeriği Godot ile açılarak hikâye ve Survival hareketleri, 20 bölümün açılışı, tüfeğin düşmesi ve alınması kontrol edildi.
- İki metreden uzun uçuşta çizginin iki ucu atış ve mermi konumlarıyla karşılaştırıldı. Sert zeminde yansıyan iz yüzeyden başladı, ikinci çarpmada mermi sonlandı. İsabet ve sekme denemelerinde sıfır başarısız kontrol kaydedildi.
- Tek atış ve seri ateş karşılaştırıldı. Uç hareket ederken zemin ışığı onu izledi. Yoğunluk düştüğünde ışıklar söndü. Işık havuzu üst sınırları art arda tetiklemeyle kontrol edildi.

- Normal oyun kamerasında kaydedilen 6,3 saniyelik görüntüde tekli pompalı izi 8,0 metre, otomatik tüfek izi 11,5 metreye ulaştı. Seri atışta mermi uçlarının altında hareketli sıcak ışık görüldü.

## Yeni kayıt düzeni

Her çalışma için tarih veya sürüm, oyuncunun isteği, gözlenen sorun, yapılan değişiklik, doğrulama ve hâlâ açık kalan iş yazılır. Aynı sorun tekrar ederse önceki kayda yeni bulgu eklenir. Oyuncu geri bildirimi, otomatik test sonucu ve cihaz üzerinde oynanış denemesi ayrı belirtilir.
