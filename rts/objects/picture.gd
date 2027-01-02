extends Node3D
# The picture of all objects of a match and of the buffs on the tanks. It asks objects.view(side) and nothing else, so the fog of the
# rules holds here too. objects.gd makes one when the match is watched.
const Beacon=preload("res://rts/objects/beacon.gd")
const LOOK=.1
const AURAS={"fury":Color(1.,.34,.05),"mark":Color(.95,.10,.42)}
static var aura_shader=preload("res://rts/objects/aura.gdshader")
var things                  # rts/objects.gd
var sim
var list=[]
var since=9.
var worn={}                 # "team:buff" -> [material, strength]
var dressed={}              # tank -> material

func start(objects):
	things=objects
	sim=things.sim
	for i in things.pads.size():
		var b=Beacon.new()
		b.name="object%d"%i
		add_child(b)
		b.setup(sim.stage.map,things.pads[i].at,things.pads[i].stand,look_of(things.cfg),things.heart)
		list.append(b)
static func look_of(cfg:Dictionary)->String:
	return OS.get_environment("RTS_OBJECT_LOOK") if OS.has_environment("RTS_OBJECT_LOOK") else str(cfg.get("look","a"))

func renew():
	since=0.
	var all:bool=sim.eyes_open
	var rows=things.view(sim.player,all)
	for i in list.size(): list[i].show_state(rows[i],sim.ink,float(things.cfg.pause),all or things.sees(sim.player,rows[i].at),all or sim.vision==null or sim.vision.explored_at(sim.player,things.pads[i].stand))

func _process(dt:float):
	if things==null: return
	since+=dt
	if since>=LOOK: renew()
	auras(dt)

# A light trace of a fighting buff on the tanks it works for: those that fight harder and those that are hurt harder.
func auras(dt:float):
	var on={}
	for e in things.effects:
		if AURAS.has(e.buff): on["%d:%s"%[e.team,e.buff]]=minf(1.,e.left/.8)
	if on.is_empty() and worn.is_empty(): return
	for key in on:
		if worn.has(key): continue
		var m=ShaderMaterial.new()
		m.shader=aura_shader
		m.set_shader_parameter("ink",AURAS[key.get_slice(":",1)])
		worn[key]=[m,0.]
	for key in worn.keys():
		var w=worn[key]
		w[1]=move_toward(w[1],on.get(key,0.),dt/.6)
		w[0].set_shader_parameter("strength",w[1])
		if w[1]<=0. and not on.has(key): worn.erase(key)
	# a tank wears one trace: what weakens it is told first
	var by={}
	for key in worn:
		var team=int(key.get_slice(":",0))
		if not by.has(team) or key.ends_with("mark"): by[team]=worn[key][0]
	var still={}
	for u in sim.units.values():
		if not u.alive or not u.combat() or not is_instance_valid(u.body): continue
		var m=by.get(u.team)
		if m==null or not sim.visible_to(sim.player,u): continue
		still[u.body]=m
		# frost, fire and healing go before it: they put their own layer on and take it off
		for n in u.body.meshes:
			if n.material_overlay==null or n.material_overlay==dressed.get(u.body): n.material_overlay=m
	for t in dressed:
		if still.has(t) or not is_instance_valid(t): continue
		for n in t.meshes: if is_instance_valid(n) and n.material_overlay==dressed[t]: n.material_overlay=null
	dressed=still

# For the lamps of the night.
func lights()->Array: return list.map(func(b): return b.light())
