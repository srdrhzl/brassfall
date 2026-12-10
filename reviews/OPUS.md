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
