# Not defteri: Serdar / Codex ↔ Opus

Bu dosya, Opus'tan istenenleri ve Opus'un yaptıklarını kronolojik olarak tutar. Yeni istekler en alta eklenir.
Çalışma dalı: `review/opus-brassfall-v18-8`. `main`'e Opus push etmez; doğrulayıp alan Codex / Serdar'dır.

## 2026-12-10, Tur 1

### İstenenler
1. **Codex (`reviews/OPUS.md`, a52c335):**
   - Girdi → atış → isabet → görsel akışını izle; en önemli üç bulguyu etki/dosya/öneri/testle sırala.
   - `_validate_links` ile bilek testini karşılaştır.
   - Sonucu `OPUS.md` sonuna yaz.
2. **Serdar:**
   - Bu dalda çalış ve kod değişikliklerini commit et.
   - `OPUS.md`'ye neyi neden değiştirdiğini, testleri ve sonuçlarını yaz.
   - Windows derlemesi aldıysan neyi kontrol ettiğini ekle.
   - Bir not defteri aç (bu dosya).
3. **Serdar:**
   - Performans optimizasyonu yap.
   - Motoru analiz et, eksik varsa düzelt.
   - "Oyun başlayınca ilk 10 sn ateş ederken kasıyor."
   - "Çok ünite çıkınca kasıyor."
   - "120 FPS'te oynamak için ne yapmam lazım?"

### Yapılanlar (ayrıntı ve sayılar `OPUS.md` içinde)

**Ölçüm araçları yazıldı (`tests/opus/`):** ragdoll restore probu, kare süresi benchmark'ı, ilk-kullanım takılma ölçümü, bölünme kalıntısı ölçümü, kalabalık tick maliyeti.

**Kök nedenler bulundu:**
- İlk 10 sn takılması: ilk zombi kıyafet yüklemesi (126 ms) ve ilk atış/kan/ölüm shader derlemesi (27–172 ms).
- Pompalı bel bölünmesi her seferinde 104–221 ms sürüyordu. Kaynağı tam mesh'i CPU'da pozlamak, `surface_get_arrays` ve arşivlemede `bake_mesh_from_current_skeleton_pose`.
- Kalabalık: fizik tick'inin ~5 ms'i `_move_enemies` (animasyon ilerletme).
- Ragdoll: Godot Physics'te 32 doğal bölünmenin 14'ünde `_validate_links` restore kilidi; yarı havada donuyor.

**Değişiklikler (commit'ler):**
1. Jolt Physics'e geçiş (ragdoll donması 14/32 → 0/32). `_validate_links` güvenlik ağı olarak aynen kaldı.
2. Bel bölünmesi: kıyafet başına önbellek, paylaşılan skinned mesh, bake'siz arşivleme, LOD. Bölünme 104–221 ms → 12–16 ms.
3. Açılış ısınması: zombi stilleri + tüm savaş efektleri siyah örtü altında bir kez çiziliyor. İlk atış 172 ms → 3 ms.
4. Kalabalıkta (40+) görünen uzak (9 m+) zombiler iki tickte bir pozlanıyor.
5. Ölçüm araçları ve bu notlar.

**Testler:**
- `wounds184`: 19/19.
- `v17_verify`: 65/65.
- Bölünme demosu görsel kontrol: OK.
- `ragdoll natural 32` (Jolt): 0 restore.
- Kalabalık benchmark'ı (ilk koşu çifti): pompalı 63 → 97 fps, AK 44 → 95 fps; en kötü kare 347 → 65 ms.

**Yapılmayan / sonraki adım önerisi:**
- 120 FPS için fizik interpolasyonu. Gerekirse `_process` VFX'lerinde interpolasyon kapatılmalı.
- Kalabalık animasyonunu GPU'ya taşımak (VAT / önceden örneklenmiş pozlar).
- Saçma ölüm sırası (1b).
- Co-op için girdi komutu ve RNG ayrımı (1c).
- Elle oynanış testi Serdar'da.

## 2026-12-11, Tur 2

### İstenenler (Serdar, video eki ile)
1. Fizik interpolasyonu (120 FPS için).
2. Hızlı koşan (hırçın) zombilerin elleri 90°'den 40°'ye tek seferde atlıyor; 90-89-88… diye akıcı geçsin.
3. AK-47 ile kalabalığa girip tararken hâlâ takılıyor.
4. Gerçekçi adım sesi; cesetlerin üzerinden geçerken "vıcık vıcık" basma sesi.
5. Zoom ya çok yakın ya çok uzak; milimetrik zoom.
6. Oyun kendini tekrar ediyor: zombileşen hayvanlar (modelleriyle), dev gibi uzun boylu mutant zombiler.
7. Referans videodaki gibi dinamik bir motor. Hedef: Crimsonland'in 2026 3D versiyonu; altyapıyı kur.
8. Onay: Yalnızca CC0 varlık indirilebilir, kaynaklar CREDITS dosyasına yazılsın ("Evet, CC0 indir").

### Yapılanlar (ayrıntı ve sayılar `OPUS.md` → "Tur 2")

**1. Fizik interpolasyonu:**
- Açıldı. Efekt, havuz ve HUD düğümlerinde kapalı.
- Kamera render karesinde interpolasyonlu oyuncuyu takip ediyor.
- Bu sırada interpolasyonun ortaya çıkardığı NaN doğma hatası bulundu ve düzeltildi.

**2. Kol atlaması:**
- Hızlı klipler 2× örneklenip yumuşatıldı.
- Yakındaki zombiler her render karesinde pozlanıyor.
- 60 Hz'de en büyük kol adımı 20.8° → 11.8°, 120 Hz'de 5.9°.

**3. AK takılması:**
- Ceset arşivleme GPU geri okumasından iş parçacığında CPU skinning'e taşındı.
- AK'da en kötü kare 59–110 → 31–41 ms.

**4. Adım sesleri:**
- Toprak, taş, çakıl, kan/çamur ve ceset setleri (toplam 35 CC0 kayıt).
- Ceset üstünde ıslak ezilme sesi, dev için gümleyen adım.

**5. Zoom:**
- Tekerlek başına %7 adım, aralık 0.55–3.2.
- Touchpad pinch, `+`/`-` tuşları ve numpad.

**6. Hayvanlar ve dev:**
- Zombi köpek ve kurt sürüleri (Quaternius CC0 modelleri, enfekte kürk shader'ı).
- Saldırı: çömel, atıl, ısır, kaç.
- Mutasyona uğramış dev: 1.9× boy, 7× can, ağır vuruş.
- Pompalıda dev zombiyi tek karede öldüren gizli bir hata bulundu ve düzeltildi.

**7. Dinamik dünya:**
- Mermiyle itilen sandık ve variller.
- 3 isabette patlayan kırmızı variller: zincirleme patlama, zombi öldürme, objeleri fırlatma.
- Yürüyenler objeleri itiyor, patlamada kamera sarsılıyor.

**8. Kaynaklar:** `game/sfx/CREDITS.md`, `game/creatures/CREDITS.md`, hepsi CC0.

**Testler:**
- v17: 65/65 (iki test güncellendi, gerekçe `OPUS.md`'de).
- wounds: 19/19.
- Yeni senaryolar: hayvanlar, objeler, kalabalık maliyeti.
- Benchmark (72 zombi): pompalı 114 fps, AK 90 fps (makine oynaması 2–3×).

**Exe:** `Brassfall_opus_perf.exe` (Serdar'ın İndirilenler klasöründe).

**Elle denenmesi gerekenler:**
- 120/144 Hz ekranda his.
- Hayvan ve dev sıklığı ile hasar dengesi.
- Varil patlamasının oyuncuya verdiği hasar.


## 2026-12-11, Tur 3

### İstenenler (Serdar)
> "abi harita secenekleri gelsin. farklı haritalar yap. haritada sınır olmasın. uı UX tarafında wow etkisi yaratacak geliştirmeler yap. sende ne eklenmeli bu oyuna"

### Yapılanlar (ayrıntı ve sayılar `OPUS.md` → "Tur 3")

**1. Harita seçimi: 7 harita.** Eski arena "Liman Kampı" olarak duruyor. Altı yeni harita **sınırsız**:
- Toz Ovası
- Konteyner Limanı
- Kül Ormanı
- Buz Geçidi
- Yağmurlu Banliyö (gece, yağmur, şimşek, el feneri)
- Kızıl Kanyon

**2. Sınırsız dünya:**
- Dünya, oyuncu yürüdükçe 24 m'lik parçalar halinde üretilir. Aynı yer hep aynı görünür.
- Mermiler engellere çarpar. Zombiler engellerin yanından dolaşır.
- Uzakta kalan leş, kan ve objeler silinir, bellek büyümez.

**3. Yeni ana menü:**
- Arkada seçili haritanın canlı 3D görüntüsü, altta harita kartları.
- Büyük OYNA düğmesi, yükleniyor geçişi, menü müziği.
- Yeni ayarlar sayfası: tam ekran, VSync, FPS sınırı, ses.
- Sonuç ekranında sayarak artan puan, "YENİ REKOR!" ve istatistikler.

**4. HUD:**
- Puan sayacı, kombo, seri yazıları ve uçan puan yazıları.
- İsabet işareti, hasar yönü, düşük can efekti.
- Radar ve dalga başlığı.

**5. Hata düzeltmeleri:**
- Ayarlar sayfasında oyunun donması (bu turda yazılan kodda bulundu).
- Sağ üst HUD panelinin ekran dışına taşması (eski hata).

**Testler:**
- v17: 65/65.
- wounds: 19/19.
- Yeni harita testi: 7/7 harita açılıyor, 144 Hz'de akıyor.
- Altı testte `_start()` öncesine "klasik harita" satırı eklendi. Menü artık son seçilen haritayı hatırlıyor (gerekçe `OPUS.md`'de).

**Exe:** `Brassfall_opus_maps.exe` (İndirilenler).

**Elle denenmesi gerekenler:**
- Haritalarda zombilerin engellere takılması.
- Gece haritasında görüş.
- Gamepad ile menü.
- Gece haritasında bir kez görülen ve tekrarlanamayan takılma.

**Önerilerim (sende ne eklenmeli), sırayla:**
1. Seviye atlama ve perk kartları.
2. Yerden toplanan silahlar ve güçlendirmeler.
3. Haritaya özel boss dalgaları.
4. Günlük meydan okuma.
5. Başarımlar.
6. Yerel co-op.
7. Erişilebilirlik ayarları.
8. 300+ zombi için GPU animasyonu.

---

## Tur 4: Seviye atlama ve perk kartları

**İstek:** Öneri listesine sırayla başla. "Yapmış olmak için değil; en güzel görüntü ve en doğru deneyimle."

**Yapılan (listenin 1. maddesi):**
- Hayatta kalma modunda leşler XP veriyor. Seviye atlayınca oyuncunun ayağında altın bir halka ve ışık sütunu çıkıyor, arpej çalıyor.
- Oyun kendiliğinden durmuyor. "Q · KART SEÇ" yazısı çıkıyor (gamepadde SELECT). Q'ya basınca 3 kart açılıyor ve oyun duruyor. Seçim fare, 1/2/3 tuşları ya da ok tuşlarıyla yapılıyor. Esc ile sonraya bırakılabiliyor.
- 12 perk 3 grupta: SİLAH, BEDEN, KAOS. Ayrıca "Takviye". Tam liste ve etkileri `OPUS.md`'de.
- HUD'ye XP çubuğu ve alınan perklerin ikon şeridi eklendi. Sonuç ekranında seviye ve perkler görünüyor.
- Varil ve roket patlamalarına ses geldi. Tüm yeni sesler kodla üretiliyor, dosya indirilmedi.

**Testler:**
- Yeni perk testi 16/16.
- v17 65/65.
- Yaralar 19/19.
- 7 harita testi.

**Elle denenmesi gerekenler:**
- Seviye temposu: kartlar çok mu sık, çok mu seyrek geliyor?
- Kor Patlaması 3. seviyede fazla güçlü mü?
- Gamepadde kart seçimi.
- Seslerin gerçek hoparlördeki dengesi. Testler sessiz sürücüyle çalıştı.

**Sıradaki:** 2. madde, yerden toplanan silahlar ve kısa güçlendirmeler.

---

## Tur 5: Gerçekçi alev ve patlamalar

**İstek:** Alevler gerçekçi olsun: patlamanın zamanlaması, alevin dağılımı, her şey gerçekteki gibi. Ücretsiz paket varsa indir.

**Yapılan:**
- **Kaynak:** Unity Labs'in CC0 lisanslı, gerçek akışkan simülasyonundan üretilmiş patlama, alev ve duman flipbook'ları indirildi. Lisans ve kaynak `game/vfx/CREDITS.md`'de.
- **Delinen varil:** önce deliğinden alev fışkırıyor. 0,55 saniye sonra patlıyor: beyaz parlama, ateş topu, kararan ve yükselen duman, zeminde toz halkası, yanık izi. Etrafa yanan parçalar fırlıyor.
- **Dökülen yakıt:** 6–9 saniye düzensizce yanıyor. Ortası en son sönüyor, üstünden kara duman yükseliyor, çevreyi titreyen turuncu ışıkla aydınlatıyor.
- **Ateşin etkisi:** alevden geçen zombiler tutuşuyor ve birkaç saniyede yanıp ölüyor. Oyuncu da alevde hasar alıyor.
- **Roket:** daha sert ateş topu, gri-kahve duman ve toz.
- **Kor Patlaması perki:** küçük patlama ve ceset ateşi.

**Testler:**
- Yeni yangın testi 10/10 (gündüz ve gece).
- v17 65/65, yaralar 19/19, perkler 16/16, 7 harita.
- Patlama sırasında en kötü kare 12,7–14,1 ms.

**Bulunan ayrı sorun:**
- Oyun bazen tamamen donuyor. Önceki derlemede de oluyor, dikey senkronizasyon kapalıyken olmuyor (ayrıntı `OPUS.md`'de).
- Sende de olursa Ayarlar'dan V-Sync'i kapatıp dene ve bana haber ver.

**Exe:** `Brassfall_opus_fire.exe` (İndirilenler).

**Elle denenmesi gerekenler:**
- Patlama sesinin görüntüyle uyumu.
- Gerçek oyunda varil zincirleme patlamaları (bir varil diğerini tutuşturuyor).
- Alev hasarının dengesi.

---

## Tur 6: 3D çevre araştırması ve gerçek zemin dokuları

**İstek:** Oyun için ücretsiz 3D çevre paketlerini araştır. Ardından "Evet, başla" (zemin dokuları). Araya Terrain3D eklentisine bakma isteği girdi.

**Yapılan:**
- **Araştırma:**
  - Oyunun gerçekçi karakterlerine uyan kaynak Poly Haven (taranmış modeller) ve ambientCG (fotoğraf dokular). İkisi de CC0.
  - Düşük poligonlu paketler (Kenney, Quaternius, KayKit) tarz olarak uymuyor.
- **Zeminler:** altı sınırsız haritanın zemini artık gerçek fotoğraf dokusu. Her haritada iki, banliyöde üç malzeme var:
  - Toz Ovası: kuru toprak ve taşlı yamalar.
  - Liman: beton plaka ve asfaltla yamanmış plakalar.
  - Kül Ormanı: kara toprak ve yaprak.
  - Kar: kar ve erimiş yamalar.
  - Banliyö: çim, asfalt ve kaldırım.
  - Kanyon: kum ve kaya.
- **Gerçekçilik ayrıntıları:**
  - Dokular gerçek ölçekte.
  - Tekrar deseni gizleniyor.
  - Malzemeler yüksekliğe göre birbirine geçiyor.
  - Yağmur suyu çukurlarda birikiyor.
  - Boya çizgileri aşınmış.
- **Terrain3D:** MIT lisanslı, güçlü bir arazi eklentisi. Ama oyun düz zemine kurulu ve tek exe olarak paketleniyor; şu an önermiyorum (gerekçesi `OPUS.md`'de).
- **Düzeltme:** 5. turda "oyun ara sıra donuyor, V-Sync'i kapat" demiştim; yanlıştı. Oyun, penceresi odak kaybedince kendini duraklatıyor. Arkada açılan test pencereleri bu yüzden duruyordu. Oyunda sorun yok. Testler artık bu duraklamaya takılmıyor.

**Testler:** v17 65/65, yaralar 19/19, perkler, yangın (gündüz ve gece), 7 harita turu. Kare süresi önceki derlemeyle aynı.

**Exe:** `Brassfall_opus_ground.exe` (İndirilenler).

**Sıradaki adım, önerilen planın 2. maddesi:** Poly Haven modelleri. Varil, lastik, sandık gibi hafifler doğrudan; kaya, bariyer ve kuru ağaç sadeleştirilerek.

---

## Tur 7: Gerçek taranmış modeller (Poly Haven)

**İstek:** "Evet, başla". Varil, lastik, sandık; sonra kaya, bariyer, kuru ağaç.

**Yapılanlar:**
- Poly Haven'dan 16 CC0 model alındı ve oyun için hafifletildi: model başına 720–2600 üçgen, toplam 3,4 MB. Kaynaklar `game/models/CREDITS.md` içinde.
- **Varil, fıçı, sandık** (vurulup itilen fiziksel nesneler): kırmızı patlayıcı varil, mavi çelik varil, tahta sandık. Patlama ve fitil eskisi gibi çalışıyor.
- **Kayalar:** gerçek taranmış kayalar, haritanın taş rengine boyanıyor, yanında küçük taşlar.
- **Beton bariyerler:** çizgili ve düz.
- **Yeni ayrıntılar:**
  - Lastik yığınları (çöl, liman, kanyon).
  - Ağaç kütükleri (orman ve kar; kül ormanında kömürleşmiş).
  - Çöp torbaları.
  - Elektrik dolapları (liman).
  - Yangın muslukları (banliyö).
  - Gaz tüpleri.
- **Hız:** modeller harita açılışında bütün işlemci çekirdeklerinde aynı anda yükleniyor; ek süre ≈0,1 saniye. Oyun sırasındaki kare süresi değişmedi.
- **Yapılmayan:** kuru ağaçlar eski çizimiyle kaldı. Uygun hafif bir tarama yok; yerine kütükler eklendi.

**Testler:** v17 65/65, yaralar 19/19, perkler, yangın (gündüz ve gece), fiziksel nesneler, 7 harita turu. Hepsi geçti.

**Exe:** `Brassfall_opus_models.exe` (İndirilenler).

---

## Fable 5.2 incelemesi

**İstek:** "fable 5.2 hakkımız var, neyde kullanmak daha uygun olur?". Önerim main'e almadan önce dalın bağımsız incelemesiydi. "Evet, başlat" dedin.

**Yapılan:**
- Fable dalı main ile karşılaştırdı; sadece okudu.
- Rapor `reviews/FABLE_REVIEW.md` içinde.
- Çökme ya da veri kaybı bulmadı.
- 4 önemli bulgu var, Opus kodda doğruladı:
  1. Editörle export edilince yeni dokular test edilmemiş ayarlarla gidebilir.
  2. Ateşte duran oyuncu zombi ısırıklarına neredeyse bağışık oluyor.
  3. Sonuç ekranındaki isabet yüzdesi yanlış.
  4. Menüde harita seçip hemen OYNA'ya basınca nadir bir geçiş hatası çıkıyor.
- 15 küçük bulgu daha var.
- Düzeltmeler henüz yapılmadı.

---

## Tur 8: Fable bulgularının düzeltilmesi

**İstek:** "Evet, düzelt".

**Yapılanlar:**
- **Editörle derleme:** yeni dokular, sesler ve hayvan modelleri artık editör export'unda da test edildikleri gibi pakete giriyor.
  - Bunu yapmasaydık editörle alınan derlemede köpek ve kurtlar hiç görünmeyecekti.
  - Bu makinede Godot editörü olmadığı için gerçek export'u deneyemedim; ilk editör derlemesinde bir kez bakmak lazım.
- **Ateş:** ateşte durmak artık zombi ısırıklarına karşı koruma vermiyor.
- **İsabet yüzdesi:** atış başına sayılıyor; pompalıda artık hep %100 çıkmıyor.
- **Menü:** harita seçip hemen OYNA'ya basınca oluşan nadir hata giderildi.
- **Küçükler:** kaldırım mesafesi düzeltildi. Yakıt gölleri yanarken patlamalar yine parlıyor.
- **Yeni test:** varsayılan harita Toz Ovası için menüden koşuya, çatışmaya kadar 18 kontrol.

**Testler:** hepsi geçti (ayrıntı `OPUS.md`, tur 8).

**Exe:** `Brassfall_opus_fixes.exe` (İndirilenler).

---

## Tur 9: Köşedeki büyük kartlar kalktı

**İstek:** "köşedeki büyük kartları al, ergonomik bir şey yap, haritayı kapatıyorlar".

**Yapılanlar:**
- Dört köşedeki koyu paneller kaldırıldı. Yerine haritanın üstüne doğrudan yazılan, konturlu küçük yazılar geldi.
- **Sol üst:** dalga, kalan zombi, leş sayısı ve perk amblemleri.
- **Sol alt:** can sayısı ve ince can çubuğu.
  - "Dalgayı durdur" gibi yazılar birkaç saniye görünüp kayboluyor.
  - Tuş ipuçları sadece başta görünüyor.
- **Sağ alt:** silah adı ve büyük mermi sayısı, üstünde daha küçük radar.
- Kar haritasında okunmayan "SV" seviye yazısı düzeltildi.

**Testler:** hepsi geçti; dört haritada ekran görüntüsüyle kontrol edildi.

**Exe:** `Brassfall_opus_hud.exe` (İndirilenler).

---

## Tur 10: Kasmanın sebebi (sadece teşhis)

**İstek:** "oyun şu anda kasıyor, önce kasmaları tespit edelim ve sebebini öğrenelim" (liman, dalga 17).

**Bulunan sebepler** (ayrıntı ve sayılar `OPUS.md`, tur 10):
1. **Fizik kısır döngüsü:** bir kare geç kalınca sonraki kare iki, sonra sekiz fizik adımı birden işliyor. 72 zombide oyun 10–20 FPS'e düşüyor.
2. **Pompalıyla belden ikiye ayırma:** tek ayırma 16–26 ms; normal ölüm 2 ms. En pahalı kısım yırtık kesik yüzeyinin her seferinde baştan kurulması.
3. **Zombi animasyonu:** zombi başına 0,08 ms, 72 zombide fizik adımının büyük kısmı.
4. **Fizik motoru ve çizim:** daha küçük ama toplama ekleniyor.

**Kodda değişiklik yok.** Ölçüm aracı eklendi: `tests/opus/stutter_probe.gd`.

---

## Tur 11: Kasma düzeltmeleri

**İstek:** "Evet" (tur 10'daki dört düzeltme).

**Yapılanlar:**
1. **Fizik adımı:** bir karede en fazla 3 fizik adımı. Oyun 10 FPS'e çakılmak yerine bir an yavaşlıyor.
2. **Belden ayırma:** kesik yüzeyi her zombi tipi için bir kez kuruluyor ve ekran kartında şekilleniyor. Ayırma başına 11–16 ms'den 2,6–4,4 ms'ye indi.
3. **Animasyon:** kalabalıkta 6 m'den uzak görünen zombiler 30 Hz, 14 m ötesi 20 Hz pozlanıyor. Yakındakiler değişmedi.
4. **Kovanlar:** aynı anda en fazla ≈20 kovan simüle ediliyor, yere düşenler daha çabuk duruyor.

**Sonuç:** liman, dalga 17, ≈70 zombi; eski ve yeni sürüm dönüşümlü koşuldu.
- FPS 8–11'den 18–28'e çıktı.
- En kötü kare 170–190 ms'den 60–116 ms'ye indi.
- Hâlâ 60 FPS değil. Kalan yük animasyon ve çizimde; sıradaki öneriler `OPUS.md` tur 11 sonunda.

**Testler:** v17 65/65, wounds 19/19, default_map, perks, fire, split, firsts temiz. Ayrıntılar `OPUS.md`'de.


---

## Tur 12: RPG-7, bonus silahlar, el bombası, yüz düzeltmesi

**İstekler:**
- RPG-7.
- "RPG omzuna girmiş gibi" ve "yüz nakli olmuş gibi" düzeltmeleri.
- Zombileşmiş askerler RPG, güvenlikçiler el bombası taşısın; ölünce düşürsünler, ben alayım.
- Bombanın patlaması RPG'nin bir tık altında olsun.

**Yapılanlar:**
1. Prosedürel RPG-7: omuzda duruyor, iki el tutamakta, doldururken sol el yükleme ağzında.
2. Survivor eklemleri ve yüz dokusu düzeltildi. Yüz artık normal bir insan yüzü; deri dokusu CC0 MakeHuman, kaynaklar `game/cast_fix/CREDITS.md`'de.
3. Taşıyıcılar: 9 zombide bir, RPG ve bomba sırayla. Asker kask, yelek ve yedek roketle; güvenlik şapka ve "GÜVENLİK" yazılı yelekle geliyor.
4. Düşen silah üstünden geçince alınıyor: RPG +3 roket, bomba +3.
5. El bombası G / sağ tık ile atılıyor. Seker, yuvarlanır, fitili tüter, 1,75 sn sonra patlar (3,3 m, RPG'den küçük).

**Testler:** v17 65/65, wounds 19/19, perks, fire, split temiz. Yeni rpgfire ve bonus senaryoları geçti. Ayrıntı `OPUS.md`'de. Commit: `afdbd65`.

## Tur 13: Perk'ler ve power-up'lar

**İstek:** 12 yeni perk ve 5 power-up (liste `OPUS.md` tur 13'te).

**Perk'ler:**
- Seri Atış (×2 hız), Zırh Delici (her gövdeyi deler, ×3), Hızlı Doldurucu (×2), Hızlı Koşucu (+%35), Yenilenme (2 can/sn).
- Zehirli Mermi: 5 sn'de öldürür, yeşil parlar.
- Perk Uzmanı: 5 kart.
- Sağlam Doldurucu: doldururken hasar yok.
- Soğukkanlı: vuran 3 sn buzda felç.
- Bandaj: anında tam can.
- Yedek Silah: diğer silah da birlikte ateşler, hareket −%15.
- Salgın: zombiden zombiye yayılan hastalık.
- Eski Tetik Parmağı, Delici Mermi, Hızlı Eller ve Atlet'in yerine yenileri geldi; diğer eski perk'ler duruyor.

**Power-up'lar:**
- Yakında yoktan beliriyor, parlayıp dönüyor, üstünden geçince açılıyor, 5 sn'de alınmazsa kayboluyor. Her birinin kendi simgesi var; sağ üstte süre sayacı.
- Çeşitleri:
  - **Ağır çekim (6 sn):** zombiler yavaşlar.
  - **Kalkan (6 sn):** balon, dokunulmazlık, zombileri iter.
  - **Toplu felç (4 sn):** herkes buzda donar.
  - **Ejder nefesi (10 sn):** ×1,5, yakar, turuncu iz.
  - **Topçu ateşi (10 sn):** renkli duman ve işaret fişeği, ardından havan mermisi.

**Testler:** yeni `tests/opus/power_ups.gd` fails=0. Regresyon temiz (tablo `OPUS.md`'de).

**Exe:** `Brassfall_tur12_perk_powerup.exe`.

**Sorulacak:** "Yedek Silah"ı eş zamanlı ateş olarak yorumladım. Başka türlü istenirse değiştiririm.

---

## Tur 14

**İstenen:**
1. Matrix gibi ağır çekim, mermilerim de ağır çekimde gitsin.
2. Her aşamada bütün power-up'lar sırayla birer kez çıksın.
3. Perk kartları biraz küçülsün.
4. AK-47 sesleri verdiğim iki dosya olsun, üstüne efekt eklenmesin.

**Yapılan:**
- **Ağır çekim:**
  - mermiler 17 m/sn hızla süzülüyor;
  - pirinç mermi gövdesi ve arkasında genişleyen hava halkaları var;
  - ekran yeşile çekiliyor, sesler kalınlaşıyor;
  - giriş ve çıkış yumuşak.
- **Sıra:** her dalgada (hikâyede her bölümde) Ağır Çekim → Kalkan → Toplu Felç → Ejder Nefesi → Topçu Ateşi geliyor. İlki 5. sn'de, sonra 9'ar sn arayla.
- **Perk'ler:** önce hiç görülmeyenler geliyor; 20 perk'ün hepsi 7 seçimde görülüyor.
- **Kartlar:** %22 küçük.
- **AK-47:**
  - tek tık `sh`, basılı tutunca `FS`;
  - `FS` atış aralarındaki boşluklardan döngüleniyor, bırakınca kaydın kendi sonu çalıyor;
  - dosyalar birebir aynı; filtre, yankı, ses seviyesi ya da perde değişikliği yok.

**Testler:**
- Yeni `matrix` testi 17/17, yeni `ak_sound` testi 12/12.
- Regresyon (v17, wounds, default_map, perks, fire, bonus, rpgfire, power_ups) temiz.

**Exe:** `Brassfall_tur14_matrix_ak.exe`.

**Teyit gerekiyor:** AK ses dosyalarının lisansı. `CREDITS.md`'de "proje sahibi tarafından verildi" yazıyor.

## Tur 14b

**İstenen:** AK'nin atış hızını ses kaydının temposuna düşür.

**Yapılan:**
- AK artık dakikada yaklaşık 640 atış yapıyor (önce yaklaşık 870). Ses ve namlu ateşi aynı tempoda; AK'nin saniyedeki hasarı yaklaşık %26 azaldı.
- v16 ve v17 testlerindeki eski "AK rate 80 percent" kontrolü yeni değere güncellendi.

**Testler:** hepsi temiz.

**Exe:** `Brassfall_tur14b_ak640.exe`.

## Tur 14c

**İstenen:** ağır çekimde mermi büyümesin, beyaz halkalar olmasın, sadece normal beyaz iz kalsın.

**Yapılan:**
- Mermi gövdesi ve halkalar tamamen kaldırıldı.
- Ağır çekimde normal ince beyaz iz yavaşça gidiyor. Yeşil ekran ve ses perdesindeki düşüş duruyor.

**Testler:** matrix 15/15, power_ups 16/16, v17 65/65, default_map 18/18, ak_sound 13/13.

**Exe:** `Brassfall_tur14c.exe`.

## Tur 14d

**İstenen:** saçmalar alevin tam ortasından çıksın, hizalamalar düzelsin.

**Sebep:**
- Silah geri tepince alev namluyla birlikte kayıp dönüyordu, izler ise ateşlendiği noktada kalıyordu.
- İzin namluya yakın kısmı çok uzun bir mesafe boyunca soluktu; çizgiler alevin önünden başlıyormuş gibi görünüyordu.

**Yapılan:**
- Alev ateş yönünde sabit kalıyor, namlu ucunu izliyor.
- İzler ilk 0,1 sn namlu ucundan başlıyor ve her karede çiziliyor.
- Soluk kısım kısaldı; iz alevin içinden görünüyor.
- Ölçüm: kayma en fazla 0,9 piksel, açı farkı 0,7°'nin altında.

**Testler:** yeni `pellet_align` testi geçti; regresyonlar temiz. rpgfire bir kez tek seferlik bozuldu, iki yeniden koşuda 16/16.

**Exe:** `Brassfall_tur14d.exe`.

## Tur 15

**İstenen:**
- M4A1 ve altında T40 bomba atar: AK ile aynı özellikler, sağ tıkla bomba, etkisi el bombası gibi.
- Klasördeki yeni ses ve silahlar incelensin.
- Çift Uzi: hasar AK / 2, her biri AK × 2 hız.
- Ağır makineli: 100 mermi, hasar AK × 1,5, hız AK, koşma yavaş.
- Tur sırasında:
  - Çift Uzide kollar öne uzansın.
  - Kahramanın çenesi aşağı uzamış görünüyor.

**Yapılan:**
- **M4A1 · T40:** sahibin modeli. Sağ tıkla 40 mm bomba atıyor (6 adet, el bombası patlaması). M4A1 eldeyken el bombası `G` ile atılıyor.
- **Çift Uzi:** CC0 Mac-10 modeliyle, iki elde. Sırayla ateş ediyor; iki kol öne uzanmış.
- **Ağır makineli:** kodla çizildi, 100 mermi, hareket hızı %72.
- **Silah sesleri:** üç yeni silaha Cyber Apps paketinden (kaynak gösterildi).
- **Taşıyıcı zombiler:** yeni silahları taşıyıp düşürüyor.
- **Çene:** baş dikleştirmesinin büyük kısmı artık boyunda; çene doğal duruyor.
- **Reddedilen:** Negev/MG38 zip'i Call of Duty'den sökülmüş, kullanılmadı. Oyundaki "SAKIN MG38" adı "Hafif makineli" oldu.

**Testler:** yeni weapons15 35/35, bütün regresyonlar temiz, exe duman testi temiz.

**Exe:** `Brassfall_tur15.exe`.

**Onayın gereken:** M4A1 modelinin lisansı.

**Sıradaki öneri:** fotoğraftaki gibi zeytinlik zemini olan "Zeytinlik" haritası.

## Tur 16

**İstenen:**
- Haritalar "aynı vektörel çizimin farklı isimleri" gibi değil, fotoğraftaki gibi gerçeğimsi görünsün. Örnek: altın saatte Akdeniz yamacı, zeytinler, kuru ve yeşil ot, toprak patika.
- Tur sırasında: ağır makineliden pompalı saçmaları çıkıyor.

**Yapılan:**
- **Yeni harita "Zeytinlik":**
  - Poly Haven fotoğraf zeminleri: kuru ot, yeşil ot, taşlı patika.
  - Fotoğraf gökyüzü (HDRI), gölgeleri ve yansımaları o aydınlatıyor; filmic ton eşleme; alçak sıcak güneş.
  - Taranmış ağaçlardan zeytinler, sıra sıra bahçeler.
  - Gerçek ot fotoğraflarından ot öbekleri, çalılar, kuru dallar.
  - Patika kenarında örme taş duvarlar: alçak siper, mermiyi tutuyor.
- **Öbür haritalar** değişmedi. Bu turda kurulan yol (fotoğraf zemin, renk dengesi, HDRI, bitki seti) onlara da uygulanabilir.
- **Ağır makinedeki saçmalar:** sebep bulundu, "Yedek Silah" yeteneği öbür yuvadaki pompalıyı ateşliyor. Nasıl düzeltileceği soruldu, cevap bekleniyor.

**Testler:**
- Yeni grove16: 18/18.
- Bütün haritalarda gezinti temiz; Zeytinlik öbür haritalar kadar hızlı.
- Regresyonlar temiz. Tek istisna pellet_align: önceden de ara sıra düşen, zamanlamaya duyarlı bir test; bu tur daha sık düştü, not edildi.
- Exe duman testi temiz.

**Exe:** `Brassfall_tur16.exe`.

**Onayın gereken:** Yedek Silah için seçenek (A: pompalı hasarı aynı kalır ama eldeki silahın mermisi gibi görünür, önerilen; B: yetenek yalnız AK ile çalışır; C: sol elde ekstra tabanca).

**Sıradaki öneri:** aynı yolla Toz Ovası ve Kızıl Kanyon'u fotoğraf gerçekliğine taşımak.

## Tur 17

**İstenen:**
- "Machine gun sound effects" sesi ağır makineliye konsun, iyi ayarlansın.
- Bütün silahlar birbiri gibi ateş ediyor: pompalı taramalı olmuş, Uzi de aynı. Düzeltilsin.
- "Micro Uzi Sound Effects" sesi Uzi'ye konsun.

**Yapılan:**
- **Ateş modları:**
  - Sebep "Yedek Silah" yeteneğiydi. Öbür yuvadaki silahı, eldeki silahın namlusundan kendi hızında ateşliyordu: pompalıdan AK ya da ağır makineli mermileri, Uzi'den saçma çıkıyordu.
  - Yetenek artık hiç ateş etmiyor. Her silah yalnız kendi mermisini kendi hızında atıyor.
  - Yeni Yedek Silah: kılıftaki silah, öbürüyle ateş ederken kendiliğinden dolar. Yavaşlatma kaldırıldı.
  - Başka bir davranış istersen değiştirilir.
- **Ağır makineli sesi:**
  - Kayıttaki uzun seri, ıslık bandı temizlenerek kesildi.
  - Tek tetik: tek mermi ve yankısı. Basılı tutunca: kesintisiz seri. Bırakınca: yankı.
  - Silahın hızı kaydın hızına (0.108 s'de bir) ayarlandı. Böylece her mermi bir patlamaya denk geliyor.
  - Mermi hasarı artırıldı; saniyedeki hasar aynı.
- **Uzi sesi:**
  - Kayıttaki en temiz seri kesildi.
  - İki tabanca için iki ayrı ses var, biraz farklı perdede; çift Uzi gibi duyuluyor.
- **Eski sesler:** Uzi ve ağır makineli için eski Cyber Apps sesleri silindi. M4A1 olduğu gibi kaldı.
- **Lisans:** iki kaydın kaynağı ve lisansı bilinmiyor, yayından önce onayın gerekiyor (CREDITS'e yazıldı).

**Testler:**
- Yeni fire_modes17: 47/47.
  - Her silahın atış hızı ve mermisi, yeteneksiz ve Yedek Silah ile kontrol ediliyor.
  - Eski kodda aynı test 11 kontrolde düşüyor.
  - Ses davranışı da kontrol ediliyor.
- Bütün regresyonlar temiz.
- pellet_align eski kodda da aynı şekilde düşüyor; bu turla ilgisi yok.

**Video:** Tur17/silah_sesleri_ve_atis_modlari.mp4 (sesli).

**Exe:** `Brassfall_tur17.exe`. Duman testi temiz.

**Sıradaki öneri:**
- M4A1 için de senin vereceğin bir kayıtla aynı yöntem.
- AK'nın ses kodunu da yeni ortak `gun_take.gd`'ye taşımak.

## Tur 17b

**İstenen:**
- Uzi sesi güzelce mixlensin; tetiği bırakınca ses kesiliyor.
- Dalga 30'da oyun çok kasıyor.
- M4A1 için verilen sesler kullanılsın.

**Yapılan:**
- **Uzi:**
  - Kayıt çok kuru olduğu için bırakınca ses kesiliyordu. Doğal bir açık hava yankısı eklendi; artık seri bitince ~0.7 s'de sönüyor.
  - Bas, tiz ve sıkıştırma ile mixlendi.
  - Sağ Uzi sağdan, sol Uzi soldan duyuluyor.
- **Kasma (eski kodda da vardı):**
  - Yavaş karede her fizik adımı bütün zombileri yeniden pozluyordu. Artık karede en çok bir kez; oyun geride kalınca uzaktakiler daha seyrek.
  - İmleç nişanı karede 3 kez yerine 1 kez hesaplanıyor.
  - Silahlı zombi doğarken silahı sıfırdan kuruluyordu (115 ms'ye kadar donma). Artık oyun yüklenirken bir kez kuruluyor; doğuş 4-8 ms.
  - 70 zombide kare başına pozlama ~%57 azaldı.
- **M4A1:** verilen üç dosya da oyun seslerinden (CS:GO ve "90 farklı oyun" derlemesi). Telif yüzünden konmadı; M4A1 eski sesiyle kaldı.

**Not:** ölçüm sırasında senin oyunun, Chrome ve Cubase açıktı. fps sayıları bu yüzden oynak; sayılan iş üzerinden doğrulandı.

**Testler:**
- Yeni crowd_load17: 9/9.
- Öbür testler temiz; pellet_align bilinen sorun.

**Video:** Tur17/uzi_yeni_mix.mp4 (sesli).

**Exe:** `Brassfall_tur17b.exe`.

**Sıradaki öneri:** render tarafı. 70 zombide 1100-1700 çizim çağrısı var; uzak zombilerde gölge ve parça sayısı azaltılabilir.

## Tur 18 · v19.0

Tur 17b kod incelemesindeki 13 bulgu düzeltildi. Akıcılık çalışmaları, yeni görsel profiller, İkinci Nabız, elektrik kesintisi, son düşman kamerası ve isteğe bağlı kurallar [Tur 18 notlarında](TUR18.md) yer alıyor. Windows sürümünde 30. dalgada 70 enfektenin tamamı hareket etti. FBX okuma ve kapanış uyarıları sürüyor.
