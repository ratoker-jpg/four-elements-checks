extends "res://rts/tests/economy_test.gd"
# Briefs 445 and 452: one gun against one target that does not shoot, under rules S. Measures what the gun really does:
# damage, the share of the time it pours (for a gun of single shots: the shots), why it is silent, what it does to itself.
#   godot --headless --path . --script rts/tests/gun_stand.gd -- <gun>.<modification>[.bank][,...]   e.g. vulcan.0,ricochet.3.bank
# Lines with two spaces are the table: they are kept in the result of a run on GitHub. The scene is flat, the attacker
# stands, the target stands or drives across the line of fire to and fro. "lay": how the turret is laid, "old" is
# rules.json "aim" "only" without the five guns of brief 452 (as it was before it), "game" is rules.json as it is.
# ".bank": a wall between the two, a second one beside them: the Ricochet can only hit off the second.
# Only a standing target there and one that drives a little to and fro.
const RulesMode=preload("res://rts/rules_mode.gd")
const SECONDS:=20.
const SWEEP:=8.          # metres to each side the moving target drives
const SPEED:=5.          # its speed, metres a second
const AT:=[6.,12.,20.]
const NEW:=["vulcan","twins","thunder","shotgun","ricochet"]
const BANK_AT:=8.        # the distance of the scene with the walls, the wall beside them this far off the line
const BANK_SIDE:=4.

var rows:={}             # "distance.motion.lay" -> measures

func go():
	RulesMode.use("s")
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts:PackedStringArray=(args[0] if args.size()>0 and args[0]!="" else "vulcan.0").split(",")
	for name in parts:
		var part:PackedStringArray=name.split(".")
		var gun:=part[0]
		var level:=part[1].to_int()
		var bank:=part.size()>2
		rows={}
		var at:=[BANK_AT] if bank else AT
		for lay in ["old","game"]:
			for d in at:
				for moving in [false,true]:
					rows["%d.%s.%s"%[int(d),"go" if moving else "stand",lay]]=await shoot(gun,level,d,moving,lay,bank)
		print("  ",gun," M",level,(" off a wall" if bank else ""),": distance | target | lay | damage/s | table at that distance | share of table | pours % | shots | silent: aim % / heat % / spin-up % | self damage/s | first shot s")
		for key in rows:
			var q:Dictionary=rows[key]
			var k:PackedStringArray=key.split(".")
			print("  %s M%d%s | %s m | %s | %s | %.1f | %.1f | %.0f%% | %.0f%% | %d | %.0f / %.0f / %.0f | %.1f | %.2f"%[gun,level," bank" if bank else "",k[0],k[1],k[2],q.dps,q.table,100.*q.dps/maxf(q.table,.01),q.pours,q.shots,q.aim,q.heat,q.spin,q.self_,q.first])
		checks(gun,level,at,bank)
	print("END PASS ",passed," BAD ",failed)
	quit()

# What the stand has to show for a gun that works: before brief 445 the spinning gun and the twins never fired at a
# driving target (0 % of the time). The slow turret of M0 holds the spinning gun back on its own, so more than half of
# the time is asked of M3 alone. Brief 452: at a standing target no gun does less than before it, at a driving one the
# five do no less, and somewhere clearly more.
func checks(gun:String,level:int,at:Array,bank:bool):
	var title:="%s M%d%s"%[gun,level," off a wall" if bank else ""]
	var gained:=false
	for d in at:
		var still:Dictionary=rows["%d.stand.game"%int(d)]
		var going:Dictionary=rows["%d.go.game"%int(d)]
		var was_still:Dictionary=rows["%d.stand.old"%int(d)]
		var was_going:Dictionary=rows["%d.go.old"%int(d)]
		ok("%s at %d m, standing target: no less damage than before"%[title,int(d)],still.dps>=was_still.dps*.97,"%.1f -> %.1f"%[was_still.dps,still.dps])
		ok("%s at %d m, driving target: no less damage than before"%[title,int(d)],going.dps>=was_going.dps*.97,"%.1f -> %.1f"%[was_going.dps,going.dps])
		if going.dps>was_going.dps*1.3 and going.dps>was_going.dps+1.: gained=true
		if gun=="vulcan":
			ok("vulcan pours at a standing target at %d m more than half of the time"%int(d),still.pours>50.,"%.0f%%"%still.pours)
			ok("vulcan fires at a driving target at %d m"%int(d),going.pours>5.,"%.0f%%"%going.pours)
			if level==3: ok("vulcan M3 pours at a driving target at %d m more than half of the time"%int(d),going.pours>50.,"%.0f%%"%going.pours)
		elif gun=="twins" and still.pours>0.:
			ok("twins fire at a driving target at %d m"%int(d),going.pours>5.,"%.0f%%"%going.pours)
		if bank:
			ok("%s at %d m: a standing target is hit off the wall"%[title,int(d)],still.dps>0.,"%.1f"%still.dps)
	if gun in NEW and not bank: ok("%s hits a driving target clearly more than before"%title,gained)

func shoot(gun:String,level:int,far:float,moving:bool,lay:String,bank:=false)->Dictionary:
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(far*.5,0)
	var me=tank(0,from,gun,"hornet",level)
	var foe=tank(1,from+Vector2(far,0),"smoky","hornet",level)
	var f=sim.fight
	if lay=="old":
		f.aim=f.aim.duplicate(true)
		f.aim.only=f.aim.only.filter(func(g): return not g in NEW)
	var kept:PackedFloat32Array
	if bank:
		kept=f.field.cover.duplicate()
		wall(f.field,Rect2(from+Vector2(far*.5-.5,-3),Vector2(1,5)))
		wall(f.field,Rect2(from+Vector2(-2,BANK_SIDE),Vector2(far+4,2)))
	issue([me],{"type":"hold"})
	issue([foe],{"type":"hold"},false,1)
	var start:Vector2=foe.m.p
	var step_:=1./25.                 # the tick of the matches of the arena
	var t:=0.
	var way:=1.
	var at:=0.
	var sweep:=1.5 if bank else SWEEP
	var hp:float=foe.body.hp
	var own:float=me.body.hp
	var pours:=0
	var silent:={"aim":0,"heat":0,"spin":0}
	var first:=-1.
	var n:=0
	var seen_d:=0.
	var began:int=me.c.shots
	while t<SECONDS:
		if moving:
			at+=way*SPEED*step_
			if absf(at)>=sweep: way=-way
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
	var out:={"dps":dmg/SECONDS,"table":table,"pours":100.*pours/n,"shots":me.c.shots-began,"aim":100.*silent.aim/n,"heat":100.*silent.heat/n,"spin":100.*silent.spin/n,"self_":(own-me.body.hp)/SECONDS,"first":first}
	if bank: f.field.cover=kept
	await close()
	return out

# A block as high as the obstacles of a map, cell by cell of the field. Thick, or a wall has no side to bounce off:
# field.normal() reads it from the neighbour cells.
func wall(field,area:Rect2):
	var cover:PackedFloat32Array=field.cover
	var top:float=world.map.height_at(area.position)+12.
	for x in range(roundi((area.position.x-field.ox)*2.),roundi((area.end.x-field.ox)*2.)+1):
		for z in range(roundi((area.position.y-field.oz)*2.),roundi((area.end.y-field.oz)*2.)+1):
			if x>=0 and z>=0 and x<field.gx and z<field.gz: cover[z*field.gx+x]=top
	field.cover=cover

func put_at(u,p:Vector2,dir:Vector2):
	u.m.p=p
	u.m.v=dir*SPEED
	u.anchor=p
	u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	u.body.rotation.y=atan2(-dir.x,-dir.y)
