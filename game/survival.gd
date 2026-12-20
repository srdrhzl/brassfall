extends RefCounted

const SCORES_PATH := "user://survival_scores.json"
const MAX_ENTRIES := 10
const MAX_SCORE_FILE_BYTES := 65536

static var _save_mutex := Mutex.new()

const MAX_WAVE := 30
const SPAWN_SECONDS := 60.0
const OPENING_WAVES := [
	Vector2i(10, 0), Vector2i(15, 0), Vector2i(25, 5), Vector2i(35, 10),
	Vector2i(50, 15), Vector2i(70, 30), Vector2i(80, 50)
]

# One budget per survival wave. Never compound a bonus against an already
# increased quota or charge a newly selected card for elapsed spawn time.
class Reinforcements:
	const WEIGHT := {
		"armor": 2.5, "fastshot": 2., "plague": 2., "poison": 1.5,
		"fastloader": 1., "caliber": 1., "mag": .75, "altweapon": 1.,
		"regen": 1., "runner": 1.5, "toughreload": 1., "leech": 1.,
		"skin": 1., "secondwind": .75, "adrenaline": .75,
		"coldblood": 1., "embers": 1.25, "shock": 1.
	}
	var base := 0
	var points := 0.0
	var permanent := 0
	var temporary := 0
	var _start := 0.0
	var _credit := 0.0
	var _boost := 0.0
	var _fraction := 0.0

	func speed_scale() -> float:
		return 1.0 + .01 * points + .05 * _boost

	func _progress(t: float) -> float:
		if t >= SPAWN_SECONDS: return float(permanent)
		return lerpf(_start, permanent, clampf((t-_credit)/(SPAWN_SECONDS-_credit),0.,1.))

	func cards(ranks: Dictionary, clock: float) -> int:
		var weight := 0.0
		for id in ranks:
			weight += float(WEIGHT.get(id,0.)) * int(ranks[id])
		weight = clampf(weight,0.,9.)
		if weight <= points: return 0
		var previous := points
		points = weight
		if clock >= SPAWN_SECONDS: return 0
		_fraction += (points-previous) * .02 * base * (1. - clock/SPAWN_SECONDS)
		# One early-wave extra even if the first card adds less than half a slot.
		var total := mini(floori(base*.18),maxi(roundi(_fraction),1 if clock < SPAWN_SECONDS*.5 else 0))
		if total <= permanent: return 0
		var increase := total-permanent
		_start = _progress(clock)
		_credit = clock
		permanent = total
		return increase

	var _timed_credit := 0.0
	func advance(power: float, delta: float, clock: float) -> int:
		# The clock stops at 60. Count only the part of this tick that was
		# actually available, even if enemies are queued behind the live cap.
		_boost = move_toward(_boost, power, delta*1.2)
		if power <= 0. or clock >= SPAWN_SECONDS: return 0
		_timed_credit += minf(delta,SPAWN_SECONDS-clock) * maxf(.37,base*.32/SPAWN_SECONDS) * power
		var slots := mini(floori(base*.1),roundi(_timed_credit))
		var increase := slots-temporary
		temporary = slots
		return increase

	func due(clock: float, quota: int) -> int:
		if clock >= SPAWN_SECONDS: return quota
		var original := quota-permanent-temporary
		return mini(quota, floori(clock*original/SPAWN_SECONDS+_progress(clock)+.00001)+temporary)

static func composition(wave: int) -> Vector2i:
	var index := clampi(wave, 1, MAX_WAVE) - 1
	if index < OPENING_WAVES.size():
		return OPENING_WAVES[index]
	return Vector2i(80, 50) + Vector2i(2, 3) * (index - 6)

# Packs of infected animals that join a wave, spread over its spawn window.
static func animal_packs(wave: int) -> int:
	if wave < 2:
		return 0
	return mini(8, 1 + floori((wave - 2) * 0.6))

# Chance that a walker spawns as a mutated giant.
static func giant_share(wave: int) -> float:
	if wave < 4:
		return 0.0
	return minf(0.06, 0.015 * (wave - 3))

static func quota(wave: int) -> int:
	var mix := composition(wave)
	return mix.x + mix.y

static func speed(wave: int) -> float:
	return lerpf(1.35, 2.06, pressure(wave))


static func pressure(wave: int) -> float:
	var difficulty := maxi(1, wave) - 1
	return 1.0 - exp(-0.065 * difficulty)


static func kill_points(wave: int) -> int:
	return 100 + 5 * (maxi(1, wave) - 1)


static func wave_bonus(wave: int) -> int:
	return 150 * maxi(1, wave)


static func _higher_rank(a: Dictionary, b: Dictionary) -> bool:
	if a.score == b.score:
		return a.wave > b.wave
	return a.score > b.score


static func _whole_number(value: Variant, minimum: int) -> int:
	if typeof(value) == TYPE_INT:
		return value if value >= minimum else -1
	if typeof(value) == TYPE_STRING and value.is_valid_int():
		var parsed := int(value)
		return parsed if parsed >= minimum and str(parsed) == value else -1
	if typeof(value) != TYPE_FLOAT:
		return -1
	# Accept numeric fields from earlier saves within JSON's exact integer range.
	var number := float(value)
	if is_finite(number) and number == floor(number) and number >= minimum and number <= 9007199254740991.0:
		return int(number)
	return -1


static func _read_table(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_SCORE_FILE_BYTES:
		return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or typeof(parser.data) != TYPE_ARRAY:
		return null
	var entries: Array = []
	for item in parser.data:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var score := _whole_number(item.get("score"), 0)
		var wave := _whole_number(item.get("wave"), 1)
		if score >= 0 and wave >= 1:
			entries.append({"score": score, "wave": wave})
	if entries.is_empty() and not parser.data.is_empty():
		return null
	entries.sort_custom(_higher_rank)
	return entries.slice(0, MAX_ENTRIES)


static func leaderboard() -> Array:
	for path in [SCORES_PATH, SCORES_PATH + ".bak"]:
		var entries: Variant = _read_table(path)
		if entries is Array:
			return entries
	return []


static func record(score: int, wave: int) -> void:
	if score < 0 or wave < 1:
		return
	_save_mutex.lock()
	var entries := leaderboard()
	entries.append({"score": score, "wave": wave})
	entries.sort_custom(_higher_rank)
	_save_table(entries.slice(0, MAX_ENTRIES))
	_save_mutex.unlock()


static func _save_table(entries: Array) -> void:
	var saved_entries: Array = []
	for entry in entries:
		# JSON numbers are read as doubles, so decimal strings preserve 64-bit scores.
		saved_entries.append({"score": str(entry.score), "wave": str(entry.wave)})
	var path := ProjectSettings.globalize_path(SCORES_PATH)
	var pending := path + ".tmp"
	var backup := path + ".bak"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		push_warning("Survival puan tablosu yazılamadı.")
		return
	var written := file.store_string(JSON.stringify(saved_entries))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if not written or write_error != OK:
		push_warning("Survival puan tablosu kaydedilemedi.")
		return

	if FileAccess.file_exists(path):
		if _read_table(path) != null:
			if DirAccess.rename_absolute(path, backup) != OK:
				push_warning("Önceki Survival puan tablosu yedeklenemedi.")
				return
		elif DirAccess.remove_absolute(path) != OK:
			push_warning("Bozuk Survival puan tablosu değiştirilemedi.")
			return
	if DirAccess.rename_absolute(pending, path) != OK:
		# leaderboard() can still read the previous complete table.
		push_warning("Yeni Survival puan tablosu etkinleştirilemedi.")
