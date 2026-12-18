extends RefCounted
## Batched stonework. Angles increase toward +X from the south side of the tower.
const WALL:=0
const PAVING:=1
const MARBLE:=2
const BRONZE:=3
const PORTAL:=4
const STAIR:=5
const SLATE:=6
const FROST:=7
const COPPER:=8
const ROOF:=9
var pts:=PackedVector3Array()
var uv:=PackedVector2Array()
var normals:=PackedVector3Array()
var tones:=PackedVector2Array()
var tri:=PackedInt32Array()
var rng:=RandomNumberGenerator.new()
var output: Array = []

func _finish()->void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=tones
	arrays[Mesh.ARRAY_INDEX]=tri
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	output.append(m)
	pts=PackedVector3Array()
	normals=PackedVector3Array()
	tones=PackedVector2Array()
	uv=PackedVector2Array()
	tri=PackedInt32Array()

func p(r:float,a:float,y:float)->Vector3:
	return Vector3(r*sin(a),y,r*cos(a))

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,k:int,intensity:=1.,u:=0.,v:=0.,du:=1.,dv:=1.)->void:
	var j:=pts.size()
	var n:=(c-a).cross(b-a).normalized()
	if n.is_zero_approx():return
	var col:=Vector2(k,intensity)
	pts.append(a)
	pts.append(b)
	pts.append(c)
	pts.append(d)
	for i in 4:
		normals.append(n)
		tones.append(col)
	uv.append(Vector2(u,v))
	uv.append(Vector2(u+du,v))
	uv.append(Vector2(u+du,v+dv))
	uv.append(Vector2(u,v+dv))
	tri.append(j)
	tri.append(j+1)
	tri.append(j+2)
	tri.append(j)
	tri.append(j+2)
	tri.append(j+3)

func band(r0:float,y0:float,r1:float,y1:float,k:int,num:=128,shade:=1.,u_scale:=1.)->void:
	for i in num:
		var a:=TAU*i/num
		var b:=TAU*(i+1)/num
		_quad(p(r0,a,y0),p(r0,b,y0),p(r1,b,y1),p(r1,a,y1),k,shade,a*r0*u_scale,-y0,(b-a)*r0*u_scale,y0-y1)

func ledge(inner:float,outer:float,y:float,h:float,k:int,shade:=1.)->void:
	band(inner,y,outer,y,k,128,shade)
	band(outer,y,outer,y-h,k,128,shade)
	band(outer,y-h,inner,y-h,k,128,shade*.67)

func block(a:float,r:float,w:float,d:float,y:float,h:float,k:int,tint:=1.)->void:
	var v:=Vector3(sin(a),0.,cos(a))
	var side:=Vector3(v.z,0.,-v.x)*w*.5
	var back:=v*(r-d*.5)
	var front:=v*(r+d*.5)
	var b:=Vector3.UP*y
	var up:=Vector3.UP*h
	var f:=front-side+b
	var g:=front+side+b
	var s:=back-side+b
	var t:=back+side+b
	_quad(f+up,g+up,g,f,k,tint)
	_quad(t+up,s+up,s,t,k,tint)
	_quad(s+up,f+up,f,s,k,tint)
	_quad(g+up,t+up,t,g,k,tint)
	_quad(s+up,t+up,g+up,f+up,k,tint)
	_quad(f,g,t,s,k,tint*.58)

func column(base:Vector3,r:float,h:float,count:int,k:int,taper:=1.)->void:
	for j in count:
		var a:=TAU*j/count
		var b:=TAU*(j+1)/count
		_quad(base+p(r*taper,a,h),base+p(r*taper,b,h),base+p(r,b,0.),base+p(r,a,0.),k)

func _port_point(a:float,u:float,v:float)->Vector3:
	var x:=absf(u-.5)
	var d:=Vector2(x,maxf(0.,.5-v)*1.5).length()
	var relief:=.025-.24*(1.-smoothstep(.223,.272,d))
	relief+=.066*(1.-smoothstep(.013,.07,absf(x-.399)))
	relief+=.068*(1.-smoothstep(.012,.033,absf(d-.298)))
	relief+=.04*(1.-smoothstep(.008,.024,absf(v-.191)))
	return p(9.93+relief,a+(u-.5)*.589,8.83*(1.-v)+.055)

func _portal(a:float)->void:
	const NX:=38
	const NY:=35
	for j in NX:
		var u:=float(j)/NX
		var d:=1./NX
		for i in NY:
			var v:=float(i)/NY
			var h:=1./NY
			_quad(_port_point(a,u,v),_port_point(a,u+d,v),_port_point(a,u+d,v+h),_port_point(a,u,v+h),PORTAL,1.,u,v,d,h)

func _paving()->void:
	# Concentric courses with a change of bond between consecutive rows.
	band(9.28,-.085,19.46,-.085,SLATE,192,.57)
	for row in 11:
		var r:=9.64+row*.89
		var count:=48+row*4
		for i in count:
			var a:=TAU*(i+.5*(row%2))/count+.00038
			var b:=a+TAU/count-.00076
			var y:=rng.randf_range(-.014,-.005)
			var tint:=rng.randf_range(.88,1.066)
			var r0:=r+.005
			var r1:=r+.885
			_quad(p(r0,a,y),p(r0,b,y),p(r1,b,y),p(r1,a,y),PAVING,tint)
			_quad(p(r1,a,y),p(r1,b,y),p(r1,b,-.092),p(r1,a,-.092),MARBLE,.7)
			_quad(p(r0,b,y),p(r0,a,y),p(r0,a,-.092),p(r0,b,-.092),MARBLE,.7)
			_quad(p(r0,a,y),p(r1,a,y),p(r1,a,-.092),p(r0,a,-.092),MARBLE,.7)
			_quad(p(r1,b,y),p(r0,b,y),p(r0,b,-.092),p(r1,b,-.092),MARBLE,.7)
	for r in [11.41,17.63]:
		band(r-.138,.001,r+.138,.001,SLATE,192)
		for edge in [-.119,.119]:
			band(r+edge-.025,.003,r+edge+.025,.003,BRONZE,192)
		for i in 96:
			var a:=TAU*i/96.
			_quad(p(r,a-.007,.004),p(r-.075,a,.004),p(r,a+.007,.004),p(r+.075,a,.004),BRONZE)
	# Outer flange, interrupted profiles and a chamfered balustrade.
	ledge(18.92,19.58,.095,.23,MARBLE)
	ledge(19.25,19.68,.152,.096,MARBLE)
	band(19.25,.15,19.25,.032,MARBLE)
	ledge(19.19,19.68,.923,.151,MARBLE)
	band(19.19,.775,19.19,.923,MARBLE)
	ledge(19.13,19.73,.967,.05,MARBLE)
	for i in 32:
		var a:=TAU*i/32.
		block(a,19.42,.82,.88,.09,.21,MARBLE,.92)
		block(a,19.42,.659,.699,.29,.85,WALL,.97)
		block(a,19.42,.765,.805,1.1,.106,SLATE,.96)
		block(a,19.42,.874,.914,1.192,.136,MARBLE)
		block(a,19.42,.704,.751,1.324,.076,MARBLE)
		block(a,19.42,.458,.463,1.398,.035,BRONZE)
		for j in 8:
			var b:=a+(j+1)*TAU/288.
			var foot:=p(19.43,b,.128)
			column(foot,.114,.22,6,MARBLE,.67)
			column(foot+Vector3.UP*.216,.078,.205,6,MARBLE,1.52)
			column(foot+Vector3.UP*.417,.119,.242,6,MARBLE,.55)
			column(foot+Vector3.UP*.65,.07,.083,6,MARBLE,1.69)

func _keep()->void:
	band(9.618,10.65,9.618,-.36,WALL,192)
	ledge(9.57,10.24,.11,.27,MARBLE)
	ledge(9.64,10.13,.19,.089,MARBLE)
	for i in 8:
		var a:=TAU*i/8.
		_portal(a)
		var b:=a+PI*.125
		block(b,9.72,1.94,.48,.1,8.83,WALL)
		for f in [-1.,1.]:
			var t:=b+float(f)*.094
			block(t,9.96,.56,.56,.18,.54,MARBLE)
			block(t,9.96,.66,.65,.72,.12,MARBLE)
			column(p(10.,t,.84),.233,6.55,12,MARBLE,.82)
			for y in [.86,1.02,7.25,7.52]:
				block(t,9.96,.53,.53,y,.099,MARBLE)
			block(t,9.96,.61,.61,7.6,1.25,MARBLE)
		block(b,10.36,1.94,.105,6.84,.094,BRONZE)
		for signum in [-1,1]:
			block(b+signum*.083,10.17,.109,.61,6.77,.18,BRONZE)
	ledge(9.53,10.34,9.06,.215,MARBLE)
	ledge(9.68,10.48,9.158,.087,BRONZE)
	band(10.72,9.6,10.28,9.16,MARBLE)
	ledge(9.18,10.88,9.88,.3,MARBLE)
	ledge(9.22,10.96,9.96,.086,MARBLE)
	band(9.27,17.95,9.27,9.93,WALL)
	for i in 32:
		var a:=TAU*i/32.
		block(a,10.66,.529,.581,9.95,1.03,MARBLE)
		block(a,10.66,.647,.67,10.97,.124,MARBLE)
		for j in 5:
			var b:=a+TAU*(j+1)/192.
			column(p(10.67,b,9.96),.085,.889,6,MARBLE,.67)
	ledge(10.51,10.85,10.91,.135,MARBLE)
	for i in 16:
		var a:=TAU*i/16.
		block(a,9.31,.91,.51,10.,7.41,WALL)
		block(a,9.31,1.28,.62,10.,.72,MARBLE)
		block(a,9.31,1.08,.62,16.21,.27,MARBLE)
		block(a,9.31,1.32,.86,16.54,.73,MARBLE)
		_window(a+PI/16.,9.34,10.48,4.45,.847)
	ledge(9.2,9.75,17.39,.24,MARBLE)
	ledge(9.2,9.825,17.57,.15,BRONZE)
	ledge(9.2,9.97,17.89,.29,MARBLE)
	ledge(9.2,10.12,18.06,.17,MARBLE)
	band(.187,28.,10.,18.06,ROOF)
	for tier in 9:
		var r:=9.78-float(tier)*1.08
		ledge(r-.125,r+.11,28.-r,.13,SLATE)
	for i in 32:
		var a:=TAU*i/32.
		_quad(p(.22,a-.009,28.1),p(.22,a+.009,28.1),p(10.,a+.009,18.19),p(10.,a-.009,18.19),BRONZE)
	column(Vector3.UP*27.67,.38,3.45,24,BRONZE,.025)

func _window(a:float,r:float,base:float,h:float,w:float)->void:
	var n:=Vector3(sin(a),0.,cos(a))
	var right:=Vector3(n.z,0.,-n.x)
	var foot:=n*r+Vector3.UP*base
	var apex:=foot+Vector3.UP*h
	var threshold:=foot+Vector3.UP*.09
	_quad(apex-right*w,apex+right*w,threshold+right*w,threshold-right*w,COPPER,1.,0.,.25,1.,.75)
	block(a,r,w*2.+.52,.62,base-.08,.22,MARBLE)
	block(a,r,w*2.+.69,.70,base-.15,.075,SLATE)
	for s in [-1.,1.]:
		var side:=a+float(s)*(w+.127)/r
		column(p(r+.084,side,base+.13),.148,h-.19,10,MARBLE)
		block(side,r+.08,.38,.42,base+h-.23,.21,MARBLE)
		block(side,r+.02,.42,.48,base+.13,.33,MARBLE)
	# Separate arched voussoirs above each recessed window.
	for i in 15:
		var t0:=PI*(float(i)+.012)/15.
		var t1:=PI*(float(i+1)-.012)/15.
		var u:=right*cos(t0)+Vector3.UP*sin(t0)
		var v:=right*cos(t1)+Vector3.UP*sin(t1)
		var front:=apex+n*(.25 if i!=7 else .34)
		var outer:=w+(.31 if i!=7 else .4)
		_quad(front+v*outer,front+u*outer,front+u*w,front+v*w,MARBLE,rng.randf_range(.85,1.02))
		_quad(apex+v*outer,apex+u*outer,front+u*outer,front+v*outer,MARBLE)
		_quad(front+v*w,front+u*w,apex+u*w,apex+v*w,MARBLE,.65)
		var x0:=cos(t0)
		var x1:=cos(t1)
		_quad(apex+v*w,apex+u*w,apex+right*x0*w,apex+right*x1*w,COPPER,.89,.5+.5*x1,.25-.25*sin(t1),.5*(x0-x1),.25*sin(t1))

func _spiral()->void:
	# 232 separate treads wrap toward the lower gallery. A short landing
	# breaks each flight. Their low outer coping follows the slope.
	const N:=232
	for k in 10:
		var r:=19.62+k*.317
		block(-.938,r,.24,.331,-.48,.51,MARBLE)
		block(-.938,r,.22,.331,.733,.157,MARBLE)
		column(p(r,-.938,0.),.085,.753,6,MARBLE)
	var y:=-.055
	var next_y:=y
	for j in N:
		var a:=-.938+TAU*j/N
		var b:=-.938+TAU*(j+1)/N
		var drops:=j%29>4
		next_y=y-(.148 if drops else 0.)
		var u:=19.40 if j<11 else 19.18
		var v:=22.59
		var tint:=rng.randf_range(.835,1.055)
		_quad(p(u,a,y),p(u,b,y),p(v,b,y),p(v,a,y),STAIR,tint)
		_quad(p(u,b,y),p(v,b,y),p(v,b,next_y-.09),p(u,b,next_y-.09),MARBLE,.78)
		_quad(p(v,a,y),p(v,b,y),p(v,b,next_y-.68),p(v,a,y-.68),WALL)
		_quad(p(u,b,y),p(u,a,y),p(u,a,y-.68),p(u,b,next_y-.68),WALL)
		_quad(p(v-.21,a,y+.092),p(v-.21,b,next_y+.092),p(v+.084,b,next_y+.092),p(v+.084,a,y+.092),MARBLE)
		_quad(p(v+.084,a,y+.092),p(v+.084,b,next_y+.092),p(v+.084,b,next_y-.125),p(v+.084,a,y-.125),MARBLE)
		_quad(p(v-.229,a,y+.892),p(v-.229,b,next_y+.892),p(v+.104,b,next_y+.892),p(v+.104,a,y+.892),MARBLE)
		_quad(p(v+.104,a,y+.892),p(v+.104,b,next_y+.892),p(v+.104,b,next_y+.754),p(v+.104,a,y+.754),MARBLE)
		_quad(p(v-.229,b,next_y+.892),p(v-.229,a,y+.892),p(v-.229,a,y+.754),p(v-.229,b,next_y+.754),MARBLE)
		if j%7==0:
			block(a,v-.062,.443,.467,y-.07,1.09,MARBLE)
			block(a,v-.062,.545,.572,y+1.01,.115,MARBLE)
			block(a,v-.062,.372,.39,y+1.12,.044,BRONZE)
			block(a,20.81,.49,3.91,y-1.2,.66,MARBLE,.84)
		else:
			column(p(v-.06,a,y+.09),.097,.671,6,MARBLE,.75)
			column(p(v-.06,(a+b)*.5,(y+next_y)*.5+.09),.094,.69,6,MARBLE,.78)
		y=next_y


func _below()->void:
	band(19.31,-.07,19.31,-1.44,WALL,192)
	ledge(18.9,19.665,-.319,.126,MARBLE)
	ledge(18.9,19.637,-.56,.108,SLATE)
	ledge(18.9,19.57,-.68,.163,MARBLE)
	band(19.38,-1.44,17.88,-2.64,MARBLE)
	ledge(17.69,18.09,-2.5,.28,MARBLE)
	band(17.78,-2.7,17.78,-40.,WALL,192)
	for i in 32:
		var a:=TAU*i/32.
		block(a,18.035,.88,1.34,-24.,21.81,WALL,.92)
		block(a,18.16,1.14,1.58,-3.12,.79,MARBLE)
		block(a,18.26,1.36,1.72,-2.41,.52,MARBLE)
		block(a,18.74,1.16,1.46,-2.07,.73,MARBLE)
		_window(a+PI/32.,17.86,-11.48,6.72,.872)
	ledge(17.4,19.5,-12.,.41,MARBLE)
	ledge(17.4,19.31,-12.42,.16,SLATE)
	ledge(17.4,19.24,-12.58,.51,MARBLE)

func build()->Array:
	rng.seed=280517
	_paving()
	_finish()
	_keep()
	_finish()
	_spiral()
	_finish()
	_below()
	_finish()
	return output

