extends Node3D
# A building goes down: a flash, it sinks, scraps fly and lie for a while. Parts are those of destroy.gd.
const Destroy=preload("res://destroy.gd")
const Burn=preload("res://rts/burn.gd")
const LIFE=16.
const PUFFS=48
var body:Node3D
var sim
var time=0.
var half=4.
var tall=5.
var debris=[]
var cloud=MultiMesh.new()
var light=OmniLight3D.new()
var rng=RandomNumberGenerator.new()
var rest:Vector3
var keep=false          # the node of the headquarters belongs to the stage

func start(u,match_):
	sim=match_
	body=u.body
	keep=u.kind=="hq"
	half=u.half
	tall=u.tall
	rest=body.position
	position=rest
	rng.seed=u.id
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	cloud.mesh=Burn.quad()
	cloud.instance_count=PUFFS
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=cloud
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin=24.
	add_child(batch)
	light.light_color=Color("ff8027")
	light.omni_range=14.
	light.position.y=3.
	add_child(light)
	for i in 34:
		var m=MeshInstance3D.new()
		m.mesh=Destroy.scrap(i)
		m.material_override=Destroy.metal(i,Color("d8d2c2"))
		var size=rng.randf_range(1.4,2.8)*half/4.
		m.scale=Vector3.ONE*size
		m.rotation=Vector3(rng.randf()*TAU,rng.randf()*TAU,0)
		add_child(m)
		m.position=Vector3(rng.randf_range(-half,half)*.6,rng.randf_range(.5,tall*.7),rng.randf_range(-half,half)*.6)
		var out=Vector3(m.position.x,0,m.position.z).normalized()
		debris.append([m,out*rng.randf_range(2.,7.)+Vector3.UP*rng.randf_range(3.,9.),0,size])
	draw()

func drop():
	if not is_instance_valid(body): return
	body.hide()
	body.position=rest
	body.rotation.z=0.
	if not keep: body.queue_free()
	body=null
func _exit_tree(): drop()

func draw():
	var n=0
	for i in PUFFS:
		var start=(i%8)*.05+(i/8)*.12
		var age=(time-start)/(1.1+.25*(i%5))
		if age<0. or age>1.: continue
		var d=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var fire=i<20
		var p=d*half*(.2+.12*(i%6))*(1.+age)+Vector3.UP*(1.+age*(3. if fire else 5.5))
		var size=(3.2*(1.-age*age) if fire else 1.8+age*3.)*half/4.
		var c=Color(4.5,1.58,.16).lerp(Color(1.32,.08,.008),age) if fire else Color(.19,.16,.13).lerp(Color(.32,.29,.25),age)
		cloud.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size,1)),p))
		cloud.set_instance_custom_data(n,Color(c.r,c.g,c.b,1.-age*age))
		n+=1
	cloud.visible_instance_count=n
	light.light_energy=9.*exp(-time*3.)
	light.visible=time<1.5

func _process(dt):
	if sim.paused: return
	time+=dt
	draw()
	if is_instance_valid(body):
		var sink=smoothstep(.05,1.3,time)
		body.position=rest+Vector3(.12*sin(time*47.)*(1.-sink),-(tall+1.)*sink,0)
		body.rotation.z=.08*sink
		if sink>=1.:
			drop()
	for b in debris:
		var m=b[0]
		if time>LIFE-2.: m.scale=Vector3.ONE*b[3]*maxf(.001,(LIFE-time)/2.)
		if b[2]>=3: continue
		b[1].y-=dt*21.
		m.position+=b[1]*dt
		m.rotate_x(dt*8.)
		var h=sim.stage.map.height_at(Vector2(position.x+m.position.x,position.z+m.position.z))-position.y
		if m.position.y<h+.15 and b[1].y<0.:
			m.position.y=h+.15
			b[1]*=Vector3(.5,-.3,.5)
			b[2]+=1
			if b[2]==3: m.rotation=Vector3(0,m.rotation.y,0)
	if time>=LIFE: queue_free()
