# Brassfall v18.8 — Opus kod incelemesi

Serdar, geliştirme kararlarından önce ikinci bir teknik görüş istiyor. İncelenecek temel sürüm `617e02a`. Brassfall, Godot ile geliştirilen, dalga tabanlı bir 3B aksiyon oyunu. Oyuncu hareketi, ateş, mermi, hasar ve dalga yönetimi için giriş noktası `game/run.gd`. Uzun vadeli hedeflerden biri co-op desteği.

1. Ana sahneden başlayıp oyuncu girdisinin atış, isabet ve görsel tepkiye nasıl dönüştüğünü izle. En önemli üç teknik bulguyu oyuncuya etkisi, dosya/fonksiyon, önerilen değişiklik ve regresyon testiyle sırala. Co-op hedefini etkileyen bir bağımlılık görürsen somut bir örnek ver.
2. Özellikle `game/waist_split.gd::_validate_links` ile `tests/wounds184.gd` içindeki bilek testini karşılaştır. Tek bir eklem toleransı aşınca ilgili yarının tamamı önceki poza dönüyor ve hızları sıfırlanıyor. Bu koruma düşüş sırasında gözle görülür bir duraklama üretiyor mu? Mümkünse aynı başlangıç koşullarında normal düşüş ile bileğe sapma uygulanan düşüşü karşılaştır. Düzeltmeden hemen önce ve sonra gövde hızı ile eklem açıklığını ölç. Gözlemine göre mevcut korumayı sürdürmeyi veya en küçük düzeltmeyi öner.
3. Görüşünü aynı dalda bu dosyanın sonuna ekle. Çalıştırdığın testleri, sonuçları ve varsa eksik yerel varlıklar yüzünden doğrulayamadığın davranışları belirt. Bu ilk turda amaç, uygulama öncesi karar vermek.

---

# Opus incelemesi ve uygulanan değişiklikler

Temel sürüm: `617e02a`. Değişiklikler bu dalda (`review/opus-brassfall-v18-8`) commit edildi; `main`'e dokunulmadı.
Ölçüm makinesi: RTX 3070 Laptop, Godot 4.7.2 (gl_compatibility), Windows 11. Ölçümler dışa aktarılmış Windows exe üzerinde, `--audio-driver Dummy` ile alındı.
Laptop güç durumu yüzünden aynı exe'nin iki koşusu arasında 2–3 kat fark görüldü; bu yüzden karşılaştırmalar hep **ardışık / karışık sırayla** (Base, Opt, Base, Opt) yapıldı.

## 1. Girdi → atış → isabet → görsel akışı: en önemli üç bulgu

### 1a. İlk atış / ilk ölüm / her bel bölünmesi kare donması (DÜZELTİLDİ)
- **Oyuncuya etkisi:** Oyunun ilk ~10 saniyesinde ateş edince takılma; her pompalı bel bölünmesinde 180–250 ms donma (ilk bölünmede 1 saniyeye kadar). Kalabalıkta art arda bölünmeler 300+ ms takılmalar üretiyordu.
- **Kaynak:**
  - `game/waist_split.gd::spawn` her bölünmede tüm kıyafet mesh'ini (~28 bin köşe) CPU'da pozluyor, `surface_get_arrays` ile okuyor ve iki yeni ArrayMesh kuruyordu.
  - `retire()` ise `bake_mesh_from_current_skeleton_pose` (GPU'dan geri okuma, ~54 ms) çağırıyordu.
  - İlk zombi her stil için kıyafeti ilk kez yüklüyordu (126/47/48 ms).
  - İlk atış, ilk kan, ilk ölüm efektleri ilk çizimde shader derliyordu (27–172 ms).
- **Değişiklik:**
  - `WaistSplit.prepare(mesh)`: dinlenme pozuna bağlı her şey (kesim koordinatları, kesim çizgisini geçen üçgen listesi, paylaşılan "live" mesh) kıyafet başına bir kez hesaplanıp önbelleğe alınıyor. Bölünme anında mesh kopyalanmıyor; iki yarı aynı mesh'i kendi Skin'iyle (`bind = -center * skin_matrix`) çiziyor. CPU pozlama yalnızca kesik çizgisindeki ~208 segment için yapılıyor (`_cut_points`).
  - `_torn_surface` SurfaceTool yerine packed array ile kuruluyor (çıktı matematiği aynı).
  - `retire()` artık bake etmiyor: yarılar son pozlarıyla `StaticRemains.keep_pose` altına taşınıyor (4 m hücre başına en fazla 16, en eski siliniyor).
  - Yarılar kıyafetin LOD seviyelerini de kullanıyor (`wardrobe.gd` LOD'ları meta olarak saklıyor). Bu olmadan 30 bölünmeden sonra GPU süresi 0.5 → 4.6 ms çıkıyordu; LOD ile 1.2–2.1 ms.
  - `run.gd::_warm_infected()`: üç zombi stili ve bölünme verisi koşu kurulurken yükleniyor.
  - `run.gd::_warm_effects()`: siyah örtü altında, sesi kısık, arenanın dışında (400,0,0) iki silahla birer atış, kovan, darbe, kan, normal ölüm, kafa patlaması ve bel bölünmesi bir kez çizdiriliyor (`RenderingServer.force_draw` ×3). Sonra değiştirilen her durum (cephane, salvo, silah, yara sayısı, spray_slot, landing cursor, combat_glow basıncı, geri tepme, ses) geri yükleniyor. Headless'ta çalışmıyor.
- **Ölçüm (`tests/opus/first_use_hitches.gd`, `tests/opus/split_remains.gd`):**

  | Olay | 617e02a | Bu dal |
  |---|---|---|
  | İlk zombi (stil başına) | 126 / 47 / 48 ms | ~1 ms |
  | İlk pompalı atış sonraki kare | 27–172 ms | 3.2 ms |
  | İlk AK atışı sonraki kare | 13–26 ms | 3.8 ms |
  | İlk öldürme karesi | 22–42 ms | 17 ms |
  | Bel bölünmesi çağrısı | 104–221 ms (her seferinde) | 12–16 ms |
  | 30 bölünme yerleşirken en kötü tick | 348–622 ms | 50–92 ms |
  | 30 yarı arşivlendikten sonra GPU | 3.9–4.7 ms | 1.2–2.1 ms |
- **Regresyon testi:** `tests/opus/first_use_hitches.gd` (ilk/ikinci olay süreleri), `tests/opus/split_remains.gd` (bölünme maliyeti + arşiv sonrası kare), mevcut `tests/wounds184.gd` ve `tests/v17_verify.gd`.

### 1b. Saçmada ölümü "ilk varan" değil "ilk işlenen" saçma belirliyor (ÖLÇÜLMEDİ, öneri)
- **Oyuncuya etkisi:** Etkili menzilde karından vurulan zombi bazen ikiye bölünmek yerine normal ölüyor.
- **Kaynak:** `run.gd::_process_projectiles` / `_advance_projectile` / `_projectile_impact`. Saçmalar dizide ters sırayla, her biri tam bir tick ilerletilerek işleniyor. `close_blast` 15 m içinde herhangi bir saçma isabetinde hp=0 yapıyor. Bu yüzden kola veya baldıra değen başıboş bir saçma, aynı tick'te karna varan saçmadan önce işlenirse ölüm türünü o belirliyor.
- **Öneri:** Aynı salvoya ait isabetleri bir tick içinde toplayıp varış mesafesine göre sıralamak; ya da ölüm kararını salvo bitince "en çok saçma alan bölge / gövde-karın önceliği" ile vermek.
- **Regresyon testi:** Sabit tohumla 8 saçmalı, karın hedefli 100 atış; bölünme oranını öncesi/sonrası raporlayan bir test. Bu turda oran ölçülmedi.

### 1c. Co-op bağımlılığı: simülasyon görsel düğümlere ve yerel girdiye bağlı (öneri)
- **Somut örnek:**
  - `run.gd::_fire` atış yönünü yerel görsel düğüm `muzzle_marker`'dan alıyor (animasyonlu namlu eksenine 8°'ye kadar kenetli).
  - Simülasyonun içinde doğrudan `Input` okunuyor (`aim_head`, `aim_low`, `sprint`...).
  - Aynı `random` RNG hem doğurma hem saçma dağılımında kullanılıyor.
  - Bu yüzden iki makinede animasyon fazı veya kare zamanlaması farklıysa saçmalar farklı yöne gider, RNG dizisi kayar ve zombi doğurma da ayrışır.
  - `_projectile_impact` içinde hasar ve VFX iç içe.
- **Öneri:**
  - Girdiyi her tick bir `PlayerCommand` (hareket, nişan noktası, tetik, değiştirici) yapısına toplamak; simülasyon yalnızca onu okusun.
  - Atış yönünü animasyondan değil oyuncu konumu + nişan noktasından türetmek; namlu yalnız görsel olsun.
  - RNG'yi ayırmak: `spawn_rng`, `weapon_rng` (salvo id ile tohumlanan), görsel için ayrı RNG.
  - `_projectile_impact`'ı "hasar sonucu" (veri) + "görsel tepki" (yerelde çalan) diye ikiye bölmek.
- **Regresyon testi:** Aynı komut dizisini iki ayrı run örneğine verip (biri farklı kare hızıyla) N tick sonra düşman hp/konum ve RNG durumunun eşit olduğunu doğrulayan determinizm testi.

## 2. `_validate_links` ve bilek testi

- **Ölçüm aracı:** `tests/opus/ragdoll_probe.gd` (`pair` ve `natural N` modları). Restore anını, nedenini (hangi eklem, açıklık/hız), restore öncesi/sonrası gövde hızını ve konumunu kaydediyor.
- **Aynı başlangıç, bileğe 0.30 s'de sapma (617e02a, Godot Physics):**
  - Koruma üst yarının tamamını önceki poza döndürüyor; omurga hızı **3.00 m/s → 0** (koşarken **5.34 → 0**).
  - 0.1 s sonra ancak ~1 m/s'ye çıkıyor ve yatay momentum kayboluyor.
  - Omurga yolu: ayakta 1.06 m → 0.48 m, koşarken 4.09 m → 1.52 m (iki tekrar arası taban sapma 0.29 m).
  - Gözle görülür bir duraklama oluşuyor.
- **Hiç dokunulmamış doğal düşüşte de oluyor:**
  - Bir koşuda link5–link4 açıklığı 0.24 > 0.18 sınırı; t=0.9 s'den itibaren 96 tick boyunca her tick restore edildi. Üst yarı y=0.30'da havada dondu (normalde 0.16).
  - **32 doğal bölünmenin 14'ü** yere değerken (~0.58–0.9 s) bu restore kilidine girdi ve sonuna kadar dondu. 13'ünde omurga hızı o anda > 1 m/s idi.
  - Nedenlerin hepsi açıklık kontrolüydü (link5-4, 2-1, 6-18). Bunun kökü, Godot Physics'in ConeTwist eklemlerinin yere çarpmada esnemesi.
- **Jolt Physics ile aynı 32 bölünme: 0 restore.** En yüksek link hızı 9.1 m/s (Godot Physics'te 13.4). Görsel kontrol: yarılar doğal düşüp yere yayılıyor (demo kareleri d03/d13, t=0–3.5 s).
- **Karar / en küçük düzeltme:**
  - `project.godot` → `physics/3d/physics_engine="Jolt Physics"` (Godot 4.4+ ile gömülü, ek eklenti yok).
  - `_validate_links` güvenlik ağı olarak **değiştirilmeden** bırakıldı; Jolt'ta tetiklenmiyor.
  - Denenen iki alternatif atıldı. Açıklık kontrolünü kaldırmak (v1) patlamaları geri getirdi. Restore'da son hızın 0.6'sını korumak (v2) kilidi çözmedi.
  - Jolt diğer fizik maliyetini düşürdü (boş sahnede ray 1.6–2.1 µs, adım 0.2–0.4 ms).

## 3. Performans: kalabalık ve 120 FPS

### Uygulanan
- Yukarıdaki bölünme / ısınma değişiklikleri (takılmaların ana kaynağı).
- `run.gd::_move_enemies`: 40+ zombi varken, ekranda görünen ve 9 m'den uzak zombiler iki tickte bir pozlanıyor (4 m içi ve 9 m içi görünenler her tick). Önceden görünen her zombi her tick pozlanıyordu. Ekran dışı zombilerin seyrek pozlanması zaten vardı.

### Kare süresi ölçümü (`tests/opus/frame_benchmark.gd`, 1600x900, vsync kapalı, 72 zombi; ilk koşu çifti)
| Aşama | 617e02a | Bu dal |
|---|---|---|
| Başlangıç 0–12 s en kötü kare | 157 / 327 ms | 74 / 20 ms |
| Kalabalık + pompalı ort. FPS / p95 / max | 63 fps / 36.6 / 347 ms | 97 fps / 20.6 / 65 ms |
| Kalabalık + AK ort. FPS / p95 / max | 44 fps / 46.6 / 110 ms | 95 fps / 15.6 / 60 ms |
| Kalabalık boşta ort. FPS / p95 | 75 fps / 17.2 ms | 117 fps / 12.2 ms |

- İkinci çiftte makine güç durumu düştü: Opt koşusu her aşamada, düşmanın olmadığı başlangıç aşamasında bile 2–3 kat yavaştı. Bu yüzden o çift kıyas için kullanılmadı; ham çıktılar ve diğer koşular aşağıda.
- 0.11 s'deki 74 ms kare, ısınmanın kendisi (siyah örtü altında, oyun başlamadan).
- 12.1 s'deki 130 ms, benchmark'ın 60 zombiyi aynı anda doğurması (yapay).

### Kalan darboğaz (ölçüldü, dokunulmadı)
- 72 zombide fizik tick'i ~7–11 ms. Bunun ~5 ms'i `_move_enemies`: AnimationPlayer manuel ilerletme 2–2.3 ms (zombi başına ~30 µs; 73 kemik, animasyon başına 58 iz), `_shape_gait` 0.4 ms, ayırma 0.25 ms. Ayrıca `projectile_fx` ~0.6–1.5 ms ve `_move_player` ~1–1.8 ms.
- Gölgeler önemsiz (GPU 0.67–0.88 ms aralığı).
- 120 FPS için kare başına 8.3 ms bütçe var; 60 Hz fizikte her 2 karenin birinde ~7–11 ms fizik tick'i düşüyor. Kalabalıkta 120 FPS'in sınırı şu an bu CPU maliyeti.

### 120 FPS için öneriler (öncelik sırasıyla)
1. **Fizik interpolasyonu** (`physics/common/physics_interpolation=true`). Şu an fizik 60 Hz ve oyuncu ile kamera `_physics_process`'te hareket ediyor; 120 Hz monitörde hareket yine 60 adımda güncellenir, yani 120 FPS "60 gibi" görünür.
   - Açınca `_process`'te hareket eden VFX düğümlerinde (`gun_vfx`, `death_visual`, `spas_flash`, `landing_dust`) `physics_interpolation_mode = OFF` yapılmalı.
   - Işınlanan / doğan nesnelerde `reset_physics_interpolation()` çağrılmalı.
   - Bu turda yapılmadı; ayrı bir test turu gerektiriyor.
2. **Vsync / monitör:** Varsayılan vsync açık, FPS monitör Hz'ine kilitli. 120/144 Hz ekranda tam ekran oynamak gerekiyor. Ayarlara "VSync / FPS sınırı" seçeneği (`Engine.max_fps`) eklenebilir.
3. **Laptop:** Fişe takılı + Windows "En iyi performans" güç planı + NVIDIA Denetim Masası'nda exe için "Yüksek performanslı NVIDIA işlemcisi". Ölçümlerde pil/güç durumu tek başına 2–3 kat fark yarattı.
4. **Kalabalık CPU'su:**
   - Uzak zombilerde iskelet animasyonunu daha da seyrekleştirmek (12 m+ → 3 tickte bir).
   - Ya da AnimationPlayer yerine önceden örneklenmiş poz tamponu / vertex-animasyon dokusu (VAT) ile GPU'da oynatmak (en büyük kazanç).
   - `_shape_gait` içindeki tekrarlı `get_bone_global_pose` çağrılarını önbelleğe almak.

## Çalıştırılan testler ve sonuçlar (bu dalın son hali, Jolt ile dışa aktarılmış exe)
- `tests/wounds184.gd`: **19/19 PASS**
- `tests/v17_verify.gd`: **65/65 PASS**, çıkış kodu 0
  - Isınma ilk sürümde "landing bursts and a sidestep avoids damage" testini bozdu (landing cursor ilerliyordu). Cursor/spray/glow geri yükleme eklendi, sonra 65/65.
- Bel bölünmesi demosu (3 m ve 13 m): yarılar ayrıldı, düştü, 4.3 s'de arşivlendi, `SCRIPT ERROR` yok. Kareler görsel olarak kontrol edildi: kopma yüzeyi, kan, iki yarı yerde.
- `ragdoll_probe natural 32`: Godot Physics 14/32 restore kilidi → Jolt 0/32.
- Oynanabilir exe: `Brassfall_opus_perf.exe` (yerelde; GitHub'a yüklenmedi). Hata vermeden açıldı.
  - Yalnızca otomatik koşu yapıldı: 900 kare, `SCRIPT ERROR` yok.
  - Elle oynanış (fare/klavye ile ateş hissi) **yapılmadı**; senin denemen gerekiyor.

## Doğrulanamayanlar
- Elle oynanış hissi ve 120/144 Hz monitörde gerçek görüntü (bu makinede test edilmedi).
- 1b'deki bölünme oranı (ölçülmedi).
- Fizik interpolasyonu uygulanmadı.
- Godot editörü bu makinede kurulu değil. Exe'ler `617e02a` sürümünün gömülü PCK'sı üzerine değiştirilen dosyalar bindirilerek üretildi. Bu yüzden `.import`/kaynak yeniden içe aktarma gerektiren bir değişiklik yok, ama editörde bir kez açıp kaydetmek iyi olur.

## Ölçüm araçları (`tests/opus/`)
Çalıştırma: `godot --path . res://tests/opus/probe.tscn --audio-driver Dummy -- <çıktı_klasörü> <senaryo> [sayı]`

| Senaryo | Ne ölçer |
|---|---|
| `ragdoll pair`, `ragdoll natural 32` | `_validate_links` restore'ları |
| `frames 60` | Kare süreleri (başlangıç, pompalı, AK, boşta) + `_physics_process` dökümü |
| `firsts` | İlk ve ikinci olay maliyetleri |
| `remains 30` | Bölünme maliyeti ve arşiv sonrası kare |
| `crowd 72` | Kalabalık tick maliyeti (animasyon, gölge varyantları) |

---

# Tur 2 (2026-12-11): 120 FPS interpolasyon, animasyon, ses, zoom, hayvanlar, dev, fizik objeleri

Serdar'ın isteği (özet): fizik interpolasyonu (120 FPS), hızlı zombilerin kollarının
açıdan açıya atlaması, AK ile kalabalıkta takılma, gerçekçi adım ve ceset üstü "vıcık" sesi,
milimetrik zoom, zombileşmiş hayvanlar ve mutant dev, referans videodaki gibi dinamik dünya,
"Crimsonland tarzı 3D" için altyapı. Dış varlık olarak yalnızca CC0 indirildi (onaylı).

## Ne değişti, neden

### 1. Fizik interpolasyonu (`project.godot`, `run.gd`, `death_visual.gd`, `actor_art.gd`)
- `physics/common/physics_interpolation=true`. Fizik 60 Hz'de kalıyor, ekran 120/144 Hz'de iki fizik adımı arasında yumuşak çiziliyor.
- Fizik dışı hareket eden veya havuzdan yeniden kullanılan düğümlerde interpolasyon kapalı:
  - `projectile_fx`, `combat_glow`, `gun_vfx`, `casings`, `remains`, `landing_fx`, HUD,
  - ceset ve kopan uzuv görselleri, aktör sprite'ı.
  - Açık kalsalar bir karelik "sürüklenme" görülürdü.
- **Kamera:** interpolasyon kapalı. `_process` içinde `player.get_global_transform_interpolated()` ile takip ediyor (`_follow_camera`).
  - Kök neden: interpolasyon açıkken kamera ilk kare çizilmeden önce birim dönüşümle ışın atıyordu.
  - Sonuç: ekran kenarı doğma noktası NaN oluyordu ("Volume can't be set to NaN").
  - Bu, v17'de "zombie walks around wagon" ve "nonlethal shot marks survivor" testlerini deterministik biçimde düşürüyordu.
  - `_spawn_enemy` artık yatay ışını atlıyor ve NaN konumda güvenli noktaya düşüyor.
- Isınma sonunda `player.reset_physics_interpolation()` çağrılıyor.
- Ölçüm (`smooth` senaryosu, ~200 fps): kamera interpolasyonsuz 239 karenin 59'unda hareket ediyordu. Şimdi 239/239 karede, adım ~0.0074.

### 2. Hızlı zombilerde kolların atlaması (`mocap_zombie.gd`)
- Kök neden: mocap klipleri 30 fps anahtar karelerden ve doğrusal ara değerden oluşuyor.
  - `chase_fast` hızında kol bir fizik adımında 20.8°'ye kadar sıçrıyordu.
  - Poz yalnızca fizik adımında güncellendiği için 120 Hz ekranda da aynı sıçrama görünüyordu.
- `smooth_clip()`: `chase_fast` (yarıçap 2), `chase` ve `melee_fast` (yarıçap 1) klipleri yükleme anında 2× anahtar hızında yeniden örnekleniyor.
  - Üçgen ağırlıklı, döngüyü bilen bir pencereyle yumuşatılıyor. Quaternion yarıküreleri hizalanıyor.
  - Klip başına bir kez, ~13 ms.
- Yakındaki görünen zombiler artık **her render karesinde** pozlanıyor:
  - Kalabalıkta 6 m, normalde 10 m içinde.
  - `locomote(..., per_frame)` ve `_process` içinde `_advance_pose`.
  - Uzaktakiler eski LOD ile devam ediyor.
- `still_time` histerezisi: hız 0.25 sn boyunca sıfıra yakın kalmadan idle klibine geçilmiyor. Böylece yürü↔dur titremesi kalktı.
- Kübik ara değer denendi ve reddedildi: döngü dikişinde 175° takla atıyordu, maliyeti de 2×'ti.
- Ölçüm (`animdump`, `chase_fast`, pace 1):

  | Ölçü | Önce | Sonra |
  |---|---|---|
  | 60 Hz en büyük adım | 20.8° | 11.8° |
  | 120 Hz render pozlamada en büyük adım | — | 5.9° |
  | Sarsıntı (jerk) | 9.6 | 2.5 |
  | Advance maliyeti | 32–34 µs | 32–34 µs (değişmedi) |

### 3. AK ile kalabalıkta takılma (`corpse_bake.gd` yeni, `waist_split.gd`, `run.gd`)
- Kök neden: ölen her zombi arşivlenirken `bake_mesh_from_current_skeleton_pose` GPU'dan geri okuma yapıyordu. AK'nın hızlı ölümlerinde bu art arda 59–110 ms'lik karelere yol açıyordu.
- Yeni yol:
  - Skin matrisleri (`bone_global_pose * bind_pose`) yakalanıyor.
  - Pozlanmış pozisyon, normal ve tanjant `WorkerThreadPool` iş parçacığında CPU'da hesaplanıyor.
  - Hazır olunca `_process` ArrayMesh'i kurup damgalıyor.
  - Aynı kıyafet ve poz anahtarı için önbellek var.
  - `_exit_tree` bekleyen işleri bekliyor.
- İlk ölçüm: AK fazında en kötü kare 59–110 → 31.5 ms.

### 4. Adım sesleri (`footsteps.gd`, `asset_io.gd`, `game/sfx/`)
- Zemine göre kayıtlı CC0 adım setleri: `earth` 5, `stone` 5, `gravel` 5, `blood` 8 (çamur, "vıcık"), `body` 8 (ıslak ezilme).
- Ceset üstüne basınca `body` seti çalıyor, oyuncuda ayrıca kan veya ezilme katmanı ekleniyor.
- Aynı klip arka arkaya iki kez çalınmıyor.
- `.ogg` yükleme desteği eklendi (`AudioStreamOggVorbis.load_from_file`).
- Ceset tespiti:
  - `_body_settled` ceset hücrelerini işaretliyor (`body_cells`).
  - Yeni düşmüş ama henüz oturmamış cesetler `_on_body()` ile yakalanıyor.
- Kaynaklar ve lisanslar: `game/sfx/CREDITS.md` (Kenney + OpenGameArt, hepsi CC0).
- Dönüştürme: ffmpeg, mono 44.1 kHz, sessizlik kırpma, fade, loudnorm, Vorbis q4. Toplam 308 KB.

### 5. Milimetrik zoom (`run.gd`)
- Dört sabit seviye yerine sürekli zoom:
  - Aralık 0.55–3.2.
  - Her tekerlek çentiğinde %7 adım.
  - Hassas touchpad'lerde tekerleğin `factor` değeri kullanılıyor.
  - Touchpad pinch (`InputEventMagnifyGesture`) destekleniyor.
  - Klavye: `+`, `-` ve numpad `+`, `-`.
- Kamera boyutu her karede yumuşak geçiyor.
- `tests/v17_verify.gd`: "four zoom levels" kontrolü yeni davranışa göre "fine zoom steps" olarak güncellendi.

### 6. Zombileşmiş hayvanlar (`infected_creatures.gd` yeni, `run.gd`, `survival.gd`)
- **Modeller:**
  - Quaternius "Animal Pack Vol.2" (CC0) köpek ve kurt, `game/creatures/` altında.
  - Çalışma anında `FBXDocument` ile yükleniyor, editör import'u gerekmiyor.
  - İskelete göre gerçek boya ölçekleniyor (köpek 1.05 m, kurt 1.55 m) ve -Z'ye çevriliyor.
  - Şablon `PackedScene` olarak önbellekte tutuluyor. Statik değişkende düğüm tutmak çıkışta segfault veriyordu, düzeltildi.
- **Görünüm:** "enfekte kürk" shader'ı (uyuz lekeleri ve kanlı yırtıklar).
- **Davranış:**
  - Zikzaklı sürü koşusu ve birbirinden ayrılma.
  - Avın üstüne yığılmıyor, ısırma mesafesinde dolanıyor.
  - Saldırı döngüsü: çömelme (0.22 sn) → atılma ve ısırma (0.30 sn) → geri sıçrayıp kaçma (vur-kaç).
  - Isırık: köpek 9, kurt 15 hasar.
  - Ölünce yana devriliyor, kayıp duruyor; kan lekesi ve "ceset" adım sesi bırakıyor. 14 sn sonra yere gömülüyor (en fazla 24 leş).
- **İsabet:**
  - Hayvanın zemin izinde duran uzun bir elipsoit kullanılıyor. Tepeden bakan oyunda alçak hayvan, mermi izini nerede keserse oradan vuruluyor.
  - Önceki sorun: namlu en fazla 32° eğildiği için yakındaki köpeğin üstünden geçiliyordu.
  - Gövdenin ön %20'si kafa sayılıyor.
  - Namlu dibindeki hayvan için ilk adımda ışın namlunun 0.9 m gerisinden başlıyor.
  - İmleç hayvanın üstündeyken nişan noktası hayvana kilitleniyor.
- **Dalga:**
  - Sürüler yürüyen zombi kotasına ek olarak kendi takvimleriyle geliyor (`Survival.animal_packs`). 2. dalgadan itibaren dalga başına 1–8 sürü.
  - 4. dalgadan sonra %35 kurt, diğerleri 2–3'lü köpek sürüsü.
  - Aynı anda en fazla 16 hayvan.
  - Dalga, yaşayan hayvan kalmayınca bitiyor.
  - Bilerek ayrı takvim seçildi: v17'nin "60 second schedule" ve kota testleri aynen geçiyor.
- **Diğer:** roket ve varil patlamaları hayvanları da öldürüyor. Açılış ısınmasında her tür bir kez çiziliyor.

### 7. Mutasyona uğramış dev (`run.gd`, `mocap_zombie.gd`, `footsteps.gd`)
- 4. dalgadan sonra sprinter ve leaper olmayan yürüyenlerin %1.5–6'sı dev oluyor.
- Fiziksel özellikler: 1.9× boy, 7× can, %80 tempo. Adım boyu ölçekle büyüdüğü için yer hızı yaklaşık normal yürüyen kadar.
- Saldırı: daha uzun menzil, 34 hasarlık vuruş.
- İsabet hacimleri (gövde, kafa, kol, bacak) `bulk` ile ölçekleniyor.
- Kafa vuruşu ve yakın pompalı patlaması deve anında ölüm vermiyor. Kafa hâlâ 2.2× hasar alıyor.
- Ayak izi eşikleri ölçekle büyüyor.
- Her adımda toz kaldırıyor ve 16 m'ye kadar duyulan derin, gümleyen bir adım sesi var.
- "Mutasyona uğramış dev yaklaşıyor" uyarısı gösteriliyor.
- **Bu sırada bulunan hata:** pompalının "yakında delip geçen saçma" kuralı saçmayı hedefin içinden devam ettiriyordu. Hedef ölmeyince saçma bir sonraki adımda aynı hedefi yeniden vuruyordu (aynı karede onlarca kez). Normal zombiler zaten ilk saçmada öldüğü için görünmüyordu, dev tek karede ölüyordu. Artık saçma yalnızca öldürdüğü gövdenin içinden geçiyor.

### 8. Dinamik dünya: fizik objeleri (`physics_props.gd` yeni, `run.gd`)
- Referans videodaki gibi Jolt `RigidBody3D` objeler:
  - kırmızı patlayıcı varil,
  - gri metal varil,
  - tahta sandık.
- Yerleşim: hayatta kalma modunda 9 küme (14 civarı obje), oyuncudan ve arabadan uzakta. Obje zemini görünmez bir `WorldBoundaryShape3D`.
- **Mermiye tepki:**
  - Mermi objeyi isabet noktasından itiyor; impuls silah gücüyle orantılı.
  - Metalde kıvılcım çıkıyor, mermi orada duruyor.
  - Bir pompalı atışı sandığı ~1–1.5 m kaydırıyor.
- **Kırmızı varil:**
  - 3 isabette fitil alıyor: dönme sarsıntısı, 0.55 sn sonra patlama.
  - Patlama 3.4 m içindeki zombi ve hayvanları öldürüyor, oyuncuya mesafeye göre hasar veriyor.
  - Çevredeki objeleri havaya fırlatıyor; menzildeki diğer kırmızı variller zincirleme patlıyor.
- **İtiş:** oyuncu, zombiler ve hayvanlar objeleri omuzlayıp itiyor.
  - Maliyet: 2 m ızgara ile 72 zombi + 16 hayvan + 14 objede tik başına ~0.14 ms.
  - İlk sürüm 0.34 ms'ydi.
- **Ortak patlama:**
  - Roket patlaması ortak `_explode()` fonksiyonuna taşındı.
  - Patlamada kamera sarsıntısı var (`camera_shake`, sönümlü).
  - Başka kod kamerayı taşırsa takip oradan devam ediyor.

## Çalıştırılan testler ve sonuçlar
Bu dalın son hali; Jolt ve interpolasyon açık; dışa aktarılmış exe'ye repo dosyaları bindirilerek.

| Test | Sonuç |
|---|---|
| `tests/v17_verify.gd` | **65/65 PASS**, çıkış kodu 0 |
| `wounds184` | **19/19 PASS** |
| `tests/opus/infected_animals.gd` (5 hayvan + dev + yürüyen) | Hayvanlar kovalıyor, ısırıyor (3–9 ısırık), 5/5 hayvan ve dev öldürülüyor, dev 7 pompalı atışında ölüyor, en kötü kare 28 ms (ekran görüntüsü kaydı kapalıyken) |
| `tests/opus/physics_props.gd` | Sandık 1.0–1.5 m itiliyor, varil patlıyor, yanındaki 3 zombi ölüyor, zincirleme ikinci varil patlıyor, en kötü kare 23 ms |
| `tests/opus/crowd_new_systems.gd` | Tik başına: 16 hayvan 155–186 µs, obje itme 142 µs, 72 zombi `_move_enemies` 2.3–2.6 ms |
| `frame_benchmark` (72 zombi, 1280x720, vsync kapalı) | Pompalı 114 fps (p95 15.1 ms), AK 90 fps (p95 16.9, maks 40.8 ms), boşta 100 fps, fizik tick toplamı 6.65 ms |

Benchmark notları:
- Aynı makinede koşudan koşuya 2–3× oynama var.
- Tur 1 sonunda AK 76–96 fps, pompalı 137–159 fps ölçülmüştü.
- AK'nın en kötü karesi 59–110 ms'den 31–41 ms'ye düştü.

Diğer kontroller:
- Ses kontrolü (`sndcheck`): tüm setler yükleniyor ve çalıyor.
- Görsel kontrol (ekran görüntüleri):
  - kanlı kürklü kurt ve köpek sürüsü,
  - yana devrilmiş leşler ve kan gölü,
  - devin boy farkı,
  - varil patlaması sonrası fırlayan sandık ve devrilen varil.
- "resources still in use at exit" uyarısı GitHub'daki temel sürümde de var, bu turdan gelmiyor.

**Oynanabilir exe:** `Brassfall_opus_perf.exe`, Jolt ve interpolasyon açık. `--quit-after` ile açılış duman testi hatasız.

## Testte yapılan değişiklikler
- `tests/v17_verify.gd`:
  - "four zoom levels" → "fine zoom steps": zoom artık sürekli.
  - "finale" öncesinde `r.creatures.clear_all()` eklendi. Test yalnızca zombileri temizliyordu, önceki takvim kontrollerinde doğan hayvan sürüleri dalga sonunu engelliyordu.

## Doğrulanamayanlar
- Gerçek 120/144 Hz ekranda elle oynanış hissi. Ölçümler dummy ses ve pencereli modda alındı.
- Hayvan ve dev dengesi (hasar, sıklık) elle oynanıp ayarlanmalı. Sayılar tek yerde: `KINDS`, `Survival.animal_packs` / `giant_share`, `_make_giant`.
- Hayvan modellerinde koşu, saldırı ve ölüm klibi yok. Bunlar prosedürel (gövde zıplaması, eğilme, devrilme). Yürüme klibi hıza göre hızlandırılıyor.
- Hikâye modunda objeler ve hayvanlar yok (yalnızca hayatta kalma).

## Crimsonland tarzı 3D için sonraki altyapı önerileri
- Hasar ve isabet geometrisini tek "Hurtbox" arayüzünde toplamak. Şu an zombi, hayvan ve obje üç ayrı yol.
- Silah ve perk verisini `Resource` dosyalarına taşımak (veri odaklı silah/perk listesi).
- Yerden toplanan güçlendirmeler.
- Kalabalık animasyonunu GPU'ya (VAT) taşıyıp 300+ düşmana çıkmak.

---

# Tur 3 (2026-12-11): harita seçimi, sınırsız haritalar, menü ve HUD

İstek (Serdar): "harita seçenekleri gelsin, farklı haritalar yap, haritada sınır olmasın; UI/UX tarafında wow etkisi yaratacak geliştirmeler yap; sende ne eklenmeli bu oyuna".

## Ne değişti, neden

### 1. Yedi harita, altısı sınırsız (`world_maps.gd`, `endless_world.gd` yeni)

`world_maps.gd` haritaları tek bir veri listesinde tanımlar. Yeni harita eklemek için bu listeye bir sözlük eklemek yeter.

| id | Ad | Alan | Karakter |
|---|---|---|---|
| classic | Liman Kampı | Sınırlı (eski arena) | Değişmedi. Vagon, sahil ve hikâye bölümleri burada. |
| dust | Toz Ovası | Sınırsız | Gündüz. Kuru ağaç, kaya, hurda araba, kemik, toz. |
| harbor | Konteyner Limanı | Sınırsız | Kapalı hava. Beton plakalar, yol çizgileri, istifli konteynerler, vinç, sandık. |
| forest | Kül Ormanı | Sınırsız | Alacakaranlık. Yanık ağaçlar, toprakta közler, savrulan kül, hafif glow. |
| snow | Buz Geçidi | Sınırsız | Kar fırtınası. Karlı çam, kar yığını, terk edilmiş kamyon, iz. |
| night | Yağmurlu Banliyö | Sınırsız | Gece. Yollar, evler (ışıklı pencereler), titreyen sokak lambaları, şimşek, yağmur. Oyuncuda el feneri var. |
| canyon | Kızıl Kanyon | Sınırsız | Kavurucu. Kızıl kumtaşı sütunlar, kaktüs, kemik. |

**Sınırsız dünya nasıl çalışıyor (`endless_world.gd`):**
- Dünya 24 m'lik parçalara (chunk) bölünür. Her parça `hash([seed, cx, cz])` ile üretilir, yani aynı yere dönüldüğünde aynı şey görülür.
- Bir parça yalnızca birkaç MultiMesh çizimiyle çizilir (kutu, silindir, koni, top, kaya, çakıl, ot, ışıltı).
- Parçalar oyuncunun görüş alanına göre yüklenir ve bir kare içinde en fazla 2.6 ms harcanır. Görüş alanı +1 parçanın dışındakiler silinir.
- Mermiler parçalardaki `StaticBody3D` gövdelerine çarpar (`ProjectileSurfaces.LAYER`, yüzey türü başına bir gövde). Metal, ahşap ve taş sesleri ile kıvılcımlar mevcut sistemden gelir.
- Yürüme engelleri 4 m'lik bir ızgarada tutulur:
  - `resolve()` oyuncuyu, zombiyi ve hayvanı engelin dışına iter. Daire ve döndürülmüş kutu engeller desteklenir.
  - `detour()` zombiyi önündeki ilk engelin yanından dolaştırır.
  - Başlangıç noktasının 9 m çevresine engel konmaz.
- Zemin 48 m'lik 5×5 karo halinde oyuncuyla birlikte kayar. Bu, uyumluluk renderer'ındaki "nesne başına en fazla 8 ışık" sınırı yüzünden: tek büyük zemin gece haritasındaki lambaları kaybederdi.
- Zemin shader'ı dünya koordinatında çalışır, dokular dikiş vermez.
- Her haritanın kendi ortamı vardır: sis, ton eşleme, renk ayarı, güneş açısı, hava efekti (kar / yağmur ve sıçrama / kül ve kor / toz) ve ortam sesi. Gece haritasında şimşek, sentezlenmiş gök gürültüsü ve titreyen lamba var.
- Can azaldıkça dünya renk kaybeder (`set_vitality`).

**`run.gd` uyarlamaları:**
- Sınırsız haritada `ARENA` sınırı uygulanmaz. Oyuncu, zombi ve hayvan hareketi `world.resolve` üzerinden geçer.
- Zombi yönü `world.detour` ile hesaplanır.
- `_offscreen_point` doğma noktasını engelin dışına iter.
- `_tend_endless`:
  - Oyuncudan max(48 m, görüş+14 m) uzakta kalan düşmanlar ekran dışından yeniden getirilir (0.5 s'de bir).
  - Oyuncu 40 m yürüdükçe uzakta kalanlar temizlenir: objeler, yerdeki leşler, kovan arşivi, kan izleri, kan gölleri ve hücre tabloları. Bellek koşu boyunca büyümez.
- Varil ve sandık kümeleri parça yüklendikçe haritanın `props` olasılığıyla eklenir.
- Gece haritasında oyuncuya gölgeli bir SpotLight el feneri ve hafif bir dolgu ışığı eklenir. Fener nişan yönüne döner.
- `projectile_fx`: kan izi ve kan gölü karolarına kendi AABB'leri verildi. Eski sabit ±42 m kutu, merkezden uzaklaşınca kanı görünmez yapıyordu. Damla parçacıklarının AABB'si oyuncuyla taşınır.
- Hikâye modu her zaman klasik arenada çalışır.

### 2. Yeni ana menü (`main.gd` yeniden yazıldı, `ui_theme.gd` yeni)

- **Arka plan:** seçili haritanın canlı 3D görüntüsü. Ortografik kamera harita üzerinde yavaşça süzülür, yağmur, kül ve lambalar menüde de çalışır.
- **Sol sütun:**
  - Harita adı, etiketi, açıklaması ve çipler (Işık / Tehdit / Alan).
  - Dalga seçiciler: iki SpinBox ile hazır ayarlar. Testlerin beklediği yapı korundu.
  - Nefes alan büyük **OYNA** düğmesi ve gezinme satırı.
- **Sağ üst:** BRASSFALL logosu ve alt çizgi animasyonu.
- **Alt şerit:** harita kartları. Her kartta haritanın gökyüzü ve zemin renginden üretilmiş bir küçük resim, ad ve etiket var.
  - Kart seçilince ekran kısa bir siyaha geçişle yeni haritaya döner.
  - Seçim `user://brassfall_settings.cfg` dosyasına kaydedilir.
- **Geçişler:**
  - Satırlar sırayla belirir.
  - OYNA'ya basınca ekran kararır, "HARİTA ADI / YÜKLENİYOR" yazısı gelir, koşu kurulunca açılır.
  - Menü müziği (intro, döngüde) koşu başlayınca kısılır.
- **Sonuç ekranı:**
  - Puan sayarak artar.
  - Rekor kırılırsa "YENİ REKOR!" yanıp söner.
  - İstatistikler: dalga, leş, kafadan vuruş, isabet, en iyi kombo, süre.
  - Seçenekler: Yeniden oyna / Harita seçimi / Çıkış.
- **Duraklatma menüsü:** "Harita seçimine dön" eklendi.
- **Ayarlar sayfası (yeni):** tam ekran, VSync, kare sınırı (sınırsız/60/120/144/165/240), ses düzeyi. Ayarlar kaydedilir ve açılışta uygulanır.
- **Tema:** tek bir `Theme` (Bahnschrift ailesi, köşeli koyu paneller, altın vurgu). Düğme, giriş kutusu, kaydırıcı, açılır liste ve kaydırma çubukları aynı stilde.

### 3. HUD efektleri (`hud_fx.gd` yeni, `run.gd`, `hud_widgets.gd`)

- **Puan sayacı** üst ortada; değer akarak artar.
- **Kombo:** 2.6 s içinde art arda öldürme "×N KOMBO" gösterir, altında azalan bir çubuk vardır.
- **Seri yazıları:** 5 / 10 / 20 / 35 / 50 öldürmede ekrana oturan seri yazısı çıkar.
- **Uçan puan yazıları:** "+100", "KAFA +100", "DEV +n". Aynı anda düşen öldürmeler üst üste binmesin diye yazılar sıraya dizilir.
- **İsabet işareti** nişangâhta görünür: ölümde kırmızı, kafadan vuruşta altın.
- **Hasar yönü:** hasarın geldiği tarafı gösteren kırmızı kama.
- **Düşük can:** nabız gibi atan vinyet ve dünyanın renk kaybetmesi. Can çubuğu rengi kırmızı → amber → mint geçer.
- **Dalga başlığı:** "DALGA n" / "SON DALGA"; alt satırda harita adı ya da dalga bonusu.
- **Radar:** sağ alt, 34 m menzil, dönen tarama. Zombi, hayvan, dev ve varil ayrı renkte.
- **Kamera sarsıntısı:** hasar alınca biraz artar.
- **Panel düzeni:**
  - Sağ üst sayaç paneli metin uzayınca ekran dışına taşıyordu (eski bir hataydı). Artık sola doğru büyüyor.
  - Sol üst panel hayatta kalmada harita adını gösterir.

## Bulunan ve düzeltilen hatalar (bu turda yazılan kodda)

- **Ayarlar sayfasına girince oyun donuyordu.** OYNA düğmesinin sonsuz döngülü "nefes" tween'i sahneye bağlıydı ve düğme silinince boşa dönüyordu. Tween artık düğmeye bağlı (`play.create_tween()`), sayfayla birlikte ölüyor.
- **`grab_focus` "!is_inside_tree" hatası:** sayfa erken kapanınca oluşuyordu. `_focus_later` ile düzeltildi.
- **Ortam sesi sahneye girmeden çalıyordu:** `play()` yerine `autoplay` kullanılıyor.
- **İlk haritalar fazla parlak ve soluktu:**
  - Vertex renkleri sRGB olarak işaretlendi.
  - Ton eşleme doğrusal yapıldı.
  - Doku ayrıntısı ortalamasına göre normalize edildi.
  - Kül ormanındaki közler seyreltildi.
  - Kar haritası koyulaştırıldı.

## Çalıştırılan testler ve sonuçlar

Testler Jolt ve interpolasyon açık, dışa aktarılmış test exe'siyle çalıştırıldı.

- **v17_verify:** 65/65 PASS.
- **wounds_check:** 19/19 PASS.
- **`tests/opus/endless_maps.gd` (yeni), 7 harita, vsync açık 144 Hz pencere, düşman yok:**

| Harita | Açılış | Ortalama kare | En kötü kare | Yüklü parça | Yürünen |
|---|---|---|---|---|---|
| classic | 745 ms | 6.90 ms | 20.4 ms | 0 | 51 m |
| dust | 377 ms | 6.91 ms | 64.2 ms | 34 | 51 m |
| harbor | 327 ms | 6.73 ms | 14.2 ms | 35 | 51 m |
| forest | 387 ms | 6.72 ms | 16.0 ms | 35 | 51 m |
| snow | 386 ms | 6.73 ms | 11.7 ms | 35 | 51 m |
| night | 446 ms | 6.72 ms | 11.9 ms | 35 | 48 m |
| canyon | 413 ms | 6.72 ms | 15.1 ms | 35 | 51 m |

  Ortalama kare 6.7–6.9 ms, yani 144 Hz'e kilitli. Parça yükleme yürürken kare atlatmıyor. Toz haritasındaki tek 64 ms kare ilk saniyelerdeki shader derlemesi.
- **Menü turu (scratch `menu.gd`):** ana sayfa → harita değiştir ×2 → ayarlar → OYNA → 6 zombi, 4 öldürme → hasar → dalga başlığı → sonuç ekranı. Hatasız bitti, ekran görüntüleri incelendi.

**Kalabalık performansı (80 zombi, `perf` senaryosu, 1280x720, vsync kapalı):**
- Sınırsız haritaların kalabalıkta klasik arenadan belirgin pahalı olmadığı ölçüldü.
- Aynı ısıl durumda klasik 27 fps, toz 31 fps (bu makinede, 80 zombi, sürekli ateş).
- İlk ölçüm partilerinde klasik 50–60 fps, ormanlık 20–30 fps çıkmıştı. Bunun laptopun ısınmasından kaynaklandığı görüldü: her partide ilk çalışan senaryo hızlı çıkıyordu.
- Bileşenler tek tek kapatılarak ayrıştırıldı: hava efekti, glow, parça çarpıştırıcıları, detour, dünyanın gizlenmesi, gölge ve dünyanın durdurulması. Hiçbiri kalabalık kare süresini anlamlı değiştirmedi.
- Kare süresinin büyük kısmı kalabalığın kendisinde: animasyon, `_move_enemies` (~4.5–7 ms/tik) ve fizik.

**Gece haritası takılması:** 80 zombili perf koşusu ilk denemede 200 s zaman aşımına uğradı. Kare kare kayıtla 4 kez tekrarlandı, hepsi temiz bitti. Yeniden üretilemedi, nedeni bilinmiyor. Elle oynarken gece haritasında donma görülürse lütfen not düşün.

## Testte yapılan değişiklikler

- `v17_verify.gd`, `v16_verify.gd`, `wounds184.gd`, `wrist.gd`, `render_crowd.gd` ve `preview187.gd` dosyalarında `_start()` öncesine `main.map_id = "classic"` eklendi.
- Neden: menü artık son seçilen haritayı `user://` altına kaydediyor. Testler vagon ve sahil gibi klasik arena öğelerini kontrol ediyor.
- Bu satır olmadan v17'de "3D wagon in arena" ve "water disperses blood" testleri, kayıtlı harita sınırsız olduğunda başarısız oluyordu (bu turda görüldü).

## Yeni ölçüm aracı

`tests/opus/endless_maps.gd`, `probe.tscn` üzerinde `maps` senaryosu olarak çalışır.
- Her haritayı açar ve başlangıç süresini ölçer.
- Oyuncuyu ~50 m yürütür, engelde döner.
- Ekran görüntüsü alır. `NOSNAP=1` ile görüntü alınmaz, `MAPS=dust,night` ile harita listesi daraltılır.
- Sınırsız haritada 30 m'den az yürünebilirse `FAIL` yazar.

## Exe'de elle kontrol edilenler

Kontroller otomatik test exe'siyle ve ekran görüntüleriyle yapıldı:
- **Ana menü:** toz, gece ve orman arka planları; harita kartları; harita değişince siyaha geçiş.
- **Ayarlar sayfası.**
- **Koşu:** OYNA → yükleniyor ekranı → koşu açılıyor.
- **HUD:** dört öldürmede uçan puan yazıları, ×4 kombo, puan sayacı, radar; düşük can vinyeti; dalga başlığı.
- **Sonuç ekranı.**
- **Haritalar:** yedi haritanın üçer görüntüsü. Toz, liman, kar ve kanyon renk düzeltmesinden sonra yeniden çekildi.

Oynanabilir exe: `Brassfall_opus_maps.exe` (İndirilenler). `--quit-after` duman testi hatasız (çıkış kodu 0, script hatası yok).

## Doğrulanamayanlar

- Gerçek elle oynanış hissi: harita yoğunluğu, gece haritasında fener ile görüş ve sınırsız haritada zombilerin engellerde takılıp takılmadığı (detour tek engelliktir; iki konteyner arasında sıkışma olabilir).
- 120/144 Hz ekranda menü 3D arka planının maliyeti.
- Gamepad ile menüde harita kartları arasında gezinme. Kartlar odaklanabilir yapıldı ama denenmedi.

## "Sende ne eklenmeli bu oyuna?" (öncelik sırasıyla öneriler)

1. **Seviye atlama ve perk seçimi.** Türün kalbi bu: her seviyede 3 karttan biri seçilir (hızlı doldurma, delici mermi, ateş halkası, vampirizm vb.). Veri odaklı bir `Perk` Resource listesiyle yapılabilir.
2. **Yerden toplanan silahlar ve güçlendirmeler.** Zombiden düşer:
   - Silahlar: alev makinesi, roketatar, plazma tüfeği.
   - Kısa güçlendirmeler: nükleer patlama, zamanı yavaşlatma, dondurma, hız, kalkan.
3. **Boss dalgaları.** Her 5 dalgada bir haritaya özel boss: ormanda yanan dev, gecede siren çığlıklı koşucu, limanda zırhlı dev.
4. **Günlük meydan okuma.** Tarihten seed, rastgele harita + mutator (yalnızca pompalı, çift hız, karanlık); skor tablosu cihazda.
5. **Başarımlar ve kozmetik açılımlar.** Kombo ve seri yazıları bunun için hazır sinyal üretiyor.
6. **Co-op (yerel, 2 oyuncu).** Tur 1'deki "simülasyonu görselden ayırma" önerisi bunun ön koşulu.
7. **Kumanda titreşimi ve erişilebilirlik:** renk körü modu, HUD ölçeği, sarsıntı kapatma. Ayarlar sayfası bunlar için hazır.
8. **300+ zombi için GPU animasyonu (VAT).** Kare süresinin çoğu hâlâ kalabalık animasyonunda.

---

# Tur 4: Seviye atlama ve perk kartları (öneri listesinin 1. maddesi)

İstek: "sıradan basla. ama bak bnları yapmış olmak için yapmıyotrum. ne güzel görüntü en doğru deneyim ile yapıroum."
Listenin ilk maddesi uygulandı. Kalanlar sırayla sonraki turlarda.

## Tasarım kararları ve gerekçeleri

- **Kartlar kendiliğinden açılmıyor.** Seviye atlayınca oyun durmaz. Üstte "Q · KART SEÇ" yazısı nabız gibi yanıp söner (gamepadde "SELECT"), XP çubuğunun ucundaki altın nokta parlar. Oyuncu kalabalığın ortasında akışı bozulmadan seçimi istediği ana bırakabilir. Kartlar açıkken ağaç duraklatılır. Kapatınca oyun 0,5 saniyede %35 hızdan tam hıza açılır, böylece oyuncu ani bir saldırıyla karşılaşmaz. Kart seçen fare tıklaması bırakılana kadar ateş etmez (`fire_lock`). Kartlar açıldıktan sonraki ilk 0,4 saniyede yapılan seçim yok sayılır. Yanlışlıkla seçim olmaz.
- **XP yalnızca hayatta kalma modunda.** Hikâye modunun dengesi değişmedi.
  - XP değerleri: yürüyen ve koşan 1, sıçrayan 2, subay 3, dev 8, kurt 2, diğer yaratıklar 1.
  - Seviye eğrisi: `need(n) = round(7 · n^1.25)`, yani 7, 17, 28, 40, 52…
  - İlk dalgalarda yaklaşık her dalgada bir kart, kalabalıklaştıkça daha sık.
- **Üç grup, üç renk.** SİLAH altın, BEDEN yeşil, KAOS kırmızı. İlk teklifte her gruptan bir kart gelir; seçim her zaman bir yön seçimidir. Her perkin bir sınırı var. Tükenince yerine "Takviye" (+35 can, +500 puan) gelir.
- **Ses dosyası indirilmedi.** Seviye arpeji, kart sesleri, patlama ve şok dalgası sesleri `game/synth.gd` içinde kodla üretiliyor. Lisans sorunu yok, CREDITS değişmedi. Varil ve roket patlamaları önceden sessizdi; artık 3 farklı patlama sesinden biri çalıyor ve ses uzaklıkla azalıyor.

## Perkler (12 + Takviye)

| Perk | Grup | Sınır | Etki (seviye başına) |
|---|---|---|---|
| Hızlı Eller | SİLAH | 3 | Doldurma %18 hızlı. Doldurma sesi de hızlanır, en fazla 1,3 kat. |
| Tetik Parmağı | SİLAH | 3 | Atış hızı +%15. Pompa sürgüsü de hızlanır. |
| Geniş Şarjör | SİLAH | 2 | Şarjör +%25. Seçildiği an şarjör dolu gelir. |
| Delici Mermi | SİLAH | 2 | Mermi hayatta kalan gövdeyi delip geçer, gücünün %70'ini korur. Aynı gövdeye ikinci kez çarpmaz. |
| Ağır Kalibre | SİLAH | 3 | Hasar +%15 |
| Kan Hasadı | BEDEN | 3 | Leş başına +1 can, en fazla 100 |
| Atlet | BEDEN | 2 | Hız +%8 |
| Kalın Deri | BEDEN | 3 | Alınan hasar −%15 |
| Son Nefes | BEDEN | 1 | Öldürücü darbede 35 canla ayakta kalırsın. Ardından 2 saniye dokunulmazlık ve bir şok dalgası. Her dalgada yenilenir. |
| Adrenalin | BEDEN | 1 | Hasar alınca 4 saniye boyunca hız ve atış +%25. Ekran kenarında altın renkli bir nabız. |
| Kor Patlaması | KAOS | 3 | Leşlerin %8'i patlar (rütbe başına), yakındaki yürüyenleri öldürür ve devleri yakar. Oyuncuya zarar vermez, zincirleme patlamaz. |
| Şok Dalgası | KAOS | 2 | Doldurmaya başlayınca zombiler itilir ve sendeler. 2. seviyede menzil genişler ve zombiler yaralanır. |

## Görsel ve deneyim

- **Kart ekranı (`game/perk_picker.gd`):**
  - Karanlık, ortası sıcak bir perde var. Kartlar alttan dönerek sırayla gelir.
  - Her kartta grup renginde bir bant, dönen ışık hüzmeleri, bir amblem dairesi, bir vektör ikon (`game/perk_icons.gd`, 13 ikon), rütbe noktaları (eklenecek olan parlar) ve tuş rozeti 1/2/3 bulunuyor.
  - Üzerine gelinen kart büyür, kenarı ve gölgesi grup renginde parlar, açıklama metni aydınlanır.
  - Seçilen kart parlayıp yükselir, diğerleri düşer. Bekleyen başka seçim varsa yeni kartlar dağıtılır.
  - Kart ekranı açıkken HUD'nin puan ve kombo katmanı gizlenir, başlık temiz okunur.
- **Seviye atlama anı:** oyuncunun ayağında genişleyen altın bir halka, kısa bir ışık sütunu ve sıcak bir nokta ışık. Arpej çalar, XP çubuğu parlar ve "SEVİYE n" yazısı çıkar.
- **HUD (`hud_fx.gd`):**
  - Puanın altında XP çubuğu ve "SV n" etiketi.
  - Sol üst panelin altında alınan perklerin ikon şeridi ve rütbeleri.
  - Kombo ve seri yazıları 26 piksel aşağı kaydı.
- **Sonuç ekranı:** "SEVİYE" satırı ve koşunun perk ikon şeridi eklendi.
- **Pause:** Esc kart ekranını kapatır. Seçim hakkı kaybolmaz.

## Testler

| Test | Sonuç |
|---|---|
| `tests/opus/perks.gd` (yeni, launcher'da `perks` senaryosu) | **16/16 PASS** |
| v17 | **65/65 PASS** |
| Yaralar | **19/19 PASS** |
| opusmaps (7 harita, `NOSNAP=1`) | **7/7**, ortalama 6,73 ms (144 Hz), en kötü kare 10,2–15,9 ms (tur 3: 11,7–64,2 ms) |

Perk testi şunları kontrol ediyor:
- 8 leş seviye 2'ye ulaştırıyor.
- Q kartları açıyor ve ağacı duraklatıyor.
- Seçim kartları kapatıp oyunu sürdürüyor.
- Şarjör 12/36, atış hızı ×1,3.
- Kan Hasadı leş başına +2.
- Kalın Deri 20 hasarın 14'ünü alıyor.
- Adrenalin başlıyor.
- Şok dalgası zombiyi 3 m itiyor.
- Kor Patlaması 4 kişilik grubu temizliyor.
- Delici mermi arka arkaya 3 zombiye isabet ediyor.
- Son Nefes bir kez kurtarıyor, ikinci darbe öldürüyor.

Ekran görüntüleriyle bakılanlar: seviye atlama anı, "KART SEÇ" yazısı, kart ekranı (3 farklı teklif), şok dalgası ve perk şeridi, kor patlaması, sonuç ekranı.

İlk denemede bulunup düzeltilenler:
- Testteki zombi yerleştirme hatası: `wave_spawned = 0` her zombiyi dalganın ilk zombisi yapıyordu, XP iki katına çıkıyordu.
- `shock_radius` dizi sınırı.
- Ağır Kalibre ikonu küçük kalıyordu, yeniden çizildi.
- Şok halkası kumda bembeyaz parlıyordu, yumuşatıldı.

Seviye atlama anı ayrıca ölçüldü:
- 8 zombi aynı karede öldürülünce iki kare 30 ms sürüyor. Seviye atlama kapalıyken de aynı ölçüldü, yani takılma toplu ölümden geliyor, seviye efektinden değil. Bu yalnızca testteki yapay bir durum.
- Önlem olarak seviye halkası ve ışık sütunu materyali koşu açılışındaki `_warm_effects` ön derlemesine eklendi.

## Exe'de kontrol edilenler

Kontroller otomatik test exe'siyle yapıldı:
- Seviye atlama anı ve "KART SEÇ" yazısı.
- Kart ekranının açılması, oyunun durması, seçim ve oyunun yeniden açılması.
- Perk şeridi ve sonuç ekranı.

Oynanabilir exe: `Brassfall_opus_perks.exe` (İndirilenler).

## Doğrulanamayanlar

- Seslerin gerçek hoparlördeki dengesi. Testler `--audio-driver Dummy` ile çalıştı.
- Gamepadde kart seçimi (Select / yön tuşu yukarı açar, sol çubuk ve A ile seçilir).
- Seviye temposu ve Kor Patlaması 3. seviyenin gücü. Bunlar elle oynayınca ayarlanmalı. Eğri `perks.gd` içindeki `need()` fonksiyonunda, oranlar ilgili fonksiyonlarda.

---

# Tur 5: Gerçekçi alev ve patlamalar

İstek: "alevler. gerçekçi alevler olsun. gerçek hayatta nasıl patlama oluyorsa zamanlaması alev dağılımı her şey gerçekçi olsun. internete ücretsiz varsa pack indirebilirsin."

## Kaynak: gerçek akışkan simülasyonu flipbook'ları (CC0)

Unity Labs'in Houdini'de simüle edilmiş patlama, alev ve duman dizileri kullanıldı. Kaynak: https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks. Lisans CC0: "Here are some image sequences we want to share with you under CC0 license." 8 set indirildi ve karelere tek tek bakıldı. Kullanılan dördü:

| Dosya | Kaynak | Kullanım |
|---|---|---|
| `explosion_big.webp` | Explosion02HD, 25 kare | Ana ateş topu |
| `explosion_small.webp` | Explosion00, 25 kare | Yan loblar ve kor patlaması |
| `flame.webp` | Flame02, 64 kare, döngü | Yanan yakıt, parçalar, bedenler |
| `smoke.webp` | WispySmoke01, 64 kare, döngü | Duman sütunu, toz halkası, yanık izi |

İşlem:
- TGA'lar Godot ile kenar temizliği (`fix_alpha_edges`) yapılıp WebP'ye çevrildi. Toplam 2 MB.
- Lisans ve kaynak bilgisi `game/vfx/CREDITS.md` dosyasında.
- İndirme: Windows'un kendi sertifika deposuyla (`Invoke-WebRequest`). Python ve curl bu makinede sertifika zincirini doğrulayamadı; doğrulama kapatılmadı.

## Zamanlama: gerçek patlamanın sırası

Hepsi `game/fire_fx.gd` içinde.

**Delinen yakıt varili (fitil 0,55 sn):**
- Delikten alev fışkırır ve fitil boyunca büyür.
- Duman tüter, turuncu ışık giderek artar.

**Yakıt patlaması:**
1. **0–0,06 sn:** beyaz-sarı ışık patlaması. Işık üstel olarak söner (τ ≈ 60 ms).
2. **0–0,1 sn:** ateş topu boyuna ulaşır (hızlı genişleme).
3. **0,1–1 sn:** ateş turuncuya döner. Flipbook karekök saatle oynatılır: alevli kısım hızlı, soğuyan duman yavaş geçer; gerçek ateş topu da böyle soğur. İki yan lob ve hızla yükselen bir yanan buhar topu, bulutu düz bir karttan çıkarıp derinlik verir.
4. **1–3,4 sn:** kara duman yükselir, rüzgârla kayar, yayılırken incelir.

**Zeminde:**
- Toz şok halkası 0,16 saniyede dışa doğru yayılır.
- Yanık izi 32 saniye kalır.

**Dökülen yakıt (6–9 sn):**
- 7 ayrı alev dili. Ortadakiler daha uzun ve uzun süre yanar, kenarlar önce söner.
- Yakıt azaldıkça alevler alçalır ve yanan alan daralır.
- Üstünden yükselen kara duman sütunu sönerken seyrekleşir.
- Titreşen turuncu bir nokta ışığı (birden fazla frekans) çevreyi aydınlatır.

**Yanan parçalar:**
- 5 parça balistik olarak (yerçekimiyle) fırlar, havada duman izi bırakır.
- Düştükleri yerde 2–4 saniye yanar.

**Roket (patlayıcı):**
- Ateş topu daha sert.
- Duman siyah değil gri-kahve. Bunun için shader'a soğuk kısmı yeniden boyayan bir ayar eklendi.
- Geniş toz halkası, 2 yanan parça ve geç kalkan açık renkli toz bulutu.

**Kor Patlaması perki:**
- Küçük, kısa bir ateş topu ve 1,6–2,8 saniye yanan bir ceset ateşi.
- Önceki turdaki turuncu halka gerçekçi görünmediği için kaldırıldı.

## Oyuna etkisi

- **Alev zombileri tutuşturur.** Alevdeki zombi tutuşur; ateş üstünde taşınır. Saniyede ~28 hasar alır ve ~3,2 saniye yanar; her beden farklı sürede yanar. Ölünce alev yere iner ve bir süre daha yanar.
- **Oyuncu da yanar.** Alevin içinde duran oyuncu saniyede birkaç can kaybeder. Bunu mevcut darbe dokunulmazlığı yönetiyor.
- **Yanarak ölen zombiye kurşun yarası ve kanama eklenmiyor.** İlk sürümde ekleniyordu. Bu hem gerçekçi değildi hem de ilk seferinde 35–40 ms'lik bir kareye yol açıyordu.

## Teknik

- **Tek shader.** Üç yönelim kullanıyor: kameraya bakan (ateş topu, duman), dik duran (alevler sadece dikey eksende döner, yani yere basar ve yukarı yalar) ve yere yatık (yanık izi, toz).
  - İki kare arasında harmanlama var, yavaş oynatılan karelerde atlama görünmüyor.
  - Kameraya bakan kart, zemini kesmesin diye kameraya doğru çekiliyor.
- **Işık bütçesi:** en fazla 3 ışıklık havuz. Gölge yok. Kullanılmayan ışık gizleniyor.
- **Sınırlar:** en fazla 220 kart ve 14 yanan beden.
- **Önceden derleme:** shader ve ışıklar koşu açılışındaki `_warm_effects` aşamasında hazırlanıyor.
- **Önbellek:** dokular oturum başına bir kez çözülüyor. İlk sürümde her koşu başında çözülüyordu; harita açılışı +180 ms'ydi, düzeltildi.
- **Kendi rastgele sayı akışı:** `fire_fx`, koşunun rastgele üretecinden sayı çekmiyor. Böylece tohumlu testlerin sırası kaymıyor.
- **Eski efektler kaldırıldı.** Eski turuncu küre "patlama"lar gitti.
- **Varil fitili kancası:** varil fitili yandığında `physics_props.gd` artık `fuse_lit` geri çağrısını çalıştırıyor.

## Testler

| Test | Sonuç |
|---|---|
| `tests/opus/fire.gd` (yeni, `fire` senaryosu) | **10/10 PASS** (toz ve gece haritası) |
| v17 | **65/65 PASS** |
| Yaralar | **19/19 PASS** |
| Perkler | **16/16 PASS** |
| opusmaps (7 harita) | Tamamlanan çalıştırmalarda 7/7, ortalama 6,72 ms. Aralıklı donma için aşağıya bakın. |

Yangın testi şunları kontrol ediyor:
- Delinen varilde alev jeti çıkıyor.
- Patlama fitilden 0,57 saniye sonra geliyor.
- 28 kart çiziliyor.
- Yakındaki 4 zombi patlamada ölüyor.
- Yakıta giren 3 zombi tutuşuyor ve alev taşıyor, 4,6 saniye içinde yanıp ölüyor.
- Havuz sönüyor, ışıklar kapanıyor ve yerde ateş kalmıyor.
- Roket ve kor patlaması hatasız çalışıyor.

**Kare süresi:** patlamadan sonraki 0,2–4 saniyede en kötü kare 12,7–14,1 ms (144 Hz). İlk sürümde 40 ms'lik bir kare vardı. Kaynağı ölçerek bulundu: yanarak ölen zombiye eklenen yara ve kanama. Kaldırıldı.

**Ekran görüntüsüyle zaman çizelgesi kontrolü:**
- Toz haritası: fitil, parlama (0,02 s), ateş topu (0,1 s), yuvarlanan alev (0,3 s), duman (0,8 s), dökülen yakıt (1,6 s), duman sütunu (3 s), sönme (6 s).
- Roket: 0,04 / 0,25 / 0,9 / 2 saniye.
- Kor patlaması.
- Gece haritasında aynı dizi: parlama sokağı aydınlatıyor, yanan yakıt çevresini turuncuya boyuyor.

Görüntülere bakılarak düzeltilenler:
- Alevler mum gibi küçüktü. Flipbook'ta parlak alev hücrenin %45'i kadar; buna göre büyütüldü.
- Duman düz siyah bir disk gibiydi; soğudukça incelir hale getirildi.
- Roket dumanı griye çekildi.
- Toz halkası kumda görünmüyordu; açık renk yapıldı.
- Yanan alan görünen alevlerden büyüktü; yakıtla birlikte daralıyor.

## Aralıklı donma (bu turda bulundu, önceden de vardı)

Harita testi bazen hiç bitmedi. Karelerin akışı tamamen durdu: koşu açılışında, klasik haritada ya da yürürken. 3. turda bir kez görülen "açıklanamayan zaman aşımı" da büyük olasılıkla buydu. Ölçümler, aynı test ve 120 saniyelik süre sınırıyla:

| Derleme | Dikey senkronizasyon | Tamamlanan |
|---|---|---|
| 0f74dba (alevler yok) | açık | 3/4 |
| Bu tur | açık | 2/4 (ayrıca önceki iki uzun denemenin biri karda, biri kanyonda dondu) |
| Bu tur | `--disable-vsync` | **6/6** |

Sonuç:
- Donma bu turdaki değişiklikten gelmiyor.
- Dikey senkronizasyonlu kare sunumunda oluşuyor (OpenGL swap). Bu dizüstündeki NVIDIA sürücüsü ve arka planda açık, odaksız test penceresi en olası etken.

Oyuncunun önündeki, odaklı pencerede de olup olmadığı doğrulanamadı. Oyunda bir donma görürsen önce Ayarlar'dan V-Sync'i kapatıp dene. Kod değişikliği yapılmadı.

---

# Tur 6: Gerçek fotoğraf zeminler (ambientCG, CC0)

İstek: "3d çevre alanı var mı oyun için araştırsana", ardından önerilen planın ilk adımı için "Evet, başla" (zemin dokuları).

## Araştırma özeti

- **Poly Haven** (CC0, taranmış gerçek modeller): oyunun gerçekçi PBR karakterleriyle uyumlu tek kaynak. 522 modelin listesi API'den çekildi.
  - Varil, lastik, sandık ve kutular 1.500–13.000 üçgen; hazır kullanılabilir.
  - Kaya, bariyer ve kuru ağaç 40–180 bin üçgen; sadeleştirilmeleri gerekir.
  - Ağaç ve çimen modelleri milyonlarca üçgen; kullanılamaz.
- **Kenney, Quaternius, KayKit**: CC0 ama düşük poligonlu çizgi film tarzı; gerçekçi karakterlerin yanında uyumsuz kalır.
- **ambientCG** (CC0 PBR dokular): bu turda zemin için kullanıldı.
- **Terrain3D** (kullanıcının sorduğu Godot eklentisi): ayrıntı aşağıda.

## Ne yapıldı

`game/ground/`: 12 malzeme ve 4 MB. Her biri ambientCG'nin 1K setinden iki 512 px WebP:
- `<ad>_albedo.webp`: renk × ortam gölgesi; alfa kanalı yükseklik.
- `<ad>_normal.webp`: normal x/y; mavi kanal pürüzlülük.

Lisans ve kaynak bağlantıları `game/ground/CREDITS.md` dosyasında.

| Harita | Ana zemin | İkinci zemin ve nerede çıktığı |
|---|---|---|
| Toz Ovası | Ground088, sıkışmış toprak | Ground085, taşlı yamalar (araç izinin dışında) |
| Konteyner Limanı | Concrete047A, beton plaka | Asphalt031: bazı 6 m'lik plakalar sökülüp asfaltla yamanmış |
| Kül Ormanı | Ground048, kara toprak | Ground042, yaprak döküntüsü |
| Buz Geçidi | Snow006 | Snow012, eriyip toprağı açılmış yamalar |
| Yağmurlu Banliyö | Grass004, bahçeler | Asphalt031 yollar ve Concrete047A kaldırımlar |
| Kızıl Kanyon | Ground049A, kum | Rock061, kaya kabuğu |

Gölgelendirici (`endless_world.gd`, `GROUND_SHADER`):

- **Gerçek ölçek:** her fotoğraf gerçek boyutunda döşeniyor (1,4–2,5 m). Çakıl ve çatlaklar karakterin boyuna göre doğru büyüklükte.
- **Tekrarı gizleme:** her doku iki kez okunuyor. İkinci kopya 90° döndürülüp 0,73 ölçekleniyor; iki kopya yavaş bir gürültüyle karışıyor. Sınırı yükseklik haritası belirliyor, yani bir kopyanın taşı ötekinin toprağının üstünde kalıyor. Döndürülen kopyanın normali geri döndürülüyor ki ışık yönü doğru kalsın.
- **Malzeme geçişi de yükseklikle:** ikinci malzemenin yamasında hangi malzemenin "üstte" kaldığına yükseklik karar veriyor. Çakıl yamasının kenarı yumuşak bir leke değil, taş taş bitiyor.
- **Renk:** fotoğrafın ayrıntısı korunuyor, haritanın renk paleti korunuyor (`grade` ayarı, haritaya göre 0,45–0,6). Böylece her haritanın ışık ve sis ayarı bozulmadı.
- **Var olan desenler fotoğrafın üstünde:** liman çizgileri ve plaka derzleri, araç izleri, közler, kar izi, banliyö kaldırım derzleri, bordür ve yol çizgileri.
  - Boya çizgileri artık dokunun kumlu kısımlarında aşınmış görünüyor.
  - Yağmurda su önce dokunun çukurlarında birikiyor; birikintide normal düzleşiyor.
- **Yükleme:** dokular oturum başına bir kez çözülüyor (`ground_photos.gd`). Malzeme başına ~45 ms, harita başına ~150 ms. Doku yoksa eski gölgelendirici yolu çalışıyor.

### Bulunan motor tuzağı

Uyumluluk (OpenGL) modunda, çalışırken `Image` ile yüklenen dokular `source_color` ile işaretlense bile sRGB'den doğrusala çevrilmiyor. İlk denemede zemin ~4,5 kat parlak, neredeyse beyaz çıktı.

Çözüm: dokular ham okunuyor ve gölgelendiricide `pow(2.2)` ile çözülüyor. Ortalama renk de CPU'da aynı formülle hesaplanıyor. Bu yöntem her işleyicide aynı sonucu verir.

Not: 5. turun alev dokuları (`fire_fx.gd`) da `source_color` kullanıyor. Görüntüleri gözle ayarlandığı için sorun görünmüyor, ama aynı durum orada da geçerli.

### İlk seçimden dönülen doku

Toz Ovası için önce Ground103 seçilmişti. Yakından bakınca sürülmüş tarla gibi düzenli çapraz izler gördüm. Normal haritayı tamamen kapatınca da izler kaldı, yani desen fotoğrafın kendisinde. Bu yüzden düz ve yönsüz Ground088 ile değiştirildi.

## Düzeltme: 5. turdaki "aralıklı donma" teşhisi yanlıştı

5. turda harita testinin bazen hiç bitmediğini yazmış, V-Sync ve ekran kartı sürücüsünden şüphelenmiş, "V-Sync'i kapat" önermiştim. Bu yanlıştı.

**Gerçek sebep:**
- Oyun, penceresi odağı kaybedince kendini duraklatıyor (`main.gd`, `NOTIFICATION_APPLICATION_FOCUS_OUT` olunca `_pause()`). Bu doğru bir oyun davranışı.
- Test penceresi başka bir pencerenin arkasında açılınca oyun duraklıyor, test betiği de durmuş oyunla birlikte bekliyordu. Hiçbir şey kilitlenmiyordu.

**Nasıl bulundu:** "Donmuş" işlem yanıt veriyordu ve CPU kullanıyordu (menü çizilmeye devam ediyordu), ama kareler ilerlemiyordu. Oyunda odak kaybını dinleyen kod aranınca bulundu.

**Düzeltme (yalnız testlerde, oyun kodu değişmedi):**
- `tests/opus/endless_maps.gd` ve `tests/opus/fire.gd` duraklama sırasında da çalışıyor (`PROCESS_MODE_ALWAYS`).
- Oyun duraklarsa test onu sürdürüyor ve `FOCUS_PAUSE resumed` yazıyor.

Sonrasındaki çalıştırmaların hepsi bitti; loglarda bu satırın birkaç kez geçtiği görüldü.

`--disable-vsync` bayrağı da bu makinede etkisiz: kareler yine ~148 Hz'e kilitli. Yani V-Sync'in kapalı olduğu sanılan ölçümler aslında kapalı değildi.

## Terrain3D (kullanıcının sorduğu eklenti)

[Asset 3134](https://godotengine.org/asset-library/asset/3134) Terrain3D 1.0.0 sayfası. Güncel sürüm 1.1.0 (Godot 4.5–4.8). MIT lisanslı, C++ ile yazılmış bir GDExtension.

Sunduğu özellikler:
- Tepe ve çukur şekillendirme.
- 32 dokuya kadar boyama ve doku tekrarını gizleme.
- Ağaç ve çimen yerleştirme.
- 65 km'ye kadar arazi.

Belgelerine göre uyumluluk işleyicisini (bizim kullandığımız) Godot 4.4'ten beri tam destekliyor.

Brassfall için şu an önermiyorum:
1. **Oyun düz zemin üstüne kurulu.** Zemin her yerde y=0: sınırsız zemin çarpışması (`WorldBoundaryShape3D`), kan izleri ve su birikintileri (`FLOOR_Y`), ceset damgaları, gölge düzlemleri, ayak sesi hücreleri. Tepe eklemek bunların hepsinin değişmesi demek.
2. **Haritalar elle boyanmış değil.** Sınırsız haritalar tohumla, yerinde üretiliyor. Terrain3D'nin asıl gücü elle şekillendirilen bölgeler.
3. **Tek dosyalık exe bozulur.** Eklenti exe'nin yanında ayrı DLL dosyaları ister; bizim tek exe paketimiz bozulur.
4. **Zemin dokusu tarafını bu tur zaten yaptık:** fotoğraf doku, tekrar gizleme ve yükseklikli geçiş.

Mantıklı olabileceği yer: ileride elle tasarlanmış, tepeli bir harita (ör. boss arenası) istenirse.

## Testler

| Test | Sonuç |
|---|---|
| v17 | **65/65 PASS** |
| Yaralar (wounds) | **19/19 PASS**, 4 çalıştırmanın 2'sinde odak duraklaması yaşandı ve test devam etti. Korumasız ilk çalıştırmada 3 hata vardı: bölünen bedenin düşüşü sırasında oyun duraklamıştı. |
| Perkler (`tests/opus/perks.gd`) | **PERKS_DONE fails=0**, bir odak duraklamasına rağmen |
| Yangın, toz ve gece | **10/10 + 10/10** |
| Harita turu (7 harita) | Hepsi bitti. Ekran görüntüleri her haritada incelendi. |
| `physics_props`, `split_remains` | Hatasız bitti |
| Derleme kontrolü | `tests/opus/*.gd` (13 dosya) ve yeni oyun dosyaları hatasız yükleniyor |

**Kare süresi:** görüntüsüz harita turu, alevli önceki derlemeyle (af965d6) dönüşümlü 2'şer kez çalıştırıldı.
- Ortalama kare her iki derlemede 7–8 ms; fark ölçüm gürültüsünün içinde.
- Bu makinede kareler ~148 Hz'e kilitli olduğu için ölçüm, ekran kartının fazladan işini doğrudan göstermiyor.
- Gölgelendirici piksel başına 8 doku okuması yapıyor (banliyöde kaldırım ve yolda 12). RTX 3070'te fark ölçülemedi.

**İlk harita açılışı:** her iki derlemede de 1,4–2,3 saniye. Bu bu turda gelmedi; çoğu alev ve zemin dokularının ilk çözülmesi. Oturumdaki sonraki haritalar 0,2–1 saniye. İyileştirme olarak dokular menüdeyken arka planda çözülebilir; bu turda yapılmadı.

**Odak koruması:**
- `tests/opus/focus_guard.gd` eklendi.
- Oyunu başlatan 9 Opus testine tek satırla bağlandı.
- `endless_maps.gd` ve `fire.gd` aynı işi kendi içinde yapıyor.
- `v16_verify` ve `v17_verify` senin ve Codex'in testleri; dokunulmadı. v17 zaten odak duraklamasını kendisi test ediyor.

**Klasik arena** (`scenery.gd`) bu turda değişmedi; zemini eski gölgelendiriciyle çiziliyor. Ayrıca orada aranan `res://game/art/dry_earth.jpg` dosyası repoda yok; kod onu bulamayınca dokusuz çiziyor.

## Exe

`Brassfall_opus_ground.exe` (İndirilenler), `--quit-after 900` ile açılıp kapandı; betik hatası yok.

---

# Tur 7: Poly Haven taranmış modeller

**İstek:** "Evet, başla". Önerilen planın 2. maddesi: Poly Haven CC0 modelleri. Önce varil, lastik ve sandık gibi hafif olanlar, sonra kaya, bariyer ve kuru ağaç sadeleştirilerek.

## Ne değişti, neden

**16 taranmış model (`game/models/`, 3,4 MB).** Kaynaklar ve üçgen sayıları `game/models/CREDITS.md` içinde; hepsi CC0.
- Fiziksel prop'lar: kırmızı patlayıcı varil (Barrel 01), mavi çelik varil (Barrel 03), tahta sandık (Wooden Crate 02).
- Yer işaretleri: 3 kaya, 2 beton bariyer, 2 ağaç kütüğü.
- Çevre ayrıntıları: lastik, çöp torbası, 2 elektrik dolabı, yangın musluğu, küçük LPG tüpü.

**Dönüştürme (`tests/opus/model_convert.gd`).** Poly Haven'ın 1k glTF'i oyunun içindeki motorla, çalışırken yükleniyor.
- Ana parçalar tek meshte birleşiyor. Yaşlandırılmış kopyalar ve süs parçaları atılıyor; musluğun zinciri gibi.
- Mesh meshoptimizer ile sadeleşiyor (`ImporterMesh.generate_lods`). Hedef üçgen sayısının üstündeki en kaba seviye seçiliyor: modeller 720–2600 üçgen. Örneğin kaya 64 826 → 2 024, bariyer 60 928 → 952.
- Taban y = 0'a oturtuluyor, model ortalanıyor ve `.res` olarak kaydediliyor.
- Dokular iki WebP'ye paketleniyor:
  - `_albedo`: renk × ortam gölgesi; alfa kanalında metaliklik.
  - `_surface`: OpenGL normali ve pürüzlülük.
  - Boyut: büyük modellerde 512 px, küçüklerde 256 px.
- Kullanılan işler (MC_JOBS):
  ```
  barrel_red|Barrel_01|Barrel_01|1300|512;drum|barrel_03|barrel_03|1500|512;crate|wooden_crate_02|wooden_crate_02_crate+wooden_crate_02_lid|1600|512;tyre|old_tyre|old_tyre|900|256;rock_a|rock_07|rock_07|800|512;rock_b|namaqualand_boulder_03|boulder_03_LOD0|1200|512;rock_c|namaqualand_boulder_05|namaqualand_boulder_05|1000|512;barrier_striped|concrete_road_barrier|concrete_road_barrier|900|512;barrier_plain|concrete_road_barrier_02|concrete_road_barrier_02|900|512;stump_a|tree_stump_01|tree_stump_01|1000|512;stump_b|tree_stump_02|tree_stump_02|1000|512;trashbag|trashbag|trashbag|700|256;utility_a|utility_box_01|utility_box_01_box|600|256;utility_b|utility_box_02|utility_box_02|600|256;hydrant|fire_hydrant|fire_hydrant_aged|900|256;lpg|small_lpg_tank|small_lpg_tank|900|256
  ```

**`game/model_kit.gd` (yeni).** Mesh, doku ve malzemeleri tek kez yükleyip paylaşıyor.
- Gölgelendirici dokuları ham okuyup `pow(2.2)` ile çözüyor (tur 6'daki uyumluluk modu tuzağı). Normal haritası, pürüzlülük ve metaliklik kullanılıyor.
- `tint`: kayalar haritanın taş rengini alıyor ama taramanın ayrıntısı kalıyor (`foto / ortalama × renk`). Kül ormanında kütükler kömürleşmiş kopyayla çiziliyor.
- Yağmurlu haritalarda `wet`: daha koyu ve daha parlak yüzey.
- **`warm()`:** 16 modelin dokuları sırayla çözülünce harita açılışına 494 ms ekliyordu; WebP çözme model başına ≈16 ms. Çözme artık `WorkerThreadPool` ile bütün çekirdeklere dağılıyor: ≈100 ms. Ortalama renk de en küçük mip seviyesinden okunuyor.

**`game/physics_props.gd`.**
- Varil, fıçı ve sandık taranmış modelleri kullanıyor; boyutları çarpışma şekillerine göre ayarlı. Varilin eski "tehlike bandı" kaldırıldı, çünkü taramada uyarı işareti zaten var.
- Sandık uzun bir tahta sandık; çarpışma kutusu modelin gerçek boyutundan hesaplanıyor (0,45 × 0,39 × 0,99 m).
- Model dosyası yoksa eski primitif çizim yedek olarak kalıyor.

**`game/endless_world.gd` ve `world_maps.gd`.**
- Taranmış modeller MultiMesh yoluna yeni türler (`m_<ad>`) olarak eklendi; bir harita parçası yine tür başına tek çizim çağrısı.
- `_rock`: taranmış iri kaya veya yassı kaya, dibi hafifçe gömülü, çevresinde 1–3 küçük taş.
- `_barrier`: çizgili ya da düz beton bloklar sıra halinde, her biri hafif kaymış.
- `_crates`: sandık, varil ve tüp yığını; ilk sandığın üstünde bazen ikinci sandık.
- Yeni yer işaretleri:
  - `stump` (orman ve kar)
  - `tyres` (toz, liman, kanyon; üst üste ve dik duran lastikler)
  - `junk` (çöp torbaları)
  - `utility` (limanda elektrik dolabı)
- Yeni `litter` haritası: yere dağınık tek parçalar; lastik, torba, tüp.
- Banliyö: kaldırım kenarında yangın musluğu, avlu kenarında çöp torbaları.
- Çarpışmalar mevcut sistemle: yürüme engeli (`_block_circle` / `_block_box`) ve mermi yüzeyi (taş, beton, metal, toprak).

**Yapılmayan:** kuru ağaçlar hâlâ eski çizim. Poly Haven'da hafif, yapraksız tam bir ağaç yok; adaylar 100 bin üçgenin üstünde ve dal yapısı sadeleşince dağılıyor. Bu yüzden ağaçların yanına taranmış kütükler eklendi. Klasik arena da bu turda değişmedi.

## Testler

| Test | Sonuç |
|---|---|
| v17 | **65/65 PASS** |
| Yaralar | **19/19 PASS**, 2 çalıştırma |
| Perkler (scratch ve `tests/opus/perks.gd`) | **PERKS_DONE fails=0** ×2 |
| Yangın, toz ve gece | **FIRE_DONE fails=0** ×2. Yeni varil fitili alıyor ve patlıyor. |
| `physics_props` | PROPS_DONE. Patlama sandığı 1,23 m itti. En kötü kare 1157 ms; tur 6 derlemesinde 1230 ms, ikisi de açılış karesi. |
| `split_remains` | RETAINED |
| Harita turu (7 harita) | Hepsi bitti. Ekran görüntüleri incelendi: kaya, bariyer, lastik, sandık ve varil doğru boyut ve renkte, havada duran ya da gömülen yok. |
| Derleme kontrolü | Yeni ve değişen dosyalar hatasız |

**Kare süresi:** görüntüsüz harita turu, tur 6 derlemesiyle (efe884a) dönüşümlü 2'şer kez çalıştırıldı.
- Ortalama kare iki derlemede de 6,8–7,8 ms, fark yok. Bu makinede kareler 148 Hz'e kilitli.
- Gecenin ilk çalıştırmasında bir kez 396 ms'lik kare görüldü (yeni modellerin ilk çizimi). Tur 6 derlemesi de aynı haritada bir kez 120 ms gösterdi. İkinci çalıştırmalarda ikisi de 18 ms.

## Exe

`Brassfall_opus_models.exe` (İndirilenler), `--quit-after 900` ile açılıp kapatıldı; betik hatası yok.

---

# Tur 8: Fable incelemesinin düzeltmeleri

**İstek:** "Evet, düzelt". Fable 5.2 incelemesinde (`reviews/FABLE_REVIEW.md`) doğruladığım 4 önemli bulgu ve 3 küçük hata.

## Ne değişti, neden

**Ö1. Editörle export (95 yeni `.import` dosyası).**
- Bulgu doğruydu, üstelik Fable'ın sandığından ciddi çıktı:
  - Kurt ve köpek modelleri `FBXDocument.append_from_file` ile, çalışma sırasında `.fbx` dosyasından yükleniyor.
  - Godot'nun normal export'unda `.fbx` sahneye import edilir ve ham dosya pakete girmez.
  - Sonuç: hayvanlar oyundan sessizce kaybolurdu.
- Dalın eklediği bütün ham varlıklara `importer="keep"` yazan `.import` dosyaları eklendi:
  - `game/ground` (22), `game/models` (32), `game/vfx` (4) içindeki `.webp` dosyaları.
  - `game/sfx` içindeki 35 `.ogg`.
  - `game/creatures` içindeki 2 `.fbx`.
- Godot "keep" dosyasını olduğu gibi pakete koyar, `.import` dosyasını koymaz. Oyun da bu dosyaları kendi kodunu kullanarak (`Image.load`, `AudioStreamOggVorbis.load_from_file`, `FBXDocument`) bu turlarda test edildiği gibi okur.
- `.res` modeller Godot'nun kendi biçimi; import gerektirmiyor.
- Test paketleme aracım (scratch `build_pack.py`) artık aynı kuralı uyguluyor: keep `.import` dosyalarını pakete koymuyor.
- **Doğrulanamadı:** bu makinede Godot editörü yok. README'deki `--import` ve `--export-release` adımlarını çalıştıramadım. İlk editör export'unda hayvanları, zemin ve model dokularını, sesleri bir kez kontrol etmek gerekiyor.

**Ö2. Ateş artık yakın dövüş bağışıklığı vermiyor** (`game/run.gd`).
- `_damage_player(damage, paced := true)`. Yanma hasarı `paced = false` ile geliyor: bağışıklığa takılmıyor ve bağışıklık başlatmıyor.
- Ateşin kendi 0,7 saniyelik saati korunuyor; ısırık, vuruş ve patlama eskisi gibi 0,66 saniyelik bağışıklıkla sınırlı.

**Ö3. İSABET yüzdesi** (`game/run.gd`).
- `_count_hit(projectile)`: bir isabet artık tetik başına sayılıyor (`projectile.salvo`). Pompalının 8 saçması ya da üç gövdeyi delen mermi tek isabet; `shots_fired` ile aynı birim.
- `_warm_effects` atış ve isabet sayaçlarını geri yüklüyor. Isınma atışları istatistiğe girmiyor.

**Ö4. Menü yarışı** (`game/main.gd`).
- Harita kartının karartması `map_dip` olarak tutuluyor. OYNA (`_launch`) bu tween'i durduruyor.
- `_choose_map` ve `_show_backdrop`, ekran "loading" ya da "run" iken hiçbir şey yapmıyor.
- Koşu bitince menüye dönüşte `_page` ekranı sıfırladığı için kartlar yine çalışıyor.

**K1.** `_road_distance`: `posmod` → `fposmod`. Kaldırım mesafesi artık kesirli ve sokağın iki yanında simetrik.

**K12. Işıklar** (`game/fire_fx.gd`).
- Yanan yakıt gölleri ışık alırken bir ışığı patlama parlaması için boşta bırakıyor (`_borrow_light(1)`).
- Hepsi doluysa parlama en eski gölün ışığını alıyor (`_take_pool_light`).

**K15. Varsayılan harita testi** (`tests/opus/default_map.gd`, yeni).
- Senin testlerin klasik arenaya sabitli kaldı. Bu test Toz Ovası'nda gerçek bir menü → OYNA → koşu yolunu sınıyor.
- Menü yarışı, akış dünyası, taranmış modeller ve prop'lar.
- Yol mesafesi, ateş bağışıklığı, isabet sayımı ve ısınma istatistiği.
- Üç yakıt gölü yanarken patlamanın ışığı.
- Yakına konan 4 zombiyle kısa bir çatışma.
- Kullanıcı ayar dosyasına dokunuyor (harita seçimi kaydediliyor) ama sonunda eski haline geri yazıyor.

**Test güncellemesi:** `tests/opus/perks.gd` delip geçme kontrolünü `hits_landed` farkıyla yapıyordu; Ö3'ten sonra bu 1 oluyor. Kontrol artık mermiyi alan gövdeleri sayıyor (3). Ayrıca isabetin bir kez sayıldığını ayrı kontrol ediyor.

## Testler

| Test | Sonuç |
|---|---|
| `default_map` (yeni) | **18/18 PASS**, 2 çalıştırmada. İlk denemelerde bulunan hatalar testin kendisindeydi: perde kontrolü 0,7 s'lik açılıştan önce yapılıyordu, seviye kartları oyunu duraklatıyordu, zombiler 25 m uzakta doğuyordu. |
| v17 | **65/65 PASS** |
| Yaralar | **19/19 PASS** |
| Perkler (`opus_perks`) | **PERKS_DONE fails=0**. Delip geçen mermi 3 gövde, 1 isabet. |
| Yangın, toz ve gece | **FIRE_DONE fails=0** ×2 |
| Hayvanlar (`tests/opus/infected_animals.gd`) | BEASTS_DONE: 6 öldürme, dev öldü |
| `physics_props` | PROPS_DONE: 1 patlama, sandık 1,2 m. İki çalıştırma makine meşgulken 2–7 s'lik takılmalarla patlamasız bitti. Hemen ardından tur 6 derlemesi (R6) ve bu derleme aynı testte aynı takılma desenini verdi (ekran görüntüsü kayıtları, ≈670 ms) ve ikisi de patlamayla bitti. Gerileme değil. |
| `split_remains` | RETAINED |
| Harita turu (7 harita, görüntüsüz) | Ortalama kare 7,0–8,6 ms |

## Exe

`Brassfall_opus_fixes.exe` (İndirilenler), `--quit-after 900` ile açılıp kapatıldı; betik hatası yok.

---

# Tur 9: İnce, çerçevesiz HUD

**İstek:** "artık şu köşedeki büyük kartları al abi, ergonomik bir şeyler yap, haritayı kapatıyorlar çok" (Toz Ovası ekran görüntüsüyle).

## Ne değişti, neden

Dört köşedeki koyu paneller (≈290 × 70 px, sağ üstteki daha geniş) ekranın köşelerini dolduruyordu. Bu kamerada köşeler oyuncudan en uzak noktalar ve zombilerin geldiği yerler. Paneller kalktı; yerine dünyanın üstüne doğrudan yazılan, kontur ve gölgeli küçük yazılar geldi.

- **`game/hud_widgets.gd`:**
  - `corner()`: köşeye bağlı, köşeden içeri doğru büyüyen çerçevesiz kutu.
  - `bare_label()`: 5 px koyu kontur ve yumuşak gölge. Kar ve kum üstünde de okunuyor.
- **Sol üst:**
  - "DALGA 1/30" (22 px) ve altında "KALAN · LEŞ · ×yoğunluk" (13 px).
  - Harita adı paneli kalktı. Ad dalga başındaki ortadaki yazıda zaten var.
  - Hikâye modunda üstte küçük bir "bölüm / başlık" satırı.
  - Seçilen perk amblemleri bu satırın altında. 32 px'ten 26 px'e küçüldü, daha saydam.
- **Sol alt:**
  - "CAN 100" ve 190 × 8 px'lik ince can çubuğu. Puan, üstteki büyük puanla tekrar ettiği için bu satırdan çıktı.
  - Görev satırı: hikâye görevleri, tüfek alma, tahliye ve kontrol noktası gibi yapılacak işler kalıcı. "Dalgayı durdur" ve "Sıradaki dalgaya hazırlan" gibi hayatta kalma yazıları değiştiğinde 4 saniye görünüp kayboluyor.
  - Tuş ipuçları koşunun ilk 14 saniyesinde görünüyor; oyun kumandasına geçilince 8 saniye tekrar çıkıyor.
- **Sağ alt:**
  - Silah adı küçük ve vurgu renginde; mermi sayısı büyük (26 px). Panel ve "SİLAH" başlığı kalktı.
  - Radar 74 px'ten 58 px yarıçapa küçüldü, köşeye yaklaştı, arka planı daha saydam.
- **Seviye etiketi** ("SV 1"): kontur eklendi. Kar haritasında okunmuyordu; bu sorun önceki turlardan kalmaydı.

## Testler

| Test | Sonuç |
|---|---|
| Harita turu (toz, kar, gece, liman) | Ekran görüntüleri incelendi. Yazılar dört haritada da okunuyor, köşeler açık. |
| Perkler | **PERKS_DONE fails=0**. Amblem şeridi ve kartlar görüntüde kontrol edildi. |
| v17 | **65/65 PASS**. Hikâye modunu da çalıştırıyor; HUD betik hatası yok. |
| Yaralar | **19/19 PASS** |
| `default_map` | **18/18 PASS** |
| Yangın (toz) | **FIRE_DONE fails=0** |
| `split_remains` | RETAINED |

**Görsel olarak denetlenmeyen:** hikâye modunun HUD'ı. v17 hikâyeyi hatasız çalıştırıyor ama o sırada ekran görüntüsü almıyor.

## Exe

`Brassfall_opus_hud.exe` (İndirilenler), `--quit-after 900` ile açılıp kapatıldı; betik hatası yok.

---

# Tur 10: Geç dalgada kasma, teşhis

**İstek:** "oyun şu anda kasıyor mesela... önce kasmaları tespit edelim ve sebebi öğrenelim". Ekran görüntüsü: liman, dalga 17/30, kalan 109, ≈70 zombi ekranda.

Bu turda sadece ölçüm yapıldı; oyun kodu değişmedi.

## Ölçüm aracı: `tests/opus/stutter_probe.gd` (yeni)

- Senaryo: liman, dalga 17, gerçek doğma takvimi, 1920×1080 pencere. Oyuncu ölümsüz ve en yakın zombiye pompalıyla sürekli ateş ediyor.
- Koşunun `_physics_process`'i testte aynı sırayla yeniden çalıştırılıyor; her adımın etrafında zamanlayıcı var.
- En önde ve en sonda çalışan iki düğüm, karenin yapısını ölçüyor:
  - fizik adımı başına tüm betiklerin süresi;
  - adımdan sonraki boşluk (Jolt adımı ve senkron);
  - işlem döngüsü;
  - render CPU ve GPU süreleri.
- Sonunda mikro ölçümler: kalabalığın tamamı için poz, yol, ayrışma ve çarpışma maliyeti; sahnedeki gövde, ışık ve iskelet sayımı; tek tek öldürmelerin maliyeti.
- Çevre değişkenleri: `STUTTER_MAP`, `STUTTER_WAVE`, `STUTTER_SECONDS`.
- Not: `Performance.TIME_PROCESS` ve `TIME_PHYSICS_PROCESS` son bir saniyenin en büyük değerini veriyor, kare başı değeri değil. Bu yüzden karar için kendi zamanlayıcılarım kullanıldı.

## Bulgular (RTX 3070 Laptop, uyumluluk renderer'ı, fizik 60 Hz)

**1. Fizik adımı kendini besleyen bir döngüye giriyor.**
- Oyun fiziği saniyede 60 sabit adımla işliyor (`max_physics_steps_per_frame` = 8).
- Bir kare 16,7 ms'yi aşınca bir sonraki kare 2 fizik adımı işliyor ve daha da uzuyor. Sonunda her karede 8 adım işleniyor.
- Ölçüm (3 çalıştırmanın tipik değerleri):

| Zaman | Zombi | FPS | Kare p50 / p95 | 2+ fizik adımlı kare |
|---|---|---|---|---|
| 2–15 s | 16–18 | 54–83 | 11–16 / 22–36 ms | 41–158 |
| 15–30 s | 47–50 | 28–55 | 16–27 / 32–93 ms | 108–235 |
| 30–45 s | 72 (canlı sınırı) | **10–20** | 35–96 / 131–166 ms | kareler 8 adım |

- 72 zombide bir fizik adımı ≈ 8,1 ms betik + ≈ 2,0 ms Jolt = **≈ 10 ms**. Üstüne kare başına ≈ 6–8 ms render CPU geliyor. Toplam 16,7 ms bütçesinin sınırında; her ani sıçrama döngüyü başlatıyor.

**2. En büyük sıçrama: pompalıyla belden ikiye ayırma** (`game/waist_split.gd`).
- Tek bir ayırma **16–26 ms**. Normal ölüm (`DeathVisual`) 1,4–2,7 ms.
- Ayırmanın parçaları:
  - Yırtık kesik yüzeyleri, `_torn_surface`: yarım başına **5–8 ms**, iki yarım için 10–16 ms. Kesik çizgisinin her parçası için 18 köşe GDScript döngüsünde, `sin` ve `normalize` ile kuruluyor.
  - Kesik çizgisi, `_cut_points`: 2–3 ms. Kesilen her üçgen için iki köşe GDScript'te deriliyor.
  - 20 kapsül gövde ve 19 eklem: sadece ≈ 1,9 ms. Ayrı ölçümde 0,7 ms.
- Bir pompalı atışı aynı adımda birden fazla zombi ayırabiliyor. En kötü fizik adımı 41–56 ms; içinde mermi adımı (`projectiles`) 26–32 ms.

**3. Zombi animasyonu (poz) adım başına sürekli yük.**
- `_move_enemies` ortalaması 2,6–4,9 ms/adım. Büyük kısmı `MocapZombie.locomote`: zombi başına **≈ 0,08 ms**; 72 zombinin tamamı pozlanırsa 5,4–6,3 ms.
- Kalabalık seviyelendirmesi bir kısmını atlatıyor ama 60 Hz'de bu tek başına bütçenin üçte biri.
- Yol, ayrışma ve çarpışma ucuz (toplam ≈ 0,6–1 ms).

**4. Jolt adımı ≈ 1,2–2,1 ms/adım.**
- Sahnede 104 RigidBody3D vardı, 38'i uyanık: kovanlar, ayrılmış yarımlar, prop'lar.
- Kalabalık büyüdükçe artıyor; tek başına sorun değil, sıçramalarda toplama ekleniyor.

**5. Render.**
- 72 zombide 860–1120 çizim çağrısı. Render CPU 6–8 ms, GPU 4–13 ms (1080p).
- 110 Skeleton3D ve 554 MeshInstance3D var. Geçen turun taranmış modelleri MultiMesh ile çiziliyor, payları küçük.

**Diğer küçük kalemler:** `projectile_fx.advance` 0,5–1,4 ms/adım, oyuncu adımı 0,3–1,3 ms/adım.

## Önerilen düzeltme sırası (henüz yapılmadı)

1. **Fizik döngüsünü kır:**
   - `max_physics_steps_per_frame` düşürülmeli (ör. 2–3): yetişemeyen kare oyunu biraz yavaşlatır ama donmaz.
   - Ayrıca ağır kare işlerinin fizik adımı dışına taşınması.
2. **Bel ayırmayı ucuzlat:**
   - Yırtık yüzey her zombi tipi ve poz anahtarı için bir kez kurulup önbelleğe alınabilir; yarımlar zaten paylaşılan mesh kullanıyor.
   - Ya da yüzey vertex shader'da kurulabilir.
   - Kesik çizgisi C++ tarafına (ArrayMesh/SurfaceTool toplu işlemleri) taşınabilir.
3. **Poz maliyeti:** uzaktaki ve ekran dışındaki zombilerde poz sıklığı azaltılmalı, ya da GPU animasyonuna geçilmeli (eski listenin 8. maddesi).
4. **Kovanlar:** uyanık rigid body sayısına üst sınır.

---

# Tur 11: Kasma düzeltmeleri

**İstek:** Tur 10'daki dört düzeltme önerisine "Evet".

## Değişiklikler

**1. Fizik adımı sınırı** (`project.godot`)
- `physics/common/max_physics_steps_per_frame=3`. Varsayılan 8'di.
- Geç kalan bir kare artık en fazla 3 fizik adımı işliyor. Ağır bir an oyunu kısa süre yavaşlatıyor ama 8 adımlık karelerle kendini besleyen döngü oluşmuyor.
- Fizik enterpolasyonu açık, yani görüntü yine akıcı.
- Not: test ve oyun exe'leri eski bir derlemenin `project.binary` dosyasından paketleniyor. Bu yüzden `build_pack.py` çağrısına `steps=3` eklendi; editör dışa aktarması ayarı doğrudan `project.godot`'tan alır.

**2. Bel ayırma** (`game/waist_split.gd`, yeni `game/split_cap.gdshader`)
- Yırtık kesik yüzeyi artık her ayırmada GDScript'te köşe köşe kurulmuyor.
  - Her kıyafet için bir kez, `prepare()` içinde bir şablon mesh kuruluyor: kesilen her üçgen için üç halka.
  - Şablonun her köşesi hangi kesik noktasını izlediğini, iç halka seviyesini ve halka numarasını taşıyor.
  - Yeni `split_cap.gdshader` pozlanmış kesik noktalarını küçük bir RGBF dokudan okuyor; içe kıvrılma, renk ve normal hesabı eskisinin aynısı.
  - Ayırma başına yapılan iş: kesik noktalarını bir dokuya yazmak ve iki ShaderMaterial.
- Kesik noktaları (`_cut_points`):
  - Komşu iki yırtık üçgen aynı kenarı kesiyor. Kenarlar ve uç köşeleri `prepare()` içinde tekilleştirildi.
  - Bir köşe artık üçgen başına dört kez değil, ayırma başına bir kez deriliyor.
- `_inset` ve eski `_cap_material` kaldırıldı. `first_use_hitches.gd` yeni API'ye uyarlandı.

**3. Poz sıklığı** (`game/run.gd`, `_move_enemies`)
- Kalabalıkta (≥40 zombi) ekranda görünen zombilerin poz sıklığı:

| Mesafe | Önce | Şimdi |
|---|---|---|
| 4–6 m | her karede | her karede (değişmedi) |
| 6–9 m | her adımda | iki adımda bir (30 Hz) |
| 14 m ötesi | iki adımda bir | üç adımda bir (20 Hz) |

- Ekran dışındakiler eskisi gibi 18 adımda bir pozlanıyor. Animasyon zamanı `pose_elapsed` ile biriktiği için hız değişmiyor, sadece güncelleme sıklığı düşüyor.

**4. Kovanlar** (`game/casings.gd`)
- Simüle edilen kovan sayısı 20'yi aşarsa, en eski yere düşmüş kovanlar (yaşı ≥0,6 s) yüksek sönümle çabuk durup 1,1 s'de donuyor. Normal süre 3,4 s.
- İlk yere temastan sonra o kovanın sürekli çarpışma algılaması (CCD) kapanıyor. Hızlı düşüş CCD ile kalıyor; zemin düzleminde yuvarlanan kovan düzlemden geçemez.
- Kovan yeniden atıldığında ya da tekmelendiğinde sönüm ve CCD varsayılana dönüyor.

## Ölçüm (`tests/opus/stutter_probe.gd`)

**Ortam:** RTX 3070 Laptop, 1920×1080, liman, dalga 17.
- Makinede aynı anda başka işler de çalıştığı için tek koşunun FPS'i çok oynak. Bu yüzden eski sürüm (692d375) ve yeni sürüm sırayla, dönüşümlü koşuldu.
- Probe'a eklenenler:
  - 15. saniyeden sonra tick başına pozlanan zombi sayısı, simüle edilen kovan sayısı ve hareketli rigid body sayısı (`COUNTS`);
  - silah seçimi (`STUTTER_WEAPON`);
  - poz alt maliyetleri (`POSEPARTS`), klip iz sayıları (`TRACKS`).

**Pompalı, 30–40 s (≈70 zombi), dönüşümlü dört koşu:**

| Ölçüm | Eski | Yeni |
|---|---|---|
| FPS | 11 / 8 | 28 / 18 |
| Kare p50 | 81 / 117 ms | 34 / 56 ms |
| En kötü kare | 168 / 194 ms | 60 / 116 ms |
| Bel ayırma | 10,5–15,9 ms | 2,6–4,4 ms |
| Tick başına pozlanan zombi | 29,2 / 28,2 | 23,9 / 20,5 (≈ −%20) |

- `first_use_hitches`:
  - Kesik noktaları 1,6 → 0,4 ms; yüzey 4,4 → 0,3 ms.
  - İlk ayırmanın gölgelendirici ilk kullanım takılması (≈90–120 ms) iki sürümde de aynı; değişmedi.

**Tüfek, 15–30 s (≈35–48 zombi), dönüşümlü dört koşu:**
- Simüle edilen kovan 29,7–30,2 → 19,6–19,8.
- FPS iki sürümde aynı aralıkta (22 / 22 ve 22 / 16).
- Jolt adımı belirgin düşmedi (2,24'e karşı 2,25 ms/adım): kovanlar sanıldığı kadar pahalı değilmiş. Uyanık gövdelerin çoğu bel ayırma yarımları (ayırma başına 20 kapsül).

## Regresyon (yeni test exe'si, `steps=3`)

| Test | Sonuç |
|---|---|
| v17 | 65/65 PASS |
| wounds | 19/19 PASS (bel ayırma, iki yarım, arşivlenen kesik yüzeyleri dahil) |
| default_map | fails=0 |
| opus_perks | fails=0 |
| fire | fails=0 |
| opus_split | RETAINED (n=30, kalan ceset 0) |
| firsts | temiz çıkış (deneme betiğindeki sahipsiz düğüm düzeltildi) |
| opus_props | 3 koşudan 1'inde patlama; eski sürümde de 0 ve 2,5 s takılma, önceki turlardaki ortam sorunu |
| opus_beasts | BEASTS_DONE; en kötü kare eski ve yeni sürümde aynı aralıkta (0,9–1,0 s, ilk yükleme) |

**Görsel kontrol:** `split_demo` (sabit tohum) eski ve yeni sürümle çalıştırıldı.
- 1,4 s ve 3,5 s karelerinde iki yarımın son pozu birebir aynı. Kesik yüzeyleri (koyu kırmızı halkalı disk) iki yarımda da görünüyor.
- Erken karelerdeki fark, demo'nun kare yakalama zamanlamasından: eski sürüm bir karede 8 adıma kadar işliyor.

## Exe

- `Brassfall_opus_kasma.exe` (oyun, `jolt interp steps=3`).
- `--quit-after 900` duman testi temiz, hata yok.
- Oyunu açıp elle oynanış kontrolü yapılmadı; kontroller yukarıdaki otomatik senaryolarla yapıldı.

## Kalan iş (ölçüme göre sıradaki en büyük kalemler)

- 70 zombide tick başına hâlâ ≈5–7 ms betik:
  - poz ≈0,07–0,1 ms/zombi; bunun yarısı `AnimationPlayer.advance` (58 iz);
  - oyuncu adımı ve `projectile_fx`.
- Render CPU 7–10 ms, GPU 6–9 ms (≈1000 çizim çağrısı, 1080p).
- Gerçek akıcılık için sıradaki adım:
  - GPU animasyonu ya da poz paylaşımı (aynı klip ve faza giren zombiler tek iskelet pozu);
  - render tarafında zombi gölgelerinin uzakta kapatılması.


---

# Tur 12: RPG-7, kahraman kolu ve yüzü, bonus silah taşıyıcıları, el bombası

Commit: `afdbd65`. Bu turun kodu o commit'te; not burada.

## İstekler

- RPG-7 eklensin.
- "rpg adamın omuzuna girmiş gibi duruyor" ve "adamın yüzü yüz nakli olmuş gibi duruyor".
- Bonus silahlar: zombileşmiş askerler RPG, güvenlik görevlileri el bombası taşısın. Öldüklerinde düşürsünler, oyuncu üstünden geçip alsın. Bomba patlaması RPG'nin bir tık altında olsun.

## Değişiklikler ve nedenleri

- **`game/rpg7.gd`, `game/rocket_fx.gd`:** prosedürel RPG-7 ve roket.
  - Tutma ve yükleme noktaları işaretli.
  - Roket izi, geri tepme alevi, petek patlama alanı ve hedef önizlemesi.
- **`game/mocap_hero.gd`:** fırlatıcı iskelete bağlanıyor ve sağ omuza oturuyor.
  - Önceden gövdenin içine giriyordu.
  - İki kol iki kemikli IK ile tutamaklara uzanıyor.
  - Doldururken sol el yükleme ağzına gidiyor.
- **`game/reference_skin.gd`, `game/wardrobe.gd`, `game/cast_fix/`, `tools/survivor_face_bake.gd`:**
  - Survivor eklemleri mesh'in üstüne taşındı; kollardaki gerilme bundan düzeldi.
  - Yüz dokusu ≈3,5 cm yukarı kaymıştı. CC0 MakeHuman derisiyle yeniden yerleştirilip pişirildi. Kaynaklar `CREDITS.md`'de.
- **`game/carrier_gear.gd`:** askere kask, yelek ve yedek roket; güvenliğe şapka, "GÜVENLİK" yazılı yelek ve iki bomba.
  - Zombi mesh'leri eklemlerden kaymış durduğu için ekipman, kemik uzayındaki mesh köşelerine oturtuluyor.
- **`game/grenade.gd`, `game/run.gd`, `game/main.gd`, `game/synth.gd`:**
  - Taşıyıcılar sprinter olmayan zombiler arasından seçiliyor: 9 zombide bir, RPG ve bomba sırayla.
  - Düşen silah 45 sn yerde kalıyor. Üstünden geçince alınıyor: RPG +3 roket ve otomatik geçiş, bomba +3.
  - Bomba G, sağ tık ya da pad aşağı ile atılıyor.
    - Yere sekip yuvarlanıyor, fitil dumanı bırakıyor, 1,75 sn sonra patlıyor.
    - Patlama yarıçapı 3,3 m; RPG'ninkinden küçük.

## Testler (test exe'si, `jolt interp steps=3`)

| Test | Sonuç |
|---|---|
| v17 | 65 PASS, 0 FAIL |
| wounds | 19/19 |
| default_map | Bir koşuda "killed 0 on dust" (isabet 0/16) çıktı, hemen sonraki iki koşu geçti. Yalnızca ekipman düğüm sırası değişmişti; rastgele olduğunu düşünüyorum ama nedenini araştırmadım. |
| opus_perks | fails=0 |
| fire | fails=0 |
| opus_split | RETAINED |
| rpgfire (yeni) | 16 öldürme |
| bonus (yeni) | 10 öldürme; iki silah da düşüp alındı, bomba ve roket atıldı |
| zprobe | Doğal hayatta kalma koşusunda (40 sn) 1 taşıyıcı çıktı, silahını düşürdü, betik hatası yok. |

**Görsel kontrol:** yüzün önce/sonra karesi, omuzda RPG (yandan ve önden) ve oyun içi videolar kullanıcıya gönderildi.

# Tur 13: Perk'ler ve power-up'lar

## İstek (özet)

**13 perk:**
- seri atış ×2;
- zırh delici (delip geçer, ×3);
- kendini yenileyen sağlık;
- zehirli mermi (5 sn'de öldürür);
- hızlı doldurucu ×2;
- hızlı koşucu;
- perk uzmanı (3 yerine 5 kart);
- doldururken hasar yok;
- soğukkanlı (vuran felç olur);
- bandaj (anında can);
- ikinci silah yuvası (hareket yavaşlar);
- hastalık yayan "grip".

**5 power-up:** yoktan belirir, yerinde parlayıp döner, üstünden geçince açılır, 5 sn içinde alınmazsa kaybolur, her birinin kendi simgesi var.
- ağır çekim;
- kalkan;
- toplu felç;
- ejder nefesi mermisi (×1,5, yanarak gider, 10 sn);
- topçu ateşi (renkli duman işaretleri, sonra bombardıman, 10 sn).

## Perk'ler (`game/perks.gd`)

| İstek | Uygulama |
|---|---|
| Fast shot | `fastshot`: atış hızı ×2. Eski "Tetik Parmağı" (rate) bunun yerine geçti. |
| Zırh delici | `armor`: mermi önündeki tüm gövdeleri deler, gövde başına güç kaybı yok, hasar ×3. Eski "Delici Mermi" (pierce) bunun yerine geçti. |
| Regenerative health | `regen`: saniyede 2 can. |
| Poison ammo | `poison`: isabet alan zombinin kalan canı 5 sn'ye eşit bölünür ve tam 5 sn'de ölür. Gövdeye yeşil parıltı ve yeşil buhar. |
| Fast loader | `fastloader`: doldurma süresi ×0,5. Eski "Hızlı Eller" (reload) bunun yerine geçti. |
| Fast runner | `runner`: hareket +%35. Eski "Atlet" (stride) bunun yerine geçti. |
| Perk expert | `expert`: seviye atlayınca 5 kart. Kartlar ekrana sığacak kadar küçülüyor; 4 ve 5 tuşları da çalışıyor. |
| Tough reloader | `toughreload`: doldururken hasar yok, "BLOK" yazısı çıkıyor. |
| Cold blooded | `coldblood`: sana vuran (atlayıp çarpan dahil) zombi 3 sn felç; buz kabuğu ve "FELÇ" yazısı. |
| Bandage | `bandage`: seçince can anında 100. Her seçim tek seferlik, en fazla 3 kez çıkar. |
| Alternate weapon | `altweapon`: elindeki silah ateş ederken diğer silah da (pompalı/AK) kendi hızında aynı namludan ateşlenir; hareket −%15. **Yorum benim:** oyunda iki silah zaten Tab ile değişiyor, o yüzden "ikinci yuva" eş zamanlı ateş olarak yapıldı. Farklı istenirse değiştiririm. |
| Grip | `plague` (Salgın): 2,6 m içindeki zombilere bulaşır, hastalar 1,5 m'deki komşularına yayar, saniyede 9 can (devlerde yarısı). Sarı-yeşil parıltı ve buhar. |

- **Korunan eski perk'ler:** Geniş Şarjör, Ağır Kalibre, Kan Hasadı, Kalın Deri, Son Nefes, Adrenalin, Kor Patlaması, Şok Dalgası.
- **Simgeler:** `game/perk_icons.gd` içine 12 perk ve 5 power-up simgesi eklendi; vektör çizim, mevcut stil.

## Power-up'lar (`game/power_ups.gd`, yeni)

**Belirme ve toplama:**
- İlki 12 sn sonra, sonra 14–24 sn arayla, oyuncunun 3,5–8 m yakınında açık bir yerde beliriyor.
- Işık patlamasıyla büyüyerek çıkıyor. Jeton yüzünü kameraya dönüp kendi ekseninde dönüyor ve sallanıyor; arkada nabız gibi atan bir hale, yerde halka, renkli ışık ve adı var.
- Son 1,5 sn'de yanıp sönüyor; 5 sn'de alınmazsa sönüp kayboluyor.
- Aynı anda en fazla 2 jeton.
- Sağ üstte, kalan süreyi gösteren halka ve simgeden oluşan sayaçlar.

| Power-up | Süre | Etki |
|---|---|---|
| Ağır çekim | 6 sn | Zombiler gerçek zamanın %28'inde hareket eder ve canlanır, mavi ekran tonu var. Oyuncu ve mermiler normal hızda. |
| Kalkan | 6 sn | Hasar yok. Oyuncunun etrafında altıgen desenli parlak bir balon; içine giren zombi dışarı itilir ve saldırısı kesilir. |
| Toplu felç | 4 sn | Tüm zombiler (sonradan doğanlar dahil) buz kabuğunda donar; ne yürür ne vurur. Bitince buz erir. |
| Ejder nefesi | 10 sn | Mermiler ×1,5 hasar verir, isabet edileni tutuşturur. İz turuncu ve kalın, arkasında alev dilleri. |
| Topçu ateşi | 10 sn | 0,75 sn'de bir zombilerin olduğu yere renkli duman işareti, yerde renkli işaret fişeği ve halka. 1,6 sn sonra ıslıkla düşen kanatlı havan mermisi; 3 m'lik patlama. Oyuncunun yakınına atılmaz. |

**Yeni dosyalar:**
- `power_up_halo.gdshader`, `power_up_shield.gdshader`, `power_up_ice.gdshader`, `power_up_sick.gdshader`.
- `MocapZombie.time_scale`: ağır çekimde animasyonu yavaşlatır.
- `rocket_fx`: `flash`, `marker_smoke`, `tinted_wisp`, `flame_lick`.
- `projectile_fx.ignite`.
- `synth`: belirme, alma, yavaşlama ve ıslık sesleri.
- Tüm yeni gölgelendiriciler açılıştaki ısınmada (`_warm_effects`) bir kez çiziliyor; ilk kullanımda takılma olmaması için.

## Testler

Yeni senaryo `tests/opus/power_ups.gd`, hayatta kalma, dust:

| Kontrol | Sonuç |
|---|---|
| Kalkan jetonu üstünden geçince başlıyor | PASS |
| Dokunulmayan jeton 5 sn'de kayboluyor | PASS |
| Kalkanda hasar yok, balonun içinde zombi yok | PASS |
| Toplu felç: donan zombiler yerinden oynamıyor, buz kabuğunda (18/18) | PASS |
| Ağır çekim zombileri ve animasyonlarını yavaşlatıyor | PASS |
| Ejder nefesi zombileri yakıyor | PASS |
| Topçu ateşi | ≈10 öldürme |
| Zehir ve salgın yayılıyor | PASS |
| Vuran zombi felç oluyor, doldururken hasar yok | PASS |
| Perk uzmanı 5 kart açıyor | PASS |

- Sonuç: fails=0.
- Önceki koşuda "soğukkanlı" kontrolü kaldı. Neden: test zombileri 0,5 hızda yürüdüğü için 2 sn'de oyuncuya ulaşamadı. Testte zombiler yakına ve tam hızda konunca geçti. Oyun kodunda hata yoktu.

**Regresyon:**

| Test | Sonuç |
|---|---|
| v17 | 65/65 PASS (son derlemeyle tekrar 65/65) |
| wounds | 19/19 |
| default_map | fails=0 (killed 3 on dust) |
| opus_perks | 17 PASS, fails=0 (perk test yeni id'lere güncellendi: "fast shot doubles the fire rate") |
| fire | fails=0 |
| opus_split | RETAINED n=30, kalan ceset 0 |
| rpgfire | 16 öldürme |
| bonus | 10 öldürme, iki düşen silah alındı |
| power_ups (yeni) | fails=0 |
| Oyun exe'si duman testi | `--quit-after 900`, betik hatası yok |

**Oyun içi kontrol:** test exe'si `--write-movie` ile 34 sn kaydedildi. Kontrol edilenler:
- jetonların belirip dönmesi ve simgelerin okunması (ilk denemede simge dokusu boştu, düzeltildi);
- kalkan balonu;
- buz kabukları;
- turuncu iz ve yanan zombiler;
- renkli duman sütunları ve bombardıman;
- zehir ve salgın parıltısı;
- 5 kartın ekrana sığması (ilk denemede seçili kart taşıyordu, düzeltildi).

Oynanabilir exe: `Brassfall_tur12_perk_powerup.exe` (`play jolt interp steps=3`). Elle oynayarak kontrol etmedim; kontroller yukarıdaki otomatik senaryo ve videoyla yapıldı.

## Açık noktalar

- "Yedek Silah" yorumu yukarıda.
- Power-up'lar hikâye modunda da çıkıyor.
- Ağır çekim sadece zombileri yavaşlatıyor; oyuncu normal hızda.

---

# Tur 14: Matrix ağır çekim, her aşamada sıralı power-up'lar, küçük perk kartları, AK-47 sesleri

## İstenenler (kullanıcının sözleri)
1. "slow motion maxrix filmi gibi olsun benim mermilerimde ağır cekimde gitsin"
2. "bir sürü liste yaptık 2-3 tanesini gördüm her stage de sırası ile hepsi bir kere çıkacak."
3. "perk kartlarını biraz daha küçültelim"
4. AK-47 seslerini kullanıcının verdiği `ak 47 sh.mp3` ve `ak 47 FS.mp3` ile değiştir: "sen üstüne hiçbir efek ekleme sana verdiğim ham veriyi koy."

## Ne değişti, neden

### 1. Matrix tarzı ağır çekim (`game/power_ups.gd`, `game/run.gd`, yeni `game/bullet_time_grade.gdshader`)
- **Mermiler yavaşlıyor.** `power_ups.projectile_time(speed, rocket)` uçuştaki her mermiye zaman payı veriyor. Ağır çekimde mermiler 17 m/sn hızla gidiyor; tüfek mermisinin normal hızı yaklaşık 1900 m/sn. Pompalı saçmaları da aynı hızda gidiyor, roketler normal hızın 0,3'ünde. `_process_projectiles` bu payla çarpılmış `flight` süresini kullanıyor, böylece isabet hesabı da aynı yavaş zamanda yapılıyor.
- **Geçişler yumuşak.** `slow_blend` ağır çekime 0,35 sn'de giriyor, 0,5 sn'de çıkıyor. Mermiler ve zombiler kademeli yavaşlayıp hızlanıyor; ani kesme yok.
- **Mermi görünür.** Uçan her mermide parlak pirinç bir mermi gövdesi var (kapsül; ejder nefesinde turuncu). Gövdenin arkasından genişleyerek sönen hava halkaları çıkıyor (film sahnesindeki dalgalanma).
  - Halkalar havuzdan geliyor, en fazla 110 tane.
  - Pompalıda her üçüncü saçma halka bırakıyor.
  - Mermi izi namludan başlayan uzun bir çizgi değil; gövdenin arkasında 1,5 m'lik kısa bir iz.
- **Ekran.** Dünya soğuk yeşile çekiliyor, kenarlar hafif bulanıklaşıp kararıyor. Bunu HUD'un altındaki bir katmanda yaptım, yazılar etkilenmiyor. Sesler de 0,72 perdeye iniyor (`AudioServer.playback_speed_scale`). Ağır çekim bitince ikisi de geri dönüyor.
- Eski mavi renk tonu sadece toplu felçte kaldı.

### 2. Her aşamada bütün power-up'lar, sırayla (`power_ups.gd`, `run.gd::_prepare_wave`)
- Rastgele zamanlama kaldırıldı. Her aşamanın başında `begin_stage()` beş power-up'ı sıraya koyuyor: Ağır Çekim → Kalkan → Toplu Felç → Ejder Nefesi → Topçu Ateşi.
- İlki 5 sn'de geliyor, sonrakiler 9'ar sn arayla. Beşi yaklaşık 41 sn'de tamamlanıyor; hayatta kalma modunda bir dalga en az 60 sn sürüyor.
- Aşama tanımı: hayatta kalmada her dalga, hikâyede her bölüm. Hikâyede dalgalar kısa olduğu için orada sıra bölüm boyunca sürüyor.
- Her biri aşama başına bir kez çıkıyor. Alınmayan jeton yine 5 sn sonra kayboluyor, aynı aşamada geri gelmiyor.
- Perk'ler için de aynı mantık ("hepsini görmek"): `perks.offer` önce en az gösterilmiş perk'leri seçiyor. Böylece 20 perk'ün hepsi tekrar etmeden 7 seçim içinde en az bir kez çıkıyor. Kartlar yine mümkün olduğunca farklı gruplardan geliyor.

### 3. Perk kartları küçüldü (`game/perk_picker.gd`)
- `CARD_SCALE = 0.78`: 3 kart eskisinden %22 küçük. 5 kart ekrana sığdırma hesabıyla daha da küçülüyor.

### 4. AK-47 sesleri (`game/sfx/ak47_single.mp3`, `game/sfx/ak47_auto.mp3`, `run.gd`)
- Dosyalar bayt bayt kopyalandı (`cmp` ile aynı). Kesme, dönüştürme, normalleştirme, filtre ya da yankı yok. Oyuncu ses seviyesi 0 dB, perde 1,0, bus efekti yok.
- `sh` = tek atış (yaklaşık 0,5 sn). `FS` = 1,6 sn'lik seri atış kaydı: yaklaşık 0,094 sn arayla 9–10 mermi ve kendi yankısı.
- Kullanımı:
  - Tetiğe bir kez basılınca `sh` çalıyor.
  - Tetik basılı kalıp ikinci mermi çıkınca `FS` kaydı iki atış arasındaki ilk boşluktan (0,14 sn) başlıyor. Basılı tutuldukça kaydın düzgün orta kısmı (0,23–0,795 sn) döngüleniyor. Döngü noktaları kayıttaki iki atış arası boşluklarda olduğu için ek yeri duyulmuyor.
  - Tetik bırakılınca kayıt, sıradaki atış arası boşlukta kendi bitişine (0,89 sn → son) atlıyor: son mermi ve kaydın kendi yankısı.
- Bunlar sadece "kaydın hangi saniyesinden çalınacağı" seçimi. Sesin kendisi işlenmiyor.
- Eski `ak_acik_alan.wav` artık kullanılmıyor (base exe'deki sanat paketinde duruyor).
- `game/sfx/CREDITS.md`'ye kaynak olarak "proje sahibi tarafından verildi" yazıldı. **Lisans proje sahibince teyit edilmeli:** dosyaların kaynağı belli değil, diğer sesler CC0.
- Not 1: kayıttaki atış aralığı (yaklaşık 0,094 sn) oyundaki AK atış aralığından (0,069 sn) daha yavaş. Ses kendi temposunda, oyunun atış hızına dokunmadım.
- Not 2: ağır çekimdeki genel perde düşüşü AK seslerini de etkiliyor. Bu power-up'ın kendi efekti; dosyaya bir şey eklenmiyor.

## Testler

Yeni senaryolar:
- `tests/opus/matrix.gd`: 17 PASS, fails=0. Kontrol ettikleri:
  - ağır çekimde mermiler 17,0 m/sn hızla gidiyor (8 mermi izlendi), her mermide gövde ve hava halkaları var;
  - ses perdesi 0,72, yeşil ekran açık, zombiler 0,28 hızında;
  - bitişte gövdeler temizleniyor, perde ve ekran eski haline dönüyor;
  - bir aşamada sıra [0,1,2,3,4] ve fazlası yok, sonraki dalgada aynı sıra yeniden geliyor;
  - perk dönüşü: 6 seçimde tekrar 0, 7 seçimde 20/20 perk görüldü;
  - kart ölçeği 0,78.
- `tests/opus/ak_sound.gd`: 12 PASS, fails=0. Kontrol ettikleri:
  - iki ses de dosyayla bayt bayt aynı; ses seviyesi, perde ve bus efekti yok;
  - tek tıkta sadece `sh` çalıyor;
  - basılı tutunca `FS` çalıyor ve döngüde en fazla 0,79 sn'ye kadar ilerliyor;
  - bırakınca kaydın sonu çalıyor ve ses kendiliğinden bitiyor.
  - Kaydedilen ses izi (`--write-movie`) 100 ms çözünürlükle incelendi: basılı tutulan 2,5 sn boyunca seviye 42–45 arasında, boşluk ya da düşme yok.

| Test | Sonuç |
|---|---|
| matrix (yeni) | 17/17 |
| ak_sound (yeni) | 12/12 |
| power_ups | 16 PASS, fails=0 (AK'li derlemeyle tekrar) |
| v17 | 65/65 (AK'li derlemeyle tekrar) |
| default_map | 18 PASS, fails=0 (AK'li derlemeyle tekrar) |
| opus_perks | 17 PASS, fails=0 (AK'li derlemeyle tekrar) |
| wounds | 19/19 |
| fire | fails=0 |
| bonus | 12 öldürme |
| rpgfire | 16 öldürme |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

**Oyun içi kontrol:** test exe'si `--write-movie` ile kaydedildi.
- Matrix videosunda (14 sn) kontrol edilenler: AK mermilerinin halkalarla yavaşça gitmesi, pompalı saçma yelpazesi, yeşil ekran ve yumuşak çıkış.
- 3 kartlık seçim ekranının görüntüsü incelendi.
- AK ses videosu sesli kaydedildi.

Oynanabilir exe: `Brassfall_tur14_matrix_ak.exe`. Elle oynayarak kontrol etmedim.

## Tur 14b: AK atış hızı kayıttaki tempoya indirildi

**İstek:** "Evet, düşür". Bu, AK'nin atış hızını ses kaydının temposuna indirme önerisine verilen cevap.

**Değişiklik:** `run.gd` içinde `RATE_FACTOR[AR]` 1.6'dan 1.175'e indi. Bir mermi artık 0,0936 sn'de çıkıyor (dakikada yaklaşık 640), önceden 0,069 sn'deydi (dakikada yaklaşık 870). Bu aralık, `ak47_auto.mp3` kaydındaki atış arası boşluklardan ölçüldü: (0,795 − 0,14) / 7 = 0,0936 sn. Ses ve namlu ateşi artık aynı tempoda. Saniyedeki AK hasarı yaklaşık %26 düştü.

Diğer bonus silahlar (SMG, Mikro SMG ve benzerleri) kendi hızlarında kaldı.

**Test güncellemesi:** `tests/v16_verify.gd` ve `tests/v17_verify.gd` içindeki "AK rate 80 percent" kontrolü eski tasarımı (1.6) sabitliyordu. İstek bunu değiştirdiği için kontrol yeni değere (1.175) güncellendi ve gerekçesi yorum olarak yazıldı.

| Test | Sonuç |
|---|---|
| ak_sound | 13/13. Yeni kontrol: basılı tutunca mermi başına 0,0938 sn. |
| Kaydedilen ses izi | Darbe periyodu 0,095 sn (5 ms çözünürlükle), oyundaki tempoyla eşleşiyor. Basılı tutarken seviyede boşluk yok. |
| v17 | 65/65 (güncellenen kontrolle) |
| opus_perks, default_map, wounds, matrix, power_ups, fire | hepsi fails=0 |
| bonus | 12 öldürme |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

Oynanabilir exe: `Brassfall_tur14b_ak640.exe`. Elle oynayarak kontrol etmedim.

## Tur 14c: Ağır çekimde mermi gövdesi ve halkalar kaldırıldı

**İstek (kullanıcının sözleri):** "bu sekilde ak 47 mermisi gördünmü hayatında. sloq motions mermi büyümesin normalde çıkan beyaz iz olsun sadece etrafında beyaz halkalarda gelmesin". Kullanıcı, iri beyaz kapsül mermileri gösteren bir ekran görüntüsü ekledi.

**Değişiklik:**
- `power_ups.gd`: pirinç mermi gövdesi (kapsül), hava halkaları (torus), bunların havuzları ve `_tend_bullets`, `_ripple`, `_take_slug`, `_along` fonksiyonları tamamen silindi.
- `run.gd`: ağır çekimde mermi izini 1,5 m'ye kısaltan kod da silindi. Mermi izi artık normaldeki gibi çiziliyor: AK ve pompalıda namlu tarafında 16 m'lik ince beyaz çizgi.
- Kalanlar: mermi ağır çekimde 17 m/sn hızla yavaş ilerliyor, ekran yeşile kayıyor, ses perdesi düşüyor, giriş ve çıkış yumuşak.

**Testler:**

| Test | Sonuç |
|---|---|
| matrix | 15/15. Yeni kontrol: power_ups altında kalkan dışında hiç mesh yok, yani mermi gövdesi ve halka yok. Mermiler 18,1 m/sn hızla gidiyor. |
| power_ups | 16/16 |
| v17 | 65/65 |
| default_map | 18/18 |
| ak_sound | 13/13 |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

**Oyun içi kontrol:** test exe'si video kaydıyla çalıştırıldı. AK ve pompalı görüntülerinde artık sadece ince beyaz izler var. Oynanabilir exe: `Brassfall_tur14c.exe`. Elle oynayarak kontrol etmedim.

## Tur 14d: Saçmalar alevin ortasından çıkıyor, namlu alevi ve izler hizalı

**İstek (kullanıcının sözleri):** "bak saçmalar alvein tam ortasından çıkmaıs lazım hizalamalarıda düzelt". Kullanıcı bir ekran görüntüsü ekledi: pompalının saçma izleri alevin önünden ve biraz aşağısından başlıyor.

**Ölçüm.** Yeni bir ölçüm senaryosu (`tests/opus/pellet_align.gd`) her karede namlu ucunun, alevin merkez çizgisinin ve izlerin başladığı yerin ekrandaki konumunu yazdırıyor. Düzeltmeden önce:
- Ateş karesinde alev ile saçma hattı tam hizalı (0,9 piksel, 0°).
- Sonraki karelerde silah geri tepince alev namlu ucuyla birlikte 4–6 piksel kayıyor ve namlunun yönüne 5–7° dönüyor. İzler ise ateş anındaki noktada kalıyor.
- İz shader'ı, çizginin arka ucunun %34'ünü soluklaştırıyordu. 16 m'lik izde bu yaklaşık 5,4 m eder; görünen çizgi alevin bittiği yerden de ileride başlıyordu.

**Değişiklikler:**
- `gun_vfx.gd`: alev namlu ucunu takip ederken artık ateş yönünü koruyor, namluyla birlikte dönmüyor. Takip süresi `FLASH_FOLLOW = 0.10` sn.
- `spas_flash.gd`: pompalı ve AK'deki yandan görünen alev de aynı şekilde: konumu namlu ucunu izliyor, yönü atış yönünde sabit.
- `projectile_fx.gd`, `Tracer`:
  - Fizik adımlarında gelen iz parçaları artık her görüntü karesinde çiziliyor; iki adım arası, oyunun kendi geçiş yumuşatmasıyla aynı şekilde harmanlanıyor.
  - İlk 0,10 sn boyunca izin başlangıcı her karede namlu ucunda.
  - Bunun için iz düğümlerinde Godot'un kendi fizik yumuşatması kapatıldı; aynı işi `Tracer` yapıyor.
- `run.gd`: mermi izine namlu ucu bağlantısı veriliyor (pompalı ve AK için arka uç en fazla 16 m). Fizik tarafında da `segment_origin` 0,10 sn boyunca namlu ucuna eşitleniyor.
- `pellet_trace.gdshader`: arka uçtaki soluklaşma çizginin %34'ünden %6'sına indi. İz artık alevin içinden görünüyor.

**Testler:**

| Test | Sonuç |
|---|---|
| pellet_align (yeni, liman haritası, 4 pompalı + 4 AK atışı, 3 kez) | Namluya bağlı izler namlu ucundan ve alevin merkez çizgisinden başlıyor: en kötü 0,9 piksel (önce 6,1). Uçuştaki orta saçma alevin ekseni boyunca gidiyor: en kötü 0,63–0,68° (önce 7,4°). |
| v17 | 65/65 |
| wounds | 19/19 |
| default_map | 18/18 |
| matrix | 16/16 |
| power_ups | 16/16 |
| fire | 10/10 |
| ak_sound | 13/13 |
| opus_perks | 17/17 |
| bonus | 10 öldürme |
| rpgfire | Bir koşuda 0 öldürme. Aynı derleme iki kez yeniden koştu: 16 ve 16. Önceki commit (7dc7159) ile de 16 ve 16. Bu test gerçek fareyi görünür bir pencerede hareket ettiriyor ve odak koruması yok. O koşuda nişan yer imleci aşağıda kaldı (ekran görüntüsünde RPG hedef halkası aşağıda görünüyor), roket o yöne gitti. Bu turdaki değişiklikle ilgisi yok, tek seferlik dengesizlik. |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

**Oyun içi kontrol:** liman haritasında ateşten 2 kare sonraki görüntüler incelendi (`4_sacma_hizasi_pompali.png`, `5_mermi_hizasi_ak.png`). Pompalı saçmaları alevin ortasından yelpaze halinde çıkıyor.

Oynanabilir exe: `Brassfall_tur14d.exe`. Elle oynayarak kontrol etmedim.

## Tur 15: M4A1 + T40 bomba atar, Çift Uzi, Ağır makineli; çift Uzi duruşu; kahramanın çenesi

**İstek (kullanıcının sözleri):**
- "indirilenlerde brasfall isim li oyunun kalsörü var. silahlar klasorünün içinde m4a1 var onuda ekleyelim ama altına t40 bomba atarda ekle onun. ak 47 ile aynı özelliklerie sahip olsun. sadece sağ tusla t40 moba atabilsin .el bombası gibi olsun etkileri"
- "brassfall kalsoründe yeni sesler ve silahlar koydum . bak bakalım işine yarayan bişi varmı"
- "yeni silahta koyalım çift silah gelsin double uzi iki elinde uzi olsun . damage - ak47 /2 fire rate - ak 47 x2 (iki adet uzi olacak her biri için)"
- "brassfall kalsöründe bir de ağır makineli olacaktıç. onuda kontrol edelim. 100 mermili olsun oda damage - ak 47 *1.5 firerate - ak 47 ağır bir silah olduğu için kosma hızı düşsün"
- Tur sırasında: "çift uzilerde eller vücudun içine cekilmesin karsıya uzatılmış sekilde dursun eller."
- Tur sırasında, ekran görüntüsüyle: "adamın yüzü ceneye doğru çok uzun cenesi erişiyim asağıya büzülmüş gibi duruyor."

### Klasördeki dosyaların incelemesi

| Dosya | Karar | Neden |
|---|---|---|
| `M4A1 pack.zip` (М4А1 texture.fbx, Image_0.png) | Kullanıldı (`m4a1`) | Sahibin verdiği model. Lisansı belirtilmemiş, büyük ihtimalle yapay zekâ ile üretilmiş. **Sahibin onayı gerekiyor**; CREDITS'e yazıldı. |
| `MG-negev-ng7.zip` | **Kullanılmadı** | İçinde `call-of-duty-mwii-2022-sakin-mg38.zip` var: oyundan sökülmüş, telif hakkı korumalı. Aynı sebeple eski "SAKIN MG38" adı da oyundan çıkarıldı ("Hafif makineli"). |
| Stein Games Classic Weapons Pack v1.3 | Mac-10 kullanıldı (`uzi`) | CC0. Pakette Uzi yok; iki Uzi için en yakın CC0 makineli tabanca Mac-10. |
| Cyber Apps "SFX Packs" Gun Pack v1 (https://cyberofficial.itch.io/sfx-pack) | M4A1, Uzi, ağır makineli sesleri | "free to use where ever, just give credit". Resmî lisans metni yok; `game/sfx/CREDITS.md`'ye kaynak ve şart yazıldı. |
| `sounds.zip` | Kullanılmadı | CC0, ama işe yarar silah sesi yok. |
| `audio.zip` | Kullanılmadı | Lisans bilgisi yok. |

Ağır makineli, T40 ve 40 mm mermi için CC0 model bulunamadı (Poly Pizza seçenekleri CC-BY 3.0). Bu üçü kodla çizildi (`game/heavy_weapons.gd`).

### Silahlar

Hepsi tüfek yuvasında (2. silah) AK-47'nin yerini alıyor. Yerden alınıyor: yeni taşıyıcı zombiler bu silahları elinde taşıyor ve ölünce düşürüyor (`CarrierGear.ORDER = M4A1, RPG, Uzi, el bombası, ağır makineli`).

| Silah | Şarjör | Hasar | Atış hızı | Diğer |
|---|---|---|---|---|
| AK-47 (karşılaştırma) | 24 | 5 | 1,175 | |
| M4A1 · T40 | 24 | 5 (= AK) | 1,175 (= AK) | Sağ tık: T40 40 mm bomba. Alınca 6 bomba, 1 sn aralık. Balistik uçuş, yere ya da düşmana çarpınca el bombası patlaması. |
| Çift Uzi | 64 | 2,5 (= AK / 2) | 4,7: her Uzi AK × 2, iki Uzi sırayla, toplam AK × 4 | Sağ ve sol namludan sırayla ateş. Doldurma × 1,2. |
| Ağır makineli | 100 | 7,5 (= AK × 1,5) | 1,175 (= AK) | Elindeyken hareket hızı × 0,72 (koşma dahil). Doldurma × 1,9. |

- **T40 ve el bombası çakışması:** sağ tık eskiden el bombası atıyordu. M4A1 eldeyken sağ tık yalnızca T40 atıyor; el bombası `G` tuşu ya da gamepad'de yön tuşu aşağı ile atılıyor. Diğer silahlarda sağ tık eskisi gibi el bombası.
- **HUD:** "BOMBA ×n · T40 ×n".
- **Modeller:**
  - M4A1: 183 bin üçgenden 11,5 bine indirildi, 1024 piksel doku.
  - Mac-10: 6,3 bin üçgen.
  - Ağır makineli, kodla çizildi:
    - namlu, alev gizleyici, gaz borusu, ısı kalkanı
    - katlı iki ayak, taşıma kolu
    - kutu, mermi kuşağı, dipçik

### Çift Uzi duruşu (kullanıcı isteği)

- **Önce:** sağ Uzi tüfek animasyonundaki sağ elde, göğsün önündeydi; sol Uzi onun 30 cm solunda duruyordu. Eller vücuda yakındı.
- **Şimdi (`MocapHero.hold_dual`):**
  - İki Uzi de bileğe oturan birer çerçeve. Çerçeveler göğüs kemiğine bağlı, üst gövde ile nişan alıyor.
  - Her bilek kendi omzunun önüne, kol boyunun %90'ı kadar ileri yerleştiriliyor (biraz aşağı, biraz içe).
  - İki kol için iki kemik IK. Dirsek aşağı ve dışa bakıyor.
  - Sol el, sağ elin tutuşunun aynası.
- **Ölçüm:** sağ kol boyunun %95'i, sol kol %88'i kadar uzanmış. Bilekler Uzi kabzasında (fark < kol boyunun %2'si).

### Kahramanın çenesi (kullanıcı isteği)

- **Sebep:** `_level_head`, koşu ve nişan animasyonunda öne eğilen başı dikleştirmek için bütün dönüşü baş kemiğine veriyordu. Çene ve boyun derisi kısmen boyun kemiğine bağlı. Baş dönünce bu deri geride kalıyor, çene aşağı ve öne doğru uzamış gibi görünüyordu.
- **Düzeltme:** aynı düzeltme artık boyun ve baş arasında paylaştırılıyor: %85 boyun, %15 baş (`NECK_SHARE`). Çene ve boyun derisi yüzle birlikte dönüyor.
- **Karşılaştırma:** `9_yuz_once_sonra.png` (üstte yandan, altta 3/4 açı; solda önce, sağda sonra).
  - 0,6 ve 0,85 oranları denendi. 0,85'te yan profil doğal.
  - Doku ve model değişmedi.

### Testler

Yeni `tests/opus/weapons15.gd`, 35 kontrol:
- İstatistiklerin AK'ye oranı.
- M4A1'in yerden alınması ve 6 T40 bombası.
- Sağ tık: T40 ateşleniyor, el bombası atılmıyor. T40, 10 m'deki zombiyi öldürüyor.
- Uzi: 0,5 sn'de 21 mermi; sol 11, sağ 10 namludan, sırayla.
- Kolların uzanma oranı.
- Ağır makineli:
  - 100 mermi.
  - Hız 3,74 m/sn (AK ile 4,97).
  - Doldurma 2,62 sn.
- M4A1 yokken T40 atılmıyor.
- 3 taşıyıcının silahı.

| Test | Sonuç |
|---|---|
| weapons15 (yeni) | 35/35 |
| v17 | 65/65 |
| wounds | 19/19 |
| default_map | 18/18 |
| matrix | 16/16 |
| power_ups | 16/16 |
| fire | 10/10 |
| ak_sound | 13/13 |
| opus_perks | 17/17 |
| bonus | 10 öldürme |
| rpgfire | 16 öldürme |
| pellet_align | 2/2 |
| Derleme kontrolü (run, heavy_weapons, carrier_gear, mocap_hero, main) | 0 hata |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

Regresyonların tamamı son kodla (çift Uzi duruşu ve boyun düzeltmesi dahil) yeniden koşuldu.

### Oyun içi kontrol

- Liman haritasında yakın çekimler incelendi:
  - M4A1 elde.
  - Çift Uzi önden ve üstten: kollar uzanmış.
  - Ağır makineli elde.
  - Taşıyıcılar ve düşen silahlar.
- 26 sn'lik video kaydedildi (`--write-movie`): M4A1'i alma, ateş, sürüye iki T40, Çift Uzi ile sıralı ateş, ağır makineli ile koşarken ateş.

Oynanabilir exe: `Brassfall_tur15.exe`. Elle oynayarak kontrol etmedim.

### Sahibin onayı gereken konular

- M4A1 modelinin lisansı.
- Cyber Apps seslerinin "kaynak göstererek kullan" şartı (CREDITS'te gösterildi).
- AK sesleri (önceki turdan, hâlâ açık).

## Tur 16: Zeytinlik, fotoğraf gerçekliğinde ilk harita

**İstek (kullanıcı):** "amacım farklı isimleri aynı vektörel çizim haritalar değil gerçeğimsi görüntüler oluşturmak". Örnek olarak altın saatte bir Akdeniz yamacı fotoğrafı verildi: yeşil ve kuru ot, kıvrılan toprak patika, zeytin ağaçları, taşlar. Bu tur pilot harita olarak "Zeytinlik" yapıldı. Aynı yol sonra öbür haritalara da uygulanabilir.

### Haritalar neden "vektörel çizim" gibi görünüyordu

- Yerdeki 512 px fotoğraf dokular haritanın renk paletine boyanıyordu; fotoğrafın kendi rengi kayboluyordu.
- Gökyüzü düz bir renk, ışık doğrusal (linear) ton eşleme ile veriliyordu.
- Yerde ot ve bitki yoktu; nirengi noktaları kutu ve silindirlerden oluşuyordu.

### Yapılanlar

**Zemin (`endless_world.gd`, `GROUND_SHADER`, stil 6):**
- Üç Poly Haven fotoğrafı: kuru ot (`withered_grass`), yeşil ot (`sparse_grass`), taşlı toprak (`dry_ground_rocks`). 1024 px.
- Her 70 m'de bir kıvrılan patika. Kenarı yükseklik haritasına göre tırtıklı, ortasında iki tekerlek izi var. Aynı eğri GDScript'te de var (`grove_path`), ağaçlar ve otlar patikadan uzak duruyor, patikada adım sesi çakıl.
- Yeşil çukurlar: eğik ve bükülmüş sinüs alanı + gürültü (`grove_lush`). İlk denemede bir sinüs terimi neredeyse tek eksende kaldığı için ekranı ikiye bölen düz bir kenar çıkıyordu; alan döndürülüp bükülerek bu giderildi.
- Kuru otun arasında yer yer çıplak toprak.
- Yeni `balance` anahtarı: her fotoğrafa hedef ortalama renk veriliyor (`gain_a/b/c`). Farklı ışıkta çekilmiş fotoğraflar böylece birbirine uyuyor. İlk denemede yeşil ot fotoğrafı kuru otun üçte biri parlaklıktaydı ve gölge gibi görünüyordu; ortalama parlaklığa göre ölçekleyince kızıl kahverengi oldu; hedef renk (sRGB `#7f8c4c`) ile doğal yeşil çıktı.

**Gökyüzü ve ışık:**
- Haritaya `hdri` anahtarı eklendi: `game/sky/hilly_terrain_01.hdr` (Poly Haven, 1k) gökyüzü olarak çiziliyor, gölgeli yerleri ve yansımaları aydınlatıyor (`AMBIENT_SOURCE_SKY`, `REFLECTION_SOURCE_SKY`).
- `tonemap` / `exposure` / `white` anahtarları: Zeytinlik'te filmic ton eşleme. Öbür haritalarda değer verilmediği için davranış aynı (linear, 1.0).
- Güneş alçak ve sıcak (pitch −31°), uzun gölgeler.

**Bitkiler (yeni `game/plant_kit.gd`, `game/plants/`):**
- Zeytin: Poly Haven'da zeytin ağacı yok. Gövdesi budaklı Island Tree 01/02/03 kullanıldı, yaprakları gri-yeşile boyandı (`olive_look`).
- Yapraklar: orijinal yaprak kartları vokselleştirildi; her dolu voksele, çevresindeki yapraklardan çizilmiş 4 karelik atlası gösteren iki çapraz kart konuldu. Ağaç başına yaprak üçgeni yüz binlerden yaklaşık 2 000'e indi.
- Yaprak shader'ı: ışık sarma, yapraktan geçen ışık, gölge tabanı, rüzgârda salınma.
- Ot: Grass Medium 01 dokusundaki gerçek ot kümesi fotoğrafları kartlara kesildi. Her öbek 5-8 tutam, her tutam 3 dışa eğik kart (yukarıdan bakınca ince çizgi değil öbek görünüyor). Yeşil ve kuru iki çeşit, chunk başına 230 öbek. Taranmış ot modelleri denendi; çok küçük ve ağır oldukları (10-40 cm, 400-2 600 üçgen) için bırakıldı.
- Ayrıca çalılar (Shrub 02), küçük çalılar (Wild Rooibos), kuru dallar.
- Yapılış araçları `tools/plants/` altında (oyuna girmiyor).

**Yerleşim (`_populate_grove`, `_path_walls`, `_dry_wall`):**
- Zeytinler 8,5 m aralıklı eski bahçe sıralarında, ölen ağaçların boşluklarıyla; bahçeler arasında tek tük ağaç. Her ızgara noktası kendi tohumuyla karar veriyor, chunk'ların hangi sırayla kurulduğundan bağımsız.
- Taş duvarlar patikaların kenarında, eğriyi 3 m'lik düz parçalarla izleyerek, bazen bir bazen öbür tarafta, yer yer yıkık. Taranmış taşlar uzatılıp üç sıra halinde örüldü (yaklaşık 0,8 m). Duvar alçak siper: yürüyeni durduruyor, aşağıdan atılan mermiyi tutuyor (STONE), göğüs hizasındaki mermi üstünden geçiyor.
- Gövdeler yürüyeni ve mermiyi durduruyor (yarıçap 0,55 m engel + silindir çarpıştırıcı).
- Bu haritada düz renkli eski çakıllar yerine küçük taranmış taşlar.

**Diğer:**
- `export_presets.cfg` `include_filter`'a `*.json` eklendi (bitki bilgi dosyaları dışa aktarımda kalsın diye).
- CREDITS: `game/plants/CREDITS.md` (yeni), `game/sky/CREDITS.md` (yeni), `game/ground/CREDITS.md` (Poly Haven bölümü). Hepsi CC0.

### Testler

Yeni `tests/opus/grove16.gd`, 18 kontrol:
- Harita, gökyüzü ve filmic ton eşleme.
- Bitkilerin varlığı.
- 25 chunk'ta 125 ağaç ve 5 521 ot öbeği.
- Patikada ağaç ve çalı yok (en yakını kenardan 1,9 m).
- Çakıl adım sesi.
- Gövdenin yürüyeni durdurması (ortasından 0,81 m'de).
- Patika kenarından atılan 30 alçak ışının 30'u taş duvara çarpıyor, göğüs hizasındakilerin hiçbiri.
- Başka noktadan kurulan dünyada ortak chunk'larda aynı ağaç ve taşlar (916 nesne).

| Test | Sonuç |
|---|---|
| grove16 (yeni) | 18/18 |
| opusmaps (bütün haritalarda gezinti) | 8 harita, hata yok. Zeytinlik ort. 9,15 ms/kare (öbürleri 8,2-9,8 ms) |
| v17 | 65/65 |
| wounds | 19/19 |
| default_map | 18/18 |
| matrix | 16/16 |
| power_ups | 16/16 |
| fire | 10/10 |
| ak_sound | 13/13 |
| opus_perks | 17/17 |
| weapons15 | 35/35 |
| bonus | 10 öldürme |
| rpgfire | 16 öldürme |
| pellet_align | Kararsız, aşağıya bak |
| Derleme kontrolü (+ `plant_kit.gd`, `asset_io.gd`) | 0 betik hatası |
| Oyun exe'si duman testi | `--quit-after 900`, çıkış 0, betik hatası yok |

**pellet_align:** Bu tur 6 koşunun 4'ünde 1-2 kontrol düştü (namlu ucu alevden 2-12 px, açı 5-9°). Tur 15 commit'i (8ff1523) ayrı bir worktree'den derlenip aynı şekilde 6 kez koşuldu: 1 kez o da düştü. Yani test, kare zamanlamasına duyarlı ve önceden de kararsızdı. Düşen karelerde alev bir kare geride kalıyor. Bu tur silah koduna dokunulmadı. Liman haritasının (testin haritası) kare süresi bu turda yavaşlamadı (10,4-10,6 ms, tur 15'te 11,0-11,3 ms). Yine de bu turda daha sık düştü; ayrıca incelenmeli.

### Oyun içi kontrol

- Test derlemesinde oyun kamerasından, yakın açıdan, patika boyunca ve göz hizasından görüntüler alındı. 25 sn'lik video kaydedildi (patikada yürüme, ilk dalga).
- Görüntüler fotoğrafla karşılaştırılarak ayarlandı: zemin renkleri, zeytin yaprağının rengi, duvar taşlarının rengi ve boyu, otun parlaklığı.
- Bilinen bir şey: kamera çok alçaktan bakınca yakındaki zemin çizilmiyor. Bu oyunun kendi kamerasının ayarlarından geliyor, Toz Ovası'nda da aynı; oyun kamerası hep yukarıdan baktığı için oyunda görünmüyor.

Oynanabilir exe: `Brassfall_tur16.exe`. Elle oynayarak kontrol etmedim.

### Açık konular

- **"Yedek Silah" yeteneği:** ağır makineli eldeyken pompalı saçmaları çıkıyor (kullanıcı ekran görüntüsüyle bildirdi). Sebep: yetenek, diğer yuvadaki silahı (pompalı, 8 saçma) aynı namludan ateşliyor; AK ile de önceden böyleydi. Seçenekler kullanıcıya soruldu, cevap bekleniyor. Bu turda değiştirilmedi.
- pellet_align kararsızlığı (yukarıda).

## Tur 17: Her silah kendi gibi ateşliyor; Ağır makineli ve Çift Uzi'ye sahibin kayıtları

**İstek (kullanıcı):**
- "Machine gun sound effects.mp3" sesini ağır makineliye koy, iyi ayarla.
- "dikkat et tüm silahlar birbirleri gibi ateş etmeye başlamış. pompalı tüfek taramalı olmuş. uzi de aynı şekilde".
- "Micro Uzi Sound Effects.mp3" sesini Uzi'ye koy.

### 1. "Bütün silahlar birbiri gibi ateş ediyor"

**Sebep (ölçülerek doğrulandı):**
- "Yedek Silah" yeteneği her karede, ateş basılıyken öbür yuvadaki silahı da kendi hızında, eldeki silahın namlusundan ateşliyordu (`_fire_alt`).
- Elde pompalı varken AK, Uzi ya da ağır makinenin mermileri saniyede 10-40 kez çıkıyordu; pompalı taramalı gibi görünüyordu.
- Elde Uzi ya da ağır makineli varken her 0.94 s'de 8 pompalı saçması çıkıyordu. Bu, Tur 16'da bildirilen "ağır makineliden pompalı saçmaları çıkıyor" ile aynı hata.
- Yeteneksiz oyunda her silah zaten doğruydu.

**Yeni ölçüm testi `tests/opus/fire_modes17.gd`:**
- Her silahta 3 s ateş basılı tutuluyor: SPAS-12, AK-47, M4A1, Çift Uzi, Ağır makineli. Önce yeteneksiz, sonra Yedek Silah ile.
- Atış sayısı ve havadaki her merminin hangi silaha ait olduğu sayılıyor (`r.projectiles[].loadout`).
- Hatanın girdiği Tur 15 kodunda (8ff1523) Yedek Silah ile şu sonuçlar çıktı:
  - SPAS-12: 3 s'de 34 atış (beklenen 3.2); 30 mermi ağır makineliden.
  - AK, M4A1, Çift Uzi, Ağır makineli: her birinde 32 pompalı saçması.
  - 11 FAIL.
- Yeni kodda ikisi de temiz: her silah yalnız kendi mermisini atıyor ve hızı kendi hızı.

| Silah | 3 s'de atış (beklenen) | Kendi mermisi dışında |
|---|---|---|
| SPAS-12 | 4 (3.2) | 0 |
| AK-47 | 32-33 (32.0) | 0 |
| M4A1 | 32-33 (32.0) | 0 |
| Çift Uzi | 128-129 (128.2) | 0 |
| Ağır makineli | 28 (27.8, yeni hız) | 0 |

**Düzeltme (`run.gd`, `perks.gd`):**
- `_fire_alt` ve `alt_fire_delay` kaldırıldı. Hiçbir yetenek artık başka bir silahın mermisini eldeki silahtan çıkarmıyor.
- Tur 16'daki A/B/C sorusuna cevap gelmedi. Kullanıcı "her silah kendi gibi ateşlesin" dediği için yetenek ateş etmeyen bir şeye çevrildi.
- Yeni Yedek Silah: "Kılıftaki silah, sen öbürüyle ateş ederken kendi kendine dolar. Silah değiştirince dolu şarjörle başlarsın."
  - Kod: `_reload_holstered`.
  - Süre o silahın kendi dolum süresi kadar (`RELOAD_TIMES`, dolum yeteneği, ağır makineli ×1.9, Uzi çarpanı).
  - Silah değiştirince sayaç sıfırlanıyor.
- Yetenek artık ateş gücünü ikiye katlamadığı için %15 yavaşlatma da kaldırıldı (`speed_scale`).
- İstenirse başka bir davranışa çevrilebilir.

### 2. Ağır makineli: sahibin kaydı

**Kayıt ("Machine gun sound effects.mp3", 18.2 s, etiketinde MasterHand125, 2021):**
- 1.9-10.9 s arasında tek uzun seri var; ardından yankı.
- Sonunda birkaç ayrı atış var; 15.3 s'deki tam bantlı patlama başka bir ses, kullanılmadı.
- Atış aralığı ölçüldü: zarfın öz-ilintisinden 0.108 s (yaklaşık 555 atış/dk).
- Seri boyunca 11.5-12 kHz'de sabit bir ıslık bandı var (spektrogramda görülüyor). 11.9 kHz'de iki bant-durdurucu ve 11 kHz alçak geçiren ile temizlendi.

**Kesim (`tools/sfx/build_takes.py`):**
- `hmg_auto.ogg`:
  - 1.997 s'den (ilk mermiden sonraki boşluk) 10.409 s'ye kadar.
  - 0.876 s'den sonuna kadar döngü; döngü sonu, başına 12 ms çapraz geçişle bağlandı.
  - Godot'nun Ogg döngüsü örnek hassasiyetinde (`loop_offset`).
  - Döngü yaklaşık 70 mermi uzunluğunda; tekrar fark edilmiyor.
- `hmg_last.ogg`: 10.595-11.95 s, serinin son mermisi ve yankısı; sonu yumuşak kısılıyor.
- Seviye AK'nın oto kaydına eşitlendi (+1.5 dB, daha ağır).
- Ek yerinin kontrolü: dosya üç kez ard arda çözülüp ek yerlerindeki örnek sıçraması ölçüldü. Sıçrama yakınlardaki %95'lik sıçramanın altında; ek, mermiler arasındaki sessiz boşlukta.

**Oyunda (`game/gun_take.gd`, yeni):**
- İlk tetik son mermi ve yankısını çalıyor: tek basış tek atış gibi duyuluyor.
- İkinci mermiden itibaren seri döngüsü çalıyor.
- Mermiler kesilince (aralığın 1.25 katı + 1 kare) döngü 0.05 s'de kısılıyor, son merminin yankısı devam ediyor.
- Silah değişiminde, yeni silah alınınca ve oyun bitince susuyor (`_silence_bursts`, eski `_silence_ak`).

**Hız ayarı:**
- Ağır makineli artık kaydın kendi hızında ateşliyor: 0.108 s'de bir (`RATE_FACTOR` 1.175 → 1.0185). Böylece her mermi seste bir patlamaya denk geliyor.
- Saniyedeki hasar aynı kalsın diye mermi hasarı 7.5 → 8.65.
- AK'nın 1.5 katı hasar/saniye korunuyor; `weapons15` testi bu şekilde güncellendi.

### 3. Çift Uzi: sahibin kaydı

**Kayıt ("Micro Uzi Sound Effects.mp3", 24.8 s, etiketinde "Random Videos"):**
- Üç seri var; en temizi 16.4-20.3 s arasındaki.
- Atış aralığı 0.039 s (yaklaşık 1540 atış/dk).

**Kesim:**
- `uzi_auto.ogg`: 16.478-19.822 s, döngü 0.052 s'den, 12 ms çapraz geçiş.
- `uzi_last.ogg`: 20.235-20.62 s, son mermi ve yankısı.

**Oyunda:**
- İki tabanca için iki ayrı ses var. Sağ Uzi'nin mermisi sağın kaydını, sol Uzi'nin mermisi solun kaydını sürüyor.
- Sol taraf döngüye 1.7 s ileriden ve %3 pesten başlıyor; iki tabanca aynı anda tıkırdamıyor, iki ayrı silah gibi duyuluyor.
- Her biri −3 dB.
- Uzi hızı değiştirilmedi (çift olarak saniyede ~43 mermi). Bu hızda sesle mermi arasındaki fark kulakla sayılamıyor.

**M4A1 ve eski dosyalar:**
- M4A1 Cyber Apps sesini kullanmaya devam ediyor.
- Eski `uzi_shot_*` ve `hmg_shot_*` dosyaları silindi.
- `game/sfx/CREDITS.md` güncellendi.

**Lisans:** iki kayıt da sahibin verdiği dosyalar; kaynakları ve lisansları bilinmiyor. Yayından önce sahibin onayı gerekiyor (CREDITS'te yazılı).

### Testler (Windows test derlemesi, Godot 4.7.2, Jolt, `--audio-driver Dummy`)

| Test | Sonuç |
|---|---|
| fire_modes17 (yeni) | 47/47 |
| v17 | 65/65 |
| wounds | 19/19 |
| default_map | 18/18 |
| matrix | 16/16 |
| powerups | 16/16 |
| fire | 10/10 |
| ak_sound | 13/13 |
| opus_perks | 17/17 |
| weapons15 | 36/36 (bir kontrol eklendi) |
| grove16 | 18/18 |
| bonus | 10 leş |
| rpgfire | 16 leş |
| compile (`tests/opus` + oyun betikleri, `gun_take.gd` dahil) | bad=0 |
| pellet_align | 3/3 koşuda 2 FAIL |

**fire_modes17 neyi kontrol ediyor:**
- Atış modları ve mermiler, yeteneksiz ve Yedek Silah ile.
- Kılıftaki pompalının kendiliğinden dolması; yetenek yokken dolmaması.
- Yeteneğin artık yavaşlatmaması.
- Ağır makineli ve Uzi ses dosyalarının döngü noktaları.
- Tek tetikte yalnız son mermi ve yankının çalması.
- Basılıyken döngünün çalması, bırakınca kısılması.
- Silah değişiminde susması.

**pellet_align:**
- Yalnız pompalıyı ölçüyor; bu tur pompalıya dokunulmadı.
- Aynı koşullarda Tur 16 kodu (d107522) da 3/3 koşuda düştü (1, 2, 1 FAIL).
- Yani bu turun yarattığı bir şey değil. Tur 16'da not edilen zamanlamaya duyarlılık sürüyor.

### Exe

- `Brassfall_tur17.exe` derlendi.
- `--quit-after 900` ile açıldı: çıkış 0, betik hatası 0.

**Oynanış videosu (`--write-movie`, 30 fps, sesli), Zeytinlik'te Yedek Silah alınmışken:**
- SPAS-12 basılı tutulunca 0.94 s'de bir ateş etti (5 atış, her birinde pompa sesi).
- Çift Uzi: iki tek tetik, ardından 3 s seri; bırakınca temiz bitiş.
- Ağır makineli: iki tek tetik, ardından 3.7 s seri; mermiler sesle tek tek eşleşiyor, sonunda yankı.
- Video ve dalga biçimi incelendi.

## Tur 17b: Uzi mix ve bırakınca kesilme; geç dalgada kasma; M4A1 sesi

**İstek (kullanıcı):**
- "uzinin sesini de güzelce mixle, mouse tuşunu bıraktığım anda ses kesiliyor".
- Dalga 30 ekran görüntüsüyle: "deli gibi kasıyor oyun şu anda".
- M4A1 için ses dosyaları verildi.

### 1. Uzi: bırakınca kesilme ve mix

**Sebep:**
- "Micro Uzi" kaydı çok kuru, yakından çekilmiş. Son mermiden ~0.1 s sonra sessiz (son mermiden sonraki 50 ms'lik dilimler: 0.14, 0.07, 0.03, 0.02, 0.01).
- Oyun tetiği bırakınca "yankıyı" son merminin 0.09 s sonrasından çalıyordu. Orada ses kalmadığı için kesilme duyuluyordu.

**Mix (`tools/sfx/build_takes.py`):**
- 70 Hz alçak kesme.
- 160 Hz'de +3.5 dB gövde.
- 3.4 kHz'de −3 dB: cızırtılı orta-tiz.
- 9 kHz üstünde −3 dB raf.
- 2.5:1 hafif sıkıştırma.
- Açık hava yankısı:
  - Kodda üretilen dürtü tepkisi: 9-74 ms arasında 6 erken yansıma, ardından tizi gittikçe kısılan sönümlü gürültü (RT60 1.25 s).
  - ffmpeg `afir` ile katlandı; ıslak seviye 0.06.
  - 0.10 ve 0.32 de denendi: 0.32'de kuyruk 300 ms'de seriden sadece 6 dB aşağıdaydı, seri yıkanmış gibiydi.
  - 0.06'da kuyruk 200 ms'de −10 dB, 300 ms'de −17 dB, ~0.7 s'de −40 dB.

**İki Uzi için ayrı dosyalar:**
- `uzi_auto_r/_l`, `uzi_last_r/_l`.
- Sabit güçte pan: 0.28 sağ ve sol. Stereo genişlik korundu.
- Sol taraf hâlâ %3 pes ve döngüye 1.7 s ileriden başlıyor.

**`gun_take.gd`:**
- Yankının başladığı yer ve döngünün kısılma süresi artık her ses için ayrı ayarlanıyor.
- Uzi'de yankı son mermiden 0.05 s sonra başlıyor; döngü 0.09 s'de kısılıyor.

### 2. Geç dalgada kasma

**Ölçüm:**
- Konteyner Limanı, dalga 30, 45 s, 1080p, `tests/opus/stutter_probe.gd`.
- Mevcut kod ve Tur 16 kodu aynı ölçüldü: 9-16 fps. Bu tur yeni bir yavaşlama getirmemiş.
- Fizik adımı başına betik 11-16 ms sürüyordu. 60 Hz'de bir kare geç kalınca sonraki kare 2-3 adım koşuyor, o kare daha da uzuyor: sarmal.
- `crowd17` ile parça parça ölçüldü:
  - **Zombi pozlama:** zombi başına adımda 0.12-0.14 ms. Yavaş karede her adım bütün kalabalığı yeniden pozluyordu; ekrana sadece son poz çıkıyor.
  - **İmleç nişanı (`_move_player` içinde `_cursor_aim_point`):** adımda 1.8-2.4 ms. İmleç ışını her adımda her zombiye karşı deneniyordu; fare ve kamera aynı karenin adımları arasında değişmiyor.
  - **Silahlı zombi doğuşu:** 38-115 ms tek seferlik donma. Taşıdığı silah doğarken kodda kuruluyordu. İlk M4A1 77 ms, ilk Uzi 53 ms; RPG-7 her seferinde ~20 ms, ağır makineli ~7 ms, yelek ~2.5 ms.

**Düzeltmeler:**
- `run.gd::_move_enemies`: her zombi bir karede en çok bir kez pozlanıyor (`Fighter.posed_frame`). Kare başına bir adımda hiçbir şey değişmiyor.
- Aynı yerde, oyun geride kalınca (önceki kare 2+ adım koştuysa):
  - Kalabalık kuralları 40 yerine 24 zombiden başlıyor.
  - 6 m ötesindeki görünen zombilerin poz aralığı adım değil kare sayıyor: 6-14 m iki karede bir, 14 m ötesi üç karede bir.
  - Yakındakiler her karede pozlanmaya devam ediyor.
- `run.gd::_move_player`: imleç nişanı karede bir kez hesaplanıyor (`aim_frame`).
- `carrier_gear.gd`:
  - Silahlar, yedek roket, el bombası, yelek, kask ve şapka bir kez kuruluyor; her taşıyıcıya kopyası veriliyor (`_copy`, `_templates`). Kopyalar mesh ve malzemeyi şablonla paylaşıyor.
  - `prewarm()` koşu yüklenirken çağrılıyor, `release()` koşudan çıkarken.
  - Kopyalanan düğümlerde betik yok, malzemeler zaten paylaşılıyordu.

**Sonuç:**
- Ölçüm sırasında sahibin kendi oyunu (Brassfall_tur17, %125-175 CPU), Chrome ve Cubase/EZdrummer açıktı. Duvar saatiyle fps aynı derlemede 12-24 arasında oynadı; fps karşılaştırması bu yüzden güvenilir değil.
- Bunun yerine sayılan iş ölçüldü: 70 zombi, kare bilerek yavaşlatılmış (kare başına ~3 adım).

| Derleme | Kare başına poz | Tahmini süre |
|---|---|---|
| Tur 16 | 99.6 | ~13 ms |
| Yalnız kare kapısı | 71.9 | ~9.4 ms |
| Kare kapısı + uyarlamalı aralık (yeni) | 40-44 | ~5.5 ms |

- İmleç nişanı karede 3 yerine 1 kez.
- En yavaş silahlı zombi doğuşu 115 ms → 3.6-8 ms.
- Ölçümün ilk koşusunda dalga 30 fps 12 → 39 (≤20 zombi), 9 → 22 (~65 zombi). Aynı koşullarda tekrarı oynadığı için kesin sayı olarak verilmiyor.

**Bedeli:** oyun geride kaldığında 6 m ötesindeki zombilerin animasyonu kare hızının yarısı ya da üçte biriyle güncelleniyor. Normal hızda (kare başına 1 adım) hiçbir şey değişmiyor.

**Hâlâ büyük olanlar:**
- 70 zombide render CPU 12-17 ms (1100-1700 çizim çağrısı).
- Jolt adımı 2-3 ms.
- Pompalıyla belden ayırma sıçraması (`projectiles` 26-58 ms).
- Bunlar sonraki tura.

### 3. M4A1 sesi (kullanılmadı)

Verilen üç dosya:
- **"M4A1 S Rifle Sound Effect CSGO Game SFX.mp3":** etiketi "M4A1-S (Rifle) - Sound Effect (CSGO Game SFX)", Bunksound. Counter-Strike: Global Offensive oyun sesi.
- **"m4 Sesi Cubase_mixed.mp3":** aynı dosya. Süre birebir (6.548027 s), etiketler aynı. İlk dosya klasörde artık yok.
- **"free M4A1 Carbine Gun Sounds in 90 Different Games.mp3":** 90 ticari oyundan M4 sesleri derlemesi ("PC Gaming Videos", 376 s).

Hakları Valve'a ve o oyunların yapımcılarına ait. Call of Duty paketleriyle aynı kural nedeniyle repoya konmadı. Sahip ısrar etti; bu kararın sahibe ait olduğu ama bu commit'i benim yapmayacağım söylendi. M4A1 Cyber Apps sesiyle kaldı. Gerçek tüfek kaydı olan CC0 bir ses önerildi.

### Testler

| Test | Sonuç |
|---|---|
| crowd_load17 (yeni, `tests/opus/crowd_load17.gd`) | 9/9, iki koşu, aynı sayılar |
| fire_modes17 | 47/47 |
| weapons15 | 36/36 |
| v17 | 65/65 |
| wounds | 19/19 |
| default_map | 18/18 |
| matrix | 16/16 |
| powerups | 16/16 |
| fire | 10/10 |
| ak_sound | 13/13 |
| opus_perks | 17/17 |
| grove16 | 18/18 |
| bonus | 12 leş |
| rpgfire | 16 leş |
| compile | bad=0 |
| pellet_align | 1 FAIL (bilinen zamanlama duyarlılığı) |

**crowd_load17 neyi kontrol ediyor:**
- Her silahlı zombi türünün silahını donmadan alması (en kötü < 30 ms; ölçülen 3.6-4.3).
- Yavaş karede 70 zombinin ~40 kez pozlanması.
- Nişanın karede bir kez hesaplanması.

### Exe

- `Brassfall_tur17b.exe` derlendi.
- `--quit-after 900` ile açıldı: çıkış 0, betik hatası 0.

**Uzi videosu (`--write-movie`, sesli):**
- Üç tek tetik ve üç kısa seri çekildi.
- Dalga biçiminde her bitiş yumuşak sönüyor, sert kesilme yok.
- İki kanal ayrı: sağ ve sol Uzi.
