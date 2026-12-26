extends Node3D
# A cell of ground that a scorching flame has burnt out (perk of the Flamethrower): the fire of a burning tank spread over
# the cell, then a little smoke. Nothing new is drawn: the flames are those of vfx (the Flamethrower), the smoke is that of a
# burning building (burn.gd). Only with a picture; the player sees it only where he sees.
const Burn=preload("res://rts/burn.gd")
const MOST=24              # no more fires at once than this: a wide burn needs no more to read as one
const PUFFS=8
const LIFE=4.
const FLAMES_FOR=2.6       # seconds the fire stands, after that the smoke alone
static var fire:Dictionary={}      # the flames of a burning tank, spread over a cell: one for all patches
var sim
var fx
var at=Vector2.ZERO
var age=0.
var flames:GPUParticles3D
var cloud=MultiMesh.new()

func start(match_,cell:Vector2i):
	sim=match_
	fx=sim.fight.fx
	at=(Vector2(cell)+Vector2.ONE*.5)*LandMap.CELL
	position=Vector3(at.x,sim.stage.map.height_at(at),at.y)
	if fx:
		if fire.is_empty():
			fire=fx.profile("firebird",0).status.particles[0].duplicate(true)
			for k in fire.keys(): if str(k).begins_with("pm_") or str(k)=="_mesh": fire.erase(k)
			fire.merge({"box":[1.7,.1,1.7],"amount":34,"lifetime":.7,"scale":[.35,.9,.3],"speed":1.2},true)
		flames=fx._particles_for(fire,"scorch",1.)
		flames.global_position=position+Vector3.UP*.15
		flames.amount_ratio=1.
		flames.emitting=true
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	cloud.mesh=Burn.quad()
	cloud.instance_count=PUFFS
	cloud.visible_instance_count=0
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=cloud
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin=8.
	add_child(batch)

func again(): age=minf(age,LIFE*.25)      # the flame is still on it

# The flames go back to the pool of vfx.
func put_out():
	if flames and is_instance_valid(flames) and is_instance_valid(fx):
		flames.emitting=false
		fx._free_particles(flames)
	flames=null
func _exit_tree(): put_out()

func _process(dt):
	if sim.paused: return
	age+=dt
	if age>=LIFE:
		queue_free()
		return
	var seen:bool=sim.vision==null or sim.vision.lit(sim.player,at)>0
	visible=seen
	if flames:
		flames.visible=seen
		flames.amount_ratio=clampf((FLAMES_FOR-age)/.8,0.,1.)
		if age>=FLAMES_FOR: put_out()
	if not seen: return
	var n=0
	for i in PUFFS:
		var part=fposmod(age/1.8+i*.618,1.)
		var seat=Vector3(sin(i*2.4),0,cos(i*2.4))*(.3+.22*(i%6))
		var size=.5+part*1.3
		var grey=Color(.03,.027,.028).lerp(Color(.2,.18,.17),part)
		cloud.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size,1)),seat+Vector3.UP*(.3+part*2.2)))
		cloud.set_instance_custom_data(n,Color(grey.r,grey.g,grey.b,(1.-part)*.5*clampf((LIFE-age)/1.2,0.,1.)*clampf(age*2.,0.,1.)))
		n+=1
	cloud.visible_instance_count=n
