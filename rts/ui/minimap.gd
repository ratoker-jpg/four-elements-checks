extends "res://rts/ui/pane.gd"
# The map in the corner: a diamond, north-west side up as on the screen. The picture is renewed ten times a second,
# only the frame of the camera moves with every frame.
const MapImage=preload("res://rts/ui/map_image.gd")
const SIDE=146.
const BOX=222.
var centre=Vector2(BOX,BOX)*.5
var map
var sight=null                     # fog_view.gd or null
var land=Land.new()
var marks=Marks.new()
var tokens=Tokens.new()
var frame=Frame.new()
var ping=Ping.new()
var blips=Blips.new()
var ears=Ears.new()
var masks=[null,null]
var serial=-1
var dragging=false
var full=false                     # the big picture of the setup screen: no camera, everything shown

class Land extends Control:
	var texture:Texture2D
	func _draw(): draw_texture_rect(texture,Rect2(Vector2.ZERO,size),false)
class Marks extends Control:
	var list=[]                   # [uv, half size, colour]
	func _draw():
		# all the dark rims first: a crowd reads as one spot
		for m in list: draw_rect(Rect2(m[0]*size-Vector2.ONE*(m[1]+1.2),Vector2.ONE*(m[1]+1.2)*2.),m[3])
		for m in list: draw_rect(Rect2(m[0]*size-Vector2.ONE*m[1],Vector2.ONE*m[1]*2.),m[2])
		# the emblem of a bot of the tournament over its headquarters (brief 423)
		for q in signs: draw_texture_rect(q[1],Rect2(q[0]*size-Vector2.ONE*q[2]*.5,Vector2.ONE*q[2]),false)
	var signs=[]                  # [uv, emblem, side in pixels]
# The objects with buffs: a round token with the sign of what lies there, its rim tells whose it is and how much is left.
class Tokens extends Control:
	const Look=preload("res://rts/ui/skin.gd")
	var list=[]                   # [place, sign, colour, part, open]
	var r=9.
	func _draw():
		for t in list:
			draw_circle(t[0],r+1.5,Color(0,.02,.03,.75),true,-1.,true)
			draw_circle(t[0],r,Color(.09,.13,.15) if t[4] else Color(t[2].darkened(.62)),true,-1.,true)
			draw_arc(t[0],r,0,TAU,36,Color(t[2],.95 if t[3]<0. else .35),r*.20,true)
			if t[3]>0.: draw_arc(t[0],r,-PI*.5,-PI*.5+TAU*t[3],36,t[2],r*.30,true)
			if t[1]:
				var p=Look.drawn(t[1],maxi(8,roundi(r*1.75)))
				draw_texture(p,(t[0]-p.get_size()*.5).round())
			else: draw_circle(t[0],r*.28,Color(t[2],.9),true,-1.,true)
class Frame extends Control:
	var quad=PackedVector2Array()
	var room=PackedVector2Array()
	func _draw():
		for p in Geometry2D.intersect_polygons(quad,room):
			draw_colored_polygon(p,Color(1,1,1,.07))
			p.append(p[0])
			draw_polyline(p,Color(0,0,0,.5),4.,true)
			draw_polyline(p,Color("f4f1e8"),1.8,true)
# How far a picked radar hears, dashed: on the ground the fog would cover the circle.
class Ears extends Control:
	var lines=PackedVector2Array()      # pairs of ends
	func _draw():
		if lines.is_empty(): return
		draw_multiline(lines,Color(0,0,0,.55),3.4)
		draw_multiline(lines,Color(.93,.98,1.,.9),1.6)
# What the radars hear: a large dot with a ring round it, one for every machine heard, fading away.
class Blips extends Control:
	const INK=Color("ff5a3c")
	var list=[]                   # [place on the plate, strength 0..1]
	var r=5.
	var count=[]                  # [place, strength, words] of a radar that counts, [] none
	func _draw():
		for m in list:
			draw_circle(m[0],r+1.6,Color(0,0,0,.6*m[1]))
			draw_circle(m[0],r,Color(INK,m[1]))
			draw_arc(m[0],r*2.,0,TAU,32,Color(INK,.55*m[1]),1.6,true)
		if count.is_empty(): return
		var font:Font=Look.font(800)
		var px=maxi(10,roundi(r*2.9))
		var at:Vector2=count[0]+Vector2(r*2.2,-r*1.4)
		draw_string_outline(font,at,count[2],HORIZONTAL_ALIGNMENT_LEFT,-1,px,maxi(2,roundi(r*.8)),Color(0,0,0,.8*count[1]))
		draw_string(font,at,count[2],HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(Color.WHITE,count[1]))
class Ping extends Control:
	var r=10.
	var part=0.
	var colour=Color.WHITE
	func _draw():
		for i in 2:
			var p=fposmod(part+i*.5,1.)
			draw_arc(Vector2.ZERO,r*(.5+p*1.7),0,TAU,40,Color(colour,(1.-p)*.95),2.5,true)
		draw_circle(Vector2.ZERO,r*.34,colour)

func ground_place(cam,off:Vector2)->Vector2:
	var s=cam.scale(cam.size)
	return Vector2(cam.focus.x,cam.focus.z)+cam.right()*off.x*s.x+cam.down()*off.y*s.y

func setup(the_map,view=null):
	map=the_map
	sight=view
	units=Vector2(BOX,BOX)
	plain()
	land.texture=MapImage.of(map)
	var m=ShaderMaterial.new()
	m.shader=preload("res://rts/ui/minimap.gdshader")
	land.material=m
	for n in [land,tokens,marks,frame,ears,blips,ping]:
		n.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(n)
	frame.visible=not full
	ping.visible=false
	serial=-1
	if sight:
		m.set_shader_parameter("fog",true)
		m.set_shader_parameter("coats",PackedColorArray(Look.FACTIONS.map(func(f): return Look.COATS[f])))
		m.set_shader_parameter("land",sight.land_texture())
		m.set_shader_parameter("part",Vector2(float(sight.vision.w)/(sight.vision.words*64),1.))

func shown()->bool: return true

func fit():
	var s=SIDE*k()*(2. if full else 1.)
	for n in [land,marks]:
		n.size=Vector2(s,s)
		n.pivot_offset=Vector2(s,s)*.5
		n.rotation=PI*.25
		n.position=(centre*k()-Vector2(s,s)*.5).round()
		n.queue_redraw()
	ping.r=8.*k()
	tokens.r=9.*k()
	tokens.list=[]
	ping.queue_redraw()
	blips.r=4.8*k()
	blips.queue_redraw()

func paint():
	if full: return
	plate()
	var r=SIDE*.70711+3.5
	shape(PackedVector2Array([centre+Vector2(0,-r),centre+Vector2(r,0),centre+Vector2(0,r),centre+Vector2(-r,0)]),Color(0,.02,.03,.5))

func _draw():
	super._draw()
	var r=SIDE*.70711*(2. if full else 1.)+(1. if full else 0.)
	edge(PackedVector2Array([centre+Vector2(0,-r),centre+Vector2(r,0),centre+Vector2(0,r),centre+Vector2(-r,0)]),Color(Look.TXT,.5),1.5 if full else 1.2)

# world point -> 0..1 over the map -> place on the plate, pixels
func uv(p:Vector2)->Vector2: return (p-map.org)/(Vector2(map.gx-1,map.gz-1)*LandMap.STEP)
func spot(p:Vector2)->Vector2: return centre*k()+((uv(p)-Vector2.ONE*.5)*SIDE*k()).rotated(PI*.25)
func world(at:Vector2)->Vector2:
	var q=((at-centre*k())/(SIDE*k())).rotated(-PI*.25)+Vector2.ONE*.5
	return map.org+q.clamp(Vector2.ZERO,Vector2.ONE)*Vector2(map.gx-1,map.gz-1)*LandMap.STEP
func inside(at:Vector2)->bool:
	var q=((at-centre*k())/(SIDE*k())).rotated(-PI*.25)
	return absf(q.x)<=.5 and absf(q.y)<=.5

# dots: [world point, kind "unit"|"building"|"ore", colour, rim if not the dark one]
const DOTS={"unit":2.1,"building":3.8,"ore":1.3,"core":3.,"seat":7.}
const RIM=Color(.02,.03,.03,.85)
func renew(dots:Array,alarm):
	if map==null: return
	var list=[]
	var org:Vector2=map.org
	var size_:Vector2=Vector2(map.gx-1,map.gz-1)*LandMap.STEP
	var wide={}
	for kind in DOTS: wide[kind]=maxf(1.5,DOTS[kind]*k())
	for d in dots: list.append([(d[0]-org)/size_,wide[d[1]],d[2],d[3] if d.size()>3 else RIM])
	var signs=preload("res://rts/paint.gd").plates.filter(func(q): return q.emblem!=null and q.at.is_finite() and q.get("alive",true)).map(func(q): return [(q.at-org)/size_,q.emblem,26.*k()])
	if list!=marks.list or signs!=marks.signs:
		marks.signs=signs
		marks.list=list
		marks.queue_redraw()
	ping.visible=alarm!=null
	ping.colour=Look.ENERGY
	if alarm!=null: ping.position=spot(alarm)
	if sight and sight.vision.serial!=serial:
		serial=sight.vision.serial
		var v=sight.vision
		for i in 2:
			var im=Image.create_from_data(v.words*64,v.h,false,Image.FORMAT_L8,v.bytes(sight.side,i==1))
			if masks[i]==null:
				masks[i]=ImageTexture.create_from_image(im)
				land.material.set_shader_parameter(["seen","known"][i],masks[i])
			else: masks[i].update(im)

# circles: [centre on the map, radius in metres] of each radar picked or being placed. Past the edge nothing is drawn.
func hearing(circles:Array):
	if map==null: return
	var lines=PackedVector2Array()
	var land_=Rect2(Vector2.ZERO,Vector2.ONE)
	for c in circles:
		for i in range(0,96,2):
			var a:Vector2=c[0]+Vector2.from_angle(i*TAU/96.)*c[1]
			var b:Vector2=c[0]+Vector2.from_angle((i+1)*TAU/96.)*c[1]
			if land_.has_point(uv(a)) and land_.has_point(uv(b)): lines.append_array([spot(a),spot(b)])
	if lines!=ears.lines:
		ears.lines=lines
		ears.queue_redraw()

# Every frame: what the radars heard, {at, time}. A dot comes up in a quarter of a second and dies down smoothly, no
# blinking; `keep` is how long it lasts.
func hear(list:Array,now:float,keep:float,tally:={}):
	if map==null: return
	var strength=func(time:float)->float:
		var age:float=now-time
		return clampf(age/.25,0.,1.)*(1.-smoothstep(keep*.4,keep,age))
	var out=[]
	for q in list:
		var s:float=strength.call(q.time)
		if s>.01: out.append([spot(q.at),s])
	var count=[]
	if not tally.is_empty() and strength.call(tally.time)>.01: count=[spot(tally.at),strength.call(tally.time),"10+" if tally.n>=10 else "≈%d"%tally.n]
	if out!=blips.list or count!=blips.count:
		blips.list=out
		blips.count=count
		blips.queue_redraw()
# places: of rts/ui/objects.gd read()
func show_objects(places:Array):
	if map==null: return
	var list=[]
	for q in places:
		var c:Color=Look.coat(q.team).lightened(.1) if q.team>=0 else Color("eaf6fb")
		var open_:bool=q.state!="shut"
		list.append([spot(q.at),("buff_"+(q.buff if q.buff else "unknown")) if open_ else "",c,q.part if q.state in ["shut","soon","taking"] else -1.,open_])
	if list!=tokens.list:
		tokens.list=list
		tokens.queue_redraw()

# Every frame: where the camera looks, corner by corner.
func follow(cam,time:float):
	var half=cam.screen()*.5
	var quad=PackedVector2Array()
	for c in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]: quad.append(spot(ground_place(cam,half*c)))
	if quad!=frame.quad:
		frame.quad=quad
		frame.room=scaled(outline)
		frame.queue_redraw()
	if ping.visible:
		ping.part=fposmod(time*.9,1.) if moving() else .2
		ping.queue_redraw()

func _gui_input(e):
	accept_event()
	if e is InputEventMouseMotion:
		# the button was let go outside the window: no release came, the camera must not go on following the pointer
		if not e.button_mask&MOUSE_BUTTON_MASK_LEFT: dragging=false
		if dragging: hud.map_look(world(e.position))
		elif inside(e.position): point_at("map")
		else: point_at("")
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if not e.pressed: dragging=false
			elif inside(e.position):
				if hud.map_order(world(e.position),e.shift_pressed): return
				dragging=true
				hud.map_look(world(e.position))
		elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed and inside(e.position): hud.map_smart(world(e.position),e.shift_pressed)

func point_at(id:String):
	if id==hot: return
	hot=id
	hud.tip(self,{"rect":Rect2(Vector2.ZERO,units),"title":"Карта","key":"","reason":"","off":false,"more":"Клик — камера, правый клик — приказ"} if id else null)
