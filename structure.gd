extends Node3D
# Static parts share a baked draw. Dynamic pieces stay separate after completion.
@export var id:String
var plan:Dictionary
var parts=[]
var moving={}
var merged:MeshInstance3D
var far:MeshInstance3D         # the same house in a tenth of the faces, for a camera that has gone up high
const FAR=64.                  # metres from the camera: the frame is then about 51 m high, a dot of the screen is 5 cm
var powered=true
var working=false
var active=false
var clock=0.
var level=0.   # lamps follow the orders softly: 0 dark, 1 working
const FADE=.8
static var night=0.          # the hour of the match, from rts/sky.gd
static var pool_skin:ShaderMaterial
var pools:MeshInstance3D      # light of its lamps on the ground, by night
var wound=0.
var grime=0.                 # what the match leaves on it (vfx/wear.gdshaderinc): a new house is clean
var chips=0.
var shown_wear=Vector4.ZERO
var weathered=-1.
const DUSTY=.5               # as dirty as time alone makes it, after
const YEARS=720.             # so many seconds
var alarmed=false
var progress=1.
var raiser=null    # rts/raise: while a builder works, it decides where the parts are
var flare=0.       # the lamps blaze up when the building is ready
var color_index=0
var dim=1.                  # of the lamps in the colour of the side, less when it is held back
var tempo=1.                # of its work: driven or held back (rts/house_state.gd)
var paint:ShaderMaterial
static var paints={}
# Houses that have a detailed model as well (blender/fine.py: assets/<id>_fine.*). false: the older one, which stays in the game.
static var fine={"turret":true} if OS.get_environment("RTS_NEW_HQ")!="1" else {"turret":true,"hq":true}
static var lamp:ShaderMaterial   # glow in the faction colour, shared by all buildings

func _ready():
	id=scene_file_path.get_file().get_basename()
	var file=id
	if fine.get(id,false):
		file=id+"_fine"
		var old=$Model
		remove_child(old)
		old.free()
		var model=load("res://assets/"+file+".glb").instantiate()
		model.name="Model"
		add_child(model)
	plan=JSON.parse_string(FileAccess.get_file_as_string("res://assets/"+file+".json"))
	if not paints.has(file):
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://building_fine.gdshader") if file!=id else preload("res://building.gdshader")
		for pair in ([["atlas","_paint"],["occlusion","_orm"],["relief","_normal"]] if file!=id else [["atlas","_paint"],["occlusion","_ao"]]):
			mat.set_shader_parameter(pair[0],load("res://assets/"+file+pair[1]+".png"))
		if plan.get("new",false): mat.set_shader_parameter("side_light",1.)
		paints[file]=mat
	paint=paints[file]
	merged=$Model.find_child("Merged")
	merged.material_override=paint
	var count={}
	var seen={}
	for d in plan.parts: count[d.stage]=count.get(d.stage,0)+1
	for d in plan.parts:
		var n=$Model.find_child(d.name)
		n.material_override=paint
		var i=seen.get(d.stage,0)
		seen[d.stage]=i+1
		var start=(d.stage-1.+.58*i/maxf(count[d.stage]-1.,1.))*.2
		parts.append([n,n.transform,d,start,Vector3(d.off[0],0,d.off[2])])
		if d.dynamic: moving[d.name]=n
	if ResourceLoader.exists("res://assets/"+file+"_far.glb"): lay_far(file)
	lay_pools()
	setup_effects()
	set_color(0)
	set_build_progress(1.)

# Parts that glow in the colour of the owner. Windows and slits stay blue in building.gdshader.
func light_up(node):
	if not lamp:
		lamp=ShaderMaterial.new()
		lamp.shader=preload("res://lamp.gdshader")
	node.material_override=lamp

func tint(node,glow:float):
	node.set_instance_shader_parameter("faction",coat(color_index))
	node.set_instance_shader_parameter("glow",glow*dim)

func beam(at:Vector3,reach:float)->OmniLight3D:
	var l=OmniLight3D.new()
	l.position=at
	l.omni_range=reach
	l.light_specular=0.
	add_child(l)
	return l

func setup_effects(): pass
func animate(): pass
func validate_motion(): pass

static func coat(i:int)->Color:
	# Leave headroom for the blue channel on sunlit violet trim.
	var c=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")][i]
	if i==3: c.b=.983
	if i==2: c.b=.084
	return c

func set_color(i:int):
	color_index=clampi(i,0,3)
	if pools and plan.get("new",false): pools.set_instance_shader_parameter("hue",coat(color_index))
	for n in $Model.get_children():
		if n is MeshInstance3D and (n.material_override==paint or n==far):
			n.set_instance_shader_parameter("faction",coat(color_index))
	advance(0.)

func set_build_progress(value:float):
	progress=clampf(value,0.,1.)
	if far:         # while it is being put up there is only the near one
		far.visible=progress==1.
		merged.visibility_range_end=FAR if progress==1. else 0.
		merged.visibility_range_end_margin=2.
	if raiser:
		if progress<1.:
			advance(0.)
			return
		raiser.restore()
		raiser=null
	merged.visible=progress==1.
	for a in parts:
		var n=a[0]
		n.transform=a[1]
		if merged.visible:
			n.visible=a[2].dynamic
		else:
			var q=clampf((progress-a[3])/.084,0.,1.)
			n.visible=q>0.
			n.position+=Vector3.UP*(2.2*(1.-smoothstep(0.,.78,q)))+a[4]*(1.-smoothstep(.55,1.,q))
			n.scale=Vector3.ONE*maxf(.02,smoothstep(0.,.16,q))
			if n.material_override==paint: n.set_instance_shader_parameter("glow",0.)
	advance(0.)

# How badly it is hurt, 0..1: soot on the walls of a detailed house, its lamps flicker near the end.
func hurt(share:float):
	if share<wound: grime=maxf(0.,grime-(wound-share)*1.7)      # the drone washes what it welds
	chips=0. if share<.02 else maxf(chips,share)
	if absf(share-wound)>=.01 or (share==0. and wound>0.):
		wound=share
		tell("wound",share)
	show_wear()
# Time goes by: dust gathers. The clock of the match in seconds.
func weather(now:float):
	if weathered>=0.: grime=minf(maxf(grime,DUSTY),grime+maxf(0.,now-weathered)*DUSTY/YEARS)
	weathered=now
	show_wear()
func show_wear():
	if not plan.get("fine",false): return
	var now=Vector4(grime,smoothstep(.04,.85,wound),chips*.9,fposmod(float(get_instance_id()%997)*.618,1.))
	if (now-shown_wear).length()<.012: return
	shown_wear=now
	var land=load("res://rts/biomes.gd")
	paint.set_shader_parameter("soil",land.dust(land.now))
	if far: far.material_override.set_shader_parameter("soil",land.dust(land.now))
	tell("ground",global_position.y)
	tell("grime",now)
func tell(name:String,value):
	for n in $Model.get_children(): if n is MeshInstance3D: n.set_instance_shader_parameter(name,value)
	var worn=get_node_or_null("States")
	if worn and worn.more: worn.more.set_instance_shader_parameter(name,value)

func lay_far(file:String):
	var name_=file+"_far"
	if not paints.has(name_):
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://building_fine.gdshader")
		for pair in [["atlas","_paint"],["occlusion","_orm"],["relief","_normal"]]: mat.set_shader_parameter(pair[0],load("res://assets/"+name_+pair[1]+".png"))
		if plan.get("new",false): mat.set_shader_parameter("side_light",1.)
		paints[name_]=mat
	var model=load("res://assets/"+name_+".glb").instantiate()
	far=model.find_child("Far")
	far.owner=null
	far.get_parent().remove_child(far)
	model.free()
	far.material_override=paints[name_]
	far.visibility_range_begin=FAR
	far.visibility_range_begin_margin=2.
	for part in moving:        # what moves cannot be told from there and is in the distant one as well
		moving[part].visibility_range_end=FAR
		moving[part].visibility_range_end_margin=2.
	$Model.add_child(far)

func lay_pools():
	if not plan.has("pools"): return
	if pool_skin==null:
		pool_skin=ShaderMaterial.new()
		pool_skin.shader=preload("res://rts/lamp_pool.gdshader")
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in plan.pools:
		for q in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
			st.set_uv(q)
			st.add_vertex(Vector3(p[0]+q.x*p[3],p[1]+.03,p[2]+q.y*p[3]))
	pools=MeshInstance3D.new()
	pools.mesh=st.commit()
	pools.material_override=pool_skin
	pools.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pools.visible=false
	add_child(pools)

func blaze()->float: return load("res://rts/raise/raise.gd").blaze(flare) if flare>0. else 0.

func set_power(on:bool):
	powered=on
	advance(0.)

func set_working(on:bool):
	working=on
	advance(0.)

func _process(dt): advance(dt)

func advance(dt:float):
	active=progress==1. and working and powered
	if active: clock+=dt*tempo
	level=0. if progress<1. else move_toward(level,float(active),dt/FADE)
	flare=move_toward(flare,0.,dt/2.5)
	merged.set_instance_shader_parameter("glow",maxf(.64*smoothstep(0.,1.,level),1.2*blaze()))
	if far: far.set_instance_shader_parameter("glow",maxf(.64*smoothstep(0.,1.,level),1.2*blaze()))
	if pools:
		pools.visible=night>.02 and level>.01
		if pools.visible: pools.set_instance_shader_parameter("power",level*night*(1.-.5*wound))
	if alarmed==powered:
		alarmed=not powered
		tell("alarm",float(alarmed))
	animate()

