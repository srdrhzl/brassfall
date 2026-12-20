extends RefCounted
## Experience, levels and perks of a survival run.
## Kills feed experience; every level banks one perk choice that the player opens when the
## fight allows (the run never stops by itself in the middle of a horde). The run asks this
## object for its multipliers; the picker asks it for offers and descriptions.

const GROUP_COLORS := {"SİLAH": Color("#f2b04e"), "BEDEN": Color("#6fd6b0"), "KAOS": Color("#ff6a4a")}

## Each perk: id, name, group, max rank, and one line per rank describing what that rank does.
const PERKS := [
	{"id": "fastshot", "name": "Seri Atış", "group": "SİLAH", "max": 1,
		"ranks": ["Atış hızı iki katına çıkar."]},
	{"id": "armor", "name": "Zırh Delici", "group": "SİLAH", "max": 1,
		"ranks": ["Mermiler önündeki tüm gövdeleri delip geçer ve üç kat hasar verir."]},
	{"id": "fastloader", "name": "Hızlı Doldurucu", "group": "SİLAH", "max": 1,
		"ranks": ["Şarjörü iki kat hızlı doldurursun."]},
	{"id": "poison", "name": "Zehirli Mermi", "group": "SİLAH", "max": 1,
		"ranks": ["İsabet alan zombi zehirlenir ve beş saniye içinde ölür."]},
	{"id": "caliber", "name": "Ağır Kalibre", "group": "SİLAH", "max": 3,
		"ranks": ["Tüm silahlar %15 fazla hasar verir.", "Hasar toplamda +%30.", "Hasar toplamda +%45."]},
	{"id": "mag", "name": "Geniş Şarjör", "group": "SİLAH", "max": 2,
		"ranks": ["Şarjörler %25 daha büyük.", "Şarjörler %50 daha büyük."]},
	{"id": "altweapon", "name": "Yedek Silah", "group": "SİLAH", "max": 1,
		"ranks": ["Kılıftaki silah, sen öbürüyle ateş ederken kendi kendine dolar. Silah değiştirince dolu şarjörle başlarsın."]},
	{"id": "regen", "name": "Yenilenme", "group": "BEDEN", "max": 1,
		"ranks": ["Sağlığın kendi kendine yenilenir: saniyede 2 can."]},
	{"id": "runner", "name": "Hızlı Koşucu", "group": "BEDEN", "max": 1,
		"ranks": ["Yürüme ve koşu %35 daha hızlı."]},
	{"id": "toughreload", "name": "Sağlam Doldurucu", "group": "BEDEN", "max": 1,
		"ranks": ["Şarjör değiştirirken hiç hasar almazsın."]},
	{"id": "bandage", "name": "Bandaj", "group": "BEDEN", "max": 3,
		"ranks": ["Tek seferlik: canın anında tamamen dolar."]},
	{"id": "leech", "name": "Kan Hasadı", "group": "BEDEN", "max": 3,
		"ranks": ["Her leş 1 can verir.", "Her leş 2 can verir.", "Her leş 3 can verir."]},
	{"id": "skin", "name": "Kalın Deri", "group": "BEDEN", "max": 3,
		"ranks": ["Alınan hasar %15 azalır.", "Alınan hasar %30 azalır.", "Alınan hasar %45 azalır."]},
	{"id": "secondwind", "name": "Son Nefes", "group": "BEDEN", "max": 1,
		"ranks": ["Öldürücü darbede bir kez ayakta kal: 35 can, iki saniye dokunulmazlık ve sarsıcı bir dalga. Her dalgada yenilenir."]},
	{"id": "adrenaline", "name": "Adrenalin", "group": "BEDEN", "max": 1,
		"ranks": ["Hasar alınca dört saniye boyunca %25 daha hızlı koş ve ateş et."]},
	{"id": "coldblood", "name": "Soğukkanlı", "group": "KAOS", "max": 1,
		"ranks": ["Sana vuran zombi üç saniye felç olur."]},
	{"id": "plague", "name": "Salgın", "group": "KAOS", "max": 1,
		"ranks": ["Yakınındaki zombilere hastalık bulaşır; sürekli can kaybederler ve hastalığı yanlarındakilere yayarlar."]},
	{"id": "expert", "name": "Perk Uzmanı", "group": "KAOS", "max": 1,
		"ranks": ["Seviye atladığında üç yerine beş yetenek arasından seçersin."]},
	{"id": "embers", "name": "Kor Patlaması", "group": "KAOS", "max": 3,
		"ranks": ["Leşlerin %8'i yanarak patlar ve çevresini yakar.", "Patlama şansı %16.", "Patlama şansı %24, alan genişler."]},
	{"id": "shock", "name": "Şok Dalgası", "group": "KAOS", "max": 2,
		"ranks": ["Doldururken çevrendeki zombiler geri savrulur.", "Dalga genişler ve çarptığı zombileri yaralar."]},
]
## One repeatable reward when fewer upgrades remain than the hand can hold.
const SUPPLY := {"id": "supply", "name": "Takviye", "group": "BEDEN", "max": 999, "ranks": ["35 can ve 500 puan."]}

var level := 1
var xp := 0.0
var pending := 0
var ranks := {}
var taken: Array[String] = []
## How often each perk has been offered this run, so every one comes round.
static var last_opening: Array[String] = []
var shown := {}
var _pending_offer: Array[String] = []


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


## How many cards a level-up deals: five with the perk expert.
func offer_count() -> int:
	return 5 if rank("expert") > 0 else 3


## Different perks to choose from, spread over the groups where possible.
func offer(rng: RandomNumberGenerator) -> Array[String]:
	var picks := _offer_picks(rng)
	if shown.is_empty():
		last_opening = picks.duplicate()
	for id in picks:
		if pending <= 0 or not _pending_offer.has(id):
			shown[id] = int(shown.get(id, 0)) + 1
	if pending > 0:
		_pending_offer = picks.duplicate()
	return picks


func _can_upgrade(perk: Dictionary) -> bool:
	return not perk.is_empty() and rank(perk.id) < int(perk.max)


func _offer_picks(rng: RandomNumberGenerator) -> Array[String]:
	var count := offer_count()
	var pool: Array[String] = []
	for perk: Dictionary in PERKS:
		if _can_upgrade(perk):
			pool.append(perk.id)
	var picks: Array[String] = []
	var groups := {}
	# Reopening a banked hand keeps its valid cards without spending RNG.
	# Remove each retained ID from the pool so stale duplicates cannot return.
	if pending > 0:
		for id in _pending_offer:
			if picks.size() == count: break
			if not pool.has(id): continue
			pool.erase(id)
			picks.append(id)
			groups[str(info(id).group)] = true
	# Perks shown least so far come first, so every perk comes round before any repeats;
	# among those, a group not yet in the offer where one is left.
	# Keep the previous opening out of the first hand only. It is eligible again on hand two.
	if shown.is_empty() and pool.size() >= count + last_opening.size():
		for id in last_opening:
			pool.erase(id)
	while not pool.is_empty() and picks.size() < count:
		var fewest := 1 << 30
		for id in pool:
			fewest = mini(fewest, int(shown.get(id, 0)))
		var tier: Array[int] = []
		var fresh: Array[int] = []
		for index in pool.size():
			if int(shown.get(pool[index], 0)) == fewest:
				tier.append(index)
				if not groups.has(str(info(pool[index]).group)):
					fresh.append(index)
		var choice: Array[int] = fresh if not fresh.is_empty() else tier
		var id: String = pool.pop_at(choice[rng.randi_range(0, choice.size() - 1)])
		groups[str(info(id).group)] = true
		picks.append(id)
	if picks.size() < count:
		picks.append(SUPPLY.id)
	return picks


func can_take(id: String) -> bool:
	if pending <= 0:
		return false
	# Before the first deal a run may grant a starting perk directly.
	# Afterwards a second callback must wait until another hand is dealt.
	if not _pending_offer.has(id) and (not shown.is_empty() or not _pending_offer.is_empty() or id == SUPPLY.id):
		return false
	return id == SUPPLY.id or _can_upgrade(info(id))


func take(id: String) -> bool:
	if not can_take(id):
		return false
	pending -= 1
	_pending_offer.clear()
	if id != SUPPLY.id:
		ranks[id] = rank(id) + 1
	taken.append(id)
	return true


## What the next rank of a perk does, for its card.
func describe(id: String) -> String:
	var lines: Array = info(id).get("ranks", [])
	if lines.is_empty():
		return ""
	return str(lines[mini(rank(id), lines.size() - 1)])


# ---------------------------------------------------------------- effects the run reads

func reload_scale() -> float:
	return 0.5 if rank("fastloader") > 0 else 1.0


func rate_scale() -> float:
	return 2.0 if rank("fastshot") > 0 else 1.0


func capacity(base: int) -> int:
	return maxi(base, roundi(base * (1.0 + 0.25 * rank("mag"))))


## Bodies a bullet passes through: every one with armor-piercing rounds.
func pierce() -> int:
	return 99 if rank("armor") > 0 else 0


func damage_scale() -> float:
	return (1.0 + 0.15 * rank("caliber")) * (3.0 if rank("armor") > 0 else 1.0)


func leech() -> int:
	return rank("leech")


func speed_scale() -> float:
	return 1.35 if rank("runner") > 0 else 1.0


## Health regained per second.
func regen_rate() -> float:
	return 2.0 if rank("regen") > 0 else 0.0


func damage_taken_scale() -> float:
	return 1.0 - 0.15 * rank("skin")


func ember_chance() -> float:
	return 0.08 * rank("embers")


func ember_radius() -> float:
	return 2.6 if rank("embers") < 3 else 3.3


func shock_radius() -> float:
	return [0.0, 3.4, 4.6][clampi(rank("shock"), 0, 2)]
