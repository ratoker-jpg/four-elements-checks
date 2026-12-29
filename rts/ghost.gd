extends Node3D
# The building under the cursor before it is ordered: green where it may stand, yellow where not, cell by cell,
# grey while the ground is still being asked.
# The same, faint, marks the places already ordered.
const GREEN=Color("5bf06a")
const YELLOW=Color("ffd23a")
const GREY=Color("c6d0d6")
var sim
var selection
var controls
var models={}            # type -> {node, paint}
var tiles=[]
var arrow=MeshInstance3D.new()
var circles=null          # how far a reactor reaches, under its ghost
var circles_at=Vector2.INF
var planned={}           # plan id -> node
var reach:Node3D         # how far the turret or radar under the cursor would reach
var reach_at=[]
const Reach=preload("res://rts/reach.gd")

func start(match_,selection_,controls_):
	sim=match_
	selection=selection_
	controls=controls_
	if sim.blind:
		add_child(arrow)      # or it is lost without a window
		return
	for type in preload("res://rts/construct.gd").TYPES: models[type]=model(type)
	var quad=PlaneMesh.new()
	quad.size=Vector2(3.7,3.7)
	for i in 4:
		var n=MeshInstance3D.new()
		n.mesh=quad
		n.material_override=flat(GREEN,.35)
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		n.hide()
		tiles.append(n)
	var tip=PrismMesh.new()
	tip.size=Vector3(2.6,2.,.1)
	arrow.mesh=tip
	arrow.material_override=flat(Color.WHITE,.85)
	arrow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arrow)
	arrow.hide()

func flat(c:Color,alpha:float)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.albedo_color=Color(c,alpha)
	return m

# The real model, every part painted over with one see-through colour.
func model(type:String,tier:=1)->Dictionary:
	var node=load("res://"+type+".tscn").instantiate()
	add_child(node)
	node.set_process(false)
	if node.has_method("set_tier"): node.set_tier(tier)
	var paint=flat(GREEN,.38)
	for m in node.find_children("*","MeshInstance3D",true,false):
		m.material_override=paint
		for i in m.get_surface_override_material_count(): m.set_surface_override_material(i,paint)
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in node.find_children("*","Light3D",true,false): l.queue_free()
	for p in node.find_children("*","GPUParticles3D",true,false): p.queue_free()
	node.hide()
	return {"node":node,"paint":paint}

func drive_reach(g:Dictionary):
	var at:Vector2=sim.works.build.centre(g.cell) if g and controls.place_type=="reactor" else Vector2.INF
	if at==circles_at: return
	circles_at=at
	if circles: circles.queue_free()
	circles=null
	if not at.is_finite(): return
	circles=preload("res://rts/circles.gd").both(sim,at)
	add_child(circles)
	circles.position=sim.stage.place(at)
func update():
	if sim.blind: return
	controls.look_round()
	var g=controls.ghost(controls.mouse) if controls.mode=="place" else {}
	for type in models: models[type].node.visible=g and type==controls.place_type
	for n in tiles: n.visible=not g.is_empty()
	arrow.visible=g and not g.has("waiting") and not controls.place_type in sim.works.build.GATELESS
	drive_reach(g)
	if g:
		var build=sim.works.build
		var at:Vector2=build.centre(g.cell)
		var ink=GREY if g.has("waiting") else (GREEN if g.reason=="" else YELLOW)
		var m=models[controls.place_type]
		# a house that changes with the tier of the side is shown as it will be built
		if m.node.has_method("set_tier") and m.node.young()!=(sim.works.tech.grown(selection.team)<1.):
			m.node.queue_free()
			m=model(controls.place_type,2 if m.node.young() else 1)
			models[controls.place_type]=m
			m.node.show()
		m.node.position=sim.stage.place(at)
		m.node.rotation_degrees.y=g.yaw
		m.paint.albedo_color=Color(ink,.38)
		for i in 4:
			var p=at+Vector2(i%2*4.-2.,i/2*4.-2.)
			tiles[i].position=sim.stage.place(p)+Vector3.UP*.25
			# a cell that spoils the place by itself shows it
			var bad=not g.has("waiting") and build.ground_reason(build.rect_at(p,1.9))!=""
			tiles[i].material_override.albedo_color=Color(YELLOW if bad else ink,.55 if bad else .3)
		var f=build.front(g.yaw)
		arrow.position=sim.stage.place(at+f*5.4)+Vector3.UP*.4
		arrow.rotation=Vector3(-PI*.5,atan2(-f.x,-f.y),0)
	var far=[controls.place_type,g.cell] if g and controls.place_type in ["turret","radar"] else []
	if far!=reach_at:
		reach_at=far
		if reach: reach.queue_free()
		reach=null
		if far:
			reach=Reach.node(sim,sim.works.build.centre(g.cell),controls.place_type,sim.ink(selection.team))
			add_child(reach)
	var plans=sim.works.build.plans.filter(func(p): return p.team==selection.team)
	for p in plans:
		if planned.has(p.id): continue
		var m=model(p.type,1 if sim.works.tech.grown(selection.team)<1. else 2)
		m.node.position=sim.stage.place(sim.works.build.centre(p.cell))
		m.node.rotation_degrees.y=p.yaw
		m.paint.albedo_color=Color(.85,.95,1.,.16)
		m.node.show()
		planned[p.id]=m.node
	for id in planned.keys():
		if not plans.any(func(p): return p.id==id):
			planned[id].queue_free()
			planned.erase(id)
