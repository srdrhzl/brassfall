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
