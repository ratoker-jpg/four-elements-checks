extends Node
# Real tanks for the interface: the one on the stand of the factory and small portraits, each rendered once.
const Look=preload("res://rts/ui/skin.gd")
const SIZE=Vector2i(160,120)
const TURN=.32                  # radians a second
const JOIN=.19                  # seconds: the hull rolls in, then the gun comes down
var stand:SubViewport
var turn:Node3D
var body=null                   # the tank on the stand
var seat=0.                     # where the gun rests on this hull
var shown=""
var hull=""
var since=9.
var fresh=false                 # the hull is new, not only the gun
var angle=-2.2
var alive=false                 # the stand is on the screen
var motion=true
var ring:MeshInstance3D
var studio:SubViewport          # portraits
var pictures={}                 # key -> ImageTexture, null while it waits
var waiting=[]
var busy=false
var blind=DisplayServer.get_name()=="headless"
signal ready_picture

func _ready():
	stand=room(Vector2i(560,260),7.5,-19.,true,.92)
	floor_()
	studio=room(SIZE*2,3.7,-24.,false,.62)

# A little world of its own: camera, light, nothing else.
func room(size:Vector2i,wide:float,pitch:float,shadow:bool,lift:float)->SubViewport:
	var v=SubViewport.new()
	v.size=size
	v.own_world_3d=true
	v.transparent_bg=true
	v.msaa_3d=Viewport.MSAA_4X
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(v)
	var cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=wide*size.y/size.x
	cam.rotation_degrees=Vector3(pitch,0,0)
	cam.position=Vector3(0,lift,0)+cam.basis.z*12.
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color(0,0,0,0)
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color=Color("a9bccb")
	cam.environment.ambient_light_energy=.42
	v.add_child(cam)
	# the same light as in bake_pictures.gd
	for q in [[Vector3(-46,-42,0),Color("fff1dc"),1.45,shadow],[Vector3(-18,150,0),Color("a8d4ff"),1.1,false]]:
		var l=DirectionalLight3D.new()
		l.rotation_degrees=q[0]
		l.light_color=q[1]
		l.light_energy=q[2]
		l.shadow_enabled=q[3]
		l.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		l.directional_shadow_max_distance=30.
		v.add_child(l)
	return v

# A turntable of steel: the light lies in the middle, the rim goes into the plate.
func floor_():
	var top=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(9,9)
	top.mesh=plane
	var m=ShaderMaterial.new()
	m.shader=preload("res://rts/ui/podium.gdshader")
	top.material_override=m
	top.position.y=-.005
	stand.add_child(top)
	ring=top

func tank(hull_:String,gun:String,hull_mod:int,gun_mod:int,side:int)->Node3D:
	var t=Tank.new()
	t.setup(hull_,gun,Look.sides[side],hull_mod,gun_mod)
	t.process_mode=Node.PROCESS_MODE_DISABLED
	return t

# ---------- the stand ----------
func put(hull_:String,gun:String,hull_mod:=0,gun_mod:=0):
	var key=hull_+gun+Look.sides[Look.me]+"/%d/%d"%[hull_mod,gun_mod]
	if key==shown or blind: return
	fresh=hull_!=hull
	since=0. if shown!="" and motion else 9.
	shown=key
	hull=hull_
	if turn: turn.queue_free()
	turn=Node3D.new()
	stand.add_child(turn)
	body=tank(hull_,gun,hull_mod,gun_mod,Look.me)
	turn.add_child(body)
	seat=body.turret.position.y
	ring.material_override.set_shader_parameter("coat",Look.own())
	pose()
	stand.render_target_update_mode=SubViewport.UPDATE_ONCE

static func ease_(p:float)->float: return 1.-pow(1.-clampf(p,0.,1.),3.)
func pose():
	turn.rotation.y=angle
	ring.material_override.set_shader_parameter("angle",angle)
	var a=ease_(since/JOIN) if fresh else 1.
	var b=ease_((since-(JOIN*.7 if fresh else 0.))/JOIN)
	body.position=Vector3(0,0,-1.1*(1.-a))
	body.turret.position.y=seat+(1.-b)*.75/body.visual.scale.y
	body.turret.visible=since>=JOIN*.5 or not fresh

func _process(dt):
	if blind or turn==null or not alive or not get_parent().visible: return
	since+=dt
	if motion: angle+=TURN*dt
	elif since>1.: return
	pose()
	stand.render_target_update_mode=SubViewport.UPDATE_ONCE

# ---------- portraits ----------
func portrait(hull_:String,gun:String,hull_mod:int,gun_mod:int,side:int):
	if blind: return null
	var key="%s %s %d %d %s"%[hull_,gun,hull_mod,gun_mod,Look.sides[side]]
	if not pictures.has(key):
		pictures[key]=null
		waiting.append([key,hull_,gun,hull_mod,gun_mod,side])
		work.call_deferred()
	return pictures[key]

func work():
	if busy: return
	busy=true
	while waiting:
		var q=waiting.pop_front()
		var t=tank(q[1],q[2],q[3],q[4],q[5])
		t.rotation_degrees.y=-128.
		studio.add_child(t)
		studio.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree(): return
		var im=studio.get_texture().get_image()
		im.generate_mipmaps()
		pictures[q[0]]=ImageTexture.create_from_image(im)
		t.queue_free()
		await get_tree().process_frame
	busy=false
	ready_picture.emit()
