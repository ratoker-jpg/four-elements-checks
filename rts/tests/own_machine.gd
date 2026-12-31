extends "res://rts/tests/own_paint.gd"
# The stand of poses of a machine of nodes (brief 262) in the light of a real match: every pose of its .json from four sides and three quarters, by day and night,
# near and from the usual height, beside the Gvozd on the Raider of the game (size and tone). Own sheets assets/textures/own/<name>.png and _n.png
# are taken as soon as they lie there (no import needed); without them a grey clay.
#   RTS_OWN_TANKS=1 RTS_HULL=wasp RTS_GUN=smoky RTS_ENGINE='--script rts/tests/own_machine.gd --fixed-fps 60' auto/run.ps1 look   -> RTS_RUN_DIR/machine/<pose>_<view>.png
# RTS_MACHINE: name of the model (own_stroitel_m0). RTS_ONLY: only pictures whose name has one of these words (commas). RTS_SIDE: green, cyan, yellow, purple.
var ID:=OS.get_environment("RTS_MACHINE") if OS.has_environment("RTS_MACHINE") else "own_stroitel_m0"
var SIDE:=OS.get_environment("RTS_SIDE") if OS.has_environment("RTS_SIDE") else "green"
var ONLY:=OS.get_environment("RTS_ONLY").split(",",false)
var about:Dictionary
var holder:=Node3D.new()
var parts:Array=[]                    # the meshes of the machine
var road:={}                          # transforms of the model as imported
var wheels:={}                        # name -> radius, metres
var buddy
var here:=Vector2.ZERO

# how light the links are and their shoes as a share of that, where the Raider's do not do: the links of the harvester show a broad flank, at his tone it was a brown plank with a bright edge
const TREAD:={"own_sborshik_m0":[.8,.34]}
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/machine/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	root.mesh_lod_threshold=1.
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel")
	s.text.get_parent().visible=false
	Contact.light(world.sun,world.cam.environment,Contact.HIGH)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	var b=Basis(Vector3.UP,deg_to_rad(world.YAW))
	across=Vector2(b.x.x,b.x.z)
	ahead=Vector2(b.z.x,b.z.z)
	here=place("grass",10.,8.,full())
	for i in 20: await process_frame
	s.set_process(false)
	sim.eye_at=here
	build()
	buddy=sim.spawn_tank(0,kit_(),here+across*6.,ahead)
	print("SHOT buddy ",buddy.body.hull_file," ",buddy.body.turret_file," sheets ","own" if has_sheets() else "clay")
	levels_count()
	var all:Array=about.poses.keys()
	for pose in ["road","legs","up","open","mid"]+all.filter(func(q): return not q in ["road","legs","up","open","mid"]):
		if pose in all: await poses(pose)
	await track_shots()
	await flicker_shots()
	await edge_shot()
	await level_shots()
	print("END machine")
	await preload("res://rts/farewell.gd").leave(self)

func sheet_file(tail:String)->String:
	for ext in [".png",".webp"]:
		var f="res://assets/textures/own/"+ID+tail+ext
		if FileAccess.file_exists(f): return ProjectSettings.globalize_path(f)
	return ""
func has_sheets()->bool: return sheet_file("")!="" and sheet_file("_n")!=""
func flat(c:Color)->Texture2D:
	var i=Image.create(4,4,false,Image.FORMAT_RGBA8)
	i.fill(c)
	return ImageTexture.create_from_image(i)

func paint_()->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=preload("res://vfx/own_tank.gdshader")
	var own=has_sheets()
	m.set_shader_parameter("paint",picture(sheet_file("")) if own else flat(Color(.45,.45,.43,.56)))          # clay: alpha .56, the paint itself
	m.set_shader_parameter("relief",picture(sheet_file("_n")) if own else flat(Color(.5,.5,1.,0.)))         # flat, no shade, no metal
	m.set_shader_parameter("team",Tank.OWN_SIDES[SIDE])
	m.set_shader_parameter("flag",Tank.SIDES[SIDE])
	m.set_shader_parameter("night_green",own_night(SIDE))
	var edges=own_edges(SIDE)
	if not edges.is_empty():
		m.set_shader_parameter("bare_gain",edges[0])
		m.set_shader_parameter("edge",edges[1])
	if about.has("crisp"): m.set_shader_parameter("crisp",float(about.crisp))
	m.set_shader_parameter("narrow",1.)          # panes and lamps glow by the alpha of the sheet, .72..1 (the painter's coat)
	return m

func belt_()->ShaderMaterial:
	var line:Dictionary=about.track
	var path:=PackedVector3Array()
	for q in line.path: path.append(Vector3(q[0],q[1],q[2]))
	var count:=path.size()
	path.resize(40)
	var m=ShaderMaterial.new()
	m.shader=preload("res://vfx/own_track.gdshader")
	m.set_shader_parameter("tread",load("res://assets/textures/own/own_tread2.png"))
	m.set_shader_parameter("relief",load("res://assets/textures/own/own_tread2_n.png"))
	m.set_shader_parameter("path",path)
	m.set_shader_parameter("count",count)
	m.set_shader_parameter("pitch",float(line.pitch))
	m.set_shader_parameter("tone",float(TREAD.get(ID,[Tank.TREAD_TONE.reyder])[0]))        # the links as the Raider has them; its paint is the painter's to settle
	m.set_shader_parameter("pad",float(TREAD.get(ID,[0.,Tank.TREAD_PAD.reyder])[1]))
	m.set_shader_parameter("gap",float(Tank.TREAD_GAP.reyder))
	return m

func build():
	about=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/machines/%s.json"%ID))
	var model=load("res://assets/models/machines/%s.glb"%ID).instantiate()
	holder.add_child(model)
	world.add_child(holder)
	parts=model.find_children("*","MeshInstance3D",true,false)
	var paint=paint_()
	var belt=belt_()
	for m in parts:
		road[m]=m.transform
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i,belt if m.mesh.surface_get_material(i).resource_name=="tracks" else paint)
		if String(m.name).begins_with("Wheel"):
			var a:AABB=m.mesh.get_aabb()
			wheels[m]=maxf(a.size.y,a.size.z)*.5*m.transform.basis.get_scale().y
	print("SHOT nodes ",parts.size(),", wheel radii ",wheels.values().slice(0,6))

# travel: metres gone; the belt runs, the wheels turn with it
func set_pose(pose:String,travel:=0.):
	var q:Dictionary=about.poses.get(pose,{})
	var missing:=0
	for m in parts:
		var t:Transform3D=road[m]
		if q.has(String(m.name)):
			var w:Dictionary=q[String(m.name)]
			var r:Array=w.turn
			var turn=Basis(Vector3(r[0][0],r[1][0],r[2][0]),Vector3(r[0][1],r[1][1],r[2][1]),Vector3(r[0][2],r[1][2],r[2][2]))
			t=Transform3D(turn*road[m].basis,Vector3(w.at[0],w.at[1],w.at[2]))
		elif pose!="road": missing+=1
		if wheels.has(m): t.basis=Basis(Vector3.RIGHT,-travel/wheels[m])*t.basis
		m.transform=t
		m.set_instance_shader_parameter("rise",t.origin.y)
		if String(m.name).begins_with("Track"):
			var phase=travel/(float(about.track.pitch)*.006)
			m.set_instance_shader_parameter("belt_phase",Vector2(phase,phase))
	if missing>2 and travel==0.: print("SHOT ",pose,": nodes without a place ",missing)      # the two tracks have none

func corners(m:MeshInstance3D)->Array:
	var a:AABB=m.mesh.get_aabb()
	var out=[]
	for i in 8: out.append(m.global_transform*a.get_endpoint(i))           # the turned box itself: a world box of it is far wider
	return out

# The camera takes in all the given meshes: height of the frame and the point it looks at.
func frame(meshes:Array,pitch:float,spare:=1.1)->Array:
	var basis_=Basis.from_euler(Vector3(deg_to_rad(pitch),deg_to_rad(world.YAW),0))
	var low=Vector3.INF
	var high=-Vector3.INF
	for m in meshes:
		for c in corners(m):
			var p=basis_.transposed()*c
			low=low.min(p)
			high=high.max(p)
	var mid=basis_*((low+high)*.5)
	return [mid,maxf(high.y-low.y,(high.x-low.x)*9./16.)*spare]

func wanted(name_:String)->bool:
	if ONLY.is_empty(): return true
	for w in ONLY: if w in name_: return true
	return false

func night(on:bool):
	sim.day.mode="night" if on else "day"
	sim.daylight=sim.day.daylight() if on else 1.
	s.sky.paint(true)

# turn: 0 we see the back, 180 the nose, +-90 the sides
func turn_to(turn:float,at:=Vector2.INF):
	var p=here if at==Vector2.INF else at
	holder.position=Vector3(p.x,world.map.height_at(p),p.y)
	holder.rotation=Vector3(0,deg_to_rad(world.YAW+turn),0)

# size 0: fitted to the machine (and the tank beside it when with_buddy)
func shot(name_:String,pose:String,turn:float,size:=0.,pitch:=-35.,with_buddy:=false,dark:=false,travel:=0.):
	if not wanted(name_): return
	set_pose(pose,travel)
	turn_to(turn)
	var high:float=holder.position.y
	buddy.body.visible=with_buddy
	if with_buddy:
		var right=-1e9
		for m in parts: for c in corners(m): right=maxf(right,(Vector2(c.x,c.z)-here).dot(across))
		put_tank(buddy,here+across*(right+1.9),world.YAW-128.)
	if dark: night(true)
	var meshes=parts.duplicate()
	if with_buddy: meshes+=buddy.body.meshes
	var f=frame(meshes,pitch,1.08 if size==0. else 1.)
	world.view(f[0] if size==0. or with_buddy else Vector3(here.x,high+.8,here.y),f[1] if size==0. else size,pitch,world.YAW)
	await shoot(name_)
	if dark: night(false)

func poses(pose:String):
	for q in [["front",180.],["left",90.],["back",0.],["right",-90.]]:
		await shot(pose+"_"+q[0],pose,q[1])
	await shot(pose+"_34",pose,-128.,0.,-35.,true)
	await shot(pose+"_far",pose,-128.,34.,-35.,true)
	await shot(pose+"_mid14",pose,-128.,14.,-35.,true)
	await shot(pose+"_night",pose,-128.,0.,-35.,true,true)
	await shot(pose+"_nightfar",pose,-128.,34.,-35.,true,true)
	await shot(pose+"_farfront",pose,180.,34.,-35.,true)

# The belt at three places of one link, from the side and close: links must not tear, the wheels turn with them.
func track_shots():
	var step:float=float(about.track.pitch)*.006
	for i in 4:
		var name_="track_%d"%i
		if not wanted(name_): continue
		set_pose("road",step*i/3.)
		turn_to(90.)
		buddy.body.visible=false
		var f=frame(parts.filter(func(m): return String(m.name).begins_with("Track")),-8.,1.05)
		world.view(f[0],f[1],-8.,world.YAW)
		await shoot(name_)

# The places where solid_check still sees two faces in one plane (build axes, units: x, y towards the back of the screen of build.py, z up), each from two cameras a hair apart.
func flicker_shots():
	var places=[Vector3(43.9,281.9,95.5),Vector3(-116.7,283.9,95.4),Vector3(-184.2,258.5,95.5),Vector3(69.7,258.3,95.3),Vector3(92.2,258.3,95.3)]
	if ID!="own_stroitel_m0": return
	set_pose("road")
	turn_to(180.)
	buddy.body.visible=false
	for i in places.size():
		var p:Vector3=places[i]
		var w:Vector3=holder.global_transform*(Vector3(p.x,p.z,-p.y)*.006)
		for k in 2:
			var name_="flick_%d_%d"%[i,k]
			if not wanted(name_): continue
			world.view(w+Vector3(.0013,.0007,.0011)*k,.9,-55.,world.YAW)
			await shoot(name_)

# Only the far end of the opened frame on the screen: nothing of it may be missing (the common box of own_nodes.gd).
func edge_shot():
	if not wanted("edge"): return
	set_pose("open" if about.poses.has("open") else "pour")
	turn_to(90.)
	buddy.body.visible=false
	var f=frame(parts,-35.)
	for i in 2:
		var side=1. if i==0 else -1.
		var size=7.
		var half=size*16./18.
		var basis_=Basis.from_euler(Vector3(deg_to_rad(-35.),deg_to_rad(world.YAW),0))
		var low=1e9
		var high=-1e9
		for m in parts:
			for c in corners(m):
				var x=(basis_.transposed()*(c-f[0])).x
				low=minf(low,x)
				high=maxf(high,x)
		world.view(f[0]+basis_.x*(high+half-.8 if side>0 else low-half+.8),size,-35.,world.YAW)
		await shoot("edge_%d"%i)

func levels_count():
	var sum=[0,0,0,0]
	for m in parts:
		if m.mesh.surface_get_material(0).resource_name!="paint": continue
		var d:Dictionary=RenderingServer.mesh_get_surface(m.mesh.get_rid(),0)
		var bytes:int=2 if d.vertex_count<=65535 else 4
		sum[0]+=d.index_count/3
		var switches=[2.9,4.7,40.]           # own_nodes.gd LEVELS; a level a node has not is its full list
		for i in 3:
			var n:int=d.index_count/3
			for l in d.get("lods",[]):
				if absf(l.edge_length-switches[i])<.1:
					n=l.index_data.size()/bytes/3
					if n==1: n=0
			sum[i+1]+=n
	var track:=0
	for m in parts:
		if m.mesh.surface_get_material(0).resource_name=="tracks": track+=m.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
	print("SHOT triangles by level ",sum,", track ",track)

# The same view with the full mesh, with what the engine takes by itself from far away, and with the coarsest level forced.
func level_shots():
	for q in [["lod_full",0.,4.],["lod_coarse",0.,.02],["lod_auto34",34.,1.],["lod_coarse34",34.,.02]]:
		if not wanted(q[0]): continue
		for m in parts: m.lod_bias=q[2]
		await shot(q[0],"road",-128.,q[1])
		for m in parts: m.lod_bias=1.
