extends RefCounted
## Survival maps. The coast, grove and fortress are bounded arenas. Endless maps are
## seeded worlds streamed around the player by endless_world.gd.
##
## ground: [low, high, accent] colors. style: ground shader pattern
##   0 dirt track, 1 concrete slabs, 2 ash with embers, 3 snow, 4 city blocks, 5 sand.
## sun: [color, energy, pitch, yaw]. fog: [color, density]. adjust: [brightness, contrast, saturation].
## features: relative weights of landmark kinds; density: landmarks per 24 m chunk.
## props: chance that a chunk holds a barrel/drum/crate cluster.
## litter: scanned models (game/models) dropped loose on the ground, expected count per chunk.
## surface: photographed ground materials (game/ground), each followed by the metres one
##   repeat covers; style decides where the second (and third) shows. grade: 0 keeps the
##   photos' own colour, 1 recolours them fully to the ground palette.

const DEFAULT := "dust"

const MAPS := [
	{
		"id": "classic", "name": "Liman Kampı", "tag": "KLASİK ARENA",
		"desc": "İlk arena. Kıyıya sıkışmış küçük bir kamp, deniz ve terk edilmiş istasyon arabası. Alan sınırlı.",
		"endless": false, "accent": Color("#e3aa62"), "sky": Color("#463e39"),
		"threat": "Dar alan", "light": "Akşam",
	},
	{
		"id": "dust", "name": "Toz Ovası", "tag": "SINIRSIZ  ·  GÜNDÜZ",
		"desc": "Uçsuz bucaksız kurak ova. Paslı araba enkazları, ölü ağaçlar, çit kalıntıları ve rüzgârın savurduğu toz.",
		"endless": true, "accent": Color("#e0a95c"),
		"ground": [Color("#5a4630"), Color("#93744b"), Color("#8b7a5a")], "style": 0, "detail": 0.85,
		"surface": ["ground088", 2.4, "ground085", 2.0], "grade": 0.55,
		"sky": Color("#8a7258"), "ambient": [Color("#9ea9c8"), 0.58], "sun": [Color("#ffe9c9"), 1.23, -31.0, -41.0],
		"fog": [Color("#a88a64"), 0.004], "adjust": [1.0, 1.06, 1.0], "glow": false, "weather": "dust", "night": false,
		"step": &"earth", "density": 3.0, "props": 0.20, "pebbles": 80, "tufts": 90,
		"tuft_colors": [Color("#a88a52"), Color("#7c7147"), Color("#b39f69"), Color("#6a603f")],
		"rock_colors": [Color("#7a6c57"), Color("#988f78"), Color("#5e594b"), Color("#927b62")],
		"features": {"rock": 3.0, "deadtree": 2.2, "car": 1.3, "fence": 0.9, "pole": 0.9, "crates": 0.5, "bones": 0.7, "tank": 0.25, "sandbags": 0.4, "tyres": 0.5, "junk": 0.2},
		"litter": {"tyre": 0.25, "trashbag": 0.12},
		"threat": "Açık alan", "light": "Gündüz",
	},
	{
		"id": "frost", "name": "Ayaz Surları", "tag": "KARLI SUR  ·  ARENA",
		"desc": "Buzullar arasında, dev bir iskeletin gölgesinde nöbet tut. Sürüler dar sur yolunun iki ucundan yaklaşıyor.",
		"endless": false, "accent": Color("#abd8ff"), "sky": Color("#557294"),
		"ground": [Color("#273545"), Color("#c9dded"), Color("#8aa9c5")],
		"threat": "İki cephe", "light": "Kış güneşi",
	},
	{
		"id": "grove", "name": "Yitik Muhafız", "tag": "ORMAN HARABELERİ  ·  ARENA",
		"desc": "Dev muhafızın gölgesinde, yıkık kapının önündeki patikayı savun. Sürüler çayırın iki ucundan geliyor.",
		"endless": false, "accent": Color("#dddf90"), "sky": Color("#345550"),
		"ground": [Color("#22372c"), Color("#8eae51"), Color("#dec18a")],
		"threat": "İki cephe", "light": "Orman güneşi",
	},
	{
		"id": "harbor", "name": "Konteyner Limanı", "tag": "SINIRSIZ  ·  KAPALI HAVA",
		"desc": "Beton rıhtımlar, konteyner koridorları ve vinç ayakları. Dar geçitler, bol patlayıcı varil.",
		"endless": true, "accent": Color("#6fb3c9"),
		"ground": [Color("#46494a"), Color("#606360"), Color("#c9a43a")], "style": 1, "detail": 0.55,
		"surface": ["concrete047a", 2.5, "asphalt031", 2.0], "grade": 0.5,
		"sky": Color("#4a555a"), "ambient": [Color("#8fa8bf"), 0.52], "sun": [Color("#ffedcf"), 1.21, -30.0, -32.0],
		"fog": [Color("#7d8a90"), 0.006], "adjust": [1.0, 1.06, 0.88], "glow": false, "weather": "", "night": false,
		"step": &"stone", "density": 2.0, "props": 0.42, "pebbles": 25, "tufts": 12,
		"tuft_colors": [Color("#6d7046"), Color("#585b3a")],
		"rock_colors": [Color("#6f6f6a"), Color("#85857e"), Color("#595a56")],
		"features": {"container": 3.4, "crates": 1.4, "crane": 0.35, "lamp": 1.0, "barrier": 1.2, "tank": 0.4, "car": 0.4, "utility": 0.6, "junk": 0.6, "tyres": 0.4},
		"litter": {"trashbag": 0.35, "tyre": 0.2, "lpg": 0.1},
		"threat": "Koridorlar", "light": "Bulutlu",
	},
	{
		"id": "forest", "name": "Kül Ormanı", "tag": "SINIRSIZ  ·  ALACAKARANLIK",
		"desc": "Yangından geriye kalan kara gövdeler. Toprakta hâlâ için için yanan közler, havada savrulan kül.",
		"endless": true, "accent": Color("#ff7a2e"),
		"ground": [Color("#26211e"), Color("#433930"), Color("#ff6a1a")], "style": 2, "detail": 0.7,
		"surface": ["ground048", 1.4, "ground042", 2.0], "grade": 0.6,
		"sky": Color("#2e221c"), "ambient": [Color("#98a8ca"), 0.66], "sun": [Color("#ffb56a"), 1.56, -25.0, -60.0],
		"fog": [Color("#5a3a2a"), 0.010], "adjust": [1.0, 1.12, 0.92], "glow": true, "weather": "ash", "night": false,
		"step": &"gravel", "density": 4.2, "props": 0.12, "pebbles": 60, "tufts": 20,
		"tuft_colors": [Color("#3d3328"), Color("#55463a")],
		"rock_colors": [Color("#3e3935"), Color("#57504a"), Color("#2e2a27")],
		"features": {"burnt": 6.0, "rock": 1.4, "log": 1.4, "car": 0.3, "bones": 0.4, "stump": 1.2},
		"threat": "Düşük görüş", "light": "Gün batımı",
	},
	{
		"id": "snow", "name": "Buz Geçidi", "tag": "SINIRSIZ  ·  KAR FIRTINASI",
		"desc": "Karla kaplı çam ormanı ve yolda kalmış kamyonlar. Lapa lapa kar yağıyor, ayak sesleri gıcırdıyor.",
		"endless": true, "accent": Color("#a9d8ff"),
		"ground": [Color("#8693a3"), Color("#b3bdca"), Color("#5f5a56")], "style": 3, "detail": 0.3,
		"surface": ["snow006", 2.5, "snow012", 2.5], "grade": 0.45,
		"sky": Color("#8e9aa8"), "ambient": [Color("#b4c6dc"), 0.42], "sun": [Color("#f4f8ff"), 0.62, -34.0, -40.0],
		"fog": [Color("#aebccb"), 0.009], "adjust": [0.9, 1.08, 0.9], "glow": false, "weather": "snow", "night": false,
		"step": &"gravel", "density": 3.0, "props": 0.15, "pebbles": 18, "tufts": 0,
		"tuft_colors": [Color("#ffffff")],
		"rock_colors": [Color("#6f6a66"), Color("#85807a"), Color("#57534f")],
		"features": {"pine": 5.0, "rock": 1.6, "truck": 0.6, "snowbank": 1.6, "fence": 0.5, "log": 0.6, "stump": 0.7},
		"threat": "Yavaş görüş", "light": "Soğuk",
	},
	{
		"id": "night", "name": "Yağmurlu Banliyö", "tag": "SINIRSIZ  ·  GECE",
		"desc": "Elektrikleri kesik bir banliyö. Islak asfalt, titreyen sokak lambaları, şimşekler. Yolunu el fenerin aydınlatıyor.",
		"endless": true, "accent": Color("#ffd27a"),
		"ground": [Color("#26302a"), Color("#35402f"), Color("#ffd27a")], "style": 4, "detail": 0.45,
		"surface": ["grass004", 1.4, "asphalt031", 2.0, "concrete047a", 2.5], "grade": 0.5,
		"sky": Color("#0c1016"), "ambient": [Color("#7b97ba"), 0.46], "sun": [Color("#7badde"), 0.66, -35.0, -30.0],
		"fog": [Color("#121822"), 0.010], "adjust": [1.0, 1.1, 0.92], "glow": true, "weather": "rain", "night": true,
		"step": &"stone", "density": 0.0, "props": 0.18, "pebbles": 10, "tufts": 20,
		"tuft_colors": [Color("#334a2c"), Color("#2b3d26")],
		"rock_colors": [Color("#4a4c4e"), Color("#3a3c3e")],
		"features": {},
		"litter": {"trashbag": 0.25},
		"threat": "Karanlık", "light": "Gece · Yağmur",
	},
	{
		"id": "olive", "name": "Zeytinlik", "tag": "SINIRSIZ  ·  İKİNDİ GÜNEŞİ",
		"desc": "Akdeniz yamacında eski bir zeytinlik. Sıra sıra zeytin ağaçları, kuru ve yeşil otlar, taş duvarlar, kıvrılan toprak patika, alçak güneşin uzun gölgeleri.",
		"endless": true, "accent": Color("#e9bb6a"),
		"ground": [Color("#857250"), Color("#9c8a5e"), Color("#7a6b4d")], "style": 6, "detail": 0.7,
		"surface": ["withered_grass", 2.0, "sparse_grass", 2.0, "dry_ground_rocks", 3.0], "grade": 0.0, "relief": 1.2, "balance": [Color("#887e50"), Color("#748947"), Color("#9c8669")],
		"sky": Color("#c9b496"), "hdri": "hilly_terrain_01", "sky_energy": 1.0, "sky_ambient": 0.6,
		"ambient": [Color("#d8dde2"), 0.8], "sun": [Color("#ffe6c6"), 1.5, -31.0, -62.0],
		"tonemap": "filmic", "exposure": 1.0, "white": 6.0,
		"fog": [Color("#c8baa0"), 0.0015], "adjust": [1.0, 1.08, 0.95], "glow": false, "weather": "", "night": false,
		"step": &"earth", "density": 2.2, "props": 0.0, "pebbles": 30, "tufts": 0, "grass": 230, "bushes": 3,
		"olive_look": {"tint": Color("#889758"), "response": 1.78, "tint_amount": 0.85, "sway": 0.035, "brightness": 1.5},
		"grass_look": {"green": {"tint": Color("#8f9d53"), "response": 1.74, "tint_amount": 0.72, "brightness": 1.45}, "dry": {"tint": Color("#b6ab79"), "response": 1.91, "tint_amount": 0.6, "brightness": 1.1}},
		"tuft_colors": [Color("#a88a52")],
		"rock_colors": [Color("#8c806b"), Color("#9a8d76"), Color("#7e735f")],
		"wall_colors": [Color("#7c705e"), Color("#6f6553"), Color("#867a66")],
		"features": {"olive": 0.6, "shrub": 1.6, "wall": 0.3, "rock": 1.1, "deadwood": 0.7},
		"threat": "Ağaç arası", "light": "İkindi",
	},
	{
		"id": "canyon", "name": "Kızıl Kanyon", "tag": "SINIRSIZ  ·  KAVURUCU",
		"desc": "Kızıl kum tepeleri, rüzgârın oyduğu kaya sütunları, kaktüsler ve güneşte ağarmış kemikler.",
		"endless": true, "accent": Color("#ff8a4c"),
		"ground": [Color("#7e3f2a"), Color("#a9673f"), Color("#5e2e20")], "style": 5, "detail": 0.55,
		"surface": ["ground049a", 2.0, "rock061", 2.5], "grade": 0.6,
		"sky": Color("#9a5e40"), "ambient": [Color("#a6a6bb"), 0.52], "sun": [Color("#fff0d8"), 1.28, -33.0, -60.0],
		"fog": [Color("#b47a54"), 0.0045], "adjust": [1.0, 1.08, 1.02], "glow": false, "weather": "dust", "night": false,
		"step": &"earth", "density": 2.0, "props": 0.16, "pebbles": 50, "tufts": 14,
		"tuft_colors": [Color("#8d7d44"), Color("#6f6a3a")],
		"rock_colors": [Color("#8a4630"), Color("#a65a3c"), Color("#6e3826")],
		"features": {"mesa": 1.2, "rock": 2.6, "cactus": 2.6, "bones": 1.2, "car": 0.5, "pole": 0.5, "tyres": 0.3},
		"litter": {"tyre": 0.12},
		"threat": "Açık alan", "light": "Kavurucu",
	},
]


static func find(id: String) -> Dictionary:
	for entry: Dictionary in MAPS:
		if entry.id == id:
			return entry
	return MAPS[0]


static func ids() -> PackedStringArray:
	var list := PackedStringArray()
	for entry: Dictionary in MAPS:
		list.append(entry.id)
	return list
