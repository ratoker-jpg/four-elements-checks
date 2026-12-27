extends "res://rts/tests/chk226_test.gd"
# Brief 254: is the damage lost at a change of mark real? The "switch" scene of 226 over many places, periods and dice,
# with the turret of six versions of tank.gd (Tank.probe). Prints only. Arg: "<mode>.many" or "<mode>.<part>+<part>".
const NAMES=["old","head","soft","headhalf","headquarter","hard","softhalf"]
var probe_mode:=0

func go():
	await stage()
	var q=OS.get_cmdline_user_args()[0].split(".")
	probe_mode=int(q[0])
	Tank.probe=probe_mode
	open("bare")
	find_arena()
	lane=find_lane()
	print("  arena ",arena," lane ",lane," mode ",NAMES[probe_mode])
	await close()
	for name in q[1].split("+"): await call("p_"+name)
	print("END PASS 1 BAD 0")
	quit()

func say(title:String,v:Dictionary): print("  ROW m",probe_mode," ",title," ",JSON.stringify(v))

# variant 0 is the scene "switch" of 226 to the letter, the dice too
func p_many():
	for gun in ["railgun","smoky"]: for v in 36:
		begin_(true)
		var period:float=[5.,4.,6.,7.][v%4]
		var x:float=[14.,10.,18.][v%3]
		var z:float=[6.,9.,4.][(v/3)%3]
		var y:float=[-7.,-7.,-9.,-5.][(v/9)%4]
		if v>0: sim.fight.rng.seed=1000+v
		var me=tank(0,sim.field.settle(arena+Vector2(0,y),1.5),gun,"hunter",0)
		var two=[tank(1,sim.field.settle(arena+Vector2(-x,z),1.5),"smoky","hunter",0),tank(1,sim.field.settle(arena+Vector2(x,z),1.5),"smoky","hunter",0)]
		for u in two:
			u.c.look=1e9
			u.body.max_hp=1e5
			u.body.hp=1e5
			issue([u],{"type":"hold"},false,1)
		var now=[-1]
		var t=me.body
		var s={"shots":0,"hits":0,"off":0.,"wide":0,"first":0.,"firsts":0,"on":0,"n":0,"since":0.,"seen":true}
		var last=[me.c.shots,me.c.dealt]
		var clock=[0.]
		var after=func():
			var m=two[maxi(0,now[0])%2]
			var err=off_by(t,aim_at(m))
			var half=atan2(m.body.width,t.position.distance_to(aim_at(m)))
			s.n+=1
			s.on+=int(err<half)
			if me.c.shots>last[0]:
				s.shots+=1
				s.off+=err/half
				s.wide+=int(err>half)
				if not s.seen:
					s.seen=true
					s.first+=clock[0]-s.since
					s.firsts+=1
			if me.c.dealt>last[1]: s.hits+=1
			last[0]=me.c.shots
			last[1]=me.c.dealt
		var g=gun_of(me)
		var was:float=t.turret_rate
		var jumps:=0
		var most:=0.
		var dealt0:float=me.c.dealt
		while clock[0]<60. and sim.winner<0:
			if int(clock[0]/period)!=now[0]:
				now[0]=int(clock[0]/period)
				s.since=clock[0]
				s.seen=false
				issue([me],{"type":"attack","target":two[now[0]%2]})
			sim.step(TICK)
			clock[0]+=TICK
			if clock[0]>3.:
				after.call()
				var d:=absf(t.turret_rate-was)
				most=maxf(most,d)
				jumps+=int(d>g.acc*TICK*2.)
			else:
				last[0]=me.c.shots
				last[1]=me.c.dealt
			was=t.turret_rate
		say("many %s v%02d"%[gun,v],{"dealt":roundi(me.c.dealt-dealt0),"shots":s.shots,"hits":s.hits,"wide":s.wide,"off":snappedf(s.off/maxi(1,s.shots),.001),"first_s":snappedf(s.first/maxi(1,s.firsts),.001),"firsts":s.firsts,"on%":snappedf(100.*s.on/maxi(1,s.n),.1),"jumps":jumps,"most":snappedf(rad_to_deg(most),.1)})
		await close()
