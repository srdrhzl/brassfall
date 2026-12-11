# Fable 5.2 bağımsız incelemesi (dal `review/opus-brassfall-v18-8`, main 617e02a ile karşılaştırma)

İnceleme Fable 5.2 ile yapıldı. Sadece kodu okudu; oyunu derlemedi, çalıştırmadı, kodu değiştirmedi.

## Opus'un doğrulaması

Önemli bulguları kodda tek tek kontrol ettim:

| Bulgu | Durum |
|---|---|
| Ö1 README ile export | **Doğru.** Yeni `.webp`/`.ogg` için `.import` dosyası yok. Opus'un exe'leri eski pck'nin üstüne ham dosya bindirerek yapıldı; editörle export denenmedi. `Assets.texture` önce `ResourceLoader` ile yüklediği için çökme beklemiyorum, ama import varsayılanları (mipmap kapalı, sıkıştırma) görüntüyü bozabilir. Gerçek bir export ile denenmeli. |
| Ö2 Ateşte durunca yakın dövüş bağışıklığı | **Doğru.** Yanma hasarı `_damage_player` üzerinden geçiyor ve 0,7 s'de bir 0,66 s `immunity` veriyor. Tur 5'te Opus ekledi. |
| Ö3 İSABET yüzdesi | **Doğru.** İsabet saçma tanesi başına sayılıyor, atış tetik başına. Isınma atışları da sayaçta kalıyor. Dalda eklendi. |
| Ö4 Menü geçiş yarışı | **Doğru.** `_choose_map` tween'i `_show_backdrop`'u ekran durumuna bakmadan çağırıyor; `_launch` bu tween'i durdurmuyor. Denk gelmesi zor. |
| K1 `posmod` | **Doğru.** Tam sayı sürümü kullanılmış; `fposmod` olmalı. |
| K12 Paylaşılan 3 ışık | **Doğru.** Yakıt gölleri ve parlamalar aynı 3 ışığı paylaşıyor. |
| K15 Senin testlerin | **Doğru, ama notlarda yazıyor.** Değişiklikler `OPUS.md` içinde tur 2–3 bölümlerinde belirtilmiş. Ancak senin testlerin artık sadece klasik arenayı sınıyor; varsayılan harita olan toz ovası kapsanmıyor. |

**Tur 8'de düzeltildi:** Ö1, Ö2, Ö3, Ö4, K1, K12 ve K15 (Toz Ovası testi). Ayrıntı `OPUS.md`, tur 8.

Diğer küçük bulgular kontrol edilmedi; Fable'ın güven notlarıyla aşağıda duruyorlar.

---

# Brassfall `review/opus-brassfall-v18-8` bağımsız kod incelemesi

İncelenen aralık: `617e02a..0c176fb` (12 commit). Yalnızca okuma yapıldı; oyun derlenmedi ve çalıştırılmadı. Aşağıdaki her bulgu koddan okunarak çıkarıldı, çalışma anında doğrulanmadı. Güven düzeyleri buna göre verildi.

## Özet

- **Kritik (çökme / veri kaybı) düzeyinde bir hata bulmadım.** Parça (chunk) engel kaydı `_unload` içinde doğru geri alınıyor, `ModelKit.warm` iş parçacığı kullanımı pratikte güvenli, koşular arası statik durum (time_scale, ses kısma, pause, hayvan şablonları) temizleniyor.
- **En önemli risk dışa aktarma hattında:** yeni `.webp/.ogg/.fbx` dosyalarının `.import` dosyaları depoda yok ve yazarın exe'leri editörsüz, PCK üstüne ham dosya bindirilerek üretilmiş. README'deki resmi yol (`--import` + `--export-release`) ile üretilen exe farklı bir kod yolundan geçer (mipmap yok, iş parçacıklı çözme devre dışı). Birleştirmeden önce gerçek bir dışa aktarma ile bakılmalı.
- Oynanışta iki somut mantık sorunu var: ateşin içinde durmak yakın dövüş hasarına karşı neredeyse tam dokunulmazlık veriyor; sonuç ekranındaki "İSABET" yüzdesi pompalıda anlamsız.
- Geri kalanlar küçük: menü tween yarışları, `posmod` tam sayı kırpması, varillerin yeniden doğması, birkaç görsel/performans ayrıntısı.

---

## Önemli

### Ö1. README'deki dışa aktarma yolu, yazarın test ettiği yoldan farklı çalışır (mipmap yok, `warm()` devre dışı)
- **Yer:** `game/model_kit.gd:58`, `game/asset_io.gd:3-10`, `game/ground_photos.gd:19-25`, `game/fire_fx.gd:185-189`, `export_presets.cfg` (`export_filter="all_resources"`, `include_filter` içinde `*.webp/*.ogg/*.fbx` yok), `.gitignore`; iddia: `reviews/OPUS.md:134`, `:228`, `:887`.
- **Ne oluyor:** Dal 58 `.webp`, 35 `.ogg`, 2 `.fbx` ekliyor, hiçbirinin `.import` dosyası izlenmiyor (izlenen 12 `.import` yalnızca `game/art/cast/*.jpg`). `OPUS.md:134` exe'lerin "PCK üstüne dosya bindirilerek" üretildiğini söylüyor; yani yazarın exe'sinde bu dosyalar ham duruyor ve `Image.load` / `FBXDocument` yolu çalışıyor. README'deki yol izlenirse editör bunları içe aktarır ve PCK'ya yalnızca içe aktarılmış hâlleri girer:
  1. `ModelKit.warm` içindeki `FileAccess.file_exists(path)` dışa aktarılmış oyunda `false` döner (kaynak dosya PCK'da yok). İş parçacıklı çözme hiç çalışmaz; dokular `Assets.texture` → `load()` ile ana iş parçacığında tek tek yüklenir. `OPUS.md:887`'deki "494 ms → ≈100 ms" kazancı bu exe'de geçerli olmaz.
  2. Varsayılan doku içe aktarma ayarı `mipmaps/generate=false`. Zemin ve model shader'ları `filter_linear_mipmap_anisotropic` bekliyor; 512 px zemin fotoğrafı 2–2.5 m'ye yayılıp küçültülerek çizildiği için mipmap'siz hâlde hareket ederken kumlanma/parıldama beklenir. `asset_io.gd` yalnızca ham yolda `generate_mipmaps()` çağırıyor.
  3. Varsayılan `process/fix_alpha_border=true`, alfa kanalını veri olarak kullanan dokularda (zemin: yükseklik, model: metallik) alfa < 20 olan piksellerin RGB'sini komşudan kopyalar.
  4. Editörden çalıştırırken kaynak dosya diskte olduğu için `warm()` ham yolu kullanır, `GroundPhotos` ise içe aktarılmışı yükler: editör ve exe farklı davranır. Ayrıca içe aktarılmış bir yolu `Image.load` ile açmak hata ayıklama derlemesinde dosya başına uyarı basar.
  5. Renk: shader'lar dokuyu elle `pow(2.2)` ile çözüyor (`OPUS.md:778` çalışma anı dokuları için ölçülmüş). İçe aktarılmış dokuda aynı sonucun çıkıp çıkmadığı test edilmemiş; emin değilim, gözle kontrol edilmeli.
- **Tetikleyen senaryo:** Depoyu klonla, `godot --headless --path . --import`, sonra `--export-release "Windows Desktop"`; sınırsız bir haritada yürü.
- **Öneri:** Yeni dokular için `.import` dosyalarını depoya ekleyin (`mipmaps/generate=true`, `fix_alpha_border=false`, kayıpsız) ve `.gitignore`'a istisna koyun; ya da bu klasörleri bilinçli olarak içe aktarma dışı bırakıp ham dosyaları PCK'ya sokan bir yol seçin. Hangisi seçilirse seçilsin README yoluyla üretilmiş exe'de zemin, model ve hayvanlara bakın; `OPUS.md:134`/`:228` notlarını düzeltin.
- **Güven:** Orta. Kod yolları kesin; mipmap'siz görüntünün ne kadar rahatsız edici olacağı ve renk sonucu çalıştırmadan bilinemez.

### Ö2. Ateşin içinde durmak yakın dövüş hasarını neredeyse tamamen engelliyor
- **Yer:** `game/run.gd:3234-3238` (`fire_sting = 0.7; _damage_player(6)`), `game/run.gd:2152-2162` (`_damage_player` → `immunity = 0.66`), `_check_enemy_contact` (`if immunity <= 0.0`).
- **Ne oluyor:** Yanan yakıt oyuncuya 0.7 sn'de bir 6 hasar veriyor ve her seferinde 0.66 sn dokunulmazlık başlatıyor. Bu sürede zombi vuruşları (18/27/34), hayvan ısırıkları ve patlama hasarı `immunity>0` yüzünden yok sayılıyor. Oyuncu zamanın ~%94'ünde dokunulmaz; kalıcı bedel ~8.6 can/sn. Üstelik içeri giren zombiler de yanıyor.
- **Senaryo:** Kırmızı varil patlat, yakıt gölüne gir, sürünün ortasında dur.
- **Öneri:** Yanma hasarını `immunity`'ye dokunmayan ayrı bir yoldan uygulayın (doğrudan `player.hp` düşürüp `_play_hit`/HUD çağırın) veya ateş için ayrı bir sayaç kullanın.
- **Güven:** Yüksek (mantık); bunun istenen tasarım olup olmadığına sahibi karar verir. Yorum satırı ("the hit immunity paces it") bilinçli kullanıldığını gösteriyor ama yan etkisinden söz etmiyor.

### Ö3. Sonuç ekranındaki "İSABET" yüzdesi yanlış hesaplanıyor
- **Yer:** `game/run.gd:911` (`shots_fired += 1`, tetik başına), `:1409` ve `:1891` (`hits_landed += 1`, saçma başına ve delinen her gövde için), `game/main.gd:787`; ayrıca `game/run.gd:429-433` (`_warm_effects` içinde iki `_fire()`; `shots_fired` geri alınmıyor).
- **Ne oluyor:** Pompalı tek atışta 8 saçma (`TRIAL_PELLETS`) çıkarıyor; her isabet eden saçma bir "isabet" sayılırken atış 1 sayılıyor. `main.gd` oranı `minf(1.0, …)` ile kırptığı için pompalıyla oynayan biri neredeyse her zaman %100 görür. Delici mermi perki de tek atıştan birden çok isabet üretir. Isınma her koşuya 2 hayalet atış ekler.
- **Öneri:** İsabeti salvo başına bir kez sayın (koda zaten `last_hit_salvo` / `projectile.salvo` var) ve `_warm_effects` sonunda `shots_fired`'ı geri yükleyin.
- **Güven:** Yüksek.

### Ö4. Menüde `fader` ve arka plan için tween yarışları; dar bir pencerede koşunun kamerası çalınabilir
- **Yer:** `game/main.gd:576-597` (`_choose_map`), `:675-690` (`_launch`), `:204-227` (`_show_backdrop`), `:694-712` (`_start`).
- **Ne oluyor:** `_choose_map` 0.14 sn sonra `_show_backdrop(id)` çağıran, ardından `fader`'ı 0.45 sn'de açan bir tween kuruyor. `_launch` aynı `fader.color:a` üstünde ikinci bir tween başlatıyor; hiçbiri diğerini öldürmüyor ve `_show_backdrop` içinde `screen`/`run` koruması yok.
  - (a) Harita kartına tıklayıp ~0.6 sn içinde OYNA'ya basılırsa iki tween aynı alfa için çekişir; yükleme perdesi koşu kurulurken yarı saydam kalabilir.
  - (b) OYNA'ya basıldıktan sonraki ~0.2 sn içinde bir harita kartına tıklanırsa (`_launch` sayfayı kapatmıyor, kartlar tıklanabilir) `_show_backdrop` geri çağrısı `_start()`'tan sonra ateşlenir: koşu sürerken ikinci bir `EndlessWorld` kurulur ve `backdrop_camera.make_current()` koşunun kamerasını devralır. Ayrıca `_launch` beklerken "Hikâye" gibi bir düğmeye basılırsa `_start()` yine de çalışır.
- **Öneri:** `_launch` başında sayfa girişini kapatın (ör. `page.mouse_filter`/odak ya da `_clear_page()`), `_choose_map` tween'ini bir üye değişkende tutup `_launch`/`_start` içinde `kill()` edin, `_show_backdrop` başına `if screen in ["loading", "run"]: return` ekleyin.
- **Güven:** Mantık için yüksek, pratikte yakalanma olasılığı düşük (çok hızlı çift tıklama gerekir).

---

## Küçük

### K1. `_road_distance` içinde `posmod` tam sayı sürümü kullanılıyor
- **Yer:** `game/endless_world.gd:500-501`.
- **Ne oluyor:** GDScript'te `posmod` tam sayı alır; `point.x + 24.0` sıfıra doğru kırpılır (kayan nokta için `fposmod` gerekir). Yol mesafesi 1 m'lik basamaklarla ve asimetrik hesaplanır: yolun bir yanında kaldırımın dış 1 m'si (gerçek mesafe 6–7 m) "toprak" sayılır. Sonuç: gece haritasında o şeritte ayak sesi `earth`, mermi yüzeyi `EARTH` olur ve `_scatter` kaldırıma ot/çakıl serper; zemin shader'ı `mod` ile doğru çizdiği için görüntüyle uyuşmaz. `:1124-1135`'teki kullanımlar tam 24'ün katı olduğu için etkilenmez.
- **Öneri:** İki satırda `fposmod` kullanın.
- **Güven:** Yüksek (dil semantiği), etkisi küçük.

### K2. Parça yeniden yüklenince variller yeniden doğuyor; `chunk_unloaded` hiç bağlanmıyor
- **Yer:** `game/run.gd:1683-1697` (`_on_chunk_loaded`), `:1717-1720` (`prune_far`), `game/endless_world.gd:407-408`, `:955-956`.
- **Ne oluyor:** Parçalar görüşten yaklaşık 1–2 parça uzakta boşaltılıyor; objeler ise ayrı bir kuralla (40 m'de bir, `görüş + 46 m` ötesi) siliniyor. Parça yeniden yüklenince aynı tohumla aynı noktaya obje konuyor; tek koruma `props.clear_at(at, 1.6)`. Varil patlatılmış ya da itilmişse geri gelince yenisi doğar (2–3 parça uzaklaşıp dönerek sınırsız patlayıcı).
- **Öneri:** Obje doğurulan parça anahtarlarını bir kümede tutun; isterseniz `chunk_unloaded` ile o parçanın objelerini kaldırın.
- **Güven:** Orta-yüksek.

### K3. Perk kartı kapandıktan sonraki 0.5 sn içinde duraklatılırsa `Engine.time_scale` düşük kalıyor
- **Yer:** `game/run.gd:3202-3214`.
- **Ne oluyor:** `time_scale` 0.35'e çekilip koşuya bağlı (duraklatılabilir) bir tween ile 1.0'a döndürülüyor. Bu sürede Esc'ye basılır, pencere odağı kaybedilir ya da Q ile kartlar yeniden açılırsa tween durur; duraklatma menüsü ve kart animasyonları (ve kartın 0.4 sn'lik tıklama kilidi) 2–3 kat yavaş akar. Koşu silinince `_exit_tree` düzeltiyor, kalıcı değil.
- **Öneri:** Tween'i `set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)` ile kurun ya da `_pause`/`_open_perks` içinde `Engine.time_scale = 1.0` yapın.
- **Güven:** Orta.

### K4. `_finish_corpse_bakes`: pişirme `null` dönerse anahtar hatası ve sahipsiz rig
- **Yer:** `game/run.gd:2230-2237`.
- **Ne oluyor:** `CorpseBake.finish` `null` dönerse iş `corpse_bakes`'ten siliniyor ve yalnızca o kayıt düşürülüyor; rig `queue_free` edilmiyor (`remains` altında kalır). Aynı anahtarla bekleyen başka bir kayıt varsa sonraki turda `corpse_bakes[key]` bulunmaz ve her karede betik hatası verir.
- **Senaryo:** Yalnızca iş parçacığındaki `_skin` hata verirse (ör. beklenmeyen kemik indeksi); normalde olmaz.
- **Öneri:** `null` dalında rig'i serbest bırakın ve aynı anahtarlı bütün bekleyenleri düşürün; `corpse_bakes.get(key)` ile koruyun.
- **Güven:** Mantık yüksek, olasılık düşük.

### K5. Zemin shader'ında koşullu dal içinde `texture()` çağrısı
- **Yer:** `game/endless_world.gd:142`, `:149-156` (`if (mask_b > 0.001) layer(...)`).
- **Ne oluyor:** Piksel başına değişen bir koşulun içinde örtük türevli örnekleme GLSL'de tanımsızdır; maske sınırında (özellikle stil 4'te yol/kaldırım kenarı ve stil 1'de 6 m'lik karo sınırları) yanlış mip seviyesinden tek piksellik çizgi çıkabilir. Sürücüye bağlıdır.
- **Öneri:** Türevleri dal dışında alıp `textureGrad` kullanın ya da ikinci katmanı koşulsuz örnekleyin.
- **Güven:** Düşük-orta (çalıştırmadan görülemez).

### K6. sRGB tutarsızlığı: `fire_fx` `source_color`, zemin ve modeller elle `pow(2.2)`
- **Yer:** `game/fire_fx.gd:23`, `game/endless_world.gd:86-88`, `game/model_kit.gd:25-27`; `reviews/OPUS.md:778-782` bunu kabul ediyor.
- **Ne oluyor:** Aynı tür (çalışma anında yüklenen) doku iki farklı varsayımla okunuyor. Notlar alevlerin "gözle ayarlandığını" söylüyor; Ö1'deki içe aktarma yolu değişirse alevlerin tonu da değişebilir.
- **Öneri:** Tek bir kural seçin (ipucu yok + elle çözme) ve alev sabitlerini buna göre bir kez ayarlayın.
- **Güven:** Düşük (yalnızca tutarsızlık; görsel etkiyi doğrulamadım).

### K7. Hava parçacık kutusu uzak yakınlaştırmada ekranı örtmüyor
- **Yer:** `game/endless_world.gd:691-701` (yarı genişlik 38 m, yer sıçraması 26 m), `game/run.gd` `ZOOM_RANGE = (0.55, 3.2)`.
- **Ne oluyor:** Yakınlaştırma ~2×'in üstünde görünen yarı genişlik 38 m'yi aşıyor (3.2×'te ~60 m); kar/yağmur/külün kare sınırı ekranda görünür.
- **Öneri:** Kutu boyutunu ve parçacık sayısını `view_radius`'a bağlayın ya da sınırsız haritalarda en uzak yakınlaştırmayı düşürün.
- **Güven:** Orta (hesapla; görmedim).

### K8. Banliyö haritasında bahçe ağacı evin içine düşebiliyor
- **Yer:** `game/endless_world.gd:1139-1149`.
- **Ne oluyor:** Ağaç bahçe merkezinden eksen başına ~4.67 m uzağa konuyor; ev yarı boyutları 5.25 × 4.5 m'ye kadar çıkıyor ve merkez ±0.8 m kayıyor. Büyük evlerde gövde duvarın/çatının içinden çıkar.
- **Öneri:** Ağacı ev dikdörtgeninin dışına itin ya da çakışıyorsa atlayın.
- **Güven:** Orta.

### K9. Radar ve kombo etiketi her karede gereksiz iş yapıyor
- **Yer:** `game/hud_fx.gd:299` (her karede `add_theme_color_override` → etiket yeniden biçimlenir), `:444-488` (`queue_redraw` her karede; düşman başına 2 `draw_circle`).
- **Ne oluyor:** Uyumluluk çizicisinde her daire ayrı bir çokgen komutu. 72 canlı düşman (`LIVE_LIMIT`) + hayvanlarla karede ~150–200 ek çizim çağrısı, 144 Hz'de.
- **Öneri:** Radarı 15–20 Hz'de yenileyin ya da noktaları `draw_rect` ile çizin; rengi yalnızca kombo değişince ayarlayın.
- **Güven:** Düşük-orta (maliyeti ölçmedim).

### K10. Patlama devi tek seferde öldürüyor, kor patlaması öldürmüyor
- **Yer:** `game/run.gd:1192-1197` (`_explode` → koşulsuz `_kill`), karşılaştırma `:3111-3116` (`_ember_burst` devlerde can düşürüyor).
- **Ne oluyor:** 7 kat canlı dev, bir varil ya da roketle anında ölüyor; "dev anlık ölümleri savuşturur" kuralı (`:1441`) patlamalarda uygulanmıyor.
- **Güven:** Kod için yüksek; tasarım tercihi olabilir.

### K11. `body_cells` ceset kaybolsa da kalıyor
- **Yer:** `game/run.gd:2620-2623`, temizlik yalnızca sınırsız haritada `:1724-1728`.
- **Ne oluyor:** Klasik arenada hiç temizlenmiyor; `remains.stamp` kalabalık karoda eski cesedi değiştirince hücreler yine kalıyor. Uzun koşuda boş zeminde "ceset" ayak sesi çalar.
- **Güven:** Orta.

### K12. Üç ışık hem parlamalar hem yakıt gölleri için paylaşılıyor
- **Yer:** `game/fire_fx.gd:16` (`LIGHTS := 3`), `:455`, `:481-484`.
- **Ne oluyor:** Her yakıt gölü 6–9 sn bir ışık tutuyor. Zincirleme üç varilden sonra gelen patlamaların parlaması ve dördüncü gölün ışığı sessizce atlanıyor.
- **Güven:** Yüksek (mantık).

### K13. Klasik arenada objeler denize savrulabilir
- **Yer:** `game/physics_props.gd:28-38` (sonsuz `WorldBoundaryShape3D` zemin), `:136-146`.
- **Ne oluyor:** Objeleri kıyıda tutan bir sınır yok; patlama ile `shore_z` ötesine uçan varil su yüzeyinde durur, oyuncu ulaşamaz.
- **Güven:** Düşük-orta (kıyı kayalarının çarpışmasına bakmadım).

### K14. Yalnızca hata ayıklama derlemesinde görülecek geçerlilik boşlukları
- `game/physics_props.gd:125` — `_burst(body: RigidBody3D)` zamanlayıcıdan çağrılıyor; varil fitil süresinde `prune_far` ile silinmişse tipli parametreye serbest bırakılmış nesne gider ve hata basılır (işlev zaten çalışmamalıydı, zararsız).
- `game/physics_props.gd:137-146`, `:162-166`, `:199-204` — `blast`, `index_props`, `clear_at` `is_instance_valid` denetlemiyor. Bugün objeler yalnızca listeden çıkarılarak siliniyor, bu yüzden sorun yok; başka bir yerden `queue_free` edilirse kırılır.
- `game/fire_fx.gd:308-311` — `warm()` 0.2 sn'lik zamanlayıcıya `self` yakalayan lambda bağlıyor; koşu 0.2 sn içinde silinirse hata basar (testlerde olabilir).
- **Güven:** Orta.

### K15. Sahibin testleri değiştirilmiş
- **Yer:** `tests/v16_verify.gd`, `tests/v17_verify.gd`, `tests/preview187.gd`, `tests/render_crowd.gd`, `tests/wounds184.gd`, `tests/wrist.gd`.
- **Ne oluyor:** Hepsine `main.map_id = "classic"` eklendi; varsayılan harita artık `dust` (`world_maps.gd` `DEFAULT`). Sahibin regresyon testleri varsayılan oyun yolunu (sınırsız dünya) kapsamıyor. `v17_verify.gd:78` yakınlaştırma beklentisi (`zoom_level==4` → `pow(ZOOM_STEP,3)`) ve `:266` (`creatures.clear_all()`) de değişti.
- **Güven:** Yüksek (bilgi amaçlı).

---

## İş parçacığı güvenliği ve kaynak ömrü (bulgu yok, notlar)

- `ModelKit.warm` (`game/model_kit.gd:53-80`): görevler `_decoded`'ın ayrı indekslerine yazıyor, dizi görevler sürerken yeniden boyutlanmıyor, ana iş parçacığı `wait_for_group_task_completion` ile bekliyor. Biçimsel bir garanti değil ama pratikte güvenli. Tek uyarı Ö1: dışa aktarılmış exe'de bu yol hiç çalışmayabilir.
- `CorpseBake` (`game/corpse_bake.gd`): iş parçacığı yalnızca önbellekteki dizileri okuyor, sonuç tamamlanınca okunuyor; `_exit_tree` bekleyen görevleri bekliyor. Sorun görmedim.
- `EndlessWorld._unload` (`:398-409`) hücre kayıtlarını ve çarpışma gövdelerini doğru kaldırıyor.
- `_process_burning` (`run.gd:3245`) serbest bırakılmış anahtarları, aynı tikte ölüm işlendiği için nesne silinmeden temizliyor; sıra değişirse tipli `for` hata ayıklama derlemesinde kırılır (kırılgan ama bugün doğru).

## İncelenmeyen alanlar

- Oyun çalıştırılmadı: performans, shader derlemesi, görsel sonuçlar ve `OPUS.md`'deki ölçümler doğrulanmadı.
- `game/perk_icons.gd`, `game/ui_theme.gd`, `tests/opus/*` (yalnızca `model_convert.gd` başlığına bakıldı).
- `game/endless_world.gd`: yer şekli işlevlerinin çoğu okundu ama her birinin çarpışma/görsel ölçüsü tek tek doğrulanmadı; zemin shader'ında normal döndürme (`s2.xy`) matematiği doğrulanmadı.
- Jolt ragdoll ayarları ve `death_visual.gd`'nin değişmeyen kısmı; devlerin (1.9 ölçek) ölüm/ikiye bölünme görselleri.
- `mocap_zombie.smooth_clip` çıktısının animasyon kalitesi; kare başına pozlama ile seyreltilmiş pozlama arasındaki geçişler yalnızca mantık olarak izlendi.
- Hikâye modu uçtan uca; kumanda girdisi; ikili `.res` modelleri, ses dosyaları ve lisans/CREDITS içerikleri.
- `ModelKit._mean` kare olmayan ya da RGB8/RGBA8 dışı dokularda (şu an böyle doku yok).
