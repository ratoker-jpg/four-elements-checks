extends Node
# What the player meets first: the hangar. A tank of any parts under the lamps, turned and fired by hand; words of light on
# rails by the left wall, the rest of the menu in small keys under them; the range on the right; the wall of trophies; the gate that goes up at "play" and lets the day in.
#   hall.gd      the room and its light          bench.gd     the tank, its guns, what they leave on the walls
#   trophies.gd  the wall                        crest.gd     the name and the crests
# A page (screens.gd) calls paint(p), everything else runs by itself. Places are given in units of the hall (Hall.M).
const Look=preload("res://rts/ui/skin.gd")
const Names=preload("res://rts/names.gd")
const Crest=preload("res://rts/ui/menu/crest.gd")
const Hall=preload("res://rts/ui/menu/hall.gd")
const Bench=preload("res://rts/ui/menu/bench.gd")
const Wall=preload("res://rts/ui/menu/trophies.gd")
const Profile=preload("res://rts/ui/profile.gd")
const Living=preload("res://rts/ui/menu/living.gd")
const Words=preload("res://rts/ui/menu/words.gd")
const PageNews=preload("res://rts/ui/page_news.gd")
const Build=preload("res://rts/ui/build.gd")
const Feed=preload("res://rts/ui/feed.gd")
# The words on the rails: id, text, the size of the letters, the height their line stands at. Only what is played (brief 428).
const ITEMS=[["play","Играть",1.06,4.72],["replays","Повторы",.70,3.47],["lessons","Обучение",.70,2.30]]
const RAIL_X=.28              # the middle and the half of the length of the strip of light under a word
const RAIL=1.95
# The rest: small keys in one row at the foot of the screen, id, text, icon.
const TOOLS=[["settings","Настройки","settings"],["news","Что нового","news"],["quit","Выход","exit"]]
const ORDER=["cyan","green","purple","yellow"]
const M=Hall.M
# The wall of trophies is put aside until its things are worth looking at. The profile goes on counting; true brings all back.
static var with_trophies=false
const FOG=.030                # a metre
var shell
var t=0.                      # seconds since the menu came up
var front=1.                  # 1 the menu itself, 0 another page lies over it
var hover=""                  # the item under the mouse or the arrows
var layer=CanvasLayer.new()
var view=SubViewport.new()
var picture=TextureRect.new()
var cam=Camera3D.new()
var hall=Hall.new()
var bench=Bench.new()
var wall=Wall.new()
var logo
var words=Node3D.new()
var letters=Words.new()
var shade=MeshInstance3D.new()
var signs={}                  # item -> {node, rect, text, lies, lamp, heat, glow, shown}
var hour=-1.                  # the clock of the player; a check may set it before start
var open_=0.                  # how far the gate is up
var gate_until=-1.            # the gate stays up while there is shooting at it
var near=0.                   # 0 the tank, 1 the wall of trophies
var trophies=false
var place=-1                  # the place of the wall that is being filled
var zoom=1.
var zoom_to=1.
var mouse=Vector2.ZERO
var at_=Vector2.ZERO          # where the pointer is, from the events
var grip=null                 # where the mouse is while it holds the tank
var part=""                   # "hull" or "gun"
var fire_right=false
var wide=0.                   # the strip of parts: 0 closed, 1 open
var pinned=false
var left_at=-9.               # when the mouse left the strip
var spin=.10
var used=false                # the player has touched the tank: it no longer turns by itself
var heat=0.

func start(the_shell):
	shell=the_shell
	get_viewport().disable_3d=true
	layer.layer=1
	add_child(layer)
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	view.screen_space_aa=Viewport.SCREEN_SPACE_AA_SMAA      # bright edges, which MSAA leaves torn
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size=4096
	add_child(view)
	picture.texture=view.get_texture()
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(picture)
	if hour<0.:
		var now=Time.get_time_dict_from_system()
		hour=now.hour+now.minute/60.
	air()
	view.add_child(hall)
	hall.build(Look.own(),hour)
	bench.home=Vector3(0,.30*M,0)
	bench.solids=hall.solids
	view.add_child(bench)
	var o=shell.options
	bench.put({"hull":o.hull,"gun":o.gun,"mod":o.mod,"side":shell.lobby.mine()},false)
	bench.landed_.connect(func(_p): hall.flash())
	hall.add_child(wall)
	if with_trophies: wall.build(hall,shell.profile)
	name_()
	signs_()
	dust()
	get_viewport().size_changed.connect(fit)
	fit()
	bench.rehearse()

func air():
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("0b0f14")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("8ea6bd")
	e.ambient_light_energy=.66
	e.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure=1.1
	e.adjustment_enabled=true
	e.adjustment_contrast=1.08
	e.adjustment_saturation=1.12
	e.glow_enabled=true
	e.glow_intensity=.5
	e.glow_bloom=.03
	e.glow_hdr_threshold=1.0
	e.ssr_enabled=true
	e.ssr_max_steps=48
	e.ssao_enabled=true
	e.ssao_radius=.7
	e.volumetric_fog_enabled=true
	e.volumetric_fog_density=FOG
	e.volumetric_fog_albedo=Color("a9bfd8")
	e.volumetric_fog_length=26.
	e.volumetric_fog_anisotropy=.35
	cam.environment=e
	cam.fov=38.
	cam.near=.1
	cam.far=120.
	view.add_child(cam)

func name_():
	logo=Crest.logo()
	hall.add_child(logo.node)
	logo.four.scale=Vector3.ONE*1.62
	logo.four.position=Vector3(-4.35,-.31,0)
	logo.word.position=Vector3(.98,0,0)
	logo.node.position=Vector3(0,8.15,-11.6)
	logo.node.scale=Vector3.ONE*1.02

func signs_():
	hall.add_child(words)
	words.position=Vector3(-6.9,0,1.6)
	words.rotation.y=.50
	# a soft shade in the air behind the words, without an edge
	var q=QuadMesh.new()
	q.size=Vector2(9.4,7.2)
	shade.mesh=q
	shade.position=Vector3(0,3.75,-1.1)
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="shader_type spatial;render_mode unshaded,depth_draw_never,shadows_disabled,fog_disabled;uniform float force=.7;void fragment(){vec2 p=(UV-.5)*2.;float r=dot(p*p,p*p);float a=smoothstep(1.,.0,sqrt(r));ALBEDO=vec3(.012,.020,.032);ALPHA=a*force;}"
	shade.material_override=m
	words.add_child(shade)
	for i in ITEMS.size():
		var n=Node3D.new()
		n.position=Vector3(0,ITEMS[i][3],0)
		words.add_child(n)
		var r=ColorRect.new()
		r.mouse_filter=Control.MOUSE_FILTER_IGNORE
		r.material=ShaderMaterial.new()
		r.material.shader=preload("res://rts/ui/menu/word.gdshader")
		r.visible=false
		layer.add_child(r)
		var em:float=ITEMS[i][2]
		var lies=Words.place(ITEMS[i][1],-1.6,Words.rise(em),em)
		var low=-.30*em               # the strip lies under the tails of the letters
		r.material.set_shader_parameter("box",lies)
		r.material.set_shader_parameter("rail",Vector2(RAIL_X,low))
		r.material.set_shader_parameter("strip",RAIL)
		var lamp=OmniLight3D.new()
		lamp.position=Vector3(0,.1,.7)
		lamp.light_energy=0.
		lamp.omni_range=4.5*M
		n.add_child(lamp)
		signs[ITEMS[i][0]]={"node":n,"rect":r,"text":ITEMS[i][1],"lies":lies,"low":low,"top":em*.76,"lamp":lamp,"heat":0.,"glow":0.,"shown":0.}

	add_child(letters)
	letters.make(ITEMS.map(func(q): return q[1]))

# Lays the words over the picture just as the camera sees their planes.
func lay():
	var size=room()
	var back=cam.global_transform.affine_inverse()
	var lens=cam.get_camera_projection()
	for id in signs:
		var s=signs[id]
		var pic=letters.pictures.get(s.text)
		s.rect.visible=pic!=null and s.shown>.004
		if not s.rect.visible: continue
		var at=back*s.node.global_transform
		# (x,y,1) of the plane -> pixel times depth: the rows of the lens that matter, turned into pixels
		var col=func(v:Vector3,w:float):
			var c=lens*Vector4(v.x,v.y,v.z,w)
			return Vector3((c.x*.5+c.w*.5)*size.x,(c.w*.5-c.y*.5)*size.y,c.w)
		var m=Basis(col.call(at.basis.x,0.),col.call(at.basis.y,0.),col.call(at.origin,1.))
		var r=Rect2()
		var first=true
		var end=RAIL_X+RAIL+.33
		for p in [Vector2(s.lies.x-.3,s.lies.y+.2),Vector2(end,s.lies.y+.2),Vector2(s.lies.x-.3,s.low-.47),Vector2(end,s.low-.47)]:
			var q=m*Vector3(p.x,p.y,1.)
			var there=Vector2(q.x,q.y)/q.z
			r=Rect2(there,Vector2.ZERO) if first else r.expand(there)
			first=false
		r=Rect2(r.position.floor(),(r.end.ceil()-r.position.floor()))
		s.rect.position=r.position
		s.rect.size=r.size
		var u=s.rect.material
		u.set_shader_parameter("word",pic)
		u.set_shader_parameter("back",m.inverse())
		u.set_shader_parameter("corner",r.position)
		u.set_shader_parameter("size",r.size)
		u.set_shader_parameter("coat",hall.coat)
		u.set_shader_parameter("heat",s.glow)
		u.set_shader_parameter("show",s.shown)
		s.rect.modulate=Color(1,1,1).lerp(Color(.35,.4,.45),1.-front)

func dust():
	var p=GPUParticles3D.new()
	var m=ParticleProcessMaterial.new()
	m.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents=Vector3(5,2,5)
	m.gravity=Vector3(.01,-.005,.015)
	m.initial_velocity_min=.02
	m.initial_velocity_max=.11
	m.direction=Vector3(1,.3,.2)
	m.spread=120.
	m.scale_min=.4
	m.scale_max=1.3
	p.process_material=m
	p.amount=260
	p.lifetime=9.
	p.preprocess=9.
	p.position=Vector3(0,2.1,-.6)
	var q=QuadMesh.new()
	q.size=Vector2(.017,.017)
	var s=StandardMaterial3D.new()
	s.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	s.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	s.albedo_color=Color(1,.95,.85,.5)
	var im=GradientTexture2D.new()
	im.fill=GradientTexture2D.FILL_RADIAL
	im.fill_from=Vector2(.5,.5)
	im.fill_to=Vector2(.5,0)
	im.gradient=Gradient.new()
	im.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	s.albedo_texture=im
	q.material=s
	p.draw_pass_1=q
	view.add_child(p)

func room()->Vector2: return get_viewport().get_visible_rect().size
func fit():
	view.size=Vector2i(room())
	picture.size=room()
# The setting "living picture": off, nothing moves by itself.
func play(_live:bool): pass
func motion()->bool: return shell.options.motion
func again(): t=0.
func finish():
	bench.shut()
	get_viewport().disable_3d=false
	queue_free()

static func ease_(p:float)->float: return 1.-pow(1.-clampf(p,0.,1.),4.)
func come(from:float,long:=.6)->float: return ease_((t-from)/long) if motion() else 1.

# ---------- the player's hands ----------
# What the page gets and does not need itself: the right button fires, the wheel brings nearer.
func input(e):
	if e is InputEventMouse: at_=e.position
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT: fire_right=e.pressed and not trophies
		elif e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP: zoom_to=maxf(.62,zoom_to-.07)
		elif e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_DOWN: zoom_to=minf(1.12,zoom_to+.07)
func ray(p:Vector2)->Array: return [cam.project_ray_origin(p),cam.project_ray_normal(p)]
func drag():
	var p=shell.screens
	if p.held!="tank":
		grip=null
		part=""
		return
	var at=at_
	if grip==null:
		var r=ray(at)
		part=bench.pick(r[0],r[1])
		used=true
	else:
		var d=(at-grip)*1080./room().y
		if part=="hull": bench.turn_hull(d.x*.0075)
		else: bench.turn_gun(Vector2(-d.x*-.0062,-d.y*.0040))
	grip=at

func change(q:Dictionary):
	if not Build.available(q): return
	bench.put(q)
	var o=shell.options
	o.hull=bench.kit.hull
	o.gun=bench.kit.gun
	o.mod=bench.kit.mod
	if q.has("side"):
		o.faction=q.side
		shell.lobby.set_faction(0,q.side)
		shell.chosen()
		hall.dress(Look.own())
	o.save()

func show_wall(on:bool):
	if not with_trophies: return
	trophies=on
	place=-1
	pinned=false
	fire_right=false
	if not on: shell.profile.seen()

# ---------- every frame ----------
func _process(dt):
	t+=dt
	var p=shell.screens
	var mine:bool=p.page=="menu"
	front=move_toward(front,1. if mine else 0.,dt*4.)
	hover=p.hot if signs.has(p.hot) else (under_keys(p) if mine and signs.has(under_keys(p)) and not trophies else "")
	if not mine:
		fire_right=false
		trophies=false
	mouse=mouse.lerp(at_/room()-Vector2(.5,.5) if p.hot or p.held else Vector2.ZERO,1.-exp(-dt*3.))
	near=lerpf(near,1. if trophies else 0.,1.-exp(-dt*4.2)) if motion() else float(trophies)
	zoom=lerpf(zoom,zoom_to,1.-exp(-dt*8.))
	drag()
	# the trigger, and the gate for who aims at it
	bench.held=mine and not trophies and (fire_right or p.held=="fire")
	if bench.tank and bench.held:
		used=true
		bench.touched=true
		var d=bench.tank.barrel_forward()
		if d.z<-.80: gate_until=t+2.5
	var up=1. if hover=="play" or t<gate_until else 0.
	open_=lerpf(open_,up,1.-exp(-dt*(3.4 if up>open_ else 2.)))
	hall.step(dt,open_,func(i):
		var on=come(.10+i*.09,.35)
		# the wall of trophies is lit fully only when it is looked at: the words stand before it
		if i in [5,6]: on*=lerpf(.16,1.,near) if with_trophies else .55
		return on)          # they come up smoothly and then burn evenly
	if not used and motion() and hover=="": bench.tank.rotation.y+=spin*dt
	if hover and not bench.touched: bench.look_at_(signs[hover].node.global_position,dt)
	else: bench.rest_(dt)
	bench.eye=cam.global_position
	bench.step(dt)
	hall.table.rotation.y=bench.tank.rotation.y
	wall.lit=place if place>=0 else (int(p.hot.get_slice(":",1)) if p.hot.begins_with("place:") else -1)
	wall.step(dt,near)
	glow(dt)
	eye()
	lay()
	picture.modulate=Color.WHITE.lerp(Color(.35,.4,.45),1.-front)
	picture.modulate.a=1.
	# the strip of parts opens under the mouse and waits a little before it closes
	var over:bool=p.hot.begins_with("kit") or p.hot=="bench"
	if over: left_at=t
	wide=move_toward(wide,1. if mine and not trophies and (pinned or over or t-left_at<.35 and wide>0.) else 0.,dt*(5. if motion() else 99.))
	if t>1.5 and Engine.get_process_frames()%8==0: ahead()
	if mine: p.queue_redraw()

# The paint of what may be chosen next is read while nobody waits for it, a piece at a time.
var next_=0
func ahead():
	var k=bench.kit
	var all=Tank.HULLS.map(func(h): return {"hull":h,"gun":k.gun,"mod":k.mod,"side":k.side})+Tank.TURRETS.map(func(g): return {"hull":k.hull,"gun":g,"mod":k.mod,"side":k.side})+Look.FACTIONS.map(func(f): return {"hull":k.hull,"gun":k.gun,"mod":k.mod,"side":f})+range(4).map(func(m): return {"hull":k.hull,"gun":k.gun,"mod":m,"side":k.side})
	if Build.friend(): all=all.filter(Build.available)
	next_=(next_+1)%all.size()
	bench.stock()
	bench.fetch(all[next_])

func glow(dt:float):
	for i in ITEMS.size():
		var id=ITEMS[i][0]
		var s=signs[id]
		s.heat=lerpf(s.heat,1. if hover==id else 0.,1.-exp(-dt*(12. if hover==id else 5.)))
		var on=come(.55+i*.12,.3)
		var h=s.heat
		s.glow=h
		s.shown=on*(1.-smoothstep(0.,.45,near))
		s.lamp.light_color=hall.coat.lightened(.2)
		s.lamp.light_energy=.9*h
		s.node.position.z=.22*h-(.10 if shell.screens.held==id else 0.)
	# for the wall of trophies the words sink into the floor
	words.position.y=-7.4*smoothstep(0.,.75,near)
	words.visible=near<.97
	shade.material_override.set_shader_parameter("force",(.85 if with_trophies else .40)*come(.4,.8)*(1.-smoothstep(0.,.5,near)))
	for f in ORDER: for q in logo.stones[f]: lamp_(q.material_override,ORDER_LIVING.find(f))
	for q in logo.steel:
		q.material_override.set_shader_parameter("sweep",(-7.+fposmod(t,8.)*9.)*M)
		q.material_override.set_shader_parameter("show",come(.4,.6))
	logo.node.visible=t>.42 or not motion()
	logo.living.over=living_at(at_) if shell.screens.page=="menu" and not trophies else -1
	logo.living.material.set_shader_parameter("show",come(.4,.6))
	logo.living.step(dt,motion())

# The signs of the word live by the same clocks as the numeral.
const ORDER_LIVING=Living.ORDER
func lamp_(m:ShaderMaterial,i:int):
	m.set_shader_parameter("clock",logo.living.clocks[i]*.2 if motion() else 0.)
	m.set_shader_parameter("show",come(.4,.6)*(1.+.25*logo.living.alive[i]))

# Which element of the numeral the mouse is on.
func living_at(p:Vector2)->int:
	var n=logo.plane.global_transform
	var a=cam.unproject_position(n*Vector3(-.635,.635,0))
	var b=cam.unproject_position(n*Vector3(.635,-.635,0))
	return Living.at((p-a)/(b-a))

func eye():
	var s=come(0.,1.5)
	var from=Vector3(-1.9+mouse.x*1.2+sin(t*.17)*.14,5.1-mouse.y*.7,14.6+(1.-s)*2.6)
	var to=Vector3(-1.45+mouse.x*.3,3.05,-1.)
	# the strip of parts takes the foot of the screen: the tank goes up
	var parts_=smoothstep(0.,1.,wide)
	to.y-=.50*parts_
	# nearer: towards the tank, not towards the words
	if zoom!=1.:
		from=from.lerp(Vector3(.2,3.0,2.),1.-zoom)
		to=to.lerp(Vector3(.2,1.9,0.),clampf((1.-zoom)*2.,-.2,1.))
	var there=Vector3(5.6+mouse.x*1.5,4.9-mouse.y*.8,-1.9+mouse.x*2.)
	var wall_=Vector3(-11.,4.35,-2.9+mouse.x*1.2)
	var n=smoothstep(0.,1.,near)
	cam.position=from.lerp(there,n)*M
	cam.look_at(to.lerp(wall_,n)*M)
	# on a narrow screen the lens opens, so that the words stay whole
	var shape=room().x/room().y
	cam.fov=38. if shape>=16./9. else rad_to_deg(2.*atan(tan(deg_to_rad(19.))*16./9./shape))
	# and with the strip open it takes a little more: the name over the gate stays whole
	cam.fov+=3.4*parts_

# What the arrows stand on while the mouse is on nothing.
func under_keys(p)->String: return p.items()[p.pointer][0] if p.keyed and p.hot=="" and p.pointer>=0 and p.pointer<p.items().size() else ""

# ---------- what is drawn over the picture ----------
func paint(p):
	var w=p.units.x
	var h=p.units.y
	if near>.5:
		if trophies: shelf(p)
		return
	if trophies: return
	p.zone(Rect2(w*.31,h*.12,w*.69,h*.88),"tank")
	for id in signs:
		var s=signs[id]
		var n=s.node
		var end=RAIL_X+RAIL
		var r=Rect2(cam.unproject_position(n.global_transform*Vector3(-1.75,s.top,0))/p.k(),Vector2.ZERO)
		for c in [Vector3(end,s.top,0),Vector3(-1.75,s.low-.1,0),Vector3(end,s.low-.1,0)]: r=r.expand(cam.unproject_position(n.global_transform*c)/p.k())
		p.zone(r,id,"","",func(_e): p.act(id))
	tools(p,w,h)
	strip(p,w,h)
	if Build.label()!="": p.say(Build.label(),w-18,h-18,14,Color(Look.DIM,.75),600,1.)

# The row of small keys at the left, on one level with the keys of the tank. "новое" stands in its key until the newest release
# has been opened. The zones are there at once, the plate itself comes up with the others.
func tools(p,w:float,h:float):
	var s=come(.9,.6)
	var fresh:bool=PageNews.waiting(shell)
	var x=64.*minf(1.,w/1920.)+maxf(0.,w-1920.)*.5      # under the beginning of the words
	var y=h-70.
	var up=(1.-s)*60.
	var wide=TOOLS.map(func(q): return 46.+p.width(q[1],16,700)+18.+(p.width("новое",13,800)+25. if fresh and q[0]=="news" else 0.))
	var long=wide.reduce(func(a,b): return a+b+8.,-8.)
	if s>=.02: p.slab(Rect2(x-8,y-8+up,long+16,58),p.PLATE,Look.own(),.2,.1)
	for i in TOOLS.size():
		var q=TOOLS[i]
		var id:String=q[0]
		var r=Rect2(x,y,wide[i],42)
		if s>=.02:
			var f=p.button_face(Rect2(r.position+Vector2(0,up),r.size),p.CARD,id,under_keys(p)==id,false)
			p.icon(q[2],Vector2(f.position.x+26,f.get_center().y),20)
			p.say(q[1],f.position.x+46,f.get_center().y,16,Look.TXT,700)
			if fresh and id=="news": PageNews.badge(p,Vector2(f.end.x-12,f.get_center().y),13.,1.)
		p.zone(r,id,"","",func(_e): p.act(id))
		x+=wide[i]+8.

func key(p,r:Rect2,id:String,text:String,pic:String,on:bool,act:Callable):
	r=p.button_face(r,p.CARD,id,on,false)
	p.icon(pic,Vector2(r.position.x+26,r.get_center().y),20)
	p.say(text,r.position.x+46,r.get_center().y,16,Look.TXT,700)
	p.zone(r,id,"","",act)

func strip(p,w:float,h:float):
	var s=come(1.0,.6)
	if s<.02: return
	var mid=maxf(w*.60,690.)
	mid=minf(mid,w-610.)
	var y=h-70.+(1.-s)*60.
	# three quiet keys
	var keys=[["bench","Собрать","build",146.],["fire","Огонь","attack",124.],["wall","Трофеи","ready",138.]]
	if not with_trophies: keys.pop_back()
	var long=keys.reduce(func(a,q): return a+q[3]+8.,-8.)
	var x=mid-long*.5
	p.slab(Rect2(x-8,y-8,long+16,58),p.PLATE,Look.own(),.2,.1)
	for q in keys:
		var id:String=q[0]
		key(p,Rect2(x,y,q[3],42),id,q[1],q[2],(id=="bench" and pinned) or (id=="fire" and bench.held),func(_e):
			if id=="bench": pinned=not pinned
			elif id=="wall": show_wall(true))
		if id=="wall" and shell.profile.fresh.size():
			var dot=Rect2(x+q[3]-22,y-5,20,20)
			p.halo(dot,10,Color(Look.ENERGY,.5),8.)
			p.sheet(dot,10,Look.ENERGY.lightened(.2),Look.ENERGY)
			p.say(str(shell.profile.fresh.size()),dot.get_center().x,dot.get_center().y,13,Color("2a1c02"),800,.5)
		x+=q[3]+8.
	if p.hot in ["tank","fire"] and wide<.05 and not bench.held and t>2.:
		p.say("Тяни за корпус или за башню, правая кнопка — огонь, колесо — ближе",mid,y-26,15,Color(Look.DIM,.9),600,.5)
	if wide<.02: return
	parts(p,mid,y-22.+(1.-wide)*24.)

func parts(p,mid:float,foot:float):
	var a=wide
	var k=bench.kit
	var r=Rect2(mid-590,foot-176,1180,176)
	p.slab(r,24.,Look.own(),.2,.15)
	if a<.6: return
	p.zone(r,"kit:pad")
	var step=82.
	var x0=r.position.x+18
	for i in Tank.HULLS.size():
		var id=Tank.HULLS[i]
		tile(p,Rect2(x0+i*step,r.position.y+16,step-6,68),"kit:hull:"+id,"hull_"+id,k.hull==id,{"hull":id},Names.of(id))
	for i in Tank.TURRETS.size():
		var id=Tank.TURRETS[i]
		tile(p,Rect2(x0+i*step,r.position.y+92,step-6,68),"kit:gun:"+id,"gun_"+id,k.gun==id,{"gun":id},Names.of(id))
	# the empty end of the upper row says what is chosen
	var tx=x0+7*step+8
	p.say(Names.of(k.hull),tx,r.position.y+30,19,Look.TXT,800)
	p.say(Names.of(k.gun),tx,r.position.y+50,19,Look.TXT,800)
	# the two things hulls differ by most: what they stand and how they move (brief 289)
	var own=Feed.facts(k.hull,k.gun,k.mod,k.mod)
	p.say("Прочность %s · ход %s м/с"%[own.hp,own.speed],tx,r.position.y+68,13,Look.DIM,600,0.,254.)
	p.say("С места до полного хода: %s с"%own.run,tx,r.position.y+82,13,Look.DIM,600,0.,254.)
	var x1=x0+10*step+16
	for i in 4:
		var f=Look.FACTIONS[i]
		var q=Rect2(x1+i*76,r.position.y+16,70,68)
		q=p.button_face(q,p.KEY,"kit:side:"+f,k.side==f,false,Look.COATS[f])
		p.art("element_"+f,q.get_center(),40,Color.WHITE if k.side==f or p.hot=="kit:side:"+f else Color(1,1,1,.65))
		p.zone(q,"kit:side:"+f,"","",func(_e): change({"side":f}))
	for m in 4:
		var q=Rect2(x1+m*76,r.position.y+92,70,68)
		if not Build.available({"mod":m}):
			later(p,q,"M%d"%m)
			continue
		q=p.button_face(q,p.KEY,"kit:mod:%d"%m,k.mod==m,false)
		p.say("M%d"%m,q.get_center().x,q.get_center().y,22,Look.TXT if k.mod==m else Look.DIM,800,.5)
		p.zone(q,"kit:mod:%d"%m,"","",func(_e): change({"mod":m}))
func tile(p,r:Rect2,id:String,pic:String,on:bool,q:Dictionary,title:String):
	if not Build.available(q):
		later(p,r,title)
		return
	r=p.button_face(r,p.KEY,id,on,false)
	p.photo(pic,Rect2(r.position+Vector2(5,3),r.size-Vector2(10,20)))
	p.say(title,r.get_center().x,r.end.y-12,12,Look.TXT if on or p.hot==id else Look.DIM,700,.5,r.size.x-4)
	p.zone(r,id,"","",func(_e): change(q))

func later(p,r:Rect2,title:String):
	p.slab(r,10.,Look.DIM,.08,.08)
	var x=r.get_center().x
	p.say(title,x,r.position.y+15,13,Look.TXT,700,.5,r.size.x-4)
	p.icon("lock",Vector2(x,r.position.y+35),15,Look.DIM)
	p.say("скоро",x,r.position.y+54,12,Look.DIM,600,.5)

# ---------- the wall of trophies ----------
const PICS={"barrel":"gun_thunder","crossed":"gun_railgun","tracks":"hull_mammoth","plate":"hq"}
func shelf(p):
	var a=smoothstep(.6,.98,near)
	var w=p.units.x
	var h=p.units.y
	var f=shell.profile
	p.zone(Rect2(0,0,w,h),"wall:pad","","",func(_e): place=-1)
	p.say("Трофеи",70,74,44,Color(Look.TXT,a),800)
	p.say("%d из %d"%[f.got.size(),Profile.TROPHIES.size()],72,116,18,Color(Look.label(),a),700)
	for i in wall.places.size():
		var n=wall.places[i].node
		var c=cam.unproject_position(n.global_position)/p.k()
		var e=cam.unproject_position(n.global_transform*Vector3(1.2,0,0))/p.k()
		var r=maxf(30.,c.distance_to(e))
		p.zone(Rect2(c-Vector2(r,r),Vector2(r,r)*2.),"place:%d"%i,"","",func(_e): place=i if place!=i else -1)
	var n=Profile.TROPHIES.size()
	var size=Vector2(118,96)
	var r=Rect2(w*.5-(n*(size.x+6)-6)*.5-18,h-178,n*(size.x+6)-6+36,150)
	p.slab(r,24.,Look.own(),.2,.15)
	var told="Выбери место на стене, потом трофей. Нажми на него ещё раз, чтобы снять" if place<0 else "Место %d: выбери, что повесить"%(place+1)
	for i in n:
		var q=Profile.TROPHIES[i]
		var id="trophy:"+q[0]
		var have:bool=q[0] in f.got
		var there=f.shelf.find(q[0])
		var b=Rect2(r.position.x+18+i*(size.x+6),r.position.y+38,size.x,size.y)
		b=p.button_face(b,p.CARD,id,have and there>=0,not have)
		var c=b.get_center()-Vector2(0,10)
		var tone=Color.WHITE if have else Color(.35,.40,.44,.8)
		if q[0].begins_with("crest_"): p.art("element_"+q[0].trim_prefix("crest_"),c,46,tone)
		elif q[0]=="lamp": p.icon("moon",c,38,tone)
		else: p.photo({"barrel":"gun_smoky","tracks":"hull_wasp"}.get(q[0],PICS[q[0]]) if Build.friend() else PICS[q[0]],Rect2(c-Vector2(44,30),Vector2(88,60)),-1,tone)
		if not have: p.icon("lock",Vector2(b.end.x-18,b.position.y+18),16,Look.DIM)
		p.say(q[1],b.get_center().x,b.end.y-13,11,Look.TXT if have else Look.DIM,700,.5,size.x-6)
		if p.hot==id: told=q[1]+". "+q[2]+(" — уже %d из %d"%[mini(f.killed,Profile.TANKS),Profile.TANKS] if q[0]=="tracks" and not have else "")
		p.zone(b,id,"","",func(_e): hang(q[0]))
	p.say(told,r.position.x+20,r.position.y+20,15,Color(Look.TXT,a),600)
	p.button(Rect2(w-220,46,170,52),"wall:back","Назад",18)
	p.zones[-1].act=func(_e): show_wall(false)
func hang(id:String):
	var f=shell.profile
	if not id in f.got: return
	var to=place if place>=0 else (f.shelf.find(id) if f.shelf.find(id)>=0 else f.shelf.find(""))
	if to<0: return
	f.hang(id,to)
	place=-1
	wall.renew()
