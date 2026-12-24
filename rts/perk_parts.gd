extends RefCounted
# How a tank shows its perks: a drawing on its own armour, the outline stays. The one door for the rules:
#   Perks.on(tank, "railgun_quick")    paints it on, the other half of the pair comes off. false: not for this gun or hull
#   Perks.off(tank, "railgun_quick")   takes it off;  Perks.clear(tank)  all of them
#   Perks.of(tank)                     names of what it wears
# Any tank at any time, also one on the field. A tank that is set up anew (another M, another side) keeps them: Tank.setup calls
# dress(). The drawings are made by tools/skins/paint.py and lie in assets/skins, one per perk and model; they cost no draw.
const PAIRS={"railgun":["railgun_quick","railgun_whole"],"smoky":["smoky_crit","smoky_reload"],"isida":["isida_revive","isida_vampire"],
	"viking":["viking_ram","viking_close"],"titan":["titan_cover","titan_return"],"wasp":["wasp_steady","wasp_eye"]}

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
static var book={}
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
	for i in kept.size(): n.set_surface_override_material(i,kept[i])
	if gun: n.material_override=paint
	else: n.set_surface_override_material(0,paint)      # the tracks are the second surface

# The mesh of the model with the small things in its first surface: one for all such tanks.
static func form(src:Mesh,file:String)->Mesh:
	if forms.has(file): return forms[file]
	if not book: book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/skins/relief.json"))
	var add=book[file]
	var out=ArrayMesh.new()
	for s in src.get_surface_count():
		var a=src.surface_get_arrays(s)
		if s==0:
			var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
			var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
			var t:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			var first=v.size()
			# UV2.x: does this face carry any of the drawing
			var on_={}
			for q in add.on: on_[Vector2i(q[0],q[1])]=true
			var w:=PackedVector2Array()
			for q in u: w.append(Vector2(float(near_(on_,Vector2i((q*4096.).round()))),0))
			for p in add.v: v.append(Vector3(p[0],p[1],p[2]))
			for p in add.n: n.append(Vector3(p[0],p[1],p[2]))
			for p in add.uv:
				u.append(Vector2(p[0],p[1]))
				w.append(Vector2.RIGHT)
			for i in add.i: t.append(first+int(i))
			a=[]
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX]=v
			a[Mesh.ARRAY_NORMAL]=n
			a[Mesh.ARRAY_TEX_UV]=u
			a[Mesh.ARRAY_TEX_UV2]=w
			a[Mesh.ARRAY_INDEX]=t
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		out.surface_set_material(s,src.surface_get_material(s))
	# the small things are too low to throw a shadow worth its price
	out.shadow_mesh=src.shadow_mesh if src is ArrayMesh and src.shadow_mesh else src
	forms[file]=out
	return out
# The import may shift a corner by a hair.
static func near_(on_:Dictionary,k:Vector2i)->bool:
	for x in [0,-1,1]: for y in [0,-1,1]: if on_.has(k+Vector2i(x,y)): return true
	return false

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
		for q in [["viking","railgun",0],["viking","railgun",3],["titan","smoky",0],["titan","smoky",3],["wasp","isida",0]]:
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
