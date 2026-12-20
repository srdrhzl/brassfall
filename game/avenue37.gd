extends RefCounted
## Four streets. Dimensions and car centres are shared with the scenery.
const EDGE:=8.70
const END:=42.
const PAD:=.35
const WIDTH:=.95
const LENGTH:=2.225
const KERB:=5.85
const LANE:=3.96
const CARS:=[
	[Vector3(12.90,0,-KERB), PI*.5,0],
	[Vector3(19.80,0,KERB), -PI*.5,1],
	[Vector3(27.50,0,-KERB), PI*.5,2],
	[Vector3(-13.45,0,KERB), -PI*.5,0],
	[Vector3(-20.20,0,-KERB), PI*.5,3],
	[Vector3(-28.10,0,KERB), -PI*.5,1],
	[Vector3(KERB,0,12.95),0.,2],
	[Vector3(-KERB,0,19.35), PI,0],
	[Vector3(KERB,0,26.85),0.,3],
	[Vector3(-KERB,0,-13.30), PI,0],
	[Vector3(KERB,0,-20.10),0.,1],
	[Vector3(-KERB,0,-28.45), PI,2],
]

# Precomputed boxes, ordered cars, facades, outer limits. The moving
# capsule's centre is swept against the expanded footprints in XZ.
static var _physical:Array[AABB]=[]
static var _cabins:Array[AABB]=[]
static var _walls:Array[AABB]=[]
static var _padded:Array[AABB]=[]
static var _parking:Array[Vector3]=[]
static func _static_init()->void:
	for data in CARS:
		var p:Vector3=data[0]
		var across:=absf(p.x)>absf(p.z)
		var half:=Vector3(LENGTH,0,WIDTH) if across else Vector3(WIDTH,0,LENGTH)
		# The lower shell is the walkable footprint. Glass and roof stop
		# rounds, but a shoulder-height shot can travel over the hood.
		_physical.append(AABB(p-half-Vector3.UP*.12,half*2.+Vector3.UP*1.13))
		var wagon:bool=data[2]==3
		var rear:=-1.72 if wagon else -1.27
		var length:=(.68-rear)*.5
		var mid:=p+Vector3.BACK.rotated(Vector3.UP,data[1])*(.68+rear)*.5
		var roof:=Vector3(length,0.,.73) if across else Vector3(.73,0.,length)
		var height:=1.61 if wagon else 1.48
		_cabins.append(AABB(mid-roof+Vector3.UP*.98,roof*2.+Vector3.UP*(height-.98)))
		_parking.append(p)
	for x in [-1.,1.]:
		for z in [-1.,1.]:
			_physical.append(AABB(Vector3(EDGE if x>0. else -128.,-64.,EDGE if z>0. else -128.),Vector3(128.-EDGE,192.,128.-EDGE)))
	for s in [-128.,END]:
		_physical.append(AABB(Vector3(s,-64.,-128.),Vector3(128.-END,192.,256.)))
		_physical.append(AABB(Vector3(-128.,-64.,s),Vector3(256.,192.,128.-END)))
	for box in _physical:
		var b:=AABB(Vector3(box.position.x,-1024.,box.position.z),Vector3(box.size.x,2048.,box.size.z))
		_walls.append(b)
		_padded.append(b.grow(PAD))

static func inside(at:Vector3,margin:float=0.)->bool:
	var x:=absf(at.x)
	var z:=absf(at.z)
	if maxf(x,z)>=END-margin or minf(x,z)>=EDGE-margin:return false
	if minf(x,z)<KERB-WIDTH-margin or maxf(x,z)<12.90-LENGTH-margin:return true
	for i in CARS.size():
		var b:=_walls[i]
		if at.x>=b.position.x-margin and at.x<=b.end.x+margin and at.z>=b.position.z-margin and at.z<=b.end.z+margin:return false
	return true

static func clear(from:Vector3,to:Vector3)->bool:
	return _free(from,to,_walls)

static func _free(a:Vector3,b:Vector3,boxes:Array[AABB])->bool:
	# Movement within either central lane never needs a sweep.
	if (absf(a.x)<=4.4 and absf(b.x)<=4.4 and maxf(absf(a.z),absf(b.z))<END-PAD) or (absf(a.z)<=4.4 and absf(b.z)<=4.4 and maxf(absf(a.x),absf(b.x))<END-PAD):return true
	for box in boxes:
		if box.intersects_segment(a,b)!=null:return false
	return true

static func _normal(box:AABB,p:Vector3,roof:bool)->Vector3:
	var d:=p-box.get_center()
	var gap:=box.size*.5-d.abs()
	if roof and gap.y<minf(gap.x,gap.z):return Vector3.UP if d.y>0. else Vector3.DOWN
	if gap.x<=gap.z:return Vector3.RIGHT if d.x>0. else Vector3.LEFT
	return Vector3.BACK if d.z>0. else Vector3.FORWARD

static func contact(start:Vector3,stop:Vector3)->Dictionary:
	var target:=stop
	var hit:=-1
	var first:=CARS.size() if minf(start.y,stop.y)>1.01 else 0
	for i in range(first,_physical.size()):
		var p:Variant=_physical[i].intersects_segment(start,target)
		if p!=null:
			hit=i
			target=p
	var cabin:=-1
	if maxf(start.y,target.y)>=.98 and minf(start.y,target.y)<=1.61:
		for i in _cabins.size():
			var p:Variant=_cabins[i].intersects_segment(start,target)
			if p!=null:
				cabin=i
				target=p
	if cabin>=0:return {"position":target,"normal":_normal(_cabins[cabin],target,true),"surface":&"metal"}
	if hit<0:return {}
	return {"position":target,"normal":_normal(_physical[hit],target,true),"surface":&"metal" if hit<CARS.size() else &"stone"}

static func _project(p:Vector3)->Vector3:
	# Recovery for a displaced spawn or an out-of-bounds saved position.
	var limit:=END-PAD-.002
	p.x=clampf(p.x,-limit,limit)
	p.z=clampf(p.z,-limit,limit)
	if minf(absf(p.x),absf(p.z))>=EDGE-PAD:
		if absf(p.x)>absf(p.z):p.z=signf(p.z)*(EDGE-PAD-.002)
		else:p.x=signf(p.x)*(EDGE-PAD-.002)
	for i in CARS.size():
		var b:=_padded[i]
		if b.grow(.0001).has_point(p):
			var n:=_normal(b,p,false)
			p+=n*(.002+b.size.dot(n.abs())*.5-(p-b.get_center()).dot(n))
	return p

static func hero_step(from:Vector3,to:Vector3)->Vector3:
	return step(from,to)

static func step(from:Vector3,to:Vector3)->Vector3:
	if not inside(from,PAD):
		from=_project(from)
	if _free(from,to,_padded):return to
	for pass_i in 3:
		var nearest:=to
		var index:=-1
		for i in _padded.size():
			var p:Variant=_padded[i].intersects_segment(from,nearest)
			if p!=null:
				index=i
				nearest=p
		if index<0:return to
		var normal:=_normal(_padded[index],nearest,false)
		from=nearest+normal*.002
		to=from+(to-nearest).slide(normal)
		if from.distance_squared_to(to)<.00000001:break
	return from

# Each leg has a guaranteed unobstructed central strip. When either
# endpoint lies behind a car, use its nearest accessible end and a point
# on the inner lane. The moving target can take the same route in reverse.
# A turn between streets needs at most one more point at the crossroads.
static func _gate(p:Vector3,other:Vector3)->Vector3:
	var horizontal:=absf(p.x)>absf(p.z)
	var u:=p.x if horizontal else p.z
	var v:=p.z if horizontal else p.x
	var target:=other.x if horizontal else other.z
	if absf(v)>4.45:
		for car in _parking:
			var side:=car.z if horizontal else car.x
			if not is_equal_approx(side,signf(v)*KERB):continue
			var centre:=car.x if horizontal else car.z
			if absf(u-centre)>=LENGTH+PAD+.015:continue
			var dir:=signf(u-centre) if absf(u-centre)>=LENGTH+PAD else (1. if u+target>=2.*centre else -1.)
			u=centre+dir*(LENGTH+PAD+.21)
			break
	v=clampf(v,-LANE,LANE)
	return Vector3(u,p.y,v) if horizontal else Vector3(v,p.y,u)

static func waypoint(from:Vector3,to:Vector3)->Vector3:
	if not inside(to,PAD):to=_project(to)
	if _free(from,to,_padded):return to
	var goal:=_gate(to,from)
	var end:=Vector3(goal.x,to.y,to.z) if absf(to.x)>absf(to.z) else Vector3(to.x,to.y,goal.z)
	if end!=to and _free(from,end,_padded):return end
	if goal!=to and _free(from,goal,_padded):return goal
	var here:=_gate(from,to)
	if (absf(from.x)>absf(from.z))!=(absf(to.x)>absf(to.z)):
		var corner:=Vector3(clampf(here.x+goal.x,-LANE,LANE),to.y,clampf(here.z+goal.z,-LANE,LANE))
		if _free(from,corner,_padded):return corner
	if _free(from,here,_padded):return here
	return Vector3(here.x,to.y,from.z) if absf(from.x)>absf(from.z) else Vector3(from.x,to.y,here.z)

static func entry(player:Vector3,rng:RandomNumberGenerator,n:int)->Vector3:
	var axis:Vector3=[Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT][posmod(n,4)]
	var depth:=player.dot(axis)
	var along:=rng.randf_range(32.5,40.75)
	if depth>25.:along=rng.randf_range(9.,10.)
	elif depth>14.:along=rng.randf_range(39.,40.9)
	return axis*along+axis.cross(Vector3.UP)*rng.randf_range(-4.02,4.02)
