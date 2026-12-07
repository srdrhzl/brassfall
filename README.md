# Brassfall v16

Godot 4.7.2 ile geliştirilen 3D hayatta kalma oyunu. Güncel giriş sahnesi `game/main.tscn`. Önceki tarayıcı prototipi [prototype/index.html](prototype/index.html) dosyasında.

## Kaynaktan çalıştırma

Godot projesini depo kökündeki `project.godot` ile açın. Tam oyun için, yerel v16 projesinin `game/art/` varlıklarını aynı dizine ve kullanılan Godot eklentilerini proje köküne yerleştirin. `tools/assets.sha256` aktif yerel proje varlıklarının yollarını ve SHA-256 özetlerini içerir. Ticari paketler ve ses kayıtları ayrıca temin edilir.

## Windows paketleme ve test

Mevcut paketleme iş akışı, özgün Windows temel oyun EXE'sindeki gömülü Godot kaynak paketini kullanır. Temel EXE hazır kaynakları ve içe aktarma önbelleğini sağlar. PowerShell'de:

```powershell
$env:BRASSFALL_BASE_EXE = 'C:\Brassfall\base\Brassfall.exe'
python tools/package_v16.py
python tools/package_v16.py test
.\V16Verify.exe --audio-driver Dummy
```

Paketleyici önce yerel varlıkları doğrular. Oyun ve test EXE'leri çalışma dizinine yazılır. Oynanış kontrolleri `tests/v16_verify.gd` içinde, 96 düşmanlı kare süresi senaryosu `tests/render_crowd.gd` içindedir.
