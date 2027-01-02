extends Control
# What the commander points at: a button is lit and beats while the rest is a little darker, a place on the ground gets a
# ring and an arrow over it, a place out of sight an arrow at the edge of the screen. It takes no clicks: nothing is locked.
const Look=preload("res://rts/ui/skin.gd")
const Forms=preload("res://rts/ui/forms.gd")
const DARK=.34
var tutor
var veil=ColorRect.new()
var beat=0.
var dark=0.
var push=0.                 # an extra flash when it is shown again
var hole=Rect2()
var last=""
var badge:Control

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
	veil.show_behind_parent=true
	veil.material=ShaderMaterial.new()
	veil.material.shader=preload("res://rts/tutorial/spot.gdshader")
	add_child(veil)
func ping(): push=1.
func _process(dt):
	if not tutor.hud.visible: return
	beat+=dt if tutor.hud.motion else 0.
	push=maxf(0.,push-dt*.8)
	var t=tutor.target
	var lit:bool=t.get("kind","")=="zone"
	dark=move_toward(dark,(DARK*(.6 if t.get("soft",false) else 1.)+push*.14) if lit else 0.,dt*1.6)
	if lit:
		# the light slides from one button to the next
		hole=t.rect if last=="" or not tutor.hud.motion else Rect2(hole.position.lerp(t.rect.position,1.-exp(-dt*14.)),hole.size.lerp(t.rect.size,1.-exp(-dt*14.)))
	last=t.id if lit else ""
	veil.visible=dark>.002
	if veil.visible:
		var m=veil.material
		var r=hole.grow(5.*tutor.hud.k)
		m.set_shader_parameter("hole",Vector4(r.position.x,r.position.y,r.size.x,r.size.y))
		m.set_shader_parameter("radius",14.*tutor.hud.k)
		m.set_shader_parameter("scale",tutor.hud.k)
		m.set_shader_parameter("dark",dark)
		m.set_shader_parameter("lit",1. if lit else 0.)
		m.set_shader_parameter("beat",beat)
		m.set_shader_parameter("coat",Look.own().lightened(.25))
	queue_redraw()

func bounce()->float: return absf(sin(beat*3.4))*7.
func _draw():
	if tutor==null or tutor.target.is_empty(): return
	var t=tutor.target
	if t.kind=="zone": by_button(t)
	else: on_ground(t)
	if t.has("also"): on_ground({"at":t.also,"r":4.})
# An arrow over the button with its key beside it; under the button when it stands at the top of the screen.
func by_button(t:Dictionary):
	var k=tutor.hud.k
	var top:bool=hole.position.y>size.y*.3
	var c=Vector2(hole.get_center().x,hole.position.y-14.*k if top else hole.end.y+14.*k)
	arrow(c+Vector2(0,-bounce() if top else bounce())*k,PI*.5 if top else -PI*.5,k)
	if t.get("key","")!="" and not tutor.hud.hint.visible: cap(t.key,c+Vector2(0,(-44. if top else 44.)*k),k)
func arrow(tip:Vector2,turn:float,k:float,c:=Look.own().lightened(.3)):
	var x=Transform2D(turn,tip)
	var shape=PackedVector2Array([Vector2(0,0),Vector2(-20,-17),Vector2(-15,0),Vector2(-20,17)])
	for i in shape.size(): shape[i]=x*(shape[i]*k)
	var back=PackedVector2Array()
	for p in shape: back.append(p+Vector2(0,2.5*k))
	draw_colored_polygon(back,Color(0,.02,.03,.5))
	draw_colored_polygon(shape,c)
	shape.append(shape[0])
	draw_polyline(shape,Color(1,1,1,.85),1.4*k,true)
# A key as it is on the keyboard.
func cap(text:String,c:Vector2,k:float):
	var f=Look.font(800)
	var p=roundi(19*k)
	var w=f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,p).x
	var r=Rect2(c-Vector2(maxf(w+20.*k,36.*k),34.*k)*.5,Vector2(maxf(w+20.*k,36.*k),34.*k))
	Forms.sheet(get_canvas_item(),Rect2(r.position+Vector2(0,3*k),r.size),8*k,Color(0,.02,.03,.75),Color(0,.02,.03,.75))
	Forms.sheet(get_canvas_item(),r,8*k,Color("f4fafb"),Color("cfdade"))
	draw_string(f,Vector2(c.x-w*.5,c.y+(f.get_ascent(p)-f.get_descent(p))*.5),text,HORIZONTAL_ALIGNMENT_LEFT,-1,p,Color("14242b"))

func on_ground(t:Dictionary):
	var k=tutor.hud.k
	var stage=tutor.session.stage
	var cam=tutor.cam
	var c=Look.own().lightened(.3)
	var at=cam.project(stage.place(t.at))
	var room=Rect2(Vector2(60,96)*k,size-Vector2(120,96+250)*k)
	if not Rect2(Vector2(20,60)*k,size-Vector2(40,90)*k).has_point(at) or tutor.hud.covers(at) or tutor.plate.get_rect().has_point(at):
		away(at,room,k,c)
		return
	ring(t.at,t.r,Color(c,.95),3.2*k)
	var p=fmod(beat*.75,1.)
	if tutor.hud.motion: ring(t.at,t.r*(1.+p*.75),Color(c,(1.-p)*.75),2.4*k)
	if push>0.: ring(t.at,t.r*(1.+push*2.),Color(Color.WHITE,push),3.*k)
	arrow(cam.project(stage.place(t.at)+Vector3.UP*(t.r*.55+2.4))-Vector2(0,bounce()*k),PI*.5,k*1.25)
func ring(at:Vector2,r:float,c:Color,w:float):
	var line=PackedVector2Array()
	for i in 49: line.append(tutor.cam.project(tutor.session.stage.place(at+Vector2.from_angle(i*TAU/48.)*r)+Vector3.UP*.15))
	draw_polyline(line,Color(0,.02,.03,c.a*.45),w*2.1,true)
	draw_polyline(line,c,w,true)
# The place is out of sight: the arrow stands at the edge on the way there.
func away(at:Vector2,room:Rect2,k:float,c:Color):
	var mid=size*.5
	var dir=(at-mid).normalized()
	var far=INF
	for q in [[dir.x,room.position.x-mid.x,room.end.x-mid.x],[dir.y,room.position.y-mid.y,room.end.y-mid.y]]:
		if absf(q[0])>.001: far=minf(far,(q[2] if q[0]>0. else q[1])/q[0])
	var p=mid+dir*minf(far,mid.distance_to(at))
	for box in [tutor.plate.get_rect().grow(46.*k)]: if box.has_point(p): p=Vector2(box.end.x,p.y)
	var r=26.*k
	draw_circle(p+Vector2(0,3*k),r+3*k,Color(0,.02,.03,.5),true,-1.,true)
	draw_circle(p,r+2*k,Color(.02,.07,.09,.92),true,-1.,true)
	draw_arc(p,r+2*k,0,TAU,40,c,2.4*k,true)
	arrow(p+dir*(15.+bounce()*.6)*k,dir.angle(),k*1.1,c)
