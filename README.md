# Brassfall

Godot 4.7.2 ve GDScript ile geliştirilen, yukarıdan kameralı tek oyunculu hayatta kalma oyunu. Godot editöründe `project.godot` dosyasını açıp **F5** ile ana menüden başlatın.

- **Hikâye** dört perdede 20 bölüm içerir. Bir bölüm bitince sıradaki açılır. Açık bölümler cihazda kaydedilir. Dönüşmüş özel harekâtçı yalnızca yakından saldırır ve otomatik tüfeğini düşürür.
- **Survival** tek arenada sınırsız dalga sunar. Düşman sayısı ve yaklaşma hızı artar. Düşman düşürmek ve dalga tamamlamak puan kazandırır. Yenilgi veya duraklatma menüsünden koşuyu bitirme sonrasında en yüksek 10 sonuç cihazda saklanır.

| Eylem | Klavye / fare | Kumanda (Xbox düzeni) |
|---|---|---|
| Hareket | WASD / yön tuşları | Sol çubuk |
| Nişan ve ateş | Fare, sol tık | Sağ çubuk, sağ tetik |
| Silahı al / görev hedefini kullan | F | A |
| Doldur | R | X |
| Silah değiştir | Tab | Y |
| Duraklat | Esc | Menü |

Açılış sahnesi için özel hazırlanmış sabit açılı çevre görseli, gerçek zamanlı oynanış ve efektlerle birleştirilir. Hikâyedeki her konum ayrı bir çevre görseli kullanır. Yedek çevreler prosedürel 3D olarak oluşturulur. Grafikler ve bölüm dengesi geliştirme aşamasındadır.

## Hareket ve atış · v0.2.0

Kahraman, yürüyenler ve özel harekâtçı sekiz yöne döner. Yürüyüş pozu kat edilen mesafeye göre ilerler. Atışlar namludan çıkar ve uçuş sırasında düşmanla temas ettiklerinde hasar verir.

Hasar mesafesi için bir kare bir oyun birimidir. İlk iki karede tam isabet sıradan bir yürüyeni tek atışta düşürür. İki ile beş kare arasında hasar kademeli azalır. Beş kare ve ötesinde tam isabet yaklaşık üçte iki can götürür. Pompalıda toplam hasar saçmalar arasında bölünür. Zırhlı özel harekâtçı daha dayanıklıdır.

## Windows paketi

Godot 4.7.2 dışa aktarma şablonları kurulu bir bilgisayarda proje kökünde aşağıdaki komutu çalıştırmadan önce `exports` klasörünü oluşturun.

```sh
godot --headless --export-release "Windows Desktop" exports/Brassfall.exe
```

Önceki [tarayıcı prototipi](prototype/index.html) indirildikten sonra tarayıcıda açılabilir. Önceki 2D ağ denemesi `arena.tscn` içinde bulunur.
