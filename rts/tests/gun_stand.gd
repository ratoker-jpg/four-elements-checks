extends "res://rts/tests/economy_test.gd"
# Brief 445: one gun against one target that does not shoot, under rules S. Measures what the gun really does:
# damage, the share of the time it pours, why it is silent, what it does to itself.
#   godot --headless --path . --script rts/tests/gun_stand.gd -- <gun>.<modification>      e.g. vulcan.0
# Lines with two spaces are the table: they are kept in the result of a run on GitHub. The scene is flat, the attacker
# stands, the target stands or drives across the line of fire to and fro. "lay": how the turret is laid, "game" is
# rules.json as it is, "led" adds the gun to rules.json "aim" "only" (lead and window, as for Smoky and Railgun).
const RulesMode=preload("res://rts/rules_mode.gd")
const SECONDS:=20.
const SWEEP:=8.          # metres to each side the moving target drives
const SPEED:=5.          # its speed, metres a second
const AT:=[6.,12.,20.]

var rows:={}             # "distance.motion.lay" -> measures

func go():
	RulesMode.use("s")
	await stage()
	var args=OS.get_cmdline_user_args()
	var part:PackedStringArray=(args[0] if args.size()>0 and args[0]!="" else "vulcan.0").split(".")
	var gun:=part[0]
	var level:=part[1].to_int()
	for lay in ["game","led"]:
		for d in AT:
			for moving in [false,true]:
				rows["%d.%s.%s"%[int(d),"go" if moving else "stand",lay]]=await shoot(gun,level,d,moving,lay)
	print("  ",gun," M",level,": distance | target | lay | damage/s | table at that distance | share of table | pours % | silent: aim % / heat % / spin-up % | self damage/s | first shot s")
	for key in rows:
		var q:Dictionary=rows[key]
		var k:PackedStringArray=key.split(".")
		print("  %s M%d | %s m | %s | %s | %.1f | %.1f | %.0f%% | %.0f | %.0f / %.0f / %.0f | %.1f | %.2f"%[gun,level,k[0],k[1],k[2],q.dps,q.table,100.*q.dps/maxf(q.table,.01),q.pours,q.aim,q.heat,q.spin,q.self_,q.first])
	checks(gun,level)
	print("END PASS ",passed," BAD ",failed)
	quit()

# What the stand has to show for a gun that works: before brief 445 the spinning gun and the twins never fired at a
# driving target (0 % of the time). The slow turret of M0 holds the spinning gun back on its own, so more than half of
# the time is asked of M3 alone.
func checks(gun:String,level:int):
	for d in AT:
		var still:Dictionary=rows["%d.stand.game"%int(d)]
		var going:Dictionary=rows["%d.go.game"%int(d)]
		if gun=="vulcan":
			ok("vulcan pours at a standing target at %d m more than half of the time"%int(d),still.pours>50.,"%.0f%%"%still.pours)
			ok("vulcan fires at a driving target at %d m"%int(d),going.pours>5.,"%.0f%%"%going.pours)
			if level==3: ok("vulcan M3 pours at a driving target at %d m more than half of the time"%int(d),going.pours>50.,"%.0f%%"%going.pours)
		elif gun=="twins" and still.pours>0.:
			ok("twins fire at a driving target at %d m"%int(d),going.pours>5.,"%.0f%%"%going.pours)

func shoot(gun:String,level:int,far:float,moving:bool,lay:String)->Dictionary:
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(far*.5,0)
	var me=tank(0,from,gun,"hornet",level)
	var foe=tank(1,from+Vector2(far,0),"smoky","hornet",level)
	var f=sim.fight
	if lay=="led":
		f.aim=f.aim.duplicate(true)
		if not gun in f.aim.only: f.aim.only.append(gun)
	issue([me],{"type":"hold"})
	issue([foe],{"type":"hold"},false,1)
	var start:Vector2=foe.m.p
	var step_:=1./25.                 # the tick of the matches of the arena
	var t:=0.
	var way:=1.
	var at:=0.
	var hp:float=foe.body.hp
	var own:float=me.body.hp
	var pours:=0
	var silent:={"aim":0,"heat":0,"spin":0}
	var first:=-1.
	var n:=0
	var seen_d:=0.
	while t<SECONDS:
		if moving:
			at+=way*SPEED*step_
			if absf(at)>=SWEEP: way=-way
			put_at(foe,start+Vector2(0,at),Vector2(0,way))
		foe.body.cooldown=1e9
		var shots:int=me.c.shots
		sim.step(step_)
		t+=step_
		n+=1
		seen_d+=me.body.position.distance_to(foe.body.position)
		if me.c.shots>shots:
			pours+=1
			if first<0.: first=t
		elif me.c.pause: silent.heat+=1
		else:
			var v:Vector3=foe.body.position-me.body.position
			var off:=absf(wrapf(atan2(-v.x,-v.z)-me.body.rotation.y-me.body.turret.rotation.y,-PI,PI))
			if me.body.spin<.999 and me.body.spin>0. and off<atan2(foe.body.width,v.length()): silent.spin+=1
			else: silent.aim+=1
	var dmg:float=hp-foe.body.hp
	var table:float=me.body.damage*me.body.falloff(seen_d/n)
	# a gun of single shots: its table is a shot every reload
	if gun!="vulcan": table/=maxf(.01,float(me.body.stats.get("reload",1.)))
	var out:={"dps":dmg/SECONDS,"table":table,"pours":100.*pours/n,"aim":100.*silent.aim/n,"heat":100.*silent.heat/n,"spin":100.*silent.spin/n,"self_":(own-me.body.hp)/SECONDS,"first":first}
	await close()
	return out

func put_at(u,p:Vector2,dir:Vector2):
	u.m.p=p
	u.m.v=dir*SPEED
	u.anchor=p
	u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	u.body.rotation.y=atan2(-dir.x,-dir.y)
