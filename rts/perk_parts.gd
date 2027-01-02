extends RefCounted
# How a tank shows its perks: a drawing on its own armour, the outline stays. The one door for the rules:
#   Perks.on(tank, "railgun_quick")    paints it on, the other half of the pair comes off. false: not for this gun or hull
#   Perks.off(tank, "railgun_quick")   takes it off;  Perks.clear(tank)  all of them
#   Perks.of(tank)                     names of what it wears
# Any tank at any time, also one on the field. A tank that is set up anew (another M, another side) keeps them: Tank.setup calls
# dress(). The drawings are made by tools/skins/paint.py and lie in assets/skins, one per perk and model; they cost no draw.
const PAIRS={"railgun":["railgun_quick","railgun_whole"],"smoky":["smoky_crit","smoky_reload"],"isida":["isida_revive","isida_vampire"],
	"viking":["viking_ram","viking_close"],"titan":["titan_cover","titan_return"],"wasp":["wasp_steady","wasp_eye"],
	"freeze":["freeze_brittle","freeze_deep"],"shotgun":["shotgun_last","shotgun_clip"],"vulcan":["vulcan_fury","vulcan_cool"],
	"hornet":["hornet_dodge","hornet_rover"],"hunter":["hunter_aim","hunter_agile"],"mammoth":["mammoth_march","mammoth_coffin"],
	"flamethrower":["flamethrower_soot","flamethrower_scorch"],"dictator":["dictator_tower","dictator_shield"],"thunder":["thunder_wide","thunder_narrow"],
	"twins":["twins_spin","twins_ball"],"ricochet":["ricochet_next","ricochet_straight"]}

static func all()->Array:
	var out=[]
	for k in PAIRS: out.append_array(PAIRS[k])
	return out
static func owner(id:String)->String: return id.get_slice("_",0)
static func rival(id:String)->String:
	var pair=PAIRS[owner(id)]
	return pair[1] if pair[0]==id else pair[0]
static func fits(tank:Tank,id:String)->bool: return id in all() and owner(id) in [tank.hull_type,tank.turret_type]
static func of(tank:Tank)->Array: return tank.get_meta("perks",[])

static func on(tank:Tank,id:String)->bool:
	if not fits(tank,id): return false
	var list=of(tank).duplicate()
	if id in list: return true
	if rival(id) in list:
		list.erase(rival(id))
		strip(tank,rival(id))
	list.append(id)
	tank.set_meta("perks",list)
	put(tank,id)
	return true

static func off(tank:Tank,id:String):
	var list=of(tank).duplicate()
	if not id in list: return
	list.erase(id)
	if list.is_empty(): tank.remove_meta("perks")
	else: tank.set_meta("perks",list)
	strip(tank,id)
static func clear(tank:Tank): for id in of(tank).duplicate(): off(tank,id)

# After the model of the tank has been made anew.
static func dress(tank:Tank):
	for id in of(tank): if fits(tank,id): put(tank,id)

static func seat_of(tank:Tank,id:String)->Node3D: return tank.turret if owner(id)==tank.turret_type else tank.visual

# The machine that wears it: the mesh of the gun or of the hull. No node is added to the tank: its own paint changes, and its own mesh
# gets a few small things that lie on the armour inside the outline (tools/skins/relief.py).
static func node(tank:Tank,id:String)->MeshInstance3D:
	var seat=seat_of(tank,id)
	for m in tank.meshes: if seat.is_ancestor_of(m) and (seat==tank.turret or not tank.turret.is_ancestor_of(m)): return m
	return null

static var skins={}
static var forms={}

static func put(tank:Tank,id:String):
	var n=node(tank,id)
	var gun=seat_of(tank,id)==tank.turret
	if (tank.turret_file if gun else tank.hull_file).begins_with("own_"): return      # our own models get their perks later, by the word of the owner
	if not n.has_meta("bare"): n.set_meta("bare",[n.material_override if gun else n.get_surface_override_material(0),n.mesh])
	var plain:ShaderMaterial=n.get_meta("bare")[0]
	var file=id+"__"+(tank.turret_file if gun else tank.hull_file)
	var key=[plain,file]
	if not skins.has(key):
		var m=ShaderMaterial.new()
		m.shader=preload("res://vfx/skin.gdshader")
		for k in ["paint","team","gun"]: m.set_shader_parameter(k,plain.get_shader_parameter(k))
		m.set_shader_parameter("skin",load("res://assets/skins/"+file+".png"))
		m.set_shader_parameter("trait",load("res://assets/skins/"+file+"_k.png"))
		skins[key]=m
	coat(n,gun,skins[key],form(n.get_meta("bare")[1],file))

static func strip(tank:Tank,id:String):
	var n=node(tank,id)
	if n==null or not n.has_meta("bare"): return
	var bare=n.get_meta("bare")
	coat(n,seat_of(tank,id)==tank.turret,bare[0],bare[1])
	n.remove_meta("bare")

static func coat(n:MeshInstance3D,gun:bool,paint:Material,mesh:Mesh):
	var kept=[]
	for i in n.mesh.get_surface_count(): kept.append(n.get_surface_override_material(i))
	n.mesh=mesh
	for i in mini(kept.size(),mesh.get_surface_count()): n.set_surface_override_material(i,kept[i])
	if gun: n.material_override=paint
	else: n.set_surface_override_material(0,paint)      # the tracks are the second surface

# The body of a painted tank (tools/skins/mesh.py): one for all such tanks. Its first surface is everything that wears the paint,
# cut so that the drawing is looked for only where there is one; the tracks of a hull stay as they were.
static func form(src:Mesh,file:String)->Mesh:
	if forms.has(file): return forms[file]
	var q=JSON.parse_string(FileAccess.get_file_as_string("res://assets/skins/"+file+".json"))
	var raw=func(k:String)->PackedByteArray: return Marshalls.base64_to_raw(q[k])
	var a=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=raw.call("v").to_vector3_array()
	a[Mesh.ARRAY_NORMAL]=raw.call("n").to_vector3_array()
	a[Mesh.ARRAY_TEX_UV]=raw.call("uv").to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2]=raw.call("on").to_vector2_array()
	a[Mesh.ARRAY_INDEX]=raw.call("i").to_int32_array()
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	out.surface_set_material(0,src.surface_get_material(0))
	for s in range(1,src.get_surface_count()):
		var m=src.surface_get_material(s)
		if m==null or m.resource_name!="tracks": continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,src.surface_get_arrays(s))
		out.surface_set_material(out.get_surface_count()-1,m)
	# no shadow_mesh of the bare tank here: the card lays the depth of the picture with it too, and then nothing of this body is drawn
	forms[file]=out
	return out

# ---------- in a match ----------
# Whatever the laboratory has studied shows on the tanks by itself: on the field at once, and on a new one from the hall of its factory.
static var ear=[]              # [ground, what listens on it]: the ground outlives the match, so the match lets go of it (session.gd, finish)
static func listen(sim):
	deaf()
	var perks=sim.works.tech.perks
	perks.dressed.connect(func(u,gun_half,hull_half): wear(u.body,gun_half,hull_half))
	ear=[sim.stage,func(n): if n is Tank and is_instance_valid(sim): in_hall.call_deferred(sim,n)]
	ear[0].child_entered_tree.connect(ear[1])
	for team in sim.sides.size(): for u in sim.units_of(team): if u.c: wear(u.body,u.c.gun_half,u.c.hull_half)

static func deaf():
	if ear and is_instance_valid(ear[0]) and ear[0].child_entered_tree.is_connected(ear[1]): ear[0].child_entered_tree.disconnect(ear[1])
	ear=[]

# Behind the curtain of the loading (world.gd, warm): every drawing on every model once, so that no first time falls into a fight.
# The files come on other threads, `files` names them; what is made of them stays in `skins` and `forms`. Returns the tanks to be shown.
static func files()->Array:
	return Array(DirAccess.get_files_at("res://assets/skins")).filter(func(f): return f.ends_with(".png.import")).map(func(f): return "res://assets/skins/"+f.trim_suffix(".import"))
static func warm(world,side:String)->Array:
	var cast=[]
	for half in 2:
		for q in [["viking","railgun",0],["viking","railgun",3],["titan","smoky",0],["titan","smoky",3],["wasp","isida",0],["hornet","freeze",0],["hunter","shotgun",0],["mammoth","vulcan",0],
				["dictator","flamethrower",0],["dictator","flamethrower",3],["dictator","twins",0],["dictator","twins",2],["dictator","twins",3],["dictator","thunder",0],["dictator","ricochet",0]]:
			var t=Tank.new()
			world.add_child(t)
			t.setup(q[0],q[1],side,q[2],q[2])
			on(t,PAIRS[q[0]][half])
			on(t,PAIRS[q[1]][half])
			cast.append(t)
	return cast

# "": no half studied, the paint comes off.
static func wear(tank:Tank,gun_half:String,hull_half:String):
	for q in [[tank.turret_type,gun_half],[tank.hull_type,hull_half]]:
		if q[1]!="": on(tank,q[1])
		elif PAIRS.has(q[0]): for id in PAIRS[q[0]]: off(tank,id)

static func in_hall(sim,tank):
	if not is_instance_valid(sim) or not is_instance_valid(tank) or tank.is_queued_for_deletion(): return
	var perks=sim.works.tech.perks
	for team in sim.sides.size(): for u in sim.units_of(team):
		if u.building() and u.job and u.job.get("tank")==tank: wear(tank,perks.half(team,tank.turret_type),perks.half(team,tank.hull_type))
