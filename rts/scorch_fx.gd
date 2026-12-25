extends Node3D
# A cell of ground that a scorching flame has burnt out (perk of the Flamethrower): flames for a moment, then smoke. The same
# puffs as on a burning building (burn.gd), nothing new is drawn. Only with a picture; the player sees it only where he sees.
const Burn=preload("res://rts/burn.gd")
const MOST=24              # no more fires at once than this: a wide burn needs no more to read as one
const PUFFS=14
const LIFE=4.
var sim
var at=Vector2.ZERO
var age=0.
var cloud=MultiMesh.new()

func start(match_,cell:Vector2i):
	sim=match_
	at=(Vector2(cell)+Vector2.ONE*.5)*LandMap.CELL
	position=Vector3(at.x,sim.stage.map.height_at(at),at.y)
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

func _process(dt):
	if sim.paused: return
	age+=dt
	if age>=LIFE:
		queue_free()
		return
	visible=sim.vision==null or sim.vision.lit(sim.player,at)>0
	if not visible: return
	var n=0
	for i in PUFFS:
		var flame=i<8 and age<LIFE*.6
		var life=.8 if flame else 1.8
		var part=fposmod(age/life+i*.618,1.)
		# spread over the cell, each puff from its own spot
		var seat=Vector3(sin(i*2.4),0,cos(i*2.4))*(.3+.24*(i%6))
		var p=seat+Vector3.UP*(.15+part*(.9 if flame else 2.4))
		var size=(1.3*(1.-part)+.25) if flame else (.7+part*1.6)
		var c=Color(3.9,1.23,.035).lerp(Color(1.26,.045,.004),sqrt(part)) if flame else Color(.03,.027,.028).lerp(Color(.2,.18,.17),part)
		var fade=clampf((LIFE-age)/1.2,0.,1.)
		var alpha=((1.-part*part) if flame else (1.-part)*.7)*fade
		cloud.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size*(1.4 if flame else 1.),1)),p))
		cloud.set_instance_custom_data(n,Color(c.r,c.g,c.b,alpha))
		n+=1
	cloud.visible_instance_count=n
