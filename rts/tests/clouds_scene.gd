extends "res://rts/tests/kit.gd"
# Shadows of clouds (rts/clouds): auto/run.ps1 clouds <what> -> RTS_RUN_DIR/clouds/*.png. Every pair is one frozen moment.
#   looks   the same place without them, with them, and with the other way tried: a dithered sheet that casts a real shadow
#   tanks   three tanks of every side in the open and in the middle of a shadow; TANK lines say where the roof and the side are
#   hours   morning, day, sunset, night, always without and with
#   far     the widest view, eight moments eight seconds apart
#   same    one frame with the switch off, to lay over the same frame of a branch without clouds
#   shiver  the still field, 24 frames in a row
#   film    even frames without, odd frames with, tanks drive through
const Sight=preload("res://rts/ui/sight.gd")
const Contact=preload("res://rts/contact.gd")
const KITS=[["viking","twins"],["hunter","smoky"],["mammoth","thunder"]]
const TIMES={"morning":["dawn",.62],"day":["day",.5],"sunset":["dusk",.36],"night":["night",.5]}
var folder:String
var clouds
var sheet=[]

func _initialize(): go.call_deferred()

func go():
	var what=OS.get_cmdline_user_args()[0]
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/clouds/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	world=World.new()
	world.map_name=map_name
	# tanks yellow: the other two sides
	var lobby=preload("res://rts/ui/lobby.gd").new()
	lobby.preset("1x1")
	for i in lobby.maps.size(): if lobby.maps[i].id==map_name: lobby.map=i
	var sides=lobby.sides().duplicate(true)
	var crew=["yellow","purple"] if "yellow" in OS.get_cmdline_user_args() else ["green","cyan"]
	for i in 2: sides[i].faction=crew[i]
	world.crew=crew
	root.add_child(world)
	await world.build()
	Contact.light(world.sun,world.cam.environment,2)
	s=Session.new()
	s.day_mode="cycle" if what=="hours" else "day"
	root.add_child(s)
	s.start(world,"duel",0,sides)
	s.set_process(false)
	world.set_process(false)
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	clouds=s.get("clouds")
	if clouds: clouds.set_process(false)
	print("T map ",world.map.org," size ",Vector2(world.map.gx-1,world.map.gz-1)*LandMap.STEP)
	base()
	await call(what)
	print("END clouds ",what)
	quit()

func base():
	for team in 2:
		rich(team,4000.,300.)
		for type in ["powerplant","separator","factory"]:
			var c=cell(type,team)
			if c.x!=-999: put(team,type,c)
	run(20.)

func beat(dt:=1./60.):       # one frame of the world by hand
	s.advance(dt)
	world._process(dt)
func frames(n:int): for i in n: await process_frame
func eye(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size
	s.cam.place()
func shot(file:String):
	if clouds: clouds.place()
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file+".png")
	print("SHOT ",folder+file)
func pair(file:String):
	clouds.on=false
	await shot(file+"_off")
	clouds.on=true
	await shot(file+"_on")

# The moment when the middle of some cloud comes nearest to this place (or, for a sunny one, when none is near).
func moment(at:Vector2,shade:=true,from:=0.,size_from:=0.)->float:
	var best=INF if shade else -INF
	var out=from
	for i in 1200:
		var t=from+i*.5
		var near=INF
		for q in clouds.list:
			if q[0].size.x<size_from: continue
			var p:Vector2=q[1]+clouds.WIND*t-at
			p=Vector2(wrapf(p.x,-clouds.SIDE*.5,clouds.SIDE*.5),wrapf(p.y,-clouds.SIDE*.5,clouds.SIDE*.5))
			near=minf(near,p.length()-(0. if shade else q[0].size.x*.5))
		if (shade and near<best) or (not shade and near>best):
			best=near
			out=t
	print("T ","shade" if shade else "sun"," at ",out,", metres to the middle or rim ",snappedf(best,.1))
	return out

func meadow()->Vector2: return sim.field.settle(hq().at+hq().get_meta("front")*42.,6.)
func platoon(at:Vector2,team:int,n:int):
	var out=[]
	for i in n: out.append(sim.spawn_tank(team,KITS[i%3]+[1,1],at+Vector2((i%3)*5.-5.,(i/3)*5.),Vector2(1,.35)))
	return out.filter(func(u): return u!=null)

func looks():
	var at=hq().at+hq().get_meta("front")*22.
	platoon(at,0,6)
	run(1.)
	for i in 4: beat()
	sim.paused=true
	eye(at,46.)
	clouds.clock=moment(at,true,0.,70.)
	await frames(30)
	await pair("base")
	clouds.on=false
	cast()
	await shot("base_cast")
	eye(at,20.)
	await shot("near_cast")
	for n in sheet: n.queue_free()
	await pair("near")
	at=meadow()
	eye(at,34.)
	clouds.clock=moment(at,true,0.,70.)
	await pair("meadow")

# The other way: every cloud is a sheet high above that lets through a part of the points of the shadow map.
func cast():
	var sh=Shader.new()
	sh.code="""shader_type spatial;
render_mode cull_disabled,unshaded;
uniform sampler2D cloud:filter_linear_mipmap,repeat_disable;
uniform float power=.62;
float b2(vec2 p){p=floor(p);return fract(p.x*.5+p.y*p.y*.75);}
float b4(vec2 p){return b2(p*.5)*.25+b2(p);}
void fragment(){if(texture(cloud,UV).a*power<=b4(FRAGCOORD.xy*.5)*.25+b2(FRAGCOORD.xy)+.03) discard;}
"""
	clouds.place()
	var ray:Vector3=-world.sun.global_basis.z
	for q in clouds.list:
		var n=MeshInstance3D.new()
		var flat=PlaneMesh.new()
		flat.size=Vector2(q[0].size.x,q[0].size.z)
		n.mesh=flat
		n.material_override=ShaderMaterial.new()
		n.material_override.shader=sh
		n.material_override.set_shader_parameter("cloud",q[0].texture_albedo)
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		world.add_child(n)
		n.global_transform=q[0].global_transform
		n.global_position-=ray*(30./-ray.y)
		sheet.append(n)

func tanks():
	var at=meadow()
	var all=[]
	for team in sim.sides.size():
		for u in platoon(at+Vector2(0,team*6.-9.),team,3): all.append([u,team])
	run(.3)
	for i in 3: beat()
	sim.paused=true
	eye(at,24.)
	await frames(30)
	for q in all:
		var b:Node3D=q[0].body
		var side:Vector3=b.global_basis.x.normalized()
		if side.dot(world.cam.global_basis.z)<0.: side=-side
		var low=world.cam.unproject_position(b.global_position+side*b.width*.52+Vector3.UP*.75)
		var high=world.cam.unproject_position(b.global_position+Vector3.UP*2.)
		print("T TANK ",world.crew[q[1]] if q[1]<world.crew.size() else q[1]," roof ",int(high.x)," ",int(high.y)," side ",int(low.x)," ",int(low.y))
	clouds.clock=moment(at,false)
	await pair(world.crew[0]+"_sun")
	clouds.clock=moment(at,true,0.,90.)
	await pair(world.crew[0]+"_shade")
	# the ground alone, so that the machines can be cut out
	for q in all: q[0].body.visible=false
	await shot(world.crew[0]+"_none")

func hours():
	var at=hq().at+hq().get_meta("front")*24.
	platoon(at,0,6)
	run(1.)
	for i in 4: beat()
	sim.paused=true
	eye(at,46.)
	clouds.clock=moment(at,true,0.,70.)
	for name in TIMES:
		var d=sim.day
		var t=0.
		for p in d.PHASES:
			if p==TIMES[name][0]: break
			t+=float(d.rules.length[p])
		d.clock=t+float(d.rules.length[TIMES[name][0]])*TIMES[name][1]-float(d.rules.start)
		sim.daylight=d.daylight()
		await frames(20)
		print("T ",name," strength ",snappedf(clouds.strength(),.001))
		await pair("hour_"+name)

func far():
	sim.paused=true
	eye(Vector2.ZERO,62.)
	clouds.on=false
	await frames(20)
	await shot("far_off")
	clouds.on=true
	for i in 8:
		clouds.clock=i*8.
		await shot("far_%d"%i)

func same():
	platoon(meadow(),0,6)
	run(1.)
	for i in 4: beat()
	sim.paused=true
	if clouds: clouds.on=false
	eye(meadow(),46.)
	await frames(60)
	await shot("same")

func shiver():
	var at=meadow()
	platoon(at,0,6)
	run(1.)
	for i in 4: beat()
	sim.paused=true
	eye(at,24.)
	var from=moment(at+Vector2(14,10),true,0.,70.)
	await frames(30)
	for i in 24:
		clouds.clock=from+i/60.
		await shot("shiver_%02d"%i)

func film():
	var seconds=float(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args()[1]!="" else 14.
	var at=meadow()
	var team=platoon(at-hq().get_meta("front")*16.,0,6)
	run(1.)
	eye(at,40.)
	clouds.clock=moment(at,true,0.,75.)-seconds*.5
	issue(team,{"type":"move","point":at+hq().get_meta("front")*10.})
	for i in 40: await process_frame
	print("T film starts at frame ",Engine.get_frames_drawn())
	for i in int(seconds*30.):
		beat(1./30.)
		clouds.clock+=1./30.
		for yes in [false,true]:
			clouds.on=yes
			clouds.place()
			await process_frame
