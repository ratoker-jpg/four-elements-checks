class_name Tank
extends Node3D
# Hull + turret assembly.
#   socket    = "TurretSocket" node inside the hull GLB (built from the donor hull manifests)
#   pivot     = turret GLB origin (turret_pivot_manifest anchor is already subtracted from vertices)
#   shot from = "MuzzleSocket" node inside the turret GLB

const HULLS := ["wasp", "hornet", "hunter", "viking", "dictator", "titan", "mammoth"]
const TURRETS := ["smoky", "railgun", "flamethrower", "freeze", "thunder", "isida", "twins", "ricochet", "shotgun", "vulcan"]
const COLORS := {
	"cyan": Color(0.25, 0.85, 1.0), "yellow": Color(1.0, 0.85, 0.2),
	"green": Color(0.24, 0.84, 0.26), "purple": Color(0.62, 0.25, 0.97),
}

static var debug_muzzle := false
# Our own models (blender/own) in place of those of the reference game, where a level is ready. Who decides: Edition.own_tanks().
const Edition=preload("res://rts/ui/build.gd")
static var own_models := Edition.own_tanks()
const NEWER := {"varyag": "varyag2"}      # the cast hull of 25.12 (brief 142) goes before the first one, level by level
const OWN := {"wasp": "reyder", "hornet": "korsar", "hunter": "strazh", "viking": "varyag", "dictator": "kreyser", "titan": "citadel", "mammoth": "monolit",
	"smoky": "gvozd", "railgun": "relsa", "thunder": "fugas", "firebird": "plamya", "freeze": "stuzha", "isida": "tesla", "twins": "bliznetsy", "ricochet": "rikoshet", "shotgun": "kartech", "vulcan": "shkval"}
static var _debug_mat: StandardMaterial3D
var lean: Node3D
var lean_rate := 0.0
var lean_kept := 0.0   # the nod of the hull while the match is reckoned without it (rts/glide.gd)
var dust_credit := 0.0
var track_distance := 0.0
var hit_handler := Callable()
var vfx_weapon: String
var tracer_wait := 0.0
var hit_radius := 1.3
var debug_nodes: Array[MeshInstance3D] = []
var max_hp := 100.0
var hp := 100.0
var weapon_range := 12.0
var damage := 13.0
var alive := true
var respawn_left := 0.0
static var rules:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://guns.json"))
var stats:Dictionary={}
# Numbers of single guns laid over guns.json for a match (rules.json, "t1_guns"): {gun: {"damage"|"reload"|
# "penetration"|"charge"|"turret": factor}}; reload is the charge as well, "charge" lays one more on the charge alone,
# "turret" is the speed of the turret and how fast it gets there. An empty book gives guns.json back.
# "damage" may be a list, one factor a modification (M0..M3). "houses": the damage of such a gun is raised against tanks
# only, and a building or a worker gets this factor of what guns.json says (house_share).
static var tuned:Dictionary={}
static var pristine:Dictionary
# Hulls a rail shot keeps the tuned penetration through (rules.json, "t1_guns", "through"); through any other hull it
# loses what guns.json says. An empty list: no hull keeps it, as before the boost.
static var through:Array=[]
# A rail shot going through a line (rules.json, "t1_guns", "pierce"): the share of the shot each enemy on the line takes,
# the first one first, each after its own falloff by distance; past the end of the list nobody is struck. Empty: the old
# rule, each hull passed takes penetration_pct of what reached it ("penetration" and "through" above). One list for every
# modification, or a list of such lists, M0..M3.
static var pierce:Array=[]
# The Rail by distance (rules.json, "t1_guns", "range"; brief 438): "edge" is the share of the shot at the end of its
# range (guns.json says .5), "near_m" and "near" the share against whoever stands closer than that. Empty: as guns.json.
static var rail_range:Dictionary={}
func line_shares()->Array: return pierce[turret_mod] if not pierce.is_empty() and pierce[0] is Array else pierce
static func factor_at(v,level:int)->float: return float(v[level]) if v is Array else float(v)
# What of its damage to a tank this gun gives a building or a worker: 1 unless t1_guns says "houses" for it.
func house_share()->float:
	var q:Dictionary=tuned.get(turret_type,{})
	if not q.has("houses"): return 1.
	return float(q.houses)/factor_at(q.get("damage",1.),turret_mod)
# The share of its damage this gun's shot keeps after passing through `passed`, percent.
func penetration(passed:Tank)->float:
	if pristine.is_empty() or passed.hull_type in through: return stats.penetration_pct
	return pristine[turret_type].levels[turret_mod].penetration_pct
static func tune(book:Dictionary):
	if book==tuned: return
	if pristine.is_empty(): pristine=rules.types
	tuned=book.duplicate(true)
	load("res://rts/perks.gd").tables.clear()      # the numbers of a gun kept for the halves are of the old book
	rules.types=pristine if book.is_empty() else pristine.duplicate(true)
	for type in book: for level in rules.types[type].levels.size():
		var a:Dictionary=rules.types[type].levels[level]
		for key in ["damage_min","damage_max","damage_per_shot","damage_per_clip","damage_per_sec","crit_damage","damage_per_pellet","burn_damage_per_sec"]:
			if a.has(key): a[key]*=factor_at(book[type].get("damage",1.),level)
		for key in ["reload","charge"]: if a.has(key): a[key]*=float(book[type].get("reload",1.))
		if a.has("charge"): a.charge*=float(book[type].get("charge",1.))
		if a.has("penetration_pct"): a.penetration_pct=minf(100.,a.penetration_pct*float(book[type].get("penetration",1.)))
		for key in ["turret_turn_speed","turret_turn_accel"]: if a.has(key): a[key]*=float(book[type].get("turret",1.))
var heat:=0.
var burn_rate:=0.
var source_id:=0
var reserve:=1.
var empty_lock:=false
var shells:=0
var burst:=0.
var crit:=0.

func equip():
	var spec=rules.types[turret_type]
	stats=spec.levels[turret_mod]
	var ref=spec.levels[3]
	weapon_range=rules.scale*ref.get("range_min_damage",ref.get("range",0.))+spec.adjust
	damage=stats.get("damage_per_sec",stats.get("damage_per_shot",0.))
	if stats.has("damage_min"): damage=(stats.damage_min+stats.damage_max)*.5
	gun=gun.duplicate()
	gun.turret_turn_speed=deg_to_rad(stats.turret_turn_speed)
	gun.turretTurnAcceleration=deg_to_rad(stats.turret_turn_accel)
	if stats.has("reload"): gun.reload=1000.*stats.reload
	match turret_type:
		"railgun":
			gun.chargingTimeMsec=stats.shot_delay*1000.
			gun.reload=stats.charge*1000.
		"shotgun":
			shells=int(stats.clip_size)
			gun.pellets=stats.pellets
		"ricochet":
			gun.energyCapacity=stats.energy_capacity
			gun.energyPerShot=stats.energy_per_shot
			gun.energyRechargeSpeed=stats.energy_recharge
			energy=stats.energy_capacity
		"vulcan":
			gun.spinup=stats.spinup
			gun.spindown=stats.spindown
			gun.slowdown=stats.turret_slowdown_pct/100.
		"smoky": crit=stats.crit_chance_pct

func temperature()->float: return heat
func mobility()->float: return lerpf(1.,rules.min_speed,maxf(0.,-heat))
func ammo()->float:
	match turret_type:
		"ricochet": return energy/stats.energy_capacity
		"shotgun": return shells/stats.clip_size if shells else clampf(1.-cooldown/stats.charge,0.,1.)
		"smoky","railgun","thunder": return clampf(1.-cooldown/(gun.reload*.001),0.,1.)
	return reserve

func time_to_ready()->float:
	if empty_lock: return maxf(0.,(rules.restart-reserve)*stats.reload)
	if turret_type=="ricochet": return maxf(cooldown,(stats.energy_per_shot-energy)/stats.energy_recharge)
	if turret_type=="vulcan": return (1.-spin)*stats.spinup
	return maxf(0.,maxf(cooldown,charge))

func can_fire()->bool: return alive and not down and time_to_ready()<=.0000001

func stream_time(held:bool,heal:bool,dt:float)->float:
	if held and not empty_lock and not down:
		var drain:float=stats.get("energy_drain",stats.get("energy_drain_heal" if heal else "energy_drain_attack"))/stats.energy_capacity
		var active=minf(dt,reserve/drain)
		reserve=maxf(0.,reserve-active*drain)
		empty_lock=reserve<=.0000001
		return active
	reserve=minf(1.,reserve+dt/stats.reload)
	if reserve>=rules.restart: empty_lock=false
	return 0.

func falloff(d:float)->float:
	if d>weapon_range: return 0.
	if turret_type=="railgun":
		var far:=lerpf(1.,float(rail_range.get("edge",rules.rail_edge)),clampf(inverse_lerp(rules.rail_full,weapon_range,d),0.,1.))
		return far*float(rail_range.get("near",1.)) if d<float(rail_range.get("near_m",0.)) else far
	if not stats.has("range_min_damage"): return 1.
	var full:float=weapon_range*stats.range_max_damage/stats.range_min_damage
	return lerpf(1.,stats.weak_damage_pct/100.,clampf(inverse_lerp(full,weapon_range,d),0.,1.))

var target: Tank = null
var retarget_left := 0.0
var goal_left := 0.0
var heal_left := 0.0
var heal_target: Tank = null
var _muzzle_anchor: Node3D = null
var _status_anchor: Node3D = null
var hull_height := 1.0  # top of the hull above the ground, metres

static var _scenes := {}
static var _materials := {}
var hull_type := "hunter"
var turret_type := "smoky"
var hull_mod := 0
var turret_mod := 0
var hull_file := ""
var turret_file := ""
var faction_color := "cyan"

var visual: Node3D
var turret: Node3D
var muzzle: Node3D
var muzzle_local := Vector3.ZERO  # barrel end, in turret model units: where the rules of the fight reckon the shot from
var mouth := Vector3.ZERO         # the end of the barrel one sees: on an own gun the MuzzleSocket of its model, else the same
var slides := false               # the shot throws the barrel back in the picture (the part "barrel" of an own gun)
var meshes: Array[MeshInstance3D] = []

var muzzle_side := 1.0
# The rules of the fight reckon the line of fire from the turret point of the hull, written in physics.json (turret_points): the model of our
# own hull may stand its turret elsewhere, that is its look only (brief 305). From the turret one sees to that point, units of the model.
var rule_shift := Vector3.ZERO

func setup(p_hull: String, p_turret: String, p_color: String, level := 3, gun_level := 3) -> void:
	if Edition.friend():
		if not p_hull in Edition.HULLS: p_hull="wasp"
		if not p_turret in Edition.GUNS: p_turret="smoky"
		level=clampi(level,0,1)
		gun_level=clampi(gun_level,0,1)
	hull_type = p_hull
	turret_type = p_turret
	faction_color = p_color
	hull_mod = level
	turret_mod = gun_level
	var body_id := "hornet" if hull_type=="hornet_xt" else hull_type
	hull_file = body_id+"_0123"
	if body_id=="dictator": hull_file = "dictator_3" if level==3 else "dictator_012"
	var skin: String = cfg.visuals.get(turret_type,turret_type)
	turret_file = skin+"_0123"
	match skin:
		"railgun","firebird": turret_file = skin+("_3" if gun_level==3 else "_012")
		"smoky": turret_file = skin+("_23" if gun_level>=2 else "_01")
		"twins": turret_file = skin+("_01" if gun_level<2 else "_"+str(gun_level))
	if own_models:                                       # our models carry our own names
		var our_hull: String = OWN.get(body_id, body_id)
		if ResourceLoader.exists("res://assets/models/hulls/own_%s_m%d.glb" % [NEWER.get(our_hull, our_hull), level]) and ResourceLoader.exists("res://assets/textures/own/own_%s_m%d.png" % [NEWER.get(our_hull, our_hull), level]) and (OS.has_feature("template") or FileAccess.file_exists("res://assets/textures/own/own_%s_m%d.png" % [NEWER.get(our_hull, our_hull), level])): our_hull = NEWER.get(our_hull, our_hull)
		var our_gun: String = OWN.get(turret_type, OWN.get(skin, skin))      # the picture of vulcan is called vulcan_b
		if ResourceLoader.exists("res://assets/models/hulls/own_%s_m%d.glb" % [our_hull, level]): hull_file = "own_%s_m%d" % [our_hull, level]
		if ResourceLoader.exists("res://assets/models/turrets/own_%s_m%d.glb" % [our_gun, gun_level]) and ResourceLoader.exists("res://assets/textures/own/own_%s_m%d.png" % [our_gun, gun_level]) and (OS.has_feature("template") or FileAccess.file_exists("res://assets/textures/own/own_%s_m%d.png" % [our_gun, gun_level])): turret_file = "own_%s_m%d" % [our_gun, gun_level]
	_own = hull_file.begins_with("own_") or turret_file.begins_with("own_")
	visual = Node3D.new()
	visual.scale = Vector3.ONE * float(cfg.scale)
	lean = Node3D.new()
	add_child(lean)
	lean.add_child(visual)
	vfx_weapon = skin

	var hull := _instance("hulls", hull_file)
	visual.add_child(hull)
	var socket := hull.find_child("TurretSocket", true, false) as Node3D
	assert(socket != null, "TurretSocket missing: " + hull_type)

	turret = Node3D.new()
	turret.position = socket.position
	rule_shift = Vector3.ZERO
	if hull_file.begins_with("own_") and cfg.turret_points.has(body_id):
		var written: Array = cfg.turret_points[body_id]
		var point := Vector3(written[0], written[1], written[2])
		if not point.is_equal_approx(socket.position): rule_shift = point - socket.position
	visual.add_child(turret)
	var model := _instance("turrets", turret_file)
	turret.add_child(model)
	muzzle = model.find_child("MuzzleSocket", true, false) as Node3D
	assert(muzzle != null, "MuzzleSocket missing: " + turret_type)

	muzzle_local = muzzle.position
	if cfg.muzzles.has(skin):
		muzzle_local = Vector3(0,cfg.muzzles[skin][0],cfg.muzzles[skin][1])
	mouth = muzzle.position if turret_file.begins_with("own_") else muzzle_local
	slides = false                          # _own_paint() knows
	_configure()
	hull_height = height
	hit_radius = width
	_paint(hull, _own_paint(hull_file, "hulls") if hull_file.begins_with("own_") else _hull_material(body_id), body_id)
	_paint(model, _own_paint(turret_file, "turrets") if turret_file.begins_with("own_") else _coat(_material("turrets", skin, turret_mod),1.))
	lamps = _lamps.get(hull_file, PackedVector3Array())
	if has_meta("perks"): load("res://rts/perk_parts.gd").dress(self)      # what it wears stays on

static var _paints := {}
static var _lamps := {}           # own hulls that say where their head lamps are ("lamps" in own_*.json, model units): rts/night_lamps.gd
var lamps := PackedVector3Array()   # none: a lamp stands where the numbers of the old hull put it
# One sheet for all sides: its alpha says where the colour of the side goes, as on the harvester and the builder.
const Paint = preload("res://rts/paint.gd")
const SIDES := {"cyan": Color("00e1ef"), "green": Color("56e557"), "yellow": Color("ffbf16"), "purple": Color("bc63ff")}
# The paint of our own tanks: with the light of a match on it the plates have the colour of the drawings of the buildings (brief 197). SIDES
# stays for the interface, for the other machines and for the lights on the tank: bright, so that they are seen.
const GREEN_BUILDINGS := Color("698d15")
const GREEN_CLAY := Color("6da64f")            # as on docs/owner_marks/200_varyag_gvozd_clay_ok.jpg
const GREEN_DEEP := Color("176c46")            # deep emerald: his choice of the morning, 26.12.2026 (reports/197_choice2.jpg); the start of what he turned below
# The owner turned all four on the paint panel himself, 26.12.2026, 21:02..21:08 (docs/owner_pics/2026-12-26_*_paint.webp, brief 221); the numbers are
# those of the panel for the very places of his sliders. The shape of the paint (plates, joints, gleam) is one for all sides: the shader has it.
const OWN_GREEN := Color("0a3f27")
const OWN_SIDES := {"cyan": Color("6db8e1"), "green": OWN_GREEN, "yellow": Color("eaa53a"), "purple": Color("754b8d")}
# The bare edges: how many times lighter than the plate, how much white. He has the green ones a little quieter.
const OWN_EDGES := {"cyan": [1.6417, 0.4011], "green": [1.5476, 0.3422], "yellow": [1.6417, 0.4011], "purple": [1.6417, 0.4011]}
# At night only: how many times stronger the green of the paint is. The moon is blue, a deep green is black and blue under it (vfx/own_tank.gdshader).
# 1: nothing. The deep green of his choice needs none: from the usual height the four sides are told apart without it, and with 3.9 (made for 176c46) it comes to the grass (brief 221).
const OWN_NIGHT := {"green": 1.0}
# How light clean paint is on the sheets of the first models; on the later ones .75 (vfx/own_tank.gdshader).
const CLEAN := {"own_fugas": 1.08, "own_varyag_": 0.9}
# How the parts of an own model move, all of it by the video card (vfx/own_tank.gdshader): wheels and arms by the bumps under them,
# lids and loads by rough ground, the aerial by the push of the machine, the barrel by the shot. Numbers of the parts: own_*.json.
const MOVES := {"wheel": 1, "idler": 2, "arm": 3, "hood": 4, "engine": 5, "box": 6, "spade": 6, "links": 6, "aerial": 7, "barrel": 8, "hatch": 9, "lone": 10, "coil": 11, "fan": 12, "petal": 13, "roller": 14, "spin": 15, "pinion": 16, "belt": 17, "shell": 18, "disc": 19, "pulley": 20}
func _own_paint(id: String, kind: String) -> Material:
	var key := id+faction_color+Paint.mark(faction_color)
	if not _paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://vfx/own_tank.gdshader")
		paint.set_shader_parameter("paint", load("res://assets/textures/own/%s.png" % id))
		paint.set_shader_parameter("relief", load("res://assets/textures/own/%s_n.png" % id))
		paint.set_shader_parameter("team", Paint.team(faction_color, OWN_SIDES[faction_color]))
		paint.set_shader_parameter("flag", Paint.flag(faction_color, SIDES[faction_color]))
		paint.set_shader_parameter("night_green", OWN_NIGHT.get(faction_color, 1.0))
		paint.set_shader_parameter("bare_gain", OWN_EDGES[faction_color][0])
		paint.set_shader_parameter("edge", OWN_EDGES[faction_color][1])
		for first: String in CLEAN: if id.begins_with(first): paint.set_shader_parameter("clean", CLEAN[first])
		paint.set_shader_parameter("gun", 1.0 if kind == "turrets" else 0.0)
		if kind == "hulls": paint.set_shader_parameter("ring", Vector4(turret.position.x, turret.position.y, turret.position.z, 1.))
		if id.ends_with("_m3"): paint.set_shader_parameter("glow", 1.25)
		if id.ends_with("_m3"): paint.set_shader_parameter("narrow", 1.)
		var moves := PackedVector4Array()
		moves.resize(24)
		var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/%s/%s.json" % [kind, id]))
		var parts: Dictionary = about.parts
		var shut: Array = about.get("shut", [])          # parts that have their own hinge but stay closed for now
		if kind == "hulls" and about.has("lamps"): _lamps[id] = PackedVector3Array(about.lamps.map(func(q): return Vector3(q[0], q[1], q[2])))
		if about.has("lens"):          # the glass of its head lamps: a lens by day (rim: middle, radius, lean of the axis)
			paint.set_shader_parameter("lens", Vector4(about.lens[0], about.lens[1], about.lens[2], about.lens[3]))
			paint.set_shader_parameter("lens_lean", Vector2.from_angle(deg_to_rad(about.lens[4])))
		if about.has("crisp"): paint.set_shader_parameter("crisp", float(about.crisp))
		if about.has("ride"): paint.set_shader_parameter("ride", Vector2(about.ride[0], about.ride[1]))      # x of the wheel line, half a bogie
		if about.has("axis"): paint.set_shader_parameter("axis", Vector2(about.axis[0], about.axis[1]))      # an own gun on its own axle, blender/own/build3.py
		if about.has("charge"):          # its lights tell the charge of the shot, blender/own/guns3_relsa.py
			paint.set_shader_parameter("charge_line", Vector4(about.charge.line[0], about.charge.line[1], about.charge.line[2], about.charge.line[3]))
			paint.set_shader_parameter("charge_slit", Vector2(about.charge.slit[0], about.charge.slit[1]))
			paint.set_shader_parameter("charge_colour", Color(about.charge.colour))
		if about.has("belt"):
			var way: Dictionary = about.belt
			paint.set_shader_parameter("line", Vector4(way.x, way.y, way.r, way.step))
			paint.set_shader_parameter("line_long", way.length)
			paint.set_shader_parameter("line_from", way.start)
		for part: String in parts:
			var p: Dictionary = parts[part]
			var kind_of := part.rstrip("0123456789")
			var move: float = 0 if part in shut else MOVES.get(kind_of, 0)
			# a spoked wheel on an own track turns by its own radius: the way of the belt over it (vfx/own_life.gdshaderinc)
			if kind_of in ["disc", "pulley"] and about.has("track"):
				var radius := maxf(p.high[1]-p.low[1], p.high[2]-p.low[2])*.5
				move += roundi(64.0*float(about.track.pitch)/(radius*PI*.2))*.001
			moves[int(p.number)] = Vector4(move, p.pivot[0], p.pivot[1], p.pivot[2])
		paint.set_shader_parameter("moves", moves)
		_paints[key] = paint
	if kind == "turrets":
		var a: Variant = _paints[key].get_shader_parameter("axis")
		axle = a if a != null else Vector2.ZERO
		var moving: PackedVector4Array = _paints[key].get_shader_parameter("moves")
		for m in moving: if int(m.x) == MOVES.barrel: slides = true
		charges = _paints[key].get_shader_parameter("charge_line") != null
		power = Vector2(1., 0.)
	return _paints[key]
var axle := Vector2.ZERO             # where the picture of an own gun tilts: height and depth; the shot itself is reckoned from the middle of the ring
# How much lighter the links are than on the shared picture of a link, as the drawing of the hull has them.
const TREAD_TONE := {"reyder": 2.25, "korsar": 2.2}
const TREAD_PAD := {"reyder": .22, "korsar": .6}      # and its shoes, as a share of that
const TREAD_GAP := {"reyder": 1.9, "korsar": 1.9}      # its links reach each other, the dark line between two shoes is drawn: blender/own/reyder_belt.py
# The links of the own track run round its middle line (assets/models/hulls/own_*.json, written by blender/own/build.py).
func _own_belt(surface: int) -> Material:
	var key := hull_file+"belt"
	if not _paints.has(key):
		var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/hulls/%s.json" % hull_file))
		var line: Dictionary = about.track
		var tread := "own_tread2" if hull_file.begins_with("own_varyag2") or hull_file.begins_with("own_reyder") or hull_file.begins_with("own_korsar") else "own_tread"
		var steel := ShaderMaterial.new()
		var path := PackedVector3Array()
		for q in line.path: path.append(Vector3(q[0], q[1], q[2]))
		var count := path.size()
		path.resize(40)
		steel.shader = preload("res://vfx/own_track.gdshader")
		steel.set_shader_parameter("tread", load("res://assets/textures/own/%s.png" % tread))
		steel.set_shader_parameter("relief", load("res://assets/textures/own/%s_n.png" % tread))
		steel.set_shader_parameter("path", path)
		steel.set_shader_parameter("count", count)
		steel.set_shader_parameter("pitch", float(line.pitch))
		if about.has("ride"): steel.set_shader_parameter("ride", Vector2(about.ride[0], about.ride[1]))
		steel.set_shader_parameter("tone", float(TREAD_TONE.get(hull_file.get_slice("_", 1), 1.0)))
		steel.set_shader_parameter("gap", float(TREAD_GAP.get(hull_file.get_slice("_", 1), 0.0)))
		var low := INF                 # the middle of the belt across: what it goes in a turn
		var high := 0.0
		for v: Vector3 in belt_mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			low = minf(low, absf(v.x))
			high = maxf(high, absf(v.x))
		steel.set_meta("middle", (low+high)*.5)
		steel.set_shader_parameter("pad", float(TREAD_PAD.get(hull_file.get_slice("_", 1), 1.0)))
		_paints[key] = steel
	belt_arm = float(_paints[key].get_meta("middle"))*float(cfg.scale)
	belt_cycles_per_m = 1.0/(float(_paints[key].get_shader_parameter("pitch"))*float(cfg.scale))
	return _paints[key]
# The barrel takes the whole tilt, the body of an own gun half of it, the turntable none (COLOR.g of the model).
var _own := false                   # this machine wears a model of our own
var gun_life := Vector4.ZERO        # tilt, recoil 0..1, the aerial leans across and along
var hull_life := Vector4.ZERO       # roughness of the ride 0..1, clock
var _lean_v := Vector2.ZERO
var _lean := Vector2.ZERO
var _was := 0.0
# The picture of a gun with turning barrels: turn, way of the belt in rounds, clock of the cases, the clock when the fire stopped (vfx/own_life.gdshaderinc).
const TURN := 18.85                 # radians a second at full speed: three turns, a round for every barrel that passes the breech
var work := Vector4.ZERO
var firing := 0.                    # still counts as fire for that long after the last round
func _work(dt: float) -> void:
	if spin <= 0. and work.z <= 0.: return
	var step := TURN*spin*spin*(3.-2.*spin)*dt
	work.x = fmod(work.x+step, TAU)
	firing -= dt
	if firing > 0.:
		if work.z <= 0.: work.z = .0001
		work.y = fmod(work.y+step/TAU*6., 60.)
		work.w = 1e6
	elif work.w > 1e5: work.w = work.z
	if work.z > 0.:
		work.z += dt*2.                                                     # half a second in the air
		if work.z > work.w+1.01: work.z = 0.
	for m in meshes: if turret.is_ancestor_of(m): m.set_instance_shader_parameter(&"work", work)
# The lights of an own gun that gathers its shot (vfx/own_tank.gdshader): how full the accumulators are after the last shot, how far the charge has come.
var charges := false
var power := Vector2(1., 0.)
func show_charge() -> void:
	var q := Vector2(clampf(1.-cooldown/maxf(gun.reload*.001, .001), 0., 1.), 0. if charge < 0. else clampf(1.-charge/maxf(gun.chargingTimeMsec*.001, .001), 0., 1.))
	if q == power: return
	power = q
	for m in meshes: if turret.is_ancestor_of(m): m.set_instance_shader_parameter(&"charge", power)
func show_tilt() -> void:
	if turret_file.begins_with("own_") and absf(gun_life.x-turret.rotation.x) > 0.0005: show_life()
# The stand of the menu (rts/ui/menu/bench.gd) turns the gun by hand and has no live(): without this an own gun took the
# whole turret off its ring, and its barrel stayed back after a shot.
func settle(dt: float) -> void:
	if not turret_file.begins_with("own_"): return
	if charges: show_charge()
	var back := move_toward(gun_life.y, 0., dt*lerpf(1.2, 3.2, gun_life.y))      # the same pace as in live()
	if back == gun_life.y: show_tilt()
	else:
		gun_life.y = back
		show_life()
func show_life() -> void:
	gun_life.x = turret.rotation.x
	for m in meshes: m.set_instance_shader_parameter(&"life", gun_life if turret.is_ancestor_of(m) else hull_life)
	if _muzzle_anchor != null and turret_file.begins_with("own_"): _hold_anchor()      # a flash that still burns goes with the barrel
const ROUGH := {"road": .30, "grass": .38, "bare": .85, "ramp": .7, "stone": 1., "bridge": .5, "ford": .45, "water": .3}
const RECOIL := {"smoky": .38, "railgun": .7, "thunder": 1., "shotgun": .9}      # share of 25 cm
# Called for the machines in sight only (vfx/movement.gd): what trembles and lags behind on an own model.
func own() -> bool: return _own
func live(dt: float, soil: String) -> void:
	var pace := clampf(absf(speed)/4.+absf(yaw_rate)*.4, 0., 1.)
	hull_life.x = move_toward(hull_life.x, float(ROUGH.get(soil, .5))*pace, dt*2.5)
	hull_life.y = fmod(hull_life.y+dt*(6.+22.*pace), 6283.)              # its own clock: a standing tank only purrs
	var push := Vector2(speed*yaw_rate, (_was-speed)/maxf(dt, .001))
	_was = speed
	var goal := (push*.05+Vector2(-omega, pitch_rate)*.12).limit_length(1.)
	var step := minf(dt, .033)
	_lean_v += ((goal-_lean)*340.-_lean_v*5.)*step                       # a thin rod: quick, long to calm down
	_lean = (_lean+_lean_v*step).limit_length(1.4)
	var l := (_lean+Vector2(sin(hull_life.y*1.3), cos(hull_life.y*1.7))*hull_life.x*.10).rotated(turret.rotation.y)
	if turret_file.begins_with("own_") and gun.has("spinup"): _work(dt)
	if charges: show_charge()
	gun_life = Vector4(turret.rotation.x, move_toward(gun_life.y, 0., dt*lerpf(1.2, 3.2, gun_life.y)), l.x, l.y)
	show_life()
func _hull_material(id:String) -> Material:
	return _coat(_material("hulls",id,hull_mod),0.)
# The paint of the side on the armour of the reference game: the colours of our own models, vfx/coat.gdshaderinc.
func _coat(src: StandardMaterial3D, gun: float) -> Material:
	var key := [src,faction_color+Paint.mark(faction_color)]
	if not _paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader=preload("res://vfx/wet.gdshader")
		paint.set_shader_parameter("paint",src.albedo_texture)
		paint.set_shader_parameter("team",Paint.team(faction_color,OWN_SIDES[faction_color]))
		paint.set_shader_parameter("gun",gun)
		_paints[key]=paint
	return _paints[key]

func _instance(kind: String, id: String) -> Node3D:
	var path := "res://assets/models/%s/%s.glb" % [kind, id]
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path].instantiate()

# One sheet per model, the green one for all sides: the colour is laid over it (_coat), so identical tanks of a side batch together.
const SHEET := "green"
func _material(kind: String, id: String, mod: int) -> StandardMaterial3D:
	var path := "res://assets/textures/%s/%s/%s_m%d.png" % [kind, id, SHEET, mod]
	if not _materials.has(path):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load(path)
		mat.roughness = 0.75
		mat.metallic = 0.1
		_materials[path] = mat
	return _materials[path]

# Atlas U per metre measured on the flat contact patch, V bounds,
# then (start pixel, seamless strip width) for M0..M3 in the 1024px atlas.
const TREADS := {
	"dictator": [0.164468, 0.868352, 0.081412, [[718,88],[600,60],[742,76]]],
	"hornet": [0.153922, 0.702431, 0.050765, [[396,146],[554,60],[216,76],[70,93]]],
	"hunter": [0.149770, 0.795116, 0.059311, [[367,88],[219,60],[349,76],[350,116]]],
	"mammoth": [0.163271, 0.718232, 0.122989, [[297,88],[219,60],[354,76],[482,47]]],
	"titan": [0.151240, 0.802353, 0.059894, [[278,88],[631,60],[613,132],[503,95]]],
	"viking": [0.132275, 0.715308, 0.067033, [[454,88],[381,60],[504,56],[397,93]]],
	"wasp": [0.155176, 0.809513, 0.046087, [[58,88],[219,60],[174,134],[469,49]]],
}
static var _belts := {}
var belt_mesh: MeshInstance3D
var belt_phase := Vector2.ZERO
var belt_cycles_per_m := 0.0
# The only hand that writes the place of the belt; the wheels take theirs from it. way: metres each belt has gone, left and right, back is below zero.
func roll_belt(way: Vector2) -> void:
	if belt_mesh == null: return
	belt_phase = (belt_phase+way*belt_cycles_per_m).posmod(64.0)      # 64 links, not one: the spoked wheels count on it
	belt_mesh.set_instance_shader_parameter(&"belt_phase", belt_phase)
# On a map the belts go by the ground the machine has really passed since the last look, wherever it is pushed or turned. Asked every frame for the machines
# in sight (rts/match.gd) and by vfx/movement.gd; a second question in the same frame finds nothing new. move_body turns them only where nobody asks: menu, hangar, stands.
var _stood := Transform3D.IDENTITY
var _asked := -99
var belt_arm := 0.0                   # from the middle of the hull to the middle of a belt, metres
func ride_belt() -> void:
	var now := Engine.get_process_frames()
	var known := now-_asked < 30
	_asked = now
	var here := transform
	if here == _stood: return
	var was := _stood
	_stood = here
	if not known or here.origin.distance_squared_to(was.origin) > 9.: return      # new here or put to another place
	if belt_arm == 0.: belt_arm = width-TREADS[hull_type][2]/TREADS[hull_type][0]*.5
	var on := -here.basis.z
	var go := here.origin-was.origin
	var side := (here.basis.x-was.basis.x)*belt_arm
	roll_belt(Vector2((go-side).dot(on), (go+side).dot(on)))

# Each longitudinal station has two edges, often with duplicate vertices
# and different imported normals. Use the same bend normal across the width.
static func _belt_profile(mesh: Mesh, surface: int) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var stations := {}
	for i in vertices.size():
		var p := vertices[i]
		if p.x > 0:
			stations[snappedf(uv[i].x,0.001)] = Vector2(p.y,p.z)
	var keys := stations.keys()
	keys.sort()
	assert(keys.size() <= 16)
	var profile := PackedVector3Array()
	for i in keys.size():
		var point: Vector2 = stations[keys[i]]
		var incoming: Vector2 = point - stations[keys[maxi(0,i-1)]]
		var outgoing: Vector2 = stations[keys[mini(i+1,keys.size()-1)]] - point
		var tangent := (incoming.normalized()+outgoing.normalized()).normalized()
		profile.append(Vector3(keys[i],tangent.y,-tangent.x))
	profile.resize(16)
	return profile

func _belt_material(id: String, surface: int) -> ShaderMaterial:
	var spec: Array = TREADS[id]
	# Dictator M3 has a plain rubber strip. Use M2 links with M3 UVs.
	var level := mini(hull_mod, spec[3].size()-1)
	var strip: Array = spec[3][level]
	# Keep one complete shoe including both shoulders. Its texels must
	# cover the same distance across the belt and along its travel.
	var top := roundi(spec[1]*1024)+1
	var height_px := roundi((spec[1]+spec[2])*1024)-1-top
	var margin := 0
	if level == 3:
		margin = roundi(height_px * (0.06 if id == "wasp" else 0.15))
	var rows := height_px - 2*margin
	if level == 2:
		rows = 2 * roundi(height_px * 0.43)
	var repeats: float = (rows-1) / (spec[2] * strip[1])
	belt_cycles_per_m = spec[0] * repeats
	var key := hull_file + str(hull_mod)
	if not _belts.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://vfx/tracks.gdshader")
		mat.set_shader_parameter("profile", _belt_profile(belt_mesh.mesh,surface))
		var v: float = 0.905417 if hull_file == "dictator_3" else spec[1]
		mat.set_shader_parameter("mapping", Vector3(repeats, v, 1.0/spec[2]))
		# Ramp correction = segment length in metres * contact U/m - original delta U.
		match hull_file:
			"titan_0123":
				mat.set_shader_parameter("ramps", Vector4(0.266013,0.655305,0.012441,0.009743))
			"dictator_012":
				mat.set_shader_parameter("ramps", Vector4(0.296746,0.654959,-0.001443,-0.000301))
			"dictator_3":
				mat.set_shader_parameter("ramps", Vector4(0.136079,0.494291,-0.001443,-0.000301))
		if DisplayServer.get_name() != "headless":
			# Neutral metal shared by all teams. Isolate before mipmapping so
			# neither wrap nor distant filtering can sample body paint.
			var path := "res://assets/textures/hulls/%s/cyan_m%d.png" % [id,level]
			# Avoid 4x4 block compression on the small teeth in the source PNG.
			var img := Image.new()
			if not FileAccess.file_exists(path) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
				# Exported builds may contain only the imported texture.
				img = (load(path) as Texture2D).get_image()
			if img.is_compressed() and img.decompress() != OK:
				push_error("Cannot decode tread: " + key)
				return mat
			var tile := img.get_region(Rect2i(strip[0],top+margin,strip[1],rows))
			if level == 2:
				# Continue each crossbar through the dark centre hinge.
				var half := rows >> 1
				var wing := tile.get_region(Rect2i(0,0,tile.get_width(),half))
				wing.flip_y()
				tile.blit_rect(wing,Rect2i(Vector2i.ZERO,wing.get_size()),Vector2i(0,half))
			# Restore edge contrast before bilinear magnification. Wrap the
			# neighbours along travel only, just like the sampler.
			var src := tile.duplicate() as Image
			var w := tile.get_width()
			for y in rows:
				for x in w:
					var c := src.get_pixel(x,y)
					var near := src.get_pixel((x+w-1)%w,y) + src.get_pixel((x+1)%w,y)
					near += src.get_pixel(x,maxi(0,y-1)) + src.get_pixel(x,mini(rows-1,y+1))
					tile.set_pixel(x,y,(c + (c - near*0.25)*0.65).clamp())
			tile.generate_mipmaps()
			mat.set_shader_parameter("tread", ImageTexture.create_from_image(tile))
		_belts[key] = mat
	return _belts[key]

func _paint(root: Node, mat: Material, body_id := "") -> void:
	if root is MeshInstance3D:
		if body_id.is_empty():
			root.material_override = mat
		else:
			for i in root.mesh.get_surface_count():
				var source: Material = root.mesh.surface_get_material(i)
				if source != null and source.resource_name == "tracks":
					belt_mesh = root
					root.set_surface_override_material(i, _own_belt(i) if hull_file.begins_with("own_") else _belt_material(body_id,i))
				else:
					root.set_surface_override_material(i, mat)
		meshes.append(root)
	for child in root.get_children():
		_paint(child, mat, body_id)

func muzzle_position() -> Vector3:
	var p := muzzle_local
	if turret_type == "twins":  # two barrels, alternate
		p.x *= muzzle_side
	return turret.to_global(p)

# The same two points for the rules: where the turret and the end of the barrel would be if the turret stood on the point written for the hull.
func rule_offset() -> Vector3: return Vector3.ZERO if rule_shift == Vector3.ZERO else visual.global_basis * rule_shift
func rule_pivot() -> Vector3: return turret.global_position + rule_offset()
func rule_muzzle() -> Vector3: return muzzle_position() + rule_offset()

# The picture of the barrel of an own gun stops where it would cut the hull (vfx/own_life.gdshaderinc, blender/own/dip.py). The aim, the shot and
# the damage know nothing of it; the flash and the smoke come from the mouth one sees.
const DIP := 0.04363
func raised() -> float:
	return maxf(0., -DIP-turret.rotation.x) if turret_file.begins_with("own_") else 0.
const BACK := 42.                   # the way of the recoil in units of the models, as in vfx/own_life.gdshaderinc
# The same in the space of the turret, moved as the video card moves the barrel (own_move): back by the shot, then the tilt on its own axle.
func mouth_local(side: float) -> Vector3:
	var p := mouth
	if turret_type == "twins": p.x *= side
	if slides: p.z += gun_life.y*BACK
	if axle != Vector2.ZERO:
		var a := Vector3(0, axle.x, axle.y)
		return (a+(p-a).rotated(Vector3.RIGHT, turret.rotation.x+raised())).rotated(Vector3.RIGHT, -turret.rotation.x)
	return p.rotated(Vector3.RIGHT, raised())
func muzzle_seen() -> Vector3: return turret.to_global(mouth_local(muzzle_side))

func barrel_seen() -> Vector3:
	return turret.global_transform.basis.orthonormalized()*Vector3.FORWARD.rotated(Vector3.RIGHT, raised())

func barrel_forward() -> Vector3:
	return -turret.global_transform.basis.z.normalized()

static var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://physics.json"))
signal landed(speed: float)

var h: Dictionary
var gun: Dictionary
var width: float
var height: float
var length_z: float
var roll_inertia: float
var track_arm: float
var speed := 0.0
var yaw_rate := 0.0
var turret_rate := 0.0
var drift := Vector3.ZERO
var roll := 0.0
var omega := 0.0
var track_speed := Vector2.ZERO
var slip := 0.0
var acceleration_intensity := 0.0
var down := false
var down_time := 0.0
var steady := 1.0      # share of every push it feels (rts/perks.gd)
var firm := 1.0        # share of a push that throws the aim off
var thaw := 1.0        # how fast the frost leaves it
var quench := 1.0      # how fast the fire on it dies
var righting := 1.0    # how fast it gets up from its roof (rts/traits.gd)
var yaw_kick := 0.0
var kick_turn := 0.0             # radians recoil and blows have turned the hull, only counted (the journal, 288)
var pitch := 0.0
var pitch_rate := 0.0
var energy := 0.0
var charge := -1.0
var spin := 0.0
var cooldown := 0.0
var last_point := Vector3.ZERO
var last_factor := 0.0
var goal := Vector3.ZERO
var ordered := false
var cruise := 0.0
var ground := 1.0      # speed share of the ground: below 1 in water (rts/water.gd)

func _configure() -> void:
	h = cfg.hulls[hull_type][str(hull_mod)]
	gun = cfg.guns[turret_type][str(turret_mod)]
	var dims: Array = cfg.shape["hornet" if hull_type=="hornet_xt" else hull_type]
	width = dims[0]*cfg.scale
	height = dims[1]*cfg.scale
	length_z = dims[2]*cfg.scale
	roll_inertia = h.mass*(width*width+0.25*height*height)/3.0
	track_arm = width-cfg.track_inset
	energy = gun.get("energyCapacity",0.0)

func order(point: Vector3, limit := 0.0) -> void:
	cruise = limit
	goal = point
	ordered = true

func steer(error: float, dt: float, tower := false, lead := 0., room := 0.) -> float:
	var rate := turret_rate if tower else yaw_rate
	var limit: float = gun.turret_turn_speed if tower else h.maxTurnSpeed
	var accel: float = gun.turretTurnAcceleration if tower else h.turnAcceleration
	var brake: float = accel if tower else h.reverseTurnAcceleration
	var able := mobility()
	limit *= able
	accel *= able
	brake *= able
	if tower and spin>0:
		var factor: float = 1-spin*gun.slowdown
		limit *= factor
		accel *= factor
		brake = accel
	# the speed of the mark is added before the cap, not after: with a mark that comes to meet the barrel the turret
	# still turns at all it can and the two close on each other (check of brief 226). lead 0 is as it always was.
	var reach := absf(error)
	# a mark that comes to meet the barrel: brake not to its middle but a little way into the far half of its width
	# (room: how far off the barrel may be and still count as on the mark). Grows from zero, so there is no step at it.
	if lead*error<0.: reach+=minf(reach,room*.5)
	var desired := clampf(signf(error)*sqrt(2*brake*reach)+lead,-limit,limit)
	rate = move_toward(rate,desired,dt*(brake if absf(rate)>absf(desired) or rate*desired<0 else accel))
	var step := rate*dt
	if absf(step)>=absf(error) and step*error>=0:
		var on := clampf(lead,-limit,limit)
		var apart := absf(rate-on)
		# a led mark reached at another speed: it is not set on it in one jerk if braking as it can the barrel runs past
		# by no more than room, it goes through and comes back
		if lead==0. or apart<=2.*accel*dt or apart*apart>2.*brake*room:
			step = error
			# caught up: it goes on at the speed of the mark, and stands when nothing is led
			rate = on
	if tower:
		show_tilt()
		turret.rotation.y += step
		turret_rate = rate
	else:
		rotation.y += step
		keep_laid(step)
		yaw_rate = rate
	return absf(error-step)

# While a gun charges (only the Rail does) its turret keeps its heading: what the hull turns under it is taken off.
# The drive and the orders are not touched, and a gun with no charge turns with its hull as before (brief 426).
func keep_laid(turned:float)->void:
	if charge>=0.: turret.rotation.y -= turned

func aim(point: Vector3, dt: float) -> bool:
	if down: return false
	var d := point-rule_pivot()
	return steer(wrapf(atan2(-d.x,-d.z)-rotation.y-turret.rotation.y,-PI,PI),dt,true)<cfg.turn_tol

func tick(dt: float) -> void:
	advance_gun(dt)
	move_body(dt)

func advance_gun(dt:float):
	# Retain a fractional step so non-integral reloads do not drift.
	cooldown = cooldown-dt if cooldown>0.0000001 else 0.0
	if gun.has("energyCapacity"):
		energy = minf(gun.energyCapacity,energy+gun.energyRechargeSpeed*dt)
	if charge>=0: charge = maxf(0,charge-dt)
	if turret_type=="shotgun" and shells==0 and cooldown<=.0000001 and stats: shells=int(stats.clip_size)

# The start of a hull, one formula for the drive, the screen and the bot (brief 289). The pull at a speed, m/s² before
# traction: full off the mark, less the faster it goes, and past half of full speed never below the floor of the hull
# (its own "min_accel", else the common one).
static func pull(hull:Dictionary,v:float)->float:
	var a: float = minf(hull.power,hull.acceleration)*(1-v/hull.maxSpeed)
	if v>0.5*hull.maxSpeed: a = maxf(a,hull.get("min_accel",cfg.min_accel))
	return a

# From a speed to full speed on flat dry ground, or to `far` metres if that comes first: (seconds, metres).
static func run_up(hull:Dictionary,from:=0.,far:=INF)->Vector2:
	const STEP := 1./60.
	var v := clampf(from,0.,hull.maxSpeed)
	var t := 0.
	var s := 0.
	while v<hull.maxSpeed-.001 and s<far and t<60.:
		v = minf(hull.maxSpeed,v+STEP*pull(hull,v)*cfg.traction)
		s += v*STEP
		t += STEP
	return Vector2(t,s)

# Seconds a start loses over `far` metres against one who goes at full speed all the way.
static func start_lag(hull:Dictionary,from:=0.,far:=INF)->float:
	var run := run_up(hull,from,far)
	return maxf(0.,run.x-run.y/hull.maxSpeed)

func move_body(dt:float):
	var previous_heading := rotation.y
	if not down: _rotation_step(dt)
	if down or omega!=0 or roll!=0:
		_rock(dt)
	if down:
		charge = -1
		spin = 0
		pitch = 0
		pitch_rate = 0
		visual.rotation.x = 0
		yaw_kick = 0
		speed = 0
		yaw_rate = 0
		drift = Vector3.ZERO
		track_speed = Vector2.ZERO
		slip = 0
		acceleration_intensity = 0
		return
	var before := speed
	var throttle := false
	var keeps := false
	if ordered:
		var d := goal-position
		var distance := d.length()
		if distance<=cfg.arrival:
			ordered = false
			yaw_rate = 0
		else:
			var err := wrapf(atan2(-d.x,-d.z)-rotation.y,-PI,PI)
			var remaining := steer(err,dt)
			var room: bool = distance>speed*speed/(2*h.acceleration*cfg.traction)+speed*dt
			throttle = remaining<cfg.drive_angle and room
			# a hull slow off the mark (physics.json, "keep_angle") holds its speed through a small correction of the
			# course: it neither gains nor brakes. A sharp turn brakes it as any other (brief 289).
			keeps = not throttle and room and speed>0. and remaining<float(h.get("keep_angle",0.))
	if throttle:
		# Flat ground, full contact. Force demand falls at high speed.
		var force: float = pull(h,speed)*h.mass*cfg.traction
		speed = minf((cruise if cruise>0 else h.maxSpeed)*ground,speed+dt*force*mobility()/h.mass)
	elif keeps:
		speed = minf(speed,(cruise if cruise>0 else h.maxSpeed)*ground)
	else:
		speed = move_toward(speed,0,h.acceleration*cfg.traction*dt)
		if ground<1.: speed = minf(speed,h.maxSpeed*ground)
	if spin>0: turret.rotation.y -= spin*wrapf(rotation.y-previous_heading,-PI,PI)
	acceleration_intensity = (speed-before)/(dt*h.acceleration*cfg.traction)
	track_speed = Vector2(speed-yaw_rate*width,speed+yaw_rate*width)
	if Engine.get_process_frames()-_asked > 30 and track_speed != Vector2.ZERO: roll_belt(track_speed*dt)
	slip = drift.length()
	position += (drift-transform.basis.z*speed)*dt
	if slip>0:
		var local := transform.basis.inverse()*drift
		local.x = move_toward(local.x,0,h.sideAcceleration*dt)
		local.z = move_toward(local.z,0,h.reverseAcceleration*dt)
		drift = transform.basis*local

func impulse(point: Vector3, j: Vector3) -> void:
	if down: return
	j *= steady
	var centre := visual.global_position+visual.global_basis.y.normalized()*float(0.5*height+cfg.origin_offset)
	var torque := transform.basis.inverse() * (point-centre).cross(j)
	yaw_kick += firm*3*torque.y/(h.mass*(width*width+length_z*length_z))
	pitch_rate += firm*3*torque.x/(h.mass*(length_z*length_z+height*height/4))
	# As one track unloads, the instantaneous roll axis shifts towards the planted track.
	var pivot := track_arm*sin(roll)
	omega += torque.z/(roll_inertia+h.mass*pivot*pivot)
	drift += Vector3(j.x,0,j.z)/float(h.mass)

func _rotation_step(dt: float) -> void:
	if yaw_kick==0 and pitch_rate==0 and pitch==0 and omega==0: return
	# Simultaneous hits share one 3D angular speed budget.
	var rates := Vector3(pitch_rate,yaw_rate+yaw_kick,omega).limit_length(cfg.angular_limit)
	omega = rates.z
	pitch_rate = rates.x
	if yaw_kick!=0:
		yaw_kick = rates.y-yaw_rate
		rotation.y += yaw_kick*dt
		keep_laid(yaw_kick*dt)
		kick_turn += yaw_kick*dt
		var clamped := clampf(yaw_kick,-h.maxTurnSpeed,h.maxTurnSpeed)
		yaw_kick = move_toward(clamped*cfg.angular_retention,0,h.turnAcceleration*dt)
	if pitch_rate==0 and pitch==0: return
	# Five equally spaced supports over 80% of length on each side.
	var inertia: float = h.mass*(length_z*length_z+height*height/4)/3
	var arm_sq := 0.32*length_z*length_z
	var spring: float = h.mass*cfg.gravity*arm_sq/cfg.travel
	var damper: float = 2*cfg.rays*h.dampingCoeff*arm_sq
	pitch_rate = (pitch_rate-dt*(spring*pitch+damper*pitch_rate)/inertia)*cfg.angular_retention
	pitch += dt*pitch_rate
	if absf(pitch)+absf(pitch_rate)<cfg.sleep_threshold:
		pitch = 0
		pitch_rate = 0
	visual.rotation.x = pitch

# Called once per tick, including while the trigger is released.
# A committed Railgun shot uses the actual pose at expiry, even if aim was lost.
# Return 0 for no emission, 1 for a miss and 2 for a hit.
func trigger(target: Tank, held: bool, dt: float) -> int:
	if down: return 0
	if gun.has("spinup"):
		if not held:
			spin = maxf(0,spin-dt/gun.spindown)
			return 0
		var active: float = maxf(0,dt-(1-spin)*gun.spinup)
		spin = minf(1,spin+dt/gun.spinup)
		if active<0.0000001: return 0
		return 2 if fire(target,active) else 1
	if cooldown>0.0000001: return 0
	if charge<0:
		if not held or energy+0.0000001<gun.get("energyPerShot",0): return 0
		if gun.has("chargingTimeMsec"):
			charge = gun.chargingTimeMsec*0.001
			return 0
	if charge>0.0000001: return 0
	charge = -1
	return 2 if fire(target) else 1

func weakening(distance: float) -> float:
	if not gun.has("max_damage_radius"): return 1.0
	var t := clampf(inverse_lerp(gun.max_damage_radius,gun.min_damage_radius,distance),0,1)
	return lerpf(1,gun.min_damage_percent/100,t)

# Ray versus the target's oriented hull + turret envelope. A miss still kicks.
func fire(target: Tank = null, weight := 1.0) -> bool:
	# Low-level emission for trigger() and isolated impulse tests.
	if down or cooldown>0.0000001 or energy+0.0000001<gun.get("energyPerShot",0): return false
	energy = maxf(0,energy-gun.get("energyPerShot",0))
	var origin := rule_muzzle()
	var dir := barrel_forward()
	impulse(origin,-dir*float(gun.kickback*cfg.impulse*weight))
	cooldown += gun.get("reload",0)*0.001
	if stats and turret_type=="shotgun":
		shells-=1
		if not shells: cooldown=stats.charge
	muzzle_side *= -1
	gun_life.y = RECOIL.get(turret_type, 0.)
	if turret_file.begins_with("own_"): show_life()      # the barrel is back on the very frame of the flash
	if charges: show_charge()
	firing = .12
	if target==null: return true
	var pose := target.visual.global_transform.orthonormalized()
	var box := AABB(Vector3(-target.width,0,-target.length_z),Vector3(2*target.width,target.height+cfg.roof,2*target.length_z))
	# At contact range the muzzle may already be inside the other tank.
	var start := origin-dir*absf(muzzle_local.z*cfg.scale)
	var hit = box.intersects_ray(pose.affine_inverse()*start,pose.basis.inverse()*dir)
	if hit==null: return false
	var point: Vector3 = pose*hit
	var distance := maxf(0,(point-origin).dot(dir))
	if distance>gun.get("shotDistance",INF): return false
	last_point = point
	last_factor = weakening(distance)
	var j := dir*float(cfg.impulse*gun.impact_force*gun.get("pellets",1)*last_factor*weight)
	if hit_handler.is_valid():
		hit_handler.call(self,target,point,j,weight)
	else:
		target.impulse(point,j)
	return true

func _rock(dt: float) -> void:
	if down:
		down_time += dt*righting
		var t := clampf((down_time-cfg.recovery)/cfg.right_time,0,1)
		roll = signf(roll)*PI*(1-smoothstep(0,1,t))
		if t>=1:
			down = false
			landed.emit(PI*width/cfg.right_time)
	else:
		var prev := roll
		# Two half steps. The unloaded track gradually loses contact.
		for step in 2:
			var transfer := clampf(track_arm*sin(roll)/cfg.travel,-1,1)
			var restoring: float = h.mass*cfg.gravity*track_arm*transfer*cos(roll)
			# Lateral contact with the hull dissipates energy as the side approaches the ground.
			var lateral := sin(roll)
			var dampers: float = cfg.rays*(2-absf(transfer)+cfg.side_contact*lateral*lateral)
			var damping: float = h.dampingCoeff*dampers*track_arm*track_arm
			omega -= (restoring+damping*omega)/roll_inertia*dt*0.5
			omega *= pow(cfg.angular_retention,dt*30)
			roll += dt*0.5*omega
		if absf(roll)>=PI:
			roll = signf(roll)*PI
			landed.emit(absf(omega)*width)
			omega = 0
			down = true
			down_time = 0
		elif prev*roll<0:
			landed.emit(absf(omega)*width)
			omega *= cfg.restitution
		if absf(roll)+absf(omega)<cfg.sleep_threshold:
			roll = 0
			omega = 0
	visual.rotation.z = roll
	visual.position.y = width*absf(sin(roll))+maxf(0,-cos(roll))*(height+cfg.roof)


# Bright marker on every barrel end (--debug-muzzle, key M).
func show_muzzle(on: bool) -> void:
	for n in debug_nodes:
		n.queue_free()
	debug_nodes.clear()
	if not on:
		return
	if _debug_mat == null:
		_debug_mat = StandardMaterial3D.new()
		_debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_debug_mat.albedo_color = Color(1.0, 0.0, 0.85)
		_debug_mat.no_depth_test = true
		_debug_mat.render_priority = 10
		_debug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var sphere := SphereMesh.new()
	sphere.radius = 9.0
	sphere.height = 18.0
	for side in ([1.0, -1.0] if turret_type == "twins" else [1.0]):
		var n := MeshInstance3D.new()
		n.mesh = sphere
		n.material_override = _debug_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.position = Vector3(muzzle_local.x * side, muzzle_local.y, muzzle_local.z)
		turret.add_child(n)
		debug_nodes.append(n)

# Node at the barrel end that turns with the turret, unit scale, forward = -Z. Effects that must stay on the barrel
# (railgun charge, flame nozzle) are parented here.
func muzzle_anchor() -> Node3D:
	if _muzzle_anchor == null:
		_muzzle_anchor = Node3D.new()
		_muzzle_anchor.scale = Vector3.ONE / float(cfg.scale)
		turret.add_child(_muzzle_anchor)
	_anchor_side = muzzle_side
	_hold_anchor()
	return _muzzle_anchor
var _anchor_side := 1.0             # of two barrels the one that shot last: its flash stays with it
const RAILS := 50.                  # half the width of the end of Relsa with its ties, units of the model
func _hold_anchor() -> void:
	_muzzle_anchor.position = mouth_local(_anchor_side)
	# between two rails: the flat pictures of the flash stood in the middle of the gap and the near rail cut a black corner out of them. Nearer to the eye, which from a parallel camera is the same place on the screen
	if charges:
		var eye := get_viewport().get_camera_3d()
		if eye != null and eye.projection == Camera3D.PROJECTION_ORTHOGONAL: _muzzle_anchor.position += (turret.global_basis.inverse()*eye.global_basis.z).normalized()*RAILS
	_muzzle_anchor.rotation.x = raised()

# Node in the middle of the hull at mid height, unit scale (fire, frost, heal glow on the tank).
func status_anchor() -> Node3D:
	if _status_anchor == null:
		_status_anchor = Node3D.new()
		_status_anchor.position = Vector3(0, hull_height * 0.55, 0)
		add_child(_status_anchor)
	return _status_anchor

# Where a shot coming from `from` meets the hull: on the side facing the shooter, at the shot height.
func hit_point(from: Vector3) -> Vector3:
	var d := Vector3(global_position.x - from.x, 0, global_position.z - from.z)
	var dist := d.length()
	var r := minf(hit_radius, dist * 0.5)
	var p := global_position - d / maxf(dist, 0.001) * r
	p.y = clampf(from.y, global_position.y + 0.4, global_position.y + hull_height + 0.3)
	return p

func destroy():
	preload("res://destroy.gd").begin(self)
