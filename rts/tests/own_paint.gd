extends "res://rts/tests/kit.gd"
# The paint of our own tanks in the light of a real match on high settings (brief 197): the stage, the sun, the air, the corner shade, the
# glow and the edges are taken from the code of the match, nothing by eye.
#   RTS_OWN_TANKS=1 RTS_PAINT=variants.json RTS_ENGINE='--script rts/tests/own_paint.gd --fixed-fps 60' auto/run.ps1 look      -> RTS_RUN_DIR/paint/<variant>_<view>.png
# variants.json: [{"name":"now","shader":"other.gdshader","swap":[["a","b"]],"track":"","sheet":"folder with own_varyag2_m0.png","ssao":true,
#   "colours":{"green":"56e557"},"params":{"wall":.7},"views":["draw","all"]}, ...]; everything but the name may be left out, then it is as in the game.
#   "pair":"folder" puts on another mesh with its own sheets (old.scn, own_varyag2_m0.png, _n.png, .json): the hull before a new bake.
# RTS_PAINT_MATCH=1: the same through the real menu (rts/ui/shell.gd, the settings of the picture, the fog of the sight), to see that this stage does not lie.
#   "gun":{"scene":imported .scn,"sheet":folder,"id":"own_shkval_m0","parts":json}: another gun on every machine that is shown whole.
#   "tight":4,"filter":5: a finer shadow map for frames nearer than the game comes, see look().
# Views: id (what every point is, for the measure), draw and back (the hull alone, the drawing), turn8 (the hull in eight turns), all (four sides, four turns), usual (from the usual height,
# grass and road), night, close, ladder (near, and the same machine from the usual height: far, farroad), mid (the nearest the player can come), house (beside its own houses), town,
# cam:NAME:TURN:PITCH:SIZE:UP[:KEYS] one machine from any side, brief 220; KEYS: night, road, tilt (16 degrees), tilt=26, dip, recoil, lone (without the hull), one of the sides, far (the level for the distance)
# bare: without the gun, aim=X,Z: the camera looks at this place of the hull (metres to its left and to its bow) and not at its middle (brief 283)
# burnt: the materials of a destroyed one, only as the last picture of the machine
# levels (Varyag and Fugas M0..M3 as the game gives them), speed (a hundred machines, ms of the card)
const Contact=preload("res://rts/contact.gd")
const SIDES=["green","cyan","yellow","purple"]
var GUN:=OS.get_environment("RTS_GUN") if OS.has_environment("RTS_GUN") else "thunder"      # which gun the machines carry (brief 220)
var HULL:=OS.get_environment("RTS_HULL") if OS.has_environment("RTS_HULL") else "viking"      # and on which hull
# RTS_LEVELS=1,0: hull M1 with gun M0 on every machine; in a cam: view the key lv=11 or lv=01 takes a machine of these levels for that picture
var LV:=OS.get_environment("RTS_LEVELS") if OS.has_environment("RTS_LEVELS") else "0,0"
func kit_(lv:=LV)->Array: return [HULL,GUN,int(lv.get_slice(",",0)),int(lv.get_slice(",",1))]
var folder=""
var machines=[]
var grass_=Vector2.ZERO
var road_=Vector2.ZERO
var across=Vector2.ZERO
var ahead=Vector2.ZERO
var sheets={}
var town=Vector2.ZERO

func _initialize(): go.call_deferred()

func full()->Dictionary:
	var out={}
	for n in world.find_children("*","MultiMeshInstance3D",true,false):
		var mm=n.multimesh
		if mm==null or mm.mesh==null or mm.transform_format!=MultiMesh.TRANSFORM_3D: continue
		var high=mm.mesh.get_aabb().end.y
		for i in mm.instance_count:
			var t=n.global_transform*mm.get_instance_transform(i)
			if high*t.basis.get_scale().y>=.45: out[Vector2i(roundi(t.origin.x),roundi(t.origin.z))]=1
	return out

# A place round which the ground is of the wanted kind and nothing stands on it; the height must be level.
func place(kind:String,wide:float,deep:float,taken:Dictionary,not_near:=Vector2.INF)->Vector2:
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var best=Vector2.ZERO
	var least=1e9
	for i in 5000:
		var a=Vector2(rng.randf_range(-75,75),rng.randf_range(-75,75))
		if a.distance_to(not_near)<25. or sim.bases.any(func(q): return q!=null and q.at.distance_to(a)<30.): continue      # nobody to shoot at
		var cost=0.
		var h=world.map.height_at(a)
		var x=-wide
		while x<=wide and cost<least:
			var z=-deep
			while z<=deep and cost<least:
				var p=a+across*x+ahead*z
				if not world.map.open_at(p) or world.map.surface_at(p) in ["water","ford","bridge","stone"]: cost+=50.
				elif world.map.surface_at(p)!=kind: cost+=2.
				if taken.has(Vector2i(roundi(p.x),roundi(p.y))): cost+=4.
				cost+=absf(world.map.height_at(p)-h)*6.
				z+=1.
			x+=1.
		if cost<least:
			least=cost
			best=a
	print("SHOT place ",kind," ",best," in the way ",snappedf(least,.1))
	return best

func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/paint/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X                     # "high" of rts/ui/graphics.gd
	root.mesh_lod_threshold=1.
	world=World.new()
	if OS.get_environment("RTS_PAINT_MATCH")=="1": await match_of_the_menu()
	else:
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
	ahead=Vector2(b.z.x,b.z.z)                        # down the screen, towards the camera
	var taken=full()
	grass_=place("grass",10.,8.,taken)
	road_=place("road",9.,2.,taken,grass_)
	rich()
	for type in ["powerplant","factory","separator","turret"]:
		var c=cell(type)
		if c.x>-999: put(0,type,c)
	town=hq().at
	for i in 20: await process_frame
	s.set_process(false)                              # the match stands still from here on
	for i in 16: machines.append(sim.spawn_tank(0,kit_(),grass_+across*((i%4)-1.5)*5.+ahead*((i/4)-1.5)*4.6,ahead))
	var e:Environment=world.cam.environment
	print("SHOT light: sun ",world.sun.light_energy," ",world.sun.light_color," turned ",world.sun.rotation_degrees,", air ",e.ambient_light_energy," ",e.ambient_light_color,", corner shade ",e.ssao_enabled," ",e.ssao_intensity,", tone curve ",e.tonemap_mode)
	for v in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RTS_PAINT"))): await variant(v)
	print("END paint")
	await preload("res://rts/farewell.gd").leave(self)

func match_of_the_menu():
	root.add_child(world)
	var shell=load("res://rts/ui/shell.gd").new()
	root.add_child(shell)
	shell.start(world)
	for q in [["vsync",false],["quality",2],["shadows",2],["render",1.],["fps",0]]: shell.options.set(q[0],q[1])
	shell.apply()
	shell.lobby.hours="day"
	await shell.begin()
	s=shell.session
	while s.process_mode==Node.PROCESS_MODE_DISABLED or shell.building: await process_frame
	for i in 120: await process_frame
	for n in shell.find_children("*","CanvasLayer",true,false)+root.find_children("*","CanvasLayer",true,false): n.visible=false
	for n in shell.find_children("*","Control",true,false): n.visible=false
	print("SHOT match of the menu: map ",world.map_name,", edges ",root.msaa_3d,", glow ",world.cam.environment.glow_enabled,", share ",root.scaling_3d_scale)

# The far copies of a sheet: plain halves, also of the _n one. It is not a normal map for the engine: shade lies in its blue, and the
# straightening of normals (generate_mipmaps(true)) turned the shade of the far copies white. straight: only to see how much that lied.
func picture(file:String,straight:=false)->Texture2D:
	var key=file+str(straight)
	if not sheets.has(key):
		var i=Image.load_from_file(file)
		i.generate_mipmaps(straight)
		sheets[key]=ImageTexture.create_from_image(i)
	return sheets[key]

func own_sides()->Dictionary: return load("res://tank.gd").get_script_constant_map().get("OWN_SIDES",Tank.SIDES)
func own_night(side:String)->float: return load("res://tank.gd").get_script_constant_map().get("OWN_NIGHT",{}).get(side,1.)      # goes with the side as the paint does

func own_edges(side:String)->Array: return load("res://tank.gd").get_script_constant_map().get("OWN_EDGES",{}).get(side,[])

func moves_of(file:String)->PackedVector4Array:
	var out=PackedVector4Array()
	out.resize(24)
	var parts=JSON.parse_string(FileAccess.get_file_as_string(file)).parts
	for part in parts: out[int(parts[part].number)]=Vector4(load("res://tank.gd").MOVES.get(part.rstrip("0123456789"),0),parts[part].pivot[0],parts[part].pivot[1],parts[part].pivot[2])
	return out

var other=null
var n_turret_off=false                              # the hull alone: nothing over it to be dark under
func dress(u,v:Dictionary,side:String):
	for m in u.body.meshes:
		if not u.body.turret.is_ancestor_of(m):
			if not m.has_meta("mesh"): m.set_meta("mesh",m.mesh)
			var want=m.get_meta("mesh")
			if v.has("pair"):
				if other==null: other=load(v.pair+"/old.scn").instantiate()
				var n=other if other.name==m.name or not other.has_node(NodePath(str(m.name))) else other.get_node(NodePath(str(m.name)))
				if not n is MeshInstance3D: n=other.find_children("*","MeshInstance3D",true,false)[0]
				want=n.mesh
			if m.mesh!=want:
				m.mesh=want
				for i in m.mesh.get_surface_count(): m.set_surface_override_material(i,m.get_meta("own%d"%i) if m.has_meta("own%d"%i) else m.get_surface_override_material(i))
		for i in m.mesh.get_surface_count():
			var was=m.get_meta("own%d"%i) if m.has_meta("own%d"%i) else (m.material_override if m.material_override else m.get_surface_override_material(i))
			m.set_meta("own%d"%i,was)
			if not was is ShaderMaterial: continue
			var tank:bool=was.shader.resource_path.ends_with("own_tank.gdshader")
			var file=v.get("shader" if tank else "track","")
			var made=was.duplicate()
			var code:String=FileAccess.get_file_as_string(file) if file else was.shader.code
			for q in v.get("swap" if tank else "swap_track",[]):
				if not q[0] in code: print("BAD swap ",v.name,": ",q[0])
				code=code.replace(q[0],q[1])
			if v.name.begins_with("id") and not tank: code=code.replace("void fragment(){","void fragment(){\n\tif(true){ALBEDO=vec3(0.);EMISSION=vec3(%s);SPECULAR=0.;}else{"%("1.,0.,0." if v.name.begins_with("id3") else "0.")).replace("SPECULAR=.35;","SPECULAR=.35;}")
			if code!=was.shader.code:
				if not sheets.has(code):
					sheets[code]=Shader.new()
					sheets[code].code=code
				made.shader=sheets[code]
			if tank:
				made.set_shader_parameter("team",(Color(v.colours[side]) if v.colours[side] is String else Color(v.colours[side][0],v.colours[side][1],v.colours[side][2])) if v.has("colours") else own_sides()[side])
				made.set_shader_parameter("night_green",own_night(side))
				var edges=own_edges(side)
				for k in edges.size(): made.set_shader_parameter(["bare_gain","edge"][k],edges[k])
				var dial=v.get("dial",{}).get(side,[])            # the sliders of rts/pult for this side: tint (share of a circle), richness, lightness (-1..1: a share of the way to the edge), numbers of the shader
				if not dial.is_empty():
					var c:Color=own_sides()[side]
					var to=func(x,d,lo,hi): return x+(hi-x)*d if d>0. else x+(x-lo)*d
					made.set_shader_parameter("team",Color.from_ok_hsl(fposmod(c.ok_hsl_h+dial[0],1.),to.call(c.ok_hsl_s,dial[1],.25,1.),to.call(c.ok_hsl_l,dial[2],c.ok_hsl_l*.58,c.ok_hsl_l+(1.-c.ok_hsl_l)*.38)))
					for k in dial[3]: made.set_shader_parameter(k,dial[3][k])
				if v.name.begins_with("idc") and u.body.turret.is_ancestor_of(m): made.set_shader_parameter("team",Color.BLACK)      # the measure is of the hull
				if v.has("sheet") and u.body.meshes.find(m)>=0 and not u.body.turret.is_ancestor_of(m):
					made.set_shader_parameter("paint",picture(v.sheet+"/own_varyag2_m0.png"))
					if FileAccess.file_exists(v.sheet+"/own_varyag2_m0_n.png"): made.set_shader_parameter("relief",picture(v.sheet+"/own_varyag2_m0_n.png",v.get("straight",false)))
				for k in v.get("params",{}):
					var q=v.params[k]
					if q is Array: q=Vector3(q[0],q[1],q[2]) if q.size()==3 else Vector4(q[0],q[1],q[2],q[3])
					if k=="ring" and (n_turret_off or u.body.turret.is_ancestor_of(m)): q=Vector4.ZERO
					made.set_shader_parameter(k,q)
				if v.has("pair") and not u.body.turret.is_ancestor_of(m):
					made.set_shader_parameter("paint",picture(v.pair+"/own_varyag2_m0.png"))
					made.set_shader_parameter("relief",picture(v.pair+"/own_varyag2_m0_n.png"))
					made.set_shader_parameter("moves",moves_of(v.pair+"/own_varyag2_m0.json"))
			if m.material_override: m.material_override=made
			else: m.set_surface_override_material(i,made)

func put_tank(u,p:Vector2,yaw:float):
	u.body.visible=true
	u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	u.body.rotation=Vector3(0,deg_to_rad(yaw),0)
	u.m.p=p

func shoot(file:String):
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file+".png")
	camera_of(file)

# Beside every picture where the camera and the hulls stood: the lightness of each material is measured by it (blender/own/hull_tone.py, brief 283).
func camera_of(file:String):
	var c:Camera3D=root.get_camera_3d()
	var row=func(v): return [v.x,v.y,v.z]
	var rows=func(t:Transform3D): return [row.call(t.basis.x),row.call(t.basis.y),row.call(t.basis.z),row.call(t.origin)]
	var u=null
	for m in machines: if m.body.visible: u=m
	if c==null or u==null: return
	var hull=u.body.meshes.filter(func(m): return not u.body.turret.is_ancestor_of(m))
	FileAccess.open(folder+file+".json",FileAccess.WRITE).store_string(JSON.stringify({size=c.size,projection=c.projection,fov=c.fov,eye=rows.call(c.global_transform),body=rows.call(hull[0].global_transform)}))

# "tight":m keeps only so much before and behind the machine in the shadow map (nearer than the game ever comes its points are seen: 48 m of depth
# lie in 4096 points); "filter": 0..5, the quality of the soft edge; both left out: as in the match.
var tight=0.
func look(p:Vector2,size:float,pitch:=-35.,up:=.4):
	world.view(Vector3(p.x,world.map.height_at(p)+up,p.y),size,pitch,world.YAW)
	if tight>0.:
		var d=maxf(26.,size*1.25)
		var deep=size*.5/tan(deg_to_rad(-pitch))+tight
		world.cam.near=maxf(.5,d-deep)
		world.cam.far=d+deep
		world.sun.directional_shadow_max_distance=world.cam.far

# Only to look at, the light of the match stays as it is: "light":{"sun":[pitch,yaw,energy,[r,g,b]],"soft":degrees,"air":[energy,[r,g,b]],"weak":[[pitch,yaw,energy,[r,g,b]],..],
# "corner":[intensity,share in the sun]}; what is left out stays as in the match.
var plain=[]
var weak=[]
func rig(q:Dictionary,e:Environment):
	var sun:DirectionalLight3D=world.sun
	if plain.is_empty(): plain=[sun.rotation_degrees,sun.light_energy,sun.light_color,sun.light_angular_distance,e.ambient_light_energy,e.ambient_light_color,e.ssao_intensity,e.ssao_light_affect]
	for l in weak: l.free()
	weak=[]
	var u=q.get("sun",[plain[0].x,plain[0].y,plain[1],[plain[2].r,plain[2].g,plain[2].b]])
	var a=q.get("air",[plain[4],[plain[5].r,plain[5].g,plain[5].b]])
	var c=q.get("corner",[plain[6],plain[7]])
	sun.rotation_degrees=Vector3(u[0],u[1],0)
	sun.light_energy=u[2]
	sun.light_color=Color(u[3][0],u[3][1],u[3][2])
	sun.light_angular_distance=q.get("soft",plain[3])
	e.ambient_light_energy=a[0]
	e.ambient_light_color=Color(a[1][0],a[1][1],a[1][2])
	e.ssao_intensity=c[0]
	e.ssao_light_affect=c[1]
	for w in q.get("weak",[]):
		var l=DirectionalLight3D.new()
		l.rotation_degrees=Vector3(w[0],w[1],0)
		l.light_energy=w[2]
		l.light_color=Color(w[3][0],w[3][1],w[3][2])
		world.add_child(l)
		weak.append(l)

# Another gun with its own sheets on the turret: "gun":{"scene":imported .scn,"sheet":folder,"id":"own_shkval_m0","parts":json}
var guns={}
func arm(u,v:Dictionary):
	var q=v.get("gun",{})
	for m in u.body.meshes:
		if not u.body.turret.is_ancestor_of(m): continue
		if not m.has_meta("mesh"): m.set_meta("mesh",m.mesh)
		if q.is_empty():
			m.mesh=m.get_meta("mesh")
			continue
		if not guns.has(q.scene): guns[q.scene]=load(q.scene).instantiate().find_children("*","MeshInstance3D",true,false)[0] if load(q.scene).instantiate().get_class()!="MeshInstance3D" else load(q.scene).instantiate()
		m.mesh=guns[q.scene].mesh
		var mat=m.material_override
		mat.set_shader_parameter("paint",picture(q.sheet+"/"+q.id+".png"))
		mat.set_shader_parameter("relief",picture(q.sheet+"/"+q.id+"_n.png"))
		mat.set_shader_parameter("moves",moves_of(q.parts))
		mat.set_shader_parameter("clean",.75)

func one_view(v:Dictionary,q:PackedStringArray):
	var keys=q.slice(6)
	var u=machines[0]
	for k in keys: if k.begins_with("lv="):
		if not has_meta("lv"+k.substr(3)):
			set_meta("lv"+k.substr(3),sim.spawn_tank(0,kit_(k[3]+","+k[4]),grass_+across*12.,ahead))
			machines.append(get_meta("lv"+k.substr(3)))
		u=get_meta("lv"+k.substr(3))
	var side=v.get("side","green")
	for c in SIDES: if c in keys: side=c
	var p=road_ if "road" in keys else grass_
	sim.eye_at=p
	dress(u,v,side)
	put_tank(u,p,world.YAW+float(q[2]))
	var hull=u.body.meshes.filter(func(m): return not u.body.turret.is_ancestor_of(m))
	for m in hull: m.visible=not "lone" in keys
	if "far" in keys: for m in u.body.meshes: m.lod_bias=.02
	u.body.turret.rotation.x=deg_to_rad(16.) if "tilt" in keys else deg_to_rad(-2.5) if "dip" in keys else 0.
	for k in keys:
		if k.begins_with("tilt="): u.body.turret.rotation.x=deg_to_rad(float(k.trim_prefix("tilt=")))
		if k.begins_with("turret="): u.body.turret.rotation.y=deg_to_rad(float(k.trim_prefix("turret=")))
		if k.begins_with("way="):
			for m in hull: m.set_instance_shader_parameter("belt_phase",Vector2.ONE*float(k.trim_prefix("way=")))
	u.body.gun_life=Vector4(0.,u.body.RECOIL.get(GUN,0.) if "recoil" in keys else 0.,0.,0.)
	if "burnt" in keys:                              # the look it has once destroyed (destroy.gd)
		var wreck=load("res://destroy.gd").new()
		for m in u.body.meshes: m.material_override=wreck.burnt(m)
		wreck.free()
	u.body.show_life()
	if "night" in keys:
		sim.day.mode="night"
		sim.daylight=sim.day.daylight()
		s.sky.paint(true)
	if "bare" in keys: u.body.turret.visible=false
	var at=p
	for k in keys: if k.begins_with("aim="):
		var a=u.body.global_transform.basis*Vector3(-float(k.trim_prefix("aim=").get_slice(",",0)),0.,-float(k.get_slice(",",1)))
		at+=Vector2(a.x,a.z)
	look(at,float(q[4]),float(q[3]),float(q[5]))
	await shoot(v.name+"_"+q[1])
	u.body.turret.visible=true
	for m in hull: m.visible=true
	for m in u.body.meshes:
		m.lod_bias=1.
		if not u.body.turret.is_ancestor_of(m): m.set_instance_shader_parameter("belt_phase",Vector2.ZERO)
	u.body.turret.rotation.y=0.
	u.body.turret.rotation.x=0.
	u.body.gun_life=Vector4.ZERO
	u.body.show_life()
	if "night" in keys:
		sim.day.mode="day"
		sim.daylight=1.
		s.sky.paint(true)

func variant(v:Dictionary):
	print("SHOT ",v.name)
	var e:Environment=world.cam.environment
	e.ssao_enabled=v.get("ssao",true)
	e.glow_enabled=not v.name.begins_with("id")
	rig(v.get("light",{}),e)
	tight=v.get("tight",0.)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(v.get("filter",RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)))
	for n in v.get("views",["draw","all"]):
		for u in machines: u.body.visible=false
		sim.eye_at=grass_
		if n.begins_with("cam:"):
			await one_view(v,n.split(":"))
			continue
		match n:
			"draw","back":
				var u=machines[0]
				n_turret_off=true
				dress(u,v,v.get("side","green"))
				put_tank(u,grass_,world.YAW-(128. if n=="draw" else 45.))
				u.body.turret.visible=false
				look(grass_,2.7,-30. if n=="draw" else -35.)
				await shoot(v.name+"_"+n)
				u.body.turret.visible=true
				n_turret_off=false
			"turn8":                                   # the hull alone, eight turns: does a slope keep its place beside the roof
				n_turret_off=true
				for i in 8:
					dress(machines[i],v,v.get("side","green"))
					put_tank(machines[i],grass_+across*((i%4)-1.5)*3.7+ahead*((i/4)-.5)*4.4,world.YAW+45.*i)
					machines[i].body.turret.visible=false
				look(grass_,8.)
				await shoot(v.name+"_turn8")
				for i in 8: machines[i].body.turret.visible=true
				n_turret_off=false
			"ladder":                                  # near, one camera for all steps (D:/Temp/rts/197/ladder.json), and the same machine from the usual height
				var u=machines[0]
				dress(u,v,v.get("side","green"))
				arm(u,v)
				put_tank(u,grass_,world.YAW-128.)
				look(grass_,2.75,-35.,.52)
				await shoot(v.name+"_ladder")
				look(grass_,34.)
				await shoot(v.name+"_far")
				put_tank(u,road_,world.YAW-128.)
				sim.eye_at=road_
				look(road_,34.)
				await shoot(v.name+"_farroad")
			"levels":                                  # the first models with this shader: Varyag and Fugas M1..M3
				if not has_meta("lv"):
					var q=[]
					for t in [0,1,2,3]: q.append(sim.spawn_tank(0,["viking","thunder",t,t],grass_+across*(t-1.5)*5.,ahead))
					set_meta("lv",q)
				var q=get_meta("lv")
				for i in 4:
					dress(q[i],v,v.get("side","green"))
					put_tank(q[i],grass_+across*(i-1.5)*4.6,world.YAW-128.)
				look(grass_,11.5)
				await shoot(v.name+"_levels")
				for u in q: u.body.visible=false
			"mid":                                     # the nearest the player can come (rts/rules.json, min_size 14)
				var u=machines[0]
				dress(u,v,v.get("side","green"))
				arm(u,v)
				put_tank(u,grass_,world.YAW-128.)
				look(grass_,14.)
				await shoot(v.name+"_mid")
			"house":                                   # beside the houses of its own side
				var u=machines[0]
				dress(u,v,v.get("side","green"))
				arm(u,v)
				var p=town+across*3.4+ahead*10.4
				put_tank(u,p,world.YAW-128.)
				sim.eye_at=town
				look(town+across*2.+ahead*5.,20.)
				await shoot(v.name+"_house")
			"town":                                    # houses and grass in this light
				look(town,30.)
				sim.eye_at=town
				await shoot(v.name+"_town")
			"show":                                    # the whole machine as on the clay the owner liked
				var u=machines[0]
				dress(u,v,v.get("side","green"))
				put_tank(u,grass_,world.YAW-128.)
				look(grass_,3.3,-35.,.55)
				await shoot(v.name+"_show")
			"speed":
				var where=RandomNumberGenerator.new()
				while machines.size()<100:          # wherever there is room; they are put in their places below
					var more=sim.spawn_tank(0,["viking","thunder",0,0],Vector2(where.randf_range(-70,70),where.randf_range(-70,70)),ahead)
					if more: machines.append(more)
				for i in 100:
					dress(machines[i],v,SIDES[i%4])
					put_tank(machines[i],grass_+across*((i%10)-4.5)*4.+ahead*((i/10)-4.5)*4.,world.YAW-128.+90.*(i%4))
				look(grass_,34.)
				RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
				for i in 30: await process_frame
				var card=[]
				for i in 240:
					await process_frame
					card.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				card.sort()
				print("T speed ",v.name," card ms: middle ",snappedf(card[120],.001)," from ",snappedf(card[24],.001)," to ",snappedf(card[216],.001))
				await shoot(v.name+"_speed")
			"all":
				for i in 16:
					dress(machines[i],v,SIDES[i/4])
					arm(machines[i],v)
					put_tank(machines[i],grass_+across*((i%4)-1.5)*5.+ahead*((i/4)-1.5)*4.6,world.YAW-128.+90.*(i%4))
				look(grass_,13.)
				await shoot(v.name+"_all")
			"usual","night","close":
				for i in 8:
					var road=i>=4
					dress(machines[i],v,SIDES[i%4])
					arm(machines[i],v)
					put_tank(machines[i],(road_ if road else grass_)+across*((i%4)-1.5)*4.8,world.YAW-60.)
				for t in [["grass",grass_],["road",road_]]:
					sim.eye_at=t[1]
					if n=="night":
						sim.day.mode="night"
						sim.daylight=sim.day.daylight()
						s.sky.paint(true)
					look(t[1],34. if n=="usual" else 13.)
					await shoot("%s_%s_%s"%[v.name,n,t[0]])
				if n=="night":
					sim.day.mode="day"
					sim.daylight=1.
					s.sky.paint(true)
