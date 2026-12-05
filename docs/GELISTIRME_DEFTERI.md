# Brassfall geliştirme defteri

**4 Aralık 2026 · v0.4.6**
Bu defter oyuncunun ne istediğini, oyunda neyin ters gittiğini, hangi değişikliğin yapıldığını ve sonucunun nasıl kontrol edildiğini sürümler arasında izler. Geçmiş kayıtların dayanağı proje görüşmeleri, Git geçmişi ve aşağıda belirtilen oyun kontrolleridir.

## Devam noktası · 5 Aralık 2026

Son teslim edilen Windows paketi `Brassfall_v0_4_13_Keskin_Hatlar_Windows_x64.zip`. 0.4.13 karşılaştırmasında otomatik tüfeğin üst kapağı yassılaştırıldı, yan yüz geçişi daraltıldı ve ahşap kundağın yanları düzleştirildi. Önceki teslimde `game/art/brassfall_ar.glb` modelinin bağlantısı da verildi.

Bu dalda doğrulanan son oyun kaynakları `4832434` (0.4.6). 0.4.13 kaynaklarının bu dala aktarıldığı henüz doğrulanmadı. Sıradaki iş son proje kopyasını veya paket içeriğini incelemek, 0.4.6’dan sonraki değişiklikleri belirlemek ve güncel kaynaklarla ilk bölümü açıp modelin oyun kamerasındaki görünümünü kontrol etmek. Yeni oynanış değişikliği için başlangıç sürümü bu kontrolden sonra belirlenebilir.

## Açık işler ve kararlar

| Konu | İstek veya gözlem | Durum ve kapanış ölçütü |
|---|---|---|
| Steam ve pazarlama | Brassfall için Steam istek listesi (wishlist) oluşturmak, oyuncuları listeye yönlendirmek. | **Açık.** Mağaza sayfasını hazırlayıp yayınlamak ve oyuncunun oyunu istek listesine ekleyebildiğini kontrol etmek. |
| Platformlar | Windows sonrasında macOS, Xbox ve PS5 sürümleri. | **Hedef.** Her platformu kendi oynanabilir paketi, kontrolcü denemesi ve performans ölçümüyle ayrı takip et. |
| Sanat yönü | Referanstaki eğik kamera, sıcak arazi ışığı, okunaklı karakterler ve çatışma sırasında çevreye yayılan ışık. | **Devam ediyor.** İlk bölümde araç arkasından geçişi, sahne derinliğini ve engellerin mermi yolunu kesmesini oyun kamerasında değerlendir. |
| Silah konsept çizimleri | Siyah pompalı ve ahşap dipçikli, kavisli şarjörlü otomatik tüfek için referans görseller verildi. | **Açık.** Görsel üretim aracı iki çizim denemesini reddetti. Yeni çizim veya model teslim edilmedi. |
| Ses ve görsel paketleri | Doğal zombi ve tüfekli oyuncu hareketleri, kaliteli namlu, isabet ve kan efektleri, daha iyi tüfek sesleri. | **Kısmen uygulandı.** Rifle Starter ve Zombie Starter hareketleri ile Gun VFX efektleri özel pakette kullanılıyor. Kan zeminde oyun tarafından çiziliyor. Premium tüfek sesi ve ayrı kan paketi alımı için teyit yok. |
| İndirme | Önceki teslimlerden birinde indirme çalışmadı. | **Kullanıcı teyidi açık.** Arşiv bütünlüğü ve kullanıcının kendi cihazında dosyayı indirebilmesi ayrı kontroller. |
| İş paylaşımı | Geliştirme, görsel inceleme ve test işleri gerektiğinde ajanlara dağıtılsın. | **Çalışma tercihi.** Varsayılan GPT-6.2 Sol, orta akıl yürütme. Daha yüksek uzmanlık gerektiren işlerde Astra. |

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

## v0.4.6 kontrol kaydı

- Windows paketinin içeriği Godot ile açılarak hikâye ve Survival hareketleri, 20 bölümün açılışı, tüfeğin düşmesi ve alınması kontrol edildi.
- İki metreden uzun uçuşta çizginin iki ucu atış ve mermi konumlarıyla karşılaştırıldı. Sert zeminde yansıyan iz yüzeyden başladı, ikinci çarpmada mermi sonlandı. İsabet ve sekme denemelerinde sıfır başarısız kontrol kaydedildi.
- Tek atış ve seri ateş karşılaştırıldı. Uç hareket ederken zemin ışığı onu izledi. Yoğunluk düştüğünde ışıklar söndü. Işık havuzu üst sınırları art arda tetiklemeyle kontrol edildi.

- Normal oyun kamerasında kaydedilen 6,3 saniyelik görüntüde tekli pompalı izi 8,0 metre, otomatik tüfek izi 11,5 metreye ulaştı. Seri atışta mermi uçlarının altında hareketli sıcak ışık görüldü.

## Yeni kayıt düzeni

Her çalışma için tarih veya sürüm, oyuncunun isteği, gözlenen sorun, yapılan değişiklik, doğrulama ve hâlâ açık kalan iş yazılır. Aynı sorun tekrar ederse önceki kayda yeni bulgu eklenir. Oyuncu geri bildirimi, otomatik test sonucu ve cihaz üzerinde oynanış denemesi ayrı belirtilir.
