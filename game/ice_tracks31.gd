extends RefCounted
## Per-run snow compaction. The material receives one R8 texture, and the
## simulation's clock controls both footfall spacing and the drift filling in.
const SIZE := 1024
const PPM := 24.
const HALF := 7
const TILE := HALF * 2 + 1
const HEADINGS := 24
const LEVELS := 16
const LIFE := 12.
const CAPACITY := 4096
const SAMPLE := .05
const Infected := preload("res://game/infected_creatures.gd")
enum Sole { WALK, RUN, SCUFF, HEAVY, PAW }

class Gait:
	var position: Vector2
	var remainder := 0.
	var foot := 1.
	var seen := -1.

# Rows are sole/pressure profiles and ages. Columns are heading bins.
# Built once for all runs, never computed per pixel during movement.
static var _sheet: Image
static var _mask: Image
var _origin := Vector2.ZERO
var _front: Image
var _back: Image
var _surface: ImageTexture
var _steps: Dictionary = {}
var _clock := 0.
var _scan := 0.
var _prune := 0.
var _upload := 0.
var _dirty := false
var _next_fade := 0.
var _repaint := -1
var _first := 0
var _end := 0
var _cell := PackedVector2Array()
var _profile := PackedInt32Array()
var _born := PackedFloat32Array()

static func _profile_at(kind: int, x: float, y: float) -> float:
	var u := absf(x)
	if kind == Sole.PAW:
		# Main pad and two pairs of toe beans at different heights.
		var pad := 1. - smoothstep(.55,1.24,Vector2(u*.91,(y+.75)*1.2).length())
		var inner := 1. - smoothstep(.23,.76,Vector2(u-.54,y-1.06).length())
		var outer := 1. - smoothstep(.24,.72,Vector2(u-1.40,y-.35).length())
		return .52*maxf(pad,maxf(inner,outer))
	if kind == Sole.SCUFF or kind == Sole.HEAVY:
		var scale := 1.37 if kind == Sole.HEAVY else 1.
		var scuff := Vector2((x+.07*y)/1.64,(y-.04)/4.)/scale
		var pressure := 1.-smoothstep(.48,1.15,scuff.length())
		var drag := .73+.27*smoothstep(-1.,.1,sin(y*3.1+x*.27))
		return pressure*drag*(.4 if kind == Sole.HEAVY else .30)
	var toe := Vector2(u*.55,(y-1.8)*.39).length()
	var heel := Vector2(u*.63,(y+2.82)*.59).length()
	var heel_weight := .65 if kind == Sole.RUN else .93
	var weight := maxf(1.-smoothstep(.73,1.13,toe),heel_weight*(1.-smoothstep(.68,1.09,heel)))
	# Cross-lugs, a narrow arch, and a firmer rim on the outside of the boot.
	var cleat := .44+.56*smoothstep(-.65,.45,cos((y-.51*u)*3.07))
	return weight*lerpf(cleat,1.,smoothstep(.85,1.58,u))

static func _make_atlas() -> void:
	var width := TILE*HEADINGS
	var height := TILE*LEVELS*Sole.size()
	var values := PackedByteArray()
	var alpha := PackedByteArray()
	values.resize(width*height)
	alpha.resize(width*height*2)
	for angle in HEADINGS:
		var front := Vector2.from_angle(TAU*angle/HEADINGS)
		var side := Vector2(-front.y,front.x)
		for y in TILE:
			for x in TILE:
				var d := Vector2(x-HALF,y-HALF)
				if d.length_squared()>43.: continue
				for kind in Sole.size():
					var shade := _profile_at(kind,d.dot(side),d.dot(front))
					if shade<.02: continue
					var start := (kind*LEVELS*TILE+y)*width+angle*TILE+x
					for level in LEVELS:
						var k := start+level*width*TILE
						values[k]=roundi(255.*shade*(1.-float(level)/LEVELS))
						alpha[k*2+1]=255
	_sheet=Image.create_from_data(width,height,false,Image.FORMAT_R8,values)
	_mask=Image.create_from_data(width,height,false,Image.FORMAT_LA8,alpha)

func _setup(mat: ShaderMaterial) -> void:
	if _sheet == null: _make_atlas()
	_front=Image.create(SIZE,SIZE,false,Image.FORMAT_R8)
	_back=Image.create(SIZE,SIZE,false,Image.FORMAT_R8)
	_front.fill(Color.BLACK)
	_surface=ImageTexture.create_from_image(_front)
	mat.set_shader_parameter("impressions",_surface)
	_cell.resize(CAPACITY)
	_profile.resize(CAPACITY)
	_born.resize(CAPACITY)

func _draw(target: Image, slot: int, level: int) -> void:
	var shape := _profile[slot]
	var src := Rect2i((shape%HEADINGS)*TILE,(floori(float(shape)/HEADINGS)*LEVELS+level)*TILE,TILE,TILE)
	target.blit_rect_mask(_sheet,_mask,src,Vector2i(_cell[slot] - _origin*PPM))

func _stamp(where: Vector2, forward: Vector2, kind: int) -> void:
	var pixel := ((where-_origin)*PPM+Vector2.ONE*(SIZE*.5)).floor()
	if pixel.x<HALF or pixel.x>=SIZE-HALF or pixel.y<HALF or pixel.y>=SIZE-HALF: return
	var slot := _end%CAPACITY
	var angle := posmod(roundi(forward.angle()*HEADINGS/TAU),HEADINGS)
	_cell[slot]=pixel-Vector2.ONE*HALF+_origin*PPM
	_profile[slot]=kind*HEADINGS+angle
	_born[slot]=_clock
	_draw(_front,slot,0)
	if _end==_first: _next_fade=_clock+3.
	_end+=1
	_first=maxi(_first,_end-CAPACITY)
	_dirty=true

func _weather() -> void:
	# Rebuild an aged copy in small batches, never touching every footprint
	# on a busy frame. A complete swap prevents erasing newer overlapping toes.
	if _repaint<0:
		if _clock<_next_fade or _first==_end: return
		_back.fill(Color.BLACK)
		_repaint=_first
	_repaint=maxi(_first,_repaint)
	var stop := mini(_end,_repaint+88)
	while _repaint<stop:
		var slot := _repaint%CAPACITY
		var age := _clock-_born[slot]
		if age>=LIFE:
			_first=_repaint+1
		else:
			var level := mini(LEVELS-1,floori(LEVELS*smoothstep(2.7,LIFE,age)))
			_draw(_back,slot,level)
		_repaint+=1
	if _repaint==_end:
		var hold := _front
		_front=_back
		_back=hold
		_repaint=-1
		_next_fade=_clock+.34
		_dirty=true

func _observe(actor: Node3D, origin: Vector2, hero: bool, paw: bool) -> void:
	if not is_instance_valid(actor) or not actor.visible or actor.is_queued_for_deletion(): return
	var at := Vector2(actor.position.x,actor.position.z)
	if not hero and (at.distance_squared_to(origin)>18.*18.): return
	var key := actor.get_instance_id()
	var gait: Gait = _steps.get(key)
	if gait == null:
		gait=Gait.new()
		gait.foot=1. if hero or (key&1)==0 else -1.
		_steps[key]=gait
	var delta := _clock-gait.seen
	var motion := at-gait.position
	var dist := motion.length()
	gait.position=at
	gait.seen=_clock
	if delta>.13 or delta<=0. or dist>maxf(.28,delta*9.):
		gait.remainder=0.
		return
	if dist<.0002: return
	var speed := dist/delta
	var kind := Sole.RUN if speed>3.3 else Sole.WALK
	var separation := .123
	var length := clampf(.47+.074*speed,.48,.94)
	if paw:
		if actor.get(&"state")!=Infected.State.CHASE:
			gait.remainder=0.
			return
		kind=Sole.PAW
		length=.5*float(actor.get(&"stride"))
		separation=.084
	elif not hero:
		if actor.get(&"crawling") or float(actor.get(&"leap_timer"))>0.:
			gait.remainder=0.
			return
		var bulk := float(actor.get(&"bulk"))
		kind=Sole.HEAVY if bulk>1.3 else Sole.SCUFF
		length=clampf(.39+.132*speed,.43,.87)*bulk
		separation=.108*bulk
	gait.remainder+=dist
	if gait.remainder<length: return
	gait.remainder=fmod(gait.remainder,length)
	var front := motion/dist
	# Backpedalling and strafing leave toes pointing with the gunman.
	if hero:
		var facing := Vector2(-actor.basis.z.x,-actor.basis.z.z)
		if facing.dot(front)<.72 and facing.length_squared()>.75:
			front=facing.normalized()
	var lateral := Vector2(-front.y,front.x)*gait.foot
	var position := at-motion*(minf(gait.remainder,dist)/dist)+lateral*separation
	_stamp(position,front+lateral*(.035 if paw else .116),kind)
	gait.foot=-gait.foot

func advance(player: Node3D, enemies: Array, animals: Array, delta: float, mat: ShaderMaterial) -> void:
	if delta<=0. or mat==null or not is_instance_valid(player): return
	if _front==null: _setup(mat)
	_clock+=delta
	var origin := Vector2(player.position.x,player.position.z)
	# Reuse the two 1024px buffers. World-space stamps survive a move, and
	# the upload size and texel density stay constant at the far map edges.
	if absf(origin.x-_origin.x)>8. or absf(origin.y-_origin.y)>8.:
		var next := origin.snapped(Vector2(8.,8.))
		var shift := Vector2i((_origin-next)*PPM)
		_back.fill(Color.BLACK)
		_back.blit_rect(_front, Rect2i(0,0,SIZE,SIZE), shift)
		var previous := _front
		_front = _back
		_back = previous
		_origin = next
		mat.set_shader_parameter("track_origin",_origin)
		_repaint = -1
		_dirty = true
		_upload = 0.
	var before := _end
	_observe(player,origin,true,false)
	var stepped := _end!=before
	if _clock>=_scan:
		_scan=_clock+SAMPLE-.0001
		for enemy in enemies: _observe(enemy,origin,false,false)
		for animal in animals: _observe(animal,origin,false,true)
	if _clock>=_prune:
		_prune=_clock+1.
		for key in _steps.keys():
			var gait: Gait = _steps[key]
			if _clock-gait.seen>.32: _steps.erase(key)
	_weather()
	if _dirty and (stepped or _clock>=_upload):
		_surface.update(_front)
		_upload=_clock+.095
		_dirty=false
