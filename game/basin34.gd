extends RefCounted
## The same orthographic plan as the terrain bake. Each affine transform
## maps one unit circle onto a mountain in the horizontal world plane.
const LOW := Vector2((15.-285.)/7.5,(26.-335.)/6.)
const HIGH := Vector2((587.5-285.)/7.5,(639.-335.)/6.)
const SIDES := 24
const RING := 1.036
static var _out: Array[Transform2D] = []
static var _in: Array[Transform2D] = []
static var _corners := PackedVector2Array()
static var _paths: Array[PackedFloat32Array] = []
static var _skyline: Array[PackedVector3Array] = []
static var _goals: Dictionary = {}

static func _add_hill(u:float,v:float,major:float,minor:float,x:float,y:float)->void:
	var scale := Vector2(7.5,6.)
	var hill := Transform2D(Vector2(x,y)*major/scale,Vector2(-y,x)*minor/scale,(Vector2(u,v)-Vector2(285,335))/scale)
	_out.append(hill)
	_in.append(hill.affine_inverse())

static func _shapes()->void:
	if not _in.is_empty():return
	_add_hill(224.5,182.,169.8,66.4,.35470668,-.93497763)
	_add_hill(437.5,356.,167.3,65.16,.87841533,-.47789801)
	_add_hill(147.,503.,114.,116.,1.,0.)

static func _allowed(p:Vector2,margin:=0.)->bool:
	if p.x<LOW.x+margin or p.x>HIGH.x-margin or p.y<LOW.y+margin or p.y>HIGH.y-margin:return false
	for t in _in:
		var q:=t*p
		var r2:=q.length_squared()
		if margin==0.:
			if r2<1.:return false
		else:
			# Tangent-plane clearance, measured in metres rather than pixels.
			if r2<.000001 or (r2-sqrt(r2))<margin*Vector2(t.x.dot(q),t.y.dot(q)).length():return false
	return true

static func inside(pt:Vector3,margin:=0.)->bool:
	if _in.is_empty():_shapes()
	return pt.is_finite() and _allowed(Vector2(pt.x,pt.z),margin)

# Segment vs unit circles is exact even for a long jump or glancing shot.
static func _blocks(a:Vector2,b:Vector2)->int:
	var delta:=b-a
	for i in _in.size():
		var t:=_in[i]
		var q:=t*a
		var d:=t.basis_xform(delta)
		var s:=clampf(-q.dot(d)/maxf(d.length_squared(),1e-16),0.,1.)
		if (q+d*s).length_squared()<1.:return i
	return -1

static func clear(a:Vector3,b:Vector3)->bool:
	if _in.is_empty():_shapes()
	if not a.is_finite() or not b.is_finite():return false
	var p:=Vector2(a.x,a.z)
	var q:=Vector2(b.x,b.z)
	if p!=p.clamp(LOW,HIGH) or q!=q.clamp(LOW,HIGH):return false
	return _blocks(p,q)<0

# Recovery for a misplaced spawn, never used to jump across a ridge.
static func _recover(p:Vector2)->Vector2:
	p=p.clamp(LOW,HIGH)
	for i in _in.size():
		var q:=_in[i]*p
		if q.length_squared()>=1.:continue
		var rim:=_out[i]*(q.normalized()*1.0005)
		if _allowed(rim):return rim
		# At a border contact a radial projection can fall outside the arena.
		var best:=INF
		var chosen:=Vector2.ZERO
		for j in 96:
			var test:=_out[i]*(Vector2.from_angle(TAU*j/96.)*1.0005)
			if test.distance_squared_to(p)<best and _allowed(test):
				chosen=test
				best=test.distance_squared_to(p)
		return chosen
	return p

static func nearest(pt:Vector3)->Vector3:
	if _in.is_empty():_shapes()
	if not pt.is_finite():return Vector3.ZERO
	var p:=_recover(Vector2(pt.x,pt.z))
	return Vector3(p.x,pt.y,p.y)

static func step(start:Vector3,to:Vector3)->Vector3:
	if _in.is_empty():_shapes()
	if not start.is_finite():return nearest(to)
	if not to.is_finite():return nearest(start)
	var a:=Vector2(start.x,start.z)
	var b:=Vector2(to.x,to.z).clamp(LOW,HIGH)
	var i:=_blocks(a,b)
	if i<0 and a==a.clamp(LOW,HIGH) and _allowed(b):return Vector3(b.x,to.y,b.y)
	if not _allowed(a):return nearest(start)
	# Find the first contact before sliding the remaining displacement along
	# the world-space tangent. A long shove may meet more than one mountain.
	var dt:=b-a
	var first:=1.
	var normal:=Vector2.ZERO
	for t in _in:
		var q:=t*a
		var d:=t.basis_xform(dt)
		var l:=d.length_squared()
		var h:=-q.dot(d)
		var det:=h*h-l*(q.length_squared()-1.)
		if l<=1e-16 or h<=0. or det<0.:continue
		var k:=maxf(0.,(h-sqrt(det))/l)
		if k>=first:continue
		first=k
		var hit:=q+k*d
		normal=Vector2(t.x.dot(hit),t.y.dot(hit)).normalized()
	var stop:=a+dt*maxf(0.,first-.002/maxf(.002,dt.length()))
	if not _allowed(stop) or _blocks(a,stop)>=0:return start
	var slide:=(stop+dt.slide(normal)*(1.-first)).clamp(LOW,HIGH)
	if _allowed(slide) and _blocks(a,slide)<0:return Vector3(slide.x,to.y,slide.y)
	return Vector3(stop.x,to.y,stop.y)

static func hero_step(start:Vector3,to:Vector3)->Vector3:
	return step(start,to)

# In unit-circle coordinates two exterior points see one another exactly
# when their angular separation is no greater than the sum of both tangent
# angles. Store the cosine test as a dot product for repeated node queries.
static func _lift(p:Vector2)->Vector3:
	return Vector3(p.x,p.y,sqrt(maxf(0.,p.length_squared()-1.)))

# A shared visibility graph around the three obstacles, built only once.
# Chords between consecutive points clear the actual mountain. Points beyond
# the rectangle are omitted, so routes cannot squeeze around a sealed end.
static func prepare()->void:
	if not _paths.is_empty():return
	_shapes()
	for t in _out:
		for index in SIDES:
			var p:=t*(Vector2.from_angle(TAU*index/SIDES)*RING)
			if _allowed(p):_corners.append(p)
	# Keep sight of even the last sliver of ice where a mountain meets
	# the map border. There is no connection through the rock between them.
	_corners.append_array(PackedVector2Array([
		Vector2(-9.,LOW.y),Vector2(5.,LOW.y),
		Vector2(HIGH.x,-15.),Vector2(HIGH.x,0.)]))
	var n:=_corners.size()
	for t in _in:
		var nodes:=PackedVector3Array()
		for p in _corners:nodes.append(_lift(t*p))
		_skyline.append(nodes)
	for i in n:
		var row:=PackedFloat32Array()
		for j in n:
			row.append(_corners[i].distance_to(_corners[j]) if _blocks(_corners[i],_corners[j])<0 else INF)
		_paths.append(row)
	for k in n:
		var via:=_paths[k]
		for i in n:
			var row:=_paths[i]
			var cost:=row[k]
			if not is_finite(cost):continue
			for j in n:
				if cost+via[j]<row[j]:row[j]=cost+via[j]
			_paths[i]=row

# In a horde almost all chasers have the same goal. Connect it once, then
# only test lines from each actor to nodes that could improve the route.
static func _costs(to:Vector2)->PackedFloat32Array:
	if _goals.has(to):return _goals[to]
	var cost:=PackedFloat32Array()
	var seen:=PackedInt32Array()
	var hidden:=PackedInt32Array()
	var north:=_lift(_in[0]*to)
	var east:=_lift(_in[1]*to)
	var west:=_lift(_in[2]*to)
	for i in _corners.size():
		if north.dot(_skyline[0][i])>1.000002 and east.dot(_skyline[1][i])>1.000002 and west.dot(_skyline[2][i])>1.000002:
			cost.append(_corners[i].distance_to(to))
			seen.append(i)
		else:
			cost.append(INF)
			hidden.append(i)
	for i in hidden:
		var row:=_paths[i]
		var best:=INF
		for j in seen:best=minf(best,row[j]+cost[j])
		cost[i]=best
	if _goals.size()>=12:_goals.clear()
	_goals[to]=cost
	return cost

static func _route(a:Vector2,b:Vector2)->Vector3:
	if _paths.is_empty():prepare()
	if not _allowed(a):a=_recover(a)
	if not _allowed(b):b=_recover(b)
	if _blocks(a,b)<0:return Vector3(b.x,a.distance_to(b),b.y)
	var costs:=_costs(b)
	var best:=INF
	var point:=a
	var reach:=0.
	var north:=_lift(_in[0]*a)
	var east:=_lift(_in[1]*a)
	var west:=_lift(_in[2]*a)
	for i in _corners.size():
		if costs[i]>best+.001:continue
		var p:=_corners[i]
		var span:=a.distance_to(p)
		var score:=span+costs[i]
		# Prefer the farther corner on ties, especially when standing at a node.
		if score>best+.001 or (score>=best-.001 and span<=reach):continue
		if north.dot(_skyline[0][i])<=1.000002 or east.dot(_skyline[1][i])<=1.000002 or west.dot(_skyline[2][i])<=1.000002:continue
		best=score
		point=p
		reach=span
	return Vector3(point.x,best,point.y)

static func waypoint(a:Vector3,b:Vector3)->Vector3:
	if clear(a,b):return b
	var via:=_route(Vector2(a.x,a.z),Vector2(b.x,b.z))
	return Vector3(via.x,0.,via.z)

static func distance(a:Vector3,b:Vector3)->float:
	if clear(a,b):return Vector2(b.x-a.x,b.z-a.z).length()
	return _route(Vector2(a.x,a.z),Vector2(b.x,b.z)).y

# Alternate the flanks when possible. Near the rim, fan toward the other
# open corridors instead of forcing a spawn inside a mountain or corner.
static func entry(hero:Vector3,rng:RandomNumberGenerator,side:int)->Vector3:
	var origin:=Vector3(hero.x,0.,hero.z)
	var heading:=0. if side>0 else PI
	var best:=INF
	var chosen:=Vector3.ZERO
	for i in 24:
		var angle:=heading+rng.randf_range(-.74,.74) if i<8 else heading+2.39996*i
		var p:=origin+Vector3(cos(angle),0.,sin(angle))*rng.randf_range(27.,34.)
		if not inside(p,.84):continue
		var travel:=distance(p,origin)
		if travel<43.:return p
		if travel<best:
			best=travel
			chosen=p
	if is_finite(best):return chosen
	prepare()
	for p in _corners:
		var v:=Vector3(p.x,0.,p.y)
		var delta:=absf(v.distance_to(origin)-31.)
		if delta<best:
			chosen=v
			best=delta
	return chosen

