extends RefCounted
## Playable arenas. Campaign layouts come from the selected chapter.
const Assets := preload("res://game/asset_io.gd")
const MAPS := [
	{
		"id": "grove", "name": "Yitik Muhafız", "tag": "ORMAN HARABELERİ  ·  ARENA",
		"desc": "Dev muhafızın gölgesinde, yıkık kapının önündeki patikayı savun. Sürüler çayırın iki ucundan geliyor.",
		"endless": false, "accent": Color("#dddf90"), "sky": Color("#345550"),
		"ground": [Color("#22372c"), Color("#8eae51"), Color("#dec18a")],
		"threat": "İki cephe", "light": "Orman güneşi",
		"preview": "res://game/art/grove27.jpg",
	},
	{
		"id": "frost", "name": "Ayaz Surları", "tag": "KARLI SUR  ·  ARENA",
		"desc": "Buzullar arasında, dev bir iskeletin gölgesinde nöbet tut. Sürüler dar sur yolunun iki ucundan yaklaşıyor.",
		"endless": false, "accent": Color("#abd8ff"), "sky": Color("#557294"),
		"ground": [Color("#273545"), Color("#c9dded"), Color("#8aa9c5")],
		"threat": "İki cephe", "light": "Kış güneşi",
		"preview": "res://game/art/frost27.jpg",
	},
	{
		"id": "citadel", "name": "Taç Kapısı", "tag": "BUZUL KALESİ  ·  ARENA",
		"desc": "İki taş kralın gölgesindeki avluyu savun. Sürüler iki yandan ve güneyden yaklaşıyor.",
		"endless": false, "accent": Color("#c8e9f8"), "sky": Color("#7897ac"),
		"ground": [Color("#36475c"), Color("#e0e9ec"), Color("#b19761")],
		"threat": "Üç cephe", "light": "Kış güneşi",
		"plate": "res://game/art/citadel27.png",
	},
	{
		"id": "oasis", "name": "Güneş Vahası", "tag": "ÇÖL TAPINAĞI  ·  ARENA",
		"desc": "Palmiyelerin gölgesindeki taş geçidi tut. İki uçtan gelen sürüler seni kıyıya sıkıştırmadan yer değiştir.",
		"endless": false, "accent": Color("#f2c985"), "sky": Color("#947044"),
		"ground": [Color("#216269"), Color("#f0cf9c"), Color("#4fafab")],
		"threat": "İki cephe", "light": "Öğle güneşi",
		"plate": "res://game/art/oasis27.png",
	},
	{
		"id": "tower", "name": "Zirve Kulesi", "tag": "MERMER KULE  ·  ARENA",
		"desc": "Kulenin çevresindeki mermer terasta ilerle. İki yandan gelen sürüler dönüşte gözden kaybolabilir.",
		"endless": false, "accent": Color("#f4da9b"), "sky": Color("#7798b5"),
		"ground": [Color("#2d4056"), Color("#ede6d6"), Color("#7d8a94")],
		"threat": "İki cephe", "light": "Dağ güneşi", "area": "Halka",
		"preview": "res://game/art/tower28.jpg",
	},
	{
		"id": "glacier", "name": "Buzul Geçidi", "tag": "BUZUL VADİSİ  ·  ARENA",
		"desc": "Üç dağın arasındaki buz düzlüğünde savaş. Sürüleri dar geçitlere çek veya açık arazide etraflarından dolaş.",
		"endless": false, "accent": Color("#9be3ff"), "sky": Color("#678caa"),
		"ground": [Color("#213959"), Color("#e0f2fc"), Color("#6ba8c5")],
		"threat": "İki cephe", "light": "Kış güneşi", "area": "Havza",
		"preview": "res://game/art/glacier31.jpg",
	},
	{
		"id":"city", "name":"Kent Meydanı", "tag":"ŞEHİR MERKEZİ  ·  ARENA",
		"desc":"Dört caddenin kesiştiği meydanda sürüyü karşıla. Araçların arkasından gelenleri izle, kaldırımda kaçış yolu bırak.",
		"endless":false, "accent":Color("#ffb467"), "sky":Color("#91574a"),
		"ground":[Color("#43434a"),Color("#8c8072"),Color("#695848")],
		"threat":"Dört cephe", "light":"Gün batımı", "area":"Kavşak",
		"preview":"res://game/merkez37.jpg",
	},
]
const DEFAULT: String = MAPS[0].id
static var _plates := {}


# Raw images in a packed build bypass Godot's resource cache. Share each
# texture between its card, the menu backdrop and the playable arena.
static func plate(id: String) -> Texture2D:
	if _plates.has(id):
		return _plates[id]
	var path := str(find(id).get("plate", ""))
	if path.is_empty():
		return null
	var texture := Assets.texture(path)
	if texture != null:
		_plates[id] = texture
	return texture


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
