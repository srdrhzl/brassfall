extends RefCounted
## One budget for every kind of supply, independent of horde size.
## A shuffled bag keeps a long run varied without repeating a fixed order.
enum Source { CARRIER, CACHE, AIR, ELITE, BOSS }
const G := preload("res://game/carrier_gear.gd")
const GAP_MIN := 100.0
const GAP_MAX := 155.0
const TINT := [Color.WHITE,Color("#c6d5de"),Color("#75e4ff"),Color("#ffbf58")]
const POWER := [1.0,1.0,1.20,1.45]
const MAG := [1.0,1.0,1.15,1.30]
const BLAST := [1.0,1.0,1.25,1.50]
const PLUME := [1.0,1.0,1.32,1.65]
const REACH := [0.,8.5,10.5,12.5]
const SOURCE_NAMES := ["Taşıyıcı","Askerî sandık","Hava ikmali","Elit","Lider"]
var rng := RandomNumberGenerator.new()
var due := 0.0
var pending := {}
var _sources: Array[int] = []
var _goods: Array[int] = []
var _boss_ready := false
var _last := -1
var _before_last := -1
var _last_source := -1
var issued := 0

func setup(seed_value:int)->void:
	rng.seed=seed_value
	due=rng.randf_range(32.0,48.0)

func _shuffle(bag:Array[int])->void:
	for i in range(bag.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var previous:=bag[i]
		bag[i]=bag[j]
		bag[j]=previous

func _refill(bosses:bool)->void:
	for source in [Source.CARRIER,Source.CACHE,Source.AIR,Source.ELITE,Source.BOSS]:
		if not bosses and source==Source.BOSS:continue
		for n in int([9,4,3,2,2][source]):
			_sources.append(source)
	_shuffle(_sources)

func _kind(source:int)->int:
	if _goods.is_empty():
		_goods.assign([G.Kind.ROCKET,G.Kind.GRENADE,G.Kind.M4A1,G.Kind.UZI,G.Kind.HMG,G.Kind.FLAME,G.Kind.DRAGON,G.Kind.SCOUT,G.Kind.SWAT])
		_shuffle(_goods)
		if issued==0:
			_goods.erase(G.Kind.FLAME)
			_goods.insert(rng.randi_range(0,2),G.Kind.FLAME)
	var pick:=-1
	for i in _goods.size():
		if _goods[i] in [_last,_before_last] and _goods.size()>2:continue
		if source in [Source.BOSS,Source.AIR,Source.ELITE] and _goods[i] in [G.Kind.GRENADE,G.Kind.DRAGON]:continue
		pick=i
		break
	if pick<0:
		if source in [Source.BOSS,Source.AIR,Source.ELITE]:
			for k in [G.Kind.SWAT,G.Kind.SCOUT,G.Kind.ROCKET,G.Kind.FLAME]:
				if k!=_last and k!=_before_last:return k
		pick=0
	return int(_goods.pop_at(pick))

func boss_down()->bool:
	if _boss_ready:return false
	if _sources.is_empty():_refill(true)
	if not _sources.has(Source.BOSS):return false
	_boss_ready=true
	return true

func offer(now:float,wave:int,bosses:bool)->Dictionary:
	if now<due:return {}
	if not pending.is_empty():return pending
	if _sources.is_empty():_refill(bosses)
	var source:=-1
	if _boss_ready:
		source=Source.BOSS
		_boss_ready=false
	else:
		for item in _sources:
			if item!=Source.BOSS and item!=_last_source:
				source=item
				break
		if source<0:
			for item in _sources:
				if item!=Source.BOSS:
					source=item
					break
		if source<0:
			# A disabled or skipped boss cannot stall the entire loot stream.
			_sources.clear()
			_refill(bosses)
			source=Source.CARRIER
	_sources.erase(source)
	var rank:=1
	var roll:=rng.randf()
	if source==Source.BOSS:
		rank=3
	elif source in [Source.AIR,Source.ELITE]:
		rank=3 if roll<.34 else 2
	elif wave>=5 or source==Source.CACHE:
		rank=3 if roll<minf(.16,wave*.006) else (2 if roll<minf(.78,.26+wave*.021) else 1)
	pending={"source":source,"rank":rank,"kind":_kind(source)}
	return pending

func confirm(now:float)->void:
	if pending.is_empty():return
	_before_last=_last
	_last=int(pending.kind)
	_last_source=int(pending.source)
	pending={}
	issued+=1
	due=now+rng.randf_range(GAP_MIN,GAP_MAX)

# A courier can be killed late, or a cache opened at the end of its lifetime.
func delivered(now:float)->void:
	due=maxf(due,now+GAP_MIN)


