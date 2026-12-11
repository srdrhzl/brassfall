extends RefCounted
## Experience, levels and perks of a survival run.
## Kills feed experience; every level banks one perk choice that the player opens when the
## fight allows (the run never stops by itself in the middle of a horde). The run asks this
## object for its multipliers; the picker asks it for offers and descriptions.

const GROUP_COLORS := {"SİLAH": Color("#f2b04e"), "BEDEN": Color("#6fd6b0"), "KAOS": Color("#ff6a4a")}

## Each perk: id, name, group, max rank, and one line per rank describing what that rank does.
const PERKS := [
	{"id": "reload", "name": "Hızlı Eller", "group": "SİLAH", "max": 3,
		"ranks": ["Doldurma %18 daha hızlı.", "Doldurma toplamda %36 daha hızlı.", "Doldurma toplamda %54 daha hızlı."]},
	{"id": "rate", "name": "Tetik Parmağı", "group": "SİLAH", "max": 3,
		"ranks": ["Atış hızı +%15. Pompa da hızlanır.", "Atış hızı toplamda +%30.", "Atış hızı toplamda +%45."]},
	{"id": "mag", "name": "Geniş Şarjör", "group": "SİLAH", "max": 2,
		"ranks": ["Şarjörler %25 daha büyük.", "Şarjörler %50 daha büyük."]},
	{"id": "pierce", "name": "Delici Mermi", "group": "SİLAH", "max": 2,
		"ranks": ["Mermiler bir gövdeyi delip geçer, %70 güçle devam eder.", "Mermiler iki gövdeyi delip geçer."]},
	{"id": "caliber", "name": "Ağır Kalibre", "group": "SİLAH", "max": 3,
		"ranks": ["Tüm silahlar %15 fazla hasar verir.", "Hasar toplamda +%30.", "Hasar toplamda +%45."]},
	{"id": "leech", "name": "Kan Hasadı", "group": "BEDEN", "max": 3,
		"ranks": ["Her leş 1 can verir.", "Her leş 2 can verir.", "Her leş 3 can verir."]},
	{"id": "stride", "name": "Atlet", "group": "BEDEN", "max": 2,
		"ranks": ["Yürüme ve koşu %8 daha hızlı.", "Yürüme ve koşu %16 daha hızlı."]},
	{"id": "skin", "name": "Kalın Deri", "group": "BEDEN", "max": 3,
		"ranks": ["Alınan hasar %15 azalır.", "Alınan hasar %30 azalır.", "Alınan hasar %45 azalır."]},
	{"id": "secondwind", "name": "Son Nefes", "group": "BEDEN", "max": 1,
		"ranks": ["Öldürücü darbede bir kez ayakta kal: 35 can, iki saniye dokunulmazlık ve sarsıcı bir dalga. Her dalgada yenilenir."]},
	{"id": "adrenaline", "name": "Adrenalin", "group": "BEDEN", "max": 1,
		"ranks": ["Hasar alınca dört saniye boyunca %25 daha hızlı koş ve ateş et."]},
	{"id": "embers", "name": "Kor Patlaması", "group": "KAOS", "max": 3,
		"ranks": ["Leşlerin %8'i yanarak patlar ve çevresini yakar.", "Patlama şansı %16.", "Patlama şansı %24, alan genişler."]},
	{"id": "shock", "name": "Şok Dalgası", "group": "KAOS", "max": 2,
		"ranks": ["Doldururken çevrendeki zombiler geri savrulur.", "Dalga genişler ve çarptığı zombileri yaralar."]},
]
## Offered only when fewer than three perks can still rank up.
const SUPPLY := {"id": "supply", "name": "Takviye", "group": "BEDEN", "max": 999, "ranks": ["35 can ve 500 puan."]}

var level := 1
var xp := 0.0
var pending := 0
var ranks := {}
var taken: Array[String] = []


## Experience needed to go from this level to the next.
static func need(at_level: int) -> float:
	return roundf(7.0 * pow(float(at_level), 1.25))


static func info(id: String) -> Dictionary:
	if id == SUPPLY.id:
		return SUPPLY
	for perk: Dictionary in PERKS:
		if perk.id == id:
			return perk
	return {}


static func color(id: String) -> Color:
	return GROUP_COLORS.get(str(info(id).get("group", "SİLAH")), Color.WHITE)


func rank(id: String) -> int:
	return int(ranks.get(id, 0))


## Add experience; returns how many levels were gained.
func gain(amount: float) -> int:
	xp += amount
	var gained := 0
	while xp >= need(level):
		xp -= need(level)
		level += 1
		pending += 1
		gained += 1
	return gained


func progress() -> float:
	return clampf(xp / need(level), 0.0, 1.0)


## Three different perks to choose from, spread over the groups where possible.
func offer(rng: RandomNumberGenerator) -> Array[String]:
	var open: Array[String] = []
	for perk: Dictionary in PERKS:
		if rank(perk.id) < int(perk.max):
			open.append(perk.id)
	var picks: Array[String] = []
	var groups := {}
	# First pass: one perk per group; second pass: fill from what is left.
	for pass_index in 2:
		var pool := open.duplicate()
		while not pool.is_empty() and picks.size() < 3:
			var id: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
			if picks.has(id):
				continue
			var group := str(info(id).group)
			if pass_index == 0 and groups.has(group):
				continue
			groups[group] = true
			picks.append(id)
	while picks.size() < 3:
		picks.append(SUPPLY.id)
	return picks


func take(id: String) -> void:
	if pending <= 0:
		return
	pending -= 1
	if id != SUPPLY.id:
		ranks[id] = rank(id) + 1
	taken.append(id)


## What the next rank of a perk does, for its card.
func describe(id: String) -> String:
	var lines: Array = info(id).get("ranks", [])
	if lines.is_empty():
		return ""
	return str(lines[mini(rank(id), lines.size() - 1)])


# ---------------------------------------------------------------- effects the run reads

func reload_scale() -> float:
	return 1.0 - 0.18 * rank("reload")


func rate_scale() -> float:
	return 1.0 + 0.15 * rank("rate")


func capacity(base: int) -> int:
	return maxi(base, roundi(base * (1.0 + 0.25 * rank("mag"))))


func pierce() -> int:
	return rank("pierce")


func damage_scale() -> float:
	return 1.0 + 0.15 * rank("caliber")


func leech() -> int:
	return rank("leech")


func speed_scale() -> float:
	return 1.0 + 0.08 * rank("stride")


func damage_taken_scale() -> float:
	return 1.0 - 0.15 * rank("skin")


func ember_chance() -> float:
	return 0.08 * rank("embers")


func ember_radius() -> float:
	return 2.6 if rank("embers") < 3 else 3.3


func shock_radius() -> float:
	return [0.0, 3.4, 4.6][clampi(rank("shock"), 0, 2)]
