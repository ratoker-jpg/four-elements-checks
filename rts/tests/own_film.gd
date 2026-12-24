extends "res://rts/tests/kit.gd"
# Fifteen seconds of one own tank in the real match: road, grass, turn, two shots, its end. RTS_OWN_TANKS=1 auto/run.ps1 own_film -> RTS_RUN_DIR/own.avi
const LENGTH=16.
var hero
var foe
var line=[]
var clock=0.
var stage_=0
var frame=0
var had=0.
var shots=0
var before=0       # those on the way do not count
var shot_at=0.
var ended=0.
var spot=Vector2.ZERO

static var KIT:=(OS.get_environment("RTS_KIT") if OS.has_environment("RTS_KIT") else "viking,thunder").split(",")      # hull,gun
func _initialize(): go.call_deferred()

# A straight run with a road across it and room at the end for a turn.
func find()->Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var best=[]
	var most=-1.
	for i in 20000:
		var a=Vector2(rng.randf_range(-60,60),rng.randf_range(-60,60))
		var d=Vector2.from_angle(rng.randf()*TAU)
		var score=0.
		var last=""
		for k in 25:
			var p=a+d*k
			var side=d.orthogonal()*1.6
			if not (world.map.open_at(p) and world.map.open_at(p+side) and world.map.open_at(p-side)) or world.map.surface_at(p) in ["water","ford","bridge"]:
				score=-1.
				break
			var key=world.map.surface_at(p)
			if key!=last: score+=3.
			if key=="road": score+=.25
			last=key
		if score>most:
			var e=a+d*23.
			var w=e+d.rotated(1.9)*10.
			score+=9.*absf(d.rotated(1.9).dot(Vector2(.707,-.707)))      # the gun fires across the picture, so its recoil shows
			if score<=most or not world.map.open_at(w) or not world.map.open_at(w+d.rotated(1.9)*12.): continue
			var clean=clear_view(w,9.) and clear_view(e.lerp(w,.5),9.)
			var k=0.
			while clean and k<=23.:
				clean=clear_view(a+d*k,9.)
				k+=2.
			if clean:
				most=score
				best=[a,e,w,w+d.rotated(1.9)*10.]
	print("SHOT way ",best," score ",most)
	return best

# Nothing tall between the place and the camera, which looks from +x +z.
func clear_view(p:Vector2,far:float)->bool:
	var k=1.5
	while k<far:
		for side in [-3.,0.,3.]:
			if not world.map.open_at(p+Vector2(.707,.707)*k+Vector2(.707,-.707)*side): return false
		k+=1.5
	return true

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode=OS.get_environment("RTS_HOUR") if OS.has_environment("RTS_HOUR") else "day"
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	line=find()
	hero=sim.spawn_tank(0,[KIT[0],KIT[1],int(OS.get_environment("RTS_LEVEL")),int(OS.get_environment("RTS_LEVEL"))],line[0],(line[1]-line[0]).normalized())
	foe=sim.spawn_tank(1,[KIT[0],KIT[1],int(OS.get_environment("RTS_LEVEL")),int(OS.get_environment("RTS_LEVEL"))],line[3],(line[2]-line[3]).normalized())
	for u in [hero,foe]:
		u.body.max_hp*=100.
		u.body.hp=u.body.max_hp
	issue([foe],{"type":"stop"},false,1)
	s.cam.size=8.5
	s.cam.goal_size=8.5
	issue([hero],{"type":"move","point":line[1]})
	issue([hero],{"type":"move","point":line[2]},true)
	process_frame.connect(tick)

func tick():
	clock+=1./60.
	if ended>0.:
		s.cam.look_at_point(spot,false)
		if clock>ended+4.3:
			process_frame.disconnect(tick)
			print("END film")
			quit()
		return
	var b=hero.body
	var ahead=Vector2(b.position.x,b.position.z)+Vector2(-b.basis.z.x,-b.basis.z.z)*clampf(b.speed*.22,0.,1.6)
	spot=ahead
	s.cam.look_at_point(ahead,clock<.1)
	frame+=1
	if frame%6==0 and b.cooldown>0.: print("LIFE ",snappedf(clock,.01)," cooldown ",snappedf(b.cooldown,.01)," gun ",b.gun_life.snapped(Vector4.ONE*.01)," hull ",b.hull_life.snapped(Vector4.ONE*.01)," visible ",b.visible)
	if stage_==0 and clock>4. and absf(b.speed)<.2:
		stage_=1
		before=shots
		issue([hero],{"type":"attack","target":foe})
	if b.cooldown>had+.5:
		shots+=1
		shot_at=clock
	had=b.cooldown
	# after its second shot the next hit is the last one
	if stage_==1 and shots-before>=2 and clock-shot_at>.5:
		stage_=2
		b.hp=1.
	if stage_==2 and clock-shot_at>1.5 and b.alive: sim.fight.damage(b,1e9,sim.fight.of[foe.body])
	if not b.alive:
		ended=clock
		print("SHOT the end at ",snappedf(clock,.1)," shots ",shots)
	if clock>LENGTH:
		process_frame.disconnect(tick)
		print("END film")
		quit()
