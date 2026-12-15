extends RefCounted
## Playable arenas. Campaign layouts come from the selected chapter.
const MAPS := [
	{
		"id": "grove", "name": "Yitik Muhafız", "tag": "ORMAN HARABELERİ  ·  ARENA",
		"desc": "Dev muhafızın gölgesinde, yıkık kapının önündeki patikayı savun. Sürüler çayırın iki ucundan geliyor.",
		"endless": false, "accent": Color("#dddf90"), "sky": Color("#345550"),
		"ground": [Color("#22372c"), Color("#8eae51"), Color("#dec18a")],
		"threat": "İki cephe", "light": "Orman güneşi",
	},
	{
		"id": "frost", "name": "Ayaz Surları", "tag": "KARLI SUR  ·  ARENA",
		"desc": "Buzullar arasında, dev bir iskeletin gölgesinde nöbet tut. Sürüler dar sur yolunun iki ucundan yaklaşıyor.",
		"endless": false, "accent": Color("#abd8ff"), "sky": Color("#557294"),
		"ground": [Color("#273545"), Color("#c9dded"), Color("#8aa9c5")],
		"threat": "İki cephe", "light": "Kış güneşi",
	},
]
const DEFAULT: String = MAPS[0].id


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
