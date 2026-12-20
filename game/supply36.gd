extends Node3D
## Tactical supplies. Entire event follows run time, including wind and chute release.
## The radio cue and rotor pass are one original, pre-rendered stereo synthesis.
const Mix := preload("res://game/mix32.gd")
const Assets := preload("res://game/asset_io.gd")
const TOUCHDOWN := 7.
const LIFETIME := 52.
const OPEN_RANGE := 2.1
const TINT := [Color.WHITE, Color("#c6d5de"), Color("#75e4ff"), Color("#ffbf58")]

var _run
var _at: Vector3
var _air: bool
var _kind: int
var _rank: int
var _left := 0.
var _time := 0.
var _opened := -1.
var _down := false
var _hot := false
var _case := Node3D.new()
var _lid := Node3D.new()
var _chute := Node3D.new()
var _lines := Node3D.new()
var _beacon := Node3D.new()
var _marker := SupplyMarker.new()
var _red := OmniLight3D.new()
var _lamp := OmniLight3D.new()
var _shadow: MeshInstance3D
var _glow: MeshInstance3D
var _signal: MeshInstance3D
var _bands: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _puffs: Array[MeshInstance3D] = []
var _panel: MeshInstance3D
var _radio := AudioStreamPlayer.new()
var _impact := AudioStreamPlayer.new()
var _click := AudioStreamPlayer.new()
var _wires := StandardMaterial3D.new()
var _cloth := StandardMaterial3D.new()
var _green := StandardMaterial3D.new()
var _wind := 1.
var _axis: Vector3
var _gather := false

# A fixed-size glyph in HUD space stays readable at every zoom and on snow.
# Reveal a key only when the crate is actually reachable.
class SupplyMarker extends Node2D:
	var tint := Color.WHITE
	var remaining := 1.0
	var rank := 1
	var label := ""
	var direction := Vector2.ZERO

	func _draw() -> void:
		var ink := Color(0.035, 0.05, 0.065, 0.9)
		draw_circle(Vector2.ZERO, 13.0, ink, true, -1, true)
		draw_arc(Vector2.ZERO, 11.5, -PI * 0.5, -PI * 0.5 + TAU * remaining, 30, tint, 1.5, true)
		draw_rect(Rect2(-6, -4, 12, 9), tint, false, 1.5)
		draw_line(Vector2(-6, -1), Vector2(6, -1), tint, 1.0)
		draw_rect(Rect2(-1, -2, 2, 4), tint)
		for i in rank:
			draw_circle(Vector2((i - (rank - 1) * 0.5) * 3.5, -7.0), 1.0, tint)
		if direction != Vector2.ZERO:
			var tip := direction * 20.0
			var edge := direction.orthogonal() * 4.0
			var base := direction * 13.0
			draw_colored_polygon(PackedVector2Array([tip, base - edge, base + edge]), tint)
		if not label.is_empty():
			draw_string_outline(ThemeDB.fallback_font, Vector2(-46, 26), label, HORIZONTAL_ALIGNMENT_CENTER, 92, 11, 4, ink)
			draw_string(ThemeDB.fallback_font, Vector2(-46, 26), label, HORIZONTAL_ALIGNMENT_CENTER, 92, 11, tint)


const FOG := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D smoke : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 tint : source_color;
uniform float frame;
vec4 stamp(float k,vec2 uv){
	return texture(smoke,(vec2(mod(k,8.0),floor(k/8.0))+uv)/8.0);
}
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0].xyz),
	INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1].xyz),INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec4 raw=mix(stamp(floor(frame),UV),stamp(min(floor(frame)+1.,63.),UV),fract(frame));
	ALBEDO=tint.rgb*(0.30+1.12*raw.r);
	ALPHA=raw.a*tint.a;
}
"""

func setup(run) -> void:
	_run = run
	name = "Saha ikmali"
	hide()
	add_child(_case)
	_case.add_child(_lid)
	_lid.position = Vector3(0,.72,-.515)
	_build_crate()
	add_child(_chute)
	_chute.add_child(_lines)
	_make_silk()
	add_child(_beacon)
	var v := Vector3(.99,0,.32)
	_beacon.position=v
	_disc_light(_beacon,_red,Color("#ff3414"),3.6,.52)
	_disc_light(_case,_lamp,Color("#fdbe57"),2.2,1.04)
	_green.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_green.albedo_color=Color("#ffc85d")
	var led:=BoxMesh.new()
	led.size=Vector3(.24,.052,.023)
	_signal=_show_mesh(_case,led,_green)
	_signal.position=Vector3(0,.612,.531)
	# Change the inlaid chevrons independently of the immutable shell.
	var band:=BoxMesh.new()
	band.size=Vector3(.274,.016,.068)
	for n in 3:
		for side:float in [-1.,1.]:
			var stripe:=_show_mesh(_lid,band,_green)
			stripe.position=Vector3(.115*side,.235,.345+n*.172)
			stripe.rotation.y=-side*.51
			stripe.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_bands.append(stripe)
	var ground:=_disc()
	_shadow = _plane(self,ground,Color(0.012,0.016,0.02,.67),true)
	_shadow.position.y=.037
	_glow = _plane(_beacon,ground,Color(1,.135,.03,.77),false)
	_glow.position.y=.297
	var flare:=CylinderMesh.new()
	flare.height=.3
	flare.top_radius=.045
	flare.bottom_radius=.048
	flare.radial_segments=8
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color("#a52e18")
	_show_mesh(_beacon,flare,paint).position.y=.15
	var ember:=SphereMesh.new()
	ember.radius=.066
	ember.height=.15
	ember.radial_segments=8
	ember.rings=4
	var fire:=StandardMaterial3D.new()
	fire.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.albedo_color=Color("#fff5b0")
	_show_mesh(_beacon,ember,fire).position.y=.316
	for i in 13:
		var spark:=_show_mesh(_beacon,ember,fire)
		_dots.append(spark)
	var plume:=Shader.new()
	plume.code=FOG
	var quad:=QuadMesh.new()
	var texture:Texture2D=run.fire_fx.smoke.texture
	for i in 11:
		var mat:=ShaderMaterial.new()
		mat.shader=plume
		mat.set_shader_parameter("smoke",texture)
		var puff:=_show_mesh(self,quad,mat)
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_puffs.append(puff)
	_run.hud_fx.add_child(_marker)
	_marker.hide()
	_audio(_radio,"flight",-7.8)
	_audio(_impact,"land",-7.)
	_audio(_click,"unlock",-8.)

func _disc_light(parent:Node3D,light:OmniLight3D,tint:Color,reach:float,height:float) -> void:
	light.light_color=tint
	light.omni_range=reach
	light.shadow_enabled=false
	light.position.y=height
	parent.add_child(light)

func _audio(voice:AudioStreamPlayer,cue:String,gain:float) -> void:
	voice.stream=Assets.sound("res://game/supply_"+cue+"36.ogg")
	voice.bus=Mix.CUES
	voice.volume_db=gain
	add_child(voice)

func deploy(at:Vector3,air:bool,kind:int,rank:int) -> void:
	if busy() or not at.is_finite(): return
	if _run.city and not _run.Avenue.inside(at,1.1): return
	_at=at
	_air=air
	_kind=kind
	_rank=clampi(rank,1,3)
	_time=0.
	_left=LIFETIME+(TOUCHDOWN if air else 0.)
	_opened=-1.
	_hot=true
	_down=not air
	_gather=air
	_axis=_run.camera.global_basis.x.slide(Vector3.UP).normalized()
	_wind=1. if sin(at.x+at.z)>0. else -1.
	global_position=at
	rotation.y=atan2(-_axis.z,_axis.x)-.23
	_case.rotation=Vector3.ZERO
	_case.position=Vector3.ZERO
	_lid.rotation=Vector3.ZERO
	_case.scale=Vector3.ONE
	_chute.scale=Vector3.ONE
	_marker.rank=_rank
	_green.albedo_color=TINT[_rank]
	for j in _bands.size():
		_bands[j].visible=j<_rank*2
		_bands[j].position.z=.516+(floorf(j*.5)-.5*(_rank-1))*.172
	_lamp.light_color=TINT[_rank]
	_beacon.visible=air
	if air:
		_radio.play()
		_run._show_feedback("TELSİZ   ·   İkmal geliyor. Kırmızı dumanı takip et.")
	else:
		_run._show_feedback("Askerî sandık bulundu")
	show()
	advance(0.)
	reset_physics_interpolation()

func busy() -> bool:
	return _hot

func can_open() -> bool:
	if not _hot or not _down or _opened>=0. or not is_instance_valid(_run.player): return false
	var here:Vector3=_run.player.global_position
	if here.distance_squared_to(_at)>OPEN_RANGE*OPEN_RANGE: return false
	if _run.glacier and not _run.Glacier.clear(here,_at): return false
	if _run.city and not _run.Avenue.clear(here,_at): return false
	if _run.tower and not _run.Tower.clear(here,_at): return false
	return _run.player.hp>0 and not _run.ended

func open() -> void:
	if not can_open(): return
	_opened=0.
	_click.play()
	_marker.hide()
	_gather=false
	_run._open_supply36(_at,_air,_kind,_rank)

func lure(enemy:Node3D) -> Vector3:
	# The flyby draws nearby walkers for a few seconds. A close player always
	# takes priority, and far-away enemies keep using their original route.
	if not _gather: return Vector3.INF
	var p:=enemy.global_position
	var distance:=p.distance_squared_to(_at)
	if distance>144. or distance<1.6 or p.distance_squared_to(_run.player.global_position)<12.25: return Vector3.INF
	# Some stragglers keep the player under pressure.
	if (enemy.get_instance_id()>>1)%3==1: return Vector3.INF
	return _at

func advance(delta:float) -> void:
	if not _hot: return
	_time+=delta
	_left-=delta
	_gather=_air and _opened<0. and _time>=.8 and _time<TOUCHDOWN+6.
	if _opened>=0.:
		_opened+=delta
		_lid.rotation.x=-1.83*smoothstep(.01,.32,_opened)
	if _left<=0. or _opened>1.25:
		_hot=false
		_gather=false
		hide()
		_marker.hide()
		_radio.stop()
		return
	var remain:=TOUCHDOWN-_time if _air else -5.
	if not _down and remain<=0.:
		_down=true
		_impact.play()
		_run._show_feedback("İkmal indi   ·   Sandığı aç")
	var stretch:=clampf(remain/5.,0.,1.)
	var age:=maxf(-remain,0.)
	var bounce:=sin(28.*age)*exp(-age*14.)*.145
	var reveal:=1.-smoothstep(.65,1.25,_opened) if _opened>=0. else smoothstep(0.,.6,_left)
	_case.visible=remain<5.64
	_chute.visible=remain<5.64 and remain>-.8
	var entering:=smoothstep(1.36,1.8,_time) if _air else 1.
	_case.scale=Vector3.ONE*maxf(.001,reveal*entering)
	var altitude:=9.7*pow(stretch,.91)+absf(bounce)+maxf(0.,remain-5.)*6.
	var drift:=.84*sin(_time*2.65)*stretch
	var tilt:=.16*sin(_time*2.65+.95)*stretch
	_case.position=Vector3(drift+.24*_wind*stretch,altitude,.41*cos(_time*2.2)*stretch)
	_case.rotation=Vector3(.12*stretch*sin(2.3*_time),.27*stretch*(_time-4.1),tilt+bounce*.51)
	if _chute.visible:
		var fall:=smoothstep(.03,.83,age)
		_chute.position=_case.position+Vector3(-tilt*.94+fall*_wind*2.2,.68-.60*fall,-fall*1.12)
		_chute.rotation=Vector3(-.13*stretch,_time*.17,-tilt+.42*fall*_wind)
		var blooming:=smoothstep(1.52,2.4,_time)
		var width:=(.28+.72*blooming+.014*sin(_time*5.))*(1.-.76*fall)
		_chute.scale=Vector3(width,maxf(.01,1.-fall),width)*maxf(.001,entering)
		_lines.visible=fall<.29
		_panel.visible=fall<.97
	var pulse:=.5+.5*sin(_time*5.)
	_lamp.light_energy=(.23+.57*pulse)*reveal
	_shadow.scale=Vector3(2.75,1.87,1.)*(1.+stretch)*maxf(.001,reveal)
	_shadow.visible=_case.visible
	(_shadow.material_override as StandardMaterial3D).albedo_color.a=(.78-.58*stretch)*reveal
	_beacon.visible=_air and remain> -8. and _opened<.34
	if _beacon.visible:
		var flicker:=.82+.12*sin(_time*54.)+.08*sin(_time*83.)
		_red.light_energy=flicker*3.
		_glow.scale=Vector3.ONE*1.75*flicker
		for i in _dots.size():
			var p:=fposmod(_time*(2.1+.05*i)+i*.387,1.)
			var a:=TAU*i*.618
			_dots[i].position=Vector3(cos(a)*p*.39,.32+p*(1.22-p*.83),sin(a)*p*.41)
			_dots[i].scale=Vector3(.175,.35,.175)*(1.05-p)
	_plume(age,reveal)
	if _opened<0.:
		_pointer(remain)

func _pointer(remain: float) -> void:
	var size:=get_viewport().get_visible_rect().size
	var screen:Vector2=_run.camera.unproject_position(_at+Vector3.UP*(1.74 if _down else .9))
	var center:=size*.5
	var limit:=center-Vector2(45.,96.)
	var offset:=screen-center
	var here:Vector3=_run.player.global_position
	var meters:=here.distance_to(_at)
	if _run.city and not _run.Avenue.clear(here,_at):
		var turn:Vector3=_run.Avenue.waypoint(here,_at)
		meters=here.distance_to(turn)+turn.distance_to(_at)
		var origin:Vector2=_run.camera.unproject_position(here)
		var next:Vector2=_run.camera.unproject_position(turn)
		offset=origin.direction_to(next)*size.length()
	var outside := absf(offset.x) > center.x - 23.0 or absf(offset.y) > center.y - 36.0
	_marker.visible = is_visible_in_tree()
	_marker.tint = TINT[_rank] if _left > 7.0 else Color("#ff7b52")
	_marker.remaining = clampf(_left / LIFETIME if _down else remain / TOUCHDOWN, 0.001, 1.0)
	_marker.direction = offset.normalized() if outside else Vector2.ZERO
	_marker.label = ""
	if outside:
		_marker.position = center + offset / maxf(absf(offset.x) / maxf(1., limit.x), absf(offset.y) / maxf(1., limit.y))
		_marker.label = "%d m" % roundi(meters)
	else:
		_marker.position = screen.round()
		if can_open():
			_marker.label = "[A] Aç" if _run.using_pad else "[F] Aç"
		elif not _down or _left <= 7.0:
			_marker.label = "%d sn" % ceili(_left if _down else remain)
	_marker.queue_redraw()

func _plume(age:float,reveal:float) -> void:
	for i in _puffs.size():
		var part:=_puffs[i]
		var mat:=part.material_override as ShaderMaterial
		if i>=7:
			var spin:=i*TAU*.25
			var t:=age-.043*(i-7)
			part.visible=_air and t>=0. and t<.93
			if not part.visible: continue
			part.position=Vector3(cos(spin)*(.76+t*1.4),.16+t*.42,sin(spin)*(.59+t*1.28))
			part.scale=Vector3.ONE*(.51+1.8*t)
			mat.set_shader_parameter("frame",t*52.)
			mat.set_shader_parameter("tint",Color(.76,.72,.64,1.-smoothstep(.22,.93,t)))
		else:
			part.visible=_air and _time>i*.24 and _time<17.
			if not part.visible: continue
			var t:=fposmod((_time-.24*i)/1.68,1.)
			part.position=_beacon.position+Vector3((1.78+.25*sin(i*8.))*t*t+.14*sin(_time*3.+i)*t,.48+2.34*t,.41*sin(2.*t+i)*t)
			part.scale=Vector3.ONE*(.8+1.72*t)
			mat.set_shader_parameter("frame",t*35.+.9)
			var strength:=(1.-smoothstep(.45,1.,t))*(1.-smoothstep(13.,16.,_time))*reveal
			mat.set_shader_parameter("tint",Color(1.,.058+.15*t,.042+.11*t,1.3*strength))

func _show_mesh(parent:Node3D,mesh:Mesh,material:Material) -> MeshInstance3D:
	var model:=MeshInstance3D.new()
	model.mesh=mesh
	model.material_override=material
	parent.add_child(model)
	return model

func _disc() -> GradientTexture2D:
	var falloff:=GradientTexture2D.new()
	falloff.width=96
	falloff.height=96
	falloff.fill=GradientTexture2D.FILL_RADIAL
	falloff.fill_from=Vector2(.5,.5)
	falloff.fill_to=Vector2(1.,.5)
	var g:=Gradient.new()
	g.offsets=PackedFloat32Array([0.,.19,.49,1.])
	g.colors=PackedColorArray([Color.WHITE,Color(1.,1.,1.,.81),Color(1.,1.,1.,.43),Color(1.,1.,1.,0.)])
	falloff.gradient=g
	return falloff

func _plane(parent:Node3D,texture:Texture2D,tint:Color,flat:bool) -> MeshInstance3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=texture
	mat.albedo_color=tint
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	if not flat:
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	var disc:=_show_mesh(parent,QuadMesh.new(),mat)
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if flat: disc.rotation.x=-PI*.5
	return disc

# Baked surfaces keep the military case, latch plates and stencilling at two draw calls.
var _cube:=BoxMesh.new().get_mesh_arrays()

func _box(st:SurfaceTool,at:Vector3,dims:Vector3,tone:String,attitude:=Basis.IDENTITY) -> void:
	var color:=Color(tone)
	for index:int in _cube[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal(attitude*Vector3(_cube[Mesh.ARRAY_NORMAL][index]))
		st.add_vertex(at+attitude*(Vector3(_cube[Mesh.ARRAY_VERTEX][index])*dims))

func _build_crate() -> void:
	var lacquer:=StandardMaterial3D.new()
	lacquer.vertex_color_use_as_albedo=true
	lacquer.vertex_color_is_srgb=true
	lacquer.metallic=.24
	lacquer.roughness=.62
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const EDGE:="232e30"
	const PAINT:="5d674c"
	const SLATE:="414d41"
	const DARK:="151f21"
	const BRASS:="c9934b"
	const METAL:="90968c"
	const MARK:="ede4bf"
	_box(st,Vector3(0,.394,0),Vector3(1.59,.614,.994),PAINT)
	_box(st,Vector3(0,.126,0),Vector3(1.65,.089,1.02),EDGE)
	_box(st,Vector3(0,.67,0),Vector3(1.64,.102,1.044),EDGE)
	_box(st,Vector3(0,.711,0),Vector3(1.55,.016,.96),DARK)
	for n in 4:
		var x:float=-.543+n*.184
		_box(st,Vector3(x,.719,.015),Vector3(.151,.023,.62),SLATE)
		for j in 4:
			_box(st,Vector3(x,.734,-.189+.123*j),Vector3(.156,.011,.041),EDGE)
		_box(st,Vector3(x,.735,-.273),Vector3(.117,.011,.048),BRASS)
	_box(st,Vector3(.356,.722,0),Vector3(.586,.034,.687),"81584b")
	_box(st,Vector3(.356,.744,0),Vector3(.13,.015,.454),MARK)
	_box(st,Vector3(.356,.744,0),Vector3(.406,.015,.154),MARK)
	for s in [-1.,1.]:
		_box(st,Vector3(s*.59,.078,0),Vector3(.28,.115,1.09),DARK)
		_box(st,Vector3(s*.805,.43,0),Vector3(.035,.24,.53),DARK)
		_box(st,Vector3(s*.843,.49,0),Vector3(.074,.062,.41),METAL)
		_box(st,Vector3(s*.805,.24,0),Vector3(.054,.036,.78),SLATE)
		_box(st,Vector3(0,.39,s*.499),Vector3(.67,.29,.03),SLATE)
		_box(st,Vector3(0,.572,s*.51),Vector3(.4,.109,.025),DARK)
		for j in 8:
			_box(st,Vector3(j*.061-.239,.465,.517),Vector3(.023 if j%3 else .042,.068,.009),MARK)
		for z in [-1.,1.]:
			_box(st,Vector3(s*.739,.429,z*.472),Vector3(.167,.597,.149),EDGE)
			_box(st,Vector3(s*.737,.185,z*.47),Vector3(.185,.121,.186),DARK)
			_box(st,Vector3(s*.46,.425,z*.509),Vector3(.123,.596,.049),BRASS)
			_box(st,Vector3(s*.46,.545,z*.532),Vector3(.166,.228,.044),DARK)
			_box(st,Vector3(s*.46,.579,z*.56),Vector3(.092,.143,.043),METAL)
			_box(st,Vector3(s*.46,.537,z*.578),Vector3(.108,.058,.02),EDGE)
			for y in [.26,.58]:
				_box(st,Vector3(s*.738,y,z*.549),Vector3(.041,.041,.018),METAL)
	st.index()
	_show_mesh(_case,st.commit(),lacquer)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st,Vector3(0,.111,.515),Vector3(1.627,.193,1.029),PAINT)
	_box(st,Vector3(0,.06,.515),Vector3(1.68,.059,1.09),EDGE)
	_box(st,Vector3(0,.209,.515),Vector3(.72,.033,.777),SLATE)
	for s in [-1.,1.]:
		_box(st,Vector3(s*.46,.115,.515),Vector3(.123,.234,1.061),BRASS)
		_box(st,Vector3(s*.46,.232,.516),Vector3(.027,.007,1.048),"dfb574")
		for z in [-1.,1.]:
			_box(st,Vector3(s*.738,.156,.515+z*.482),Vector3(.196,.191,.173),EDGE)
			_box(st,Vector3(s*.738,.258,.515+z*.482),Vector3(.07,.02,.046),METAL)
			for j in 3:
				_box(st,Vector3(s*.628,.215,.515+z*(.1+.117*j)),Vector3(.107,.049,.055),EDGE)
		_box(st,Vector3(s*.601,-.004,.515),Vector3(.138,.022,.61),SLATE)
	_box(st,Vector3(0,-.01,.515),Vector3(.77,.039,.68),EDGE)
	for n in 4:
		_box(st,Vector3(0,-.032,.372+n*.081),Vector3(.51 if n<3 else .28,.011,.034),MARK)
	st.index()
	_show_mesh(_lid,st.commit(),lacquer)

# Each gore has its own bowed leading edge, ribs and small opening at the apex.
func _silk(panel:int,s:float,u:float) -> Vector3:
	var phi:=(panel+s)*TAU/16.
	var a:=(.98-u*.92)*PI*.5
	var bulge:=sin(s*PI)
	var r:=sin(a)*(1.91+.058*bulge)
	return Vector3(cos(phi)*r,2.36+cos(a)*1.26-.104*bulge*(1.-u)+.056*bulge*sin(PI*u),sin(phi)*r)

func _make_silk() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rig:=SurfaceTool.new()
	rig.begin(Mesh.PRIMITIVE_TRIANGLES)
	for gore in 16:
		for j in 7:
			for step in 6:
				var tone:=Color("#757c57") if gore%2 else Color("#9d9c72")
				if gore%4==0: tone=Color("#c5552c")
				if j==0: tone=Color("#404837") if gore%4 else Color("#ed9450")
				if j==5: tone=Color("#dacf9d") if gore%4 else Color("#c5552c")
				if step==0: tone=tone.darkened(.22)
				for v:Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
					var x:float=(step+v.x)/6.
					var y:float=(j+v.y)/7.
					var p:=_silk(gore,x,y)
					var normal:=Vector3(p.x,(p.y-2.37)*1.73,p.z).normalized()
					st.set_normal(normal)
					st.set_color(tone.lightened(.10*sin(x*PI)))
					st.add_vertex(p)
		var tie:=_silk(gore,0.,0.)
		var start:=Vector3(signf(tie.x)*.59,.14,signf(tie.z)*.34)
		var ray:=tie-start
		var basis:=Basis.looking_at(ray)
		_box(rig,start+ray*.5,Vector3(.016,.016,ray.length()+.03),"292b23",basis)
		_box(rig,start+ray*.14,Vector3(.036,.026,ray.length()*.33),"565742",basis)
	_cloth.vertex_color_use_as_albedo=true
	_cloth.vertex_color_is_srgb=true
	_cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
	_cloth.roughness=.98
	_cloth.diffuse_mode=BaseMaterial3D.DIFFUSE_BURLEY
	_wires.vertex_color_use_as_albedo=true
	_wires.vertex_color_is_srgb=true
	st.index()
	rig.index()
	_panel=_show_mesh(_chute,st.commit(),_cloth)
	_show_mesh(_lines,rig.commit(),_wires)

