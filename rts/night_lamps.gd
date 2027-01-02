extends Node
# Lights of the night without lights: head lamps of the machines, glow around crystals and houses.
# Every lamp is a painted quad in one small picture of the whole map (half a metre a dot, night_light.gd), all of them
# in a single draw; one pass over the frame then lights whatever stands under them: ground, tanks, trees, rocks.
# Sixty machines cost the same as one. By day nothing of it runs.
const Light=preload("res://rts/night_light.gd")
const SHAPE=16                 # floats per lamp
var stage
var sim
var cfg:Dictionary
var light                      # the pass, goes into the compositor of the camera
var bulbs=MultiMeshInstance3D.new()
var fixed=[]                   # deposits: they never move
var on={}                      # unit id -> how bright its lamps burn, they are switched on one by one
var last=0
var data=PackedFloat32Array()
var inks=[]                    # linear colour of every side
var spent=0                    # microseconds of the last frame, for the bench

func start(main,match_,settings:Dictionary):
	stage=main
	sim=match_
	sim.unit_gone.connect(func(u): on.erase(u.id))
	cfg=settings
	inks=range(sim.sides.size()).map(func(n): return sim.lamp(n).srgb_to_linear())
	light=Light.new()
	light.setup(stage.map)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	var quad=QuadMesh.new()
	quad.material=ShaderMaterial.new()
	quad.material.shader=preload("res://rts/bulb.gdshader")
	mm.mesh=quad
	mm.instance_count=512
	mm.visible_instance_count=0
	bulbs.multimesh=mm
	bulbs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulbs.custom_aabb=AABB(Vector3(-400,-20,-400),Vector3(800,80,800))
	bulbs.visible=false
	stage.add_child(bulbs)
	join()

# The camera has one compositor; the fog makes its own later and calls this again. Lamps go under the fog.
func join():
	var c=stage.cam.compositor
	if c==null:
		c=Compositor.new()
		stage.cam.compositor=c
	var list=c.compositor_effects
	if light in list: return
	list.push_front(light)
	c.compositor_effects=list

func put(at:Vector2,dir:Vector2,long:float,wide:float,high:float,kind:float,c:Color,power:float):
	var i:=room
	room+=SHAPE
	if room>data.size(): data.resize(room+SHAPE*64)       # the last five stay empty
	data[i]=at.x
	data[i+1]=at.y
	data[i+2]=dir.x
	data[i+3]=dir.y
	data[i+4]=long
	data[i+5]=wide
	data[i+6]=high
	data[i+7]=kind
	data[i+8]=c.r*power
	data[i+9]=c.g*power
	data[i+10]=c.b*power
var room:=0                    # floats of `data` in use
var bulb=PackedFloat32Array()  # the same for the glass of the head lamps: 12 of a transform and a colour each

func renew(night:float,day_light:Color):
	if night<=0.:
		light.count=0
		bulbs.visible=false
		return
	var from=Time.get_ticks_usec()
	room=0
	var map=stage.map
	var org:Vector2=map.org
	var now=Time.get_ticks_msec()
	var dt=minf(.1,(now-last)/1000.)
	last=now
	var focus=stage.cam.position-stage.cam.basis.z*(stage.cam.position.y/maxf(.1,stage.cam.basis.z.y))
	var near=stage.cam.size*1.25+16.
	var middle=Vector2(focus.x,focus.z)
	var head=cfg.head
	var warm=Color(head.colour[0],head.colour[1],head.colour[2])
	var mm:MultiMesh=bulbs.multimesh
	var most:=mm.instance_count
	if bulb.size()!=most*16: bulb.resize(most*16)
	var n:=0
	var far:float=near*near
	var head_long:float=head.long
	var head_wide:float=head.wide
	var head_power:float=head.power
	var round_radius:float=cfg.round.radius
	var round_power:float=cfg.round.power
	var turn:float=dt*3.
	for u in sim.units.values():
		var p:Vector2=u.pos()
		var body=u.body
		if p.distance_squared_to(middle)>far or not body.visible: continue
		var ink:Color=inks[u.team]
		if u.m==null:
			if u.progress<1.: continue
			var power=float(cfg.house.power)*night
			put(p-org,Vector2.RIGHT,u.half*cfg.house.radius,u.half*cfg.house.radius,map.ground(p),0.,ink.lerp(Color(1,.8,.5),.35),power)
			continue
		# each one switches on in its own moment
		var want=smoothstep(.10+.05*(u.id%7),.30+.05*(u.id%7),night)
		var k:float=move_toward(on.get(u.id,want),want,turn)
		on[u.id]=k
		if k<=0.: continue
		var tank:bool=u.c!=null
		var b:Basis=body.basis
		var stand:Vector3=body.position
		var ahead:=-b.z
		var dir:=Vector2(ahead.x,ahead.z).normalized()
		p=Vector2(stand.x,stand.z)
		var nose:float=body.length_z*.5 if tank else (body.see_reach if "see_reach" in body else body.reach)
		var arm:float=body.width*.5*.62 if tank else (body.see_arm if "see_arm" in body else body.arm)*.8
		var up:float=body.height*.62 if tank else 1.05
		var high:=stand.y
		var tone=warm.lerp(ink,head.side)
		# an own hull says where its lamps are; they lean and bounce with its picture
		var own:PackedVector3Array=body.lamps if tank or "lamps" in body else PackedVector3Array()
		var picture:Transform3D=(body.visual if tank else body.rig).global_transform if own else Transform3D.IDENTITY
		var front:float=(picture*own[0]-stand).dot(ahead) if own else nose*.8
		put(p+dir*front-org,dir,head_long,head_wide,high,1.,tone,head_power*k)
		put(p-org,dir,round_radius,round_radius,high,0.,ink.lerp(Color.WHITE,.25),round_power*k)
		for s in [-1.,1.]:
			if n>=most: break
			var at:=picture*own[int(s>0.)] if own else stand+b*Vector3(arm*s,up,-nose-.02)
			var i:=n*16
			bulb[i]=b.x.x
			bulb[i+1]=b.y.x
			bulb[i+2]=b.z.x
			bulb[i+3]=at.x
			bulb[i+4]=b.x.y
			bulb[i+5]=b.y.y
			bulb[i+6]=b.z.y
			bulb[i+7]=at.y
			bulb[i+8]=b.x.z
			bulb[i+9]=b.y.z
			bulb[i+10]=b.z.z
			bulb[i+11]=at.z
			bulb[i+12]=tone.r
			bulb[i+13]=tone.g
			bulb[i+14]=tone.b
			bulb[i+15]=k
			n+=1
	if n: mm.buffer=bulb                       # all of them in one go instead of two calls for each
	mm.visible_instance_count=n
	bulbs.visible=n>0
	var ore=cfg.ore
	var blue=Color(ore.colour[0],ore.colour[1],ore.colour[2])
	for d in sim.works.deposits.list:
		if d.dead or d.at.distance_squared_to(middle)>far: continue
		put(d.at-org,Vector2.RIGHT,d.r+3.2,d.r+3.2,map.ground(d.at),0.,blue,ore.power*night*(1. if d.endless else .45+.55*d.left/d.full))
	# the objects with buffs: their own light on the landing, the lighthouse turns its beam
	var objects=sim.objects.picture if sim.objects else null
	if objects:
		for q in objects.lights():
			if q[0].distance_squared_to(middle)>far: continue
			put(q[0]-org,Vector2.RIGHT,q[1],q[1],map.ground(q[0]),0.,q[2],q[3]*.62*night)
			if q[4]!=Vector2.ZERO: put(q[5]-org,q[4],24.,5.,map.ground(q[5])+1.,1.,q[2],q[3]*.55*night)
	light.push(data,room/SHAPE,day_light)
	spent=Time.get_ticks_usec()-from

func finish():
	light.count=0
	if stage.cam.compositor:
		var list=stage.cam.compositor.compositor_effects
		list.erase(light)
		stage.cam.compositor.compositor_effects=list
	bulbs.queue_free()
