extends "res://rts/tests/kit.gd"
# Review 98: probes, one part a run (check_r98 <part>). They print what happens; BAD marks a finding that is proved.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or args[0]=="":
		print("END PASS 0 BAD 1")
		quit(1)
		return
	var a=args[0].split(".")
	if a[0] in ["war","print_","outpost"]: map_name=a[1]
	await stage()
	await call(a[0],a)
	print("END PASS ",passed," BAD ",failed)
	quit()

func adv(seconds:float,each:=Callable()):
	var till=sim.clock+seconds
	while sim.clock<till and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()

# 1. the ring of an object and the fog
func ring(_a):
	open("bare")
	var senses=Senses.headless(sim)
	var o=sim.objects
	o.on=true
	adv(1.)
	var at:Vector2=o.pads[1].at
	sim.spawn_tank(1,["mammoth","smoky",0,0],at,Vector2.RIGHT)
	adv(6.)
	o.paint()
	var v=o.view(0)[1]
	var free=Color(.9,.95,1.,.55)
	print("  side 0 sees the place: ",o.sees(0,at),", view says holder ",v.holder,", colour of the ring ",o.marks[1][1],", nobody's colour ",free)
	ok("a ring out of sight keeps nobody's colour",o.sees(0,at) or o.marks[1][1].is_equal_approx(free))
	await close()

# 2. an order "attack", the target drops out of sight for good after a moment
func hidden(_a):
	for old in [true,false]:
		seed(5)
		var rng=RandomNumberGenerator.new()
		rng.seed=77
		var n=0
		var told=0
		var quit_=0
		var stands=0
		while n<60:
			open("bare")
			if old: sim.drill=load("res://rts/tests/r98_old_drill.gd").new(sim)
			var veil=[false]
			sim.sight=func(team,u): return not (veil[0] and team==0 and u.team==1)
			var said=[0]
			sim.note.connect(func(_t,text): if "не достать" in text: said[0]+=1)
			var list=[]
			while list.size()<20:
				var p=Vector2(rng.randf_range(-90,90),rng.randf_range(-90,90))
				var q=p+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(12.,30.)
				if sim.field.space(p)<3. or sim.field.space(q)<3. or list.any(func(e): return e[0].distance_to(p)<60. and list.size()<0): continue
				list.append([p,q])
			for e in list:
				var a=sim.spawn_tank(0,["hunter","smoky",0,0],e[0],Vector2.RIGHT)
				var b=sim.spawn_tank(1,["mammoth","smoky",0,0],e[1],Vector2.RIGHT)
				if a==null or b==null:
					if a: sim.forget(a)
					continue
				b.c.look=1e9
				b.body.max_hp=1e6
				b.body.hp=1e6
				said[0]=0
				veil[0]=false
				if sim.orders.issue(0,[a],{"type":"attack","target":b},false).done.is_empty(): continue
				adv(1.)
				var before=said[0]
				veil[0]=true
				adv(1.5)
				n+=1
				if said[0]>before: told+=1
				if a.idle(): quit_+=1
				for u in [a,b]:
					u.body.hp=0.
					u.body.alive=false
				adv(.2)
			await close()
		print("  ","old" if old else "new",": cases ",n,", said 'cannot be reached' as it hid ",told,", gave the order up ",quit_)
		if not old: ok("a target that hides is looked for, not given up",told==0,"%d of %d"%[told,n])

# 3. an enemy in the base: what the detachment does
func alarm(_a):
	open("duel")
	Senses.headless(sim)
	var bot=Bot.join(sim,0,"medium",11,"economy")
	sim.rng.seed=5
	var g=bot.war.gather_point()
	for i in 7: sim.spawn_tank(0,["hunter","smoky",0,0],sim.field.settle(g+Vector2(i%3*5.-5.,i/3*5.-5.),2.5),Vector2.DOWN)
	adv(20.)
	var guest=sim.spawn_tank(1,["mammoth","smoky",0,0],hq(0).at+hq(0).get_meta("front")*26.,Vector2.UP)
	guest.body.max_hp=1e6
	guest.body.hp=1e6
	sim.drill.start(guest,{"type":"hold"})
	var w=watch([bot])
	adv(60.,w.each)
	print("  ",w.out)
	ok("with the enemy in the base nobody leaves for a buff",w.out.sent_in_alarm==0 and w.out.sent_back==0,str(w.out))
	await close()

func watch(bots:Array)->Dictionary:
	var out={"sent":0,"sent_in_alarm":0,"called_home":0,"sent_back":0,"back_in_7s":0,"short":[],"again_in_20s":0,"why":{},"scout_in_squad":0,"scout_turned":0,"idle_at_pad":0.,"tank_seconds":0.,"alarm_seconds":0.}
	var went=bots.map(func(b): return b.war.grab.went)
	var home={}
	var from_={}
	var why={}
	var last_back={}
	var scouts=bots.map(func(_b): return -1)
	sim.orders.issued.connect(func(team,units,order,_q):
		for i in bots.size():
			var b=bots[i]
			if b.team!=team: continue
			var grab=b.war.grab
			if grab.pad<0 or not order.has("point"): continue
			var pad:Vector2=sim.objects.pads[grab.pad].at
			for u in units:
				if not grab.has(u.id): continue
				if order.point.distance_to(pad)<8.:
					if home.has(u.id):
						out.sent_back+=1
						if sim.clock-home[u.id]<7.:
							out.back_in_7s+=1
							out.short.append([snappedf(sim.clock-home[u.id],.1),snappedf(from_[u.id].distance_to(u.pos()),.1)])
							if sim.clock-last_back.get(u.id,-99.)<20.: out.again_in_20s+=1
							last_back[u.id]=sim.clock
							out.why[why[u.id]]=out.why.get(why[u.id],0)+1
						home.erase(u.id)
					if b.war.scout==u.id: out.scout_turned+=1
				elif b.war.scout!=u.id:
					out.called_home+=1
					home[u.id]=sim.clock
					from_[u.id]=u.pos()
					why[u.id]="%s, threats %d, state %s"%[order.type,mini(1,b.war.threats().size()),b.war.state])
	var each=func():
		for i in bots.size():
			var war=bots[i].war
			if war.grab.went!=went[i]:
				went[i]=war.grab.went
				out.sent+=1
				if not war.threats().is_empty(): out.sent_in_alarm+=1
			if war.scout!=scouts[i]:
				scouts[i]=war.scout
				if war.scout>=0 and war.grab.has(war.scout): out.scout_in_squad+=1
			if bots[i].cost_steps%25==0 and not sim.defeated(bots[i].team):
				if not war.threats().is_empty(): out.alarm_seconds+=1.
				for u in sim.units_of(bots[i].team):
					if not u.combat(): continue
					out.tank_seconds+=1.
					if u.order.type=="idle" and not war.grab.has(u.id) and war.state!="hold" and sim.objects.pads.any(func(p): return p.at.distance_to(u.pos())<14.): out.idle_at_pad+=1.
	return {"out":out,"each":each}

# 4. bots alone: war.<map>.<seed>.<seconds>
func war(a):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=int(a[2])*1009+pair[1]
	Senses.headless(sim)
	var bots=[]
	for team in sim.sides.size(): bots.append(Bot.join(sim,team,"medium",int(a[2])))
	var marks=mark_watch()
	var w=watch(bots)
	var out_=[]                 # [side, when, what is left of it 5 s later]
	adv(float(a[3]),func():
		w.each.call()
		marks.each.call()
		for team in sim.sides.size():
			if sim.defeated(team) and not out_.any(func(q): return q[0]==team): out_.append([team,sim.clock,-1])
		for q in out_: if q[2]<0 and sim.clock-q[1]>5.: q[2]=sim.units_of(q[0]).size())
	print("  sides out [side, second, left of it after 5 s]: ",out_)
	ok("nothing is left of a side that is out",out_.all(func(q): return q[2]<=0),str(out_))
	for q in marks.list: print("  mark: ",q)
	var v=sim.drill.vantage
	print("  ",a[1]," seed ",a[2],", ",int(sim.clock)," s, winner ",sim.winner,", taken ",sim.objects.log)
	print("  ",w.out)
	print("  places to shoot from: asked ",v.asked,", none ",v.lost,", ",snappedf(v.spent/maxf(1.,v.asked),1.)," us each, worst ",v.worst)
	ok("no detachment leaves a base under attack",w.out.sent_in_alarm==0 and w.out.back_in_7s==0,"%d of %d sent, %d turned back to the object within 7 s"%[w.out.sent_in_alarm,w.out.sent,w.out.back_in_7s])
	ok("the scout is not taken for the detachment",w.out.scout_turned==0,"%d times"%w.out.scout_turned)
	await close()

# whom the mark helps: damage done and tanks lost by every side in the 45 s before it and the 45 s of it
func mark_watch()->Dictionary:
	var list=[]
	var past=[]               # [clock, damage of the sides, lost of the sides], once a second
	var now_=func(): return [sim.clock,range(sim.sides.size()).map(func(n): return int(works.stats[n].damage)),range(sim.sides.size()).map(func(n): return works.stats[n].lost)]
	var diff=func(a,b): return [range(a[1].size()).map(func(n): return b[1][n]-a[1][n]),range(a[1].size()).map(func(n): return b[2][n]-a[2][n])]
	var open_=[]
	sim.objects.taken.connect(func(_i,team,id): if id=="mark": open_.append([team,now_.call()]))
	var each=func():
		if past.is_empty() or sim.clock-past[-1][0]>=1.: past.append(now_.call())
		if past.size()>46: past.pop_front()
		for q in open_.duplicate():
			if q.size()==2: q.append(diff.call(past[0],q[1]))
			if sim.clock-q[1][0]<45.: continue
			var got=diff.call(q[1],now_.call())
			list.append({"by":q[0],"at":int(q[1][0]),"done_before":q[2][0],"done_during":got[0],"lost_before":q[2][1],"lost_during":got[1]})
			open_.erase(q)
	return {"list":list,"each":each}
