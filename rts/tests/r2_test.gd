extends "res://rts/tests/kit.gd"
# Economy round 2 (rts/r2.gd): one case for every rule of it, and that nothing of it is there while it is switched off.
#   auto/run.ps1 check_r2
const R2=preload("res://rts/r2.gd")
const Rules=preload("res://rts/rules.gd")
const CASES=["off","rules","docks","five","portion","output","levels","razed","emergency"]

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=CASES if args.is_empty() or args[0]=="" else Array(args[0].split(","))
	for part in parts:
		open("bare")
		if part!="off" and part!="rules":
			sim.econ.r2.on=true
			sim.econ.home_stock=1920.
			works.tech.write_book()
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func front()->Vector2: return hq().get_meta("front")
func digger(n:=0,load:=80.,at=null):
	var f=front()
	var side=Vector2(f.y,-f.x)
	var h=sim.spawn_worker(0,"harvester",at if at!=null else hq().at+f*(22.+(n/3)*5.)+side*(n%3-1)*6.,-f)
	h.job.auto=false
	h.job.load=load
	purse().mined+=load          # as if dug: the books must balance
	issue([h],{"type":"return_cargo"})
	return h
func separator():
	var at=cell("separator")
	ok("setup: room for a separator",at.x!=-999)
	return put(0,"separator",at)
# Runs until every one of them has unloaded once, then holds it: no second trip. id -> the point it dumped at.
func unload(list:Array,seconds:float,watch:=Callable())->Dictionary:
	var at={}
	var held={}
	run(seconds,func(): return held.size()==list.size(),func(dt):
		if watch.is_valid(): watch.call(dt)
		for h in list:
			if held.has(h.id): continue
			if h.job.state=="dump": at[h.id]=h.job.dock
			if h.job.load==0.:
				held[h.id]=true
				issue([h],{"type":"stop"})
				h.job.auto=false)
	return at
# An outpost well away from the headquarters, wherever this map has room for one.
func far_post():
	purse().tier=maxi(purse().tier,2)
	var f=front()
	for dir in [f,Vector2(f.y,-f.x),Vector2(-f.y,f.x),(f+Vector2(f.y,-f.x)).normalized(),(f-Vector2(f.y,-f.x)).normalized()]:
		for far in [45.,35.,55.]:
			var at=cell("outpost",0,hq().at+dir*far)
			if at.x!=-999 and works.build.centre(at).distance_to(hq().at)>28.: return put(0,"outpost",at)
	ok("setup: room for an outpost away from the headquarters",false)
	return put(0,"outpost",cell("outpost"))
# what left the ground is somewhere
func even(title:String):
	var lost:float=works.raw_balance(0)
	ok(title+": raw neither made nor lost",absf(lost)<.01,"off by %.2f"%lost)

func test_off():
	ok("off: economy.r2 is off in rules.json",not R2.on(sim.econ))
	ok("off: a separator takes loads as before",R2.takes_raw(sim.econ,"separator"))
	ok("off: the pair of the separator is in the laboratory",works.tech.book.has("separator_elements"))
	var sep=separator()
	ok("off: no order of a mode",not sim.orders.can("separator","modification"))
	sep.job.store=15.
	run(7.)
	ok("off: the old cycle, 15 raw to 10 minerals and 1 element",purse().made_elements==1. and purse().converted==15. and purse().stock==0.)

func test_rules():
	var base={"a":{"b":1.,"c":[1.]},"home_stock":5.}
	ok("rules: sections merge, numbers and lists are replaced",Rules.merge(base,{"a":{"c":[2.,3.]}},"")=="" and base.a.b==1. and base.a.c==[2.,3.])
	ok("rules: an unknown key is named",Rules.merge(base,{"a":{"zz":1}},"").contains("a.zz"))
	ok("rules: a number where a section is, is refused",Rules.merge(base,{"a":2},"")!="")
	ok("rules: balance/r2.json fits rules.json",Rules.merge(Rules.all(),JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/r2.json")),"")=="")

func test_docks():
	var sep=separator()
	var h=digger()
	var used:=unload([h],60.)
	ok("docks: the load goes into the heap of the side",purse().stock+purse().converted+sep.job.get("work",0.)+purse().emergency_work==80. and sep.job.store==0.,"stock %d"%int(purse().stock))
	ok("docks: at the headquarters, not at the separator",used.get(h.id)==hq())
	ok("docks: no pay for sorting by hand",purse().handed==0.)
	ok("docks: no old pair",not works.tech.book.has("separator_elements"))
	var post=far_post()
	# before its gate, on the side of the headquarters, yet the post is the nearer
	var away:Vector2=post.at+post.at.direction_to(hq().at)*12.
	var g=digger(1,80.,away)
	used=unload([g],60.)
	ok("docks: the nearer outpost takes a load",g.job.load==0. and used.get(g.id)==post,"load %d, state %s, dock %s, %.0f m from the post at %s, hq %s, g %s"%[int(g.job.load),g.job.state,g.job.dock.kind if g.job.dock else "-",g.m.p.distance_to(post.at),post.at,hq().at,g.m.p])
	g.job.load=80.
	purse().mined+=80.
	issue([g],{"type":"return_cargo"})
	run(1.)
	sim.hurt(post,post.hp_left)
	used=unload([g],90.)
	ok("docks: the outpost razed, the load goes to the headquarters",g.job.load==0. and used.get(g.id)==hq())
	even("docks")

func test_five():
	var list=[]
	for n in 7: list.append(digger(n))
	var most=[0]
	unload(list,180.,func(_dt): most[0]=maxi(most[0],R2.holders(hq()).size()))
	ok("five: never more than five docks taken",most[0]<=5,str(most[0]))
	ok("five: several back up at once",most[0]>=3,str(most[0]))
	ok("five: all seven unload",list.all(func(h): return h.job.load==0.),"%d still loaded"%list.filter(func(h): return h.job.load>0.).size())
	ok("five: seven loads handed in",purse().brought==560.,"%d"%int(purse().brought))
	even("five")

func feed(raw:float):
	purse().stock+=raw
	purse().mined+=raw
	purse().brought+=raw

func test_portion():
	var a=separator()
	var b=separator()
	feed(79.)
	run(3.)
	ok("portion: with 79 both wait and the rest is whole",not R2.busy(a) and not R2.busy(b) and purse().stock==79.)
	ok("portion: the waiting is counted",purse().sep_wait>4.)
	feed(1.)
	run(DT)
	ok("portion: 80 go to one of them only",int(R2.busy(a))+int(R2.busy(b))==1 and purse().stock==0.)
	var first=a if R2.busy(a) else b
	var other=b if first==a else a
	run(28.)
	ok("portion: done, nothing in work",not R2.busy(first) and purse().converted==80.)
	feed(80.)
	run(DT)
	ok("portion: the one that waited takes the next",R2.busy(other) and not R2.busy(first))
	even("portion")

func test_output():
	var sep=separator()
	var from:float=purse().minerals
	feed(240.)
	run(85.)
	ok("output: three portions, 200 minerals and 8 elements",purse().minerals-from==200. and purse().made_elements==8.,"%d and %d"%[int(purse().minerals-from),int(purse().made_elements)])
	feed(80.)
	run(5.)
	ok("output: the order of the mode is taken",not issue([sep],{"type":"modification","to":1}).done.is_empty() and R2.mode(sep)==1)
	from=purse().minerals
	var elements:float=purse().made_elements
	run(25.)
	ok("output: the portion begun keeps its mode",purse().minerals-from+purse().part_minerals>66.,str(purse().minerals-from))
	from=purse().minerals+purse().part_minerals
	elements=purse().made_elements+purse().part_elements
	feed(240.)
	run(85.)
	var m:float=purse().minerals+purse().part_minerals-from
	var e:float=purse().made_elements+purse().part_elements-elements
	ok("output: elements mode, 120 minerals and 16 elements of 240 raw",absf(m-120.)<.01 and absf(e-16.)<.01,"%.2f and %.2f"%[m,e])
	ok("output: seconds of both modes",purse().mode_s[0]>100. and purse().mode_s[1]>75.)
	even("output")

func test_levels():
	var sep=separator()
	rich()
	ok("levels: 26.7 s a portion at T1",absf(R2.seconds(sim.econ,sep)-80./180.*60.)<.01)
	ok("levels: T2 asks the tier of the side",issue([sep],{"type":"refit"}).reason=="Нужен T2")
	purse().tier=3
	var money:float=purse().minerals
	var el:float=purse().elements
	ok("levels: T2 ordered and paid",not issue([sep],{"type":"refit"}).done.is_empty() and purse().minerals==money-50. and purse().elements==el-10.)
	issue([sep],{"type":"cancel"})
	ok("levels: cancelled, the price comes back",purse().minerals==money and purse().elements==el)
	issue([sep],{"type":"refit"})
	run(31.)
	ok("levels: T2 in 30 s, 270 a minute",R2.level(sep)==2 and absf(R2.seconds(sim.econ,sep)-80./270.*60.)<.01)
	issue([sep],{"type":"refit"})
	run(46.)
	ok("levels: T3, 360 a minute",R2.level(sep)==3 and absf(R2.seconds(sim.econ,sep)-80./360.*60.)<.01)
	var other=separator()
	ok("levels: every separator has its own",R2.level(other)==1)

func test_razed():
	var a=separator()
	feed(130.)
	run(2.)
	ok("razed setup: a portion in work",R2.busy(a) and purse().stock==50.)
	sim.hurt(a,a.hp_left)
	ok("razed: only the portion in work is lost",purse().stock==50. and purse().burned==80. and purse().lost_raw==80.)
	even("razed separator")
	var post=far_post()
	sim.hurt(post,post.hp_left)
	ok("razed: an outpost takes nothing of the heap",purse().stock==50.)
	sim.hurt(hq(),hq().hp_left)
	ok("razed: the headquarters down is defeat",sim.lost[0])

func test_emergency():
	var from:float=purse().minerals
	feed(70.)
	run(21.)
	ok("emergency: two times 30 raw for 5 minerals, no elements",purse().minerals-from==10. and purse().made_elements==0. and purse().stock==10.,"%d, stock %d"%[int(purse().minerals-from),int(purse().stock)])
	ok("emergency: its seconds are counted",absf(purse().emergency_s-20.)<.2,str(purse().emergency_s))
	feed(20.)
	run(3.)
	ok("emergency setup: a third portion begun",purse().emergency_work==30.)
	var at=cell("separator")
	var site=put(0,"separator",at)
	site.progress=.5
	run(2.)
	ok("emergency: a site is no separator",purse().emergency_work==30.)
	site.progress=1.
	run(DT)
	ok("emergency: off with a finished one, the unsorted goes back",purse().emergency_work==0. and purse().stock==30.)
	even("emergency")
