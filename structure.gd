extends Node3D
# Static parts share a baked draw. Dynamic pieces stay separate after completion.
@export var id:String
var plan:Dictionary
var parts=[]
var moving={}
var merged:MeshInstance3D
var far:MeshInstance3D         # the same house in a fraction of the faces, for a camera that has gone up high
const FAR=64.                  # metres from the camera: the frame is then about 51 m high, a dot of the screen is 5 cm
var keeps_near=false           # the near view stays, however far the camera (hq.gd: its door is open)
var common:AABB                # one box, in the frame of Model, for all that is shown near or far: one distance, one switch
var look=""                    # which model stands: the name of its files in assets/
var spares={}                  # the other models of the same house, hidden (rts/tiered.gd): file -> the fields of LOOKS as they are for it
var spare={}                   # of these the one that stood last
const LOOKS=["plan","paint","parts","moving","merged","far","pools","common"]
func looks()->Array: return LOOKS
var made=0                     # counts the changes of model: who holds parts of one looks here
var powered=true
var working=false
var active=false
var clock=0.
var level=0.   # lamps follow the orders softly: 0 dark, 1 working
var tick=0.                    # of the last advance()
const FADE=.8
static var night=0.            # the hour of the match, from rts/sky.gd
static var pool_skin:ShaderMaterial
var pools:MeshInstance3D       # light of its lamps on the ground, by night
var wound=0.
var grime=0.                   # what the match leaves on it (vfx/wear.gdshaderinc): a new house is clean
var chips=0.
var shown_wear=Vector4.ZERO
var weathered=-1.
const DUSTY=.5                 # as dirty as time alone makes it, after
const YEARS=720.               # so many seconds
var alarmed=false
var progress=1.
var raiser=null    # rts/raise: while a builder works, it decides where the parts are
var flare=0.       # the lamps blaze up when the building is ready
var color_index=0
var dim=1.                  # of the lamps in the colour of the side, less when it is held back
var tempo=1.                # of its work: driven or held back (rts/house_state.gd)
var paint:ShaderMaterial
static var paints={}
static var lamp:ShaderMaterial   # glow in the faction colour, shared by all buildings

func _ready():
	id=scene_file_path.get_file().get_basename()
	look=id
	fit(id)
	for other in newer_files():
		put_by()
		var model=load("res://assets/"+other+".glb").instantiate()
		model.name="Model"
		add_child(model)
		look=other
		fit(other)
	setup_effects()
	set_color(0)
	set_build_progress(1.)

# A house with newer models beside the one of its scene names their files here (rts/tiered.gd); the last one is shown first.
func newer_files()->Array: return []

# Takes the model that stands under `Model`: its files are assets/<file>*.
func fit(file:String):
	plan=JSON.parse_string(FileAccess.get_file_as_string("res://assets/"+file+".json"))
	var detailed:bool=plan.get("fine",false)      # maps of blender/fine.py: relief and the way each stuff shines
	if not paints.has(file): paints[file]=skin_of(file,detailed)
	paint=paints[file]
	merged=$Model.find_child("Merged")
	merged.material_override=paint
	parts=[]
	moving={}
	far=null
	pools=null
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
		if moves(d): moving[d.name]=n
	if detailed: lay_far(file)
	lay_pools()

func skin_of(file:String,detailed:bool)->ShaderMaterial:
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://building_fine.gdshader") if detailed else preload("res://building.gdshader")
	for pair in ([["atlas","_paint"],["occlusion","_orm"],["relief","_normal"]] if detailed else [["atlas","_paint"],["occlusion","_ao"]]):
		mat.set_shader_parameter(pair[0],load("res://assets/"+file+pair[1]+".png"))
	if plan.get("new",false): mat.set_shader_parameter("side_light",1.)
	return mat

func moves(d:Dictionary)->bool: return d.get("dynamic",d.get("lift",0.)>0. or d.get("keep",false))

# The model that is fitted goes aside, hidden and whole.
func put_by():
	var node=$Model
	node.name="Spare"
	node.visible=false
	spare={"node":node}
	for k in looks(): spare[k]=get(k)
	spares[look]=spare
	if pools: pools.visible=false

# Another model takes its place. Only what stands changes: the node of the house, its state and its damage stay.
func exchange(file:String):
	if not spares.has(file): return
	var was=spares[file]
	spares.erase(file)
	# what was lent to the old one goes back first
	for n in $Model.find_children("*","MeshInstance3D",true,false): n.material_overlay=null
	merged.material_override=paint
	put_by()
	look=file
	was.node.name="Model"
	was.node.visible=true
	for k in looks(): set(k,was[k])
	made+=1
	alarmed=false
	shown_wear=Vector4.ZERO
	set_color(color_index)
	set_build_progress(progress)
	show_wear()
	var over=get_node_or_null("Overload")
	if over: over.retake()

# Parts that glow in the colour of the owner. Windows and slits do so in building.gdshader.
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
	return Paint.flag(PLACES[i],c)
const Paint=preload("res://rts/paint.gd")
const PLACES=["cyan","green","yellow","purple"]
# The paint of the side on the plates of a detailed house, the same as on the tanks; `coat` is its light.
static func plate(i:int)->Color: return Paint.team(PLACES[i],Tank.OWN_SIDES[PLACES[i]])

func set_color(i:int):
	color_index=clampi(i,0,3)
	if pools: pools.set_instance_shader_parameter("hue",coat(color_index))
	for n in $Model.get_children():
		if n is MeshInstance3D and (n.material_override==paint or n==far):
			n.set_instance_shader_parameter("faction",coat(color_index))
			n.set_instance_shader_parameter("plate",plate(color_index))
	advance(0.)

func set_build_progress(value:float):
	progress=clampf(value,0.,1.)
	ranges()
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

# Which view is seen at which distance. No margins: with them a house that is first looked at from just the limit shows neither.
# While it is being put up there is only the near one.
func ranges():
	if not far: return
	var to:=FAR if progress==1. and not keeps_near else 0.
	merged.visibility_range_end=to
	for part in moving: moving[part].visibility_range_end=0. if keeps_moving(part) else to
	far.visible=progress==1.
	far.visibility_range_begin=1e6 if keeps_near else FAR
# The far model has only what never moves: a house whose gate or crane must be seen from afar keeps them in sight.
func keeps_moving(_part:String)->bool: return false
func hold(on:bool):
	if keeps_near==on: return
	keeps_near=on
	ranges()

# How badly it is hurt, 0..1: soot on the walls of a detailed house, its lamps flicker near the end.
func hurt(share:float):
	if share<wound: grime=maxf(0.,grime-(wound-share)*1.7)      # the drone washes what it welds
	chips=0. if share<.02 else maxf(chips,share)
	if absf(share-wound)>=.01 or (share==0. and wound>0.):
		wound=share
		if plan.get("fine",false): tell("wound",share)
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
	tell("wound",wound)
	tell("ground",global_position.y)
	tell("grime",now)
func tell(name_:String,value):
	for n in $Model.get_children(): if n is MeshInstance3D: n.set_instance_shader_parameter(name_,value)

func lay_far(file:String):
	var name_=file+"_far"
	if not paints.has(name_): paints[name_]=skin_of(name_,true)
	var model=load("res://assets/"+name_+".glb").instantiate()
	far=model.find_child("Far")
	far.owner=null
	far.get_parent().remove_child(far)
	model.free()
	far.material_override=paints[name_]
	$Model.add_child(far)
	one_box()

# Godot measures the range of a view to the middle of its box, and every node has a box of its own: the far view, which has
# the lamp of the mast in it, took over 0.2 m before the near one let go, and in between the house was not there at all.
# So the near body, the far one and the moving parts get one box, each in its own frame.
func one_box():
	common=merged.transform*merged.mesh.get_aabb()
	common=common.merge(far.transform*far.mesh.get_aabb())
	for part in moving: common=common.merge(moving[part].transform*moving[part].mesh.get_aabb())
	common=swung(common)
	for n in [merged,far]+moving.values(): seat(n)
# What a part that moves on the spot sweeps besides.
func swung(box:AABB)->AABB: return box
# Again whenever the part has turned.
func seat(n:MeshInstance3D): n.custom_aabb=n.transform.affine_inverse()*common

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
	tick=dt
	active=progress==1. and working and powered
	if active: clock+=dt*tempo
	level=0. if progress<1. else move_toward(level,float(active),dt/FADE)
	flare=move_toward(flare,0.,dt/2.5)
	var shine:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	merged.set_instance_shader_parameter("glow",shine)
	if far: far.set_instance_shader_parameter("glow",shine)
	if pools:
		pools.visible=night>.02 and level>.01
		if pools.visible: pools.set_instance_shader_parameter("power",level*night*(1.-.5*wound))
	if plan.get("fine",false) and alarmed==powered:
		alarmed=not powered
		tell("alarm",float(alarmed))
	animate()
