extends "res://rts/tests/kit.gd"
# Brief 430: the harvester's half "harvester_cargo" under both sets of rules. A body that cannot grow (R2.fixed_cargo)
# digs and dumps quicker instead. Real match, real harvester and deposit, no bots; the times are measured.
#   godot --headless --path . --script rts/tests/fix430_cargo_test.gd
const R2=preload("res://rts/r2.gd")
const Study=preload("res://rts/ui/study.gd")
const RulesMode=preload("res://rts/rules_mode.gd")

func _initialize(): go.call_deferred()
func near(a:float,b:float,by:=.001)->bool: return absf(a-b)<by

func go():
	for rules in ["","c"]:
		RulesMode.use(rules)
		await stage()
		open("bare")
		await (old() if rules=="" else fixed())
		await close()
		world.queue_free()
		await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func worker(team:int):
	var f:Vector2=hq(team).get_meta("front")
	return sim.spawn_worker(team,"harvester",hq(team).at+f*20.,f)
# One whole trip of a real machine, which finds its ore by itself: the seconds of one scoop (a trip takes three of them,
# or more when a deposit runs out under it) and the seconds it tips at the dock.
func trip(w)->Dictionary:
	if w.order.type=="idle": w.order={"type":"gather","dep":null}      # it finds the ore itself, as after a trip
	var out:={"dig":0.,"dump":0.,"scoops":0,"load":float(w.job.load)}
	run(200.,func(): return w.job.state=="leave" and out.dump>0.,func(dt):
		if out.has(w.job.state): out[w.job.state]+=dt
		if w.job.load>out.load+.001: out.scoops+=1
		out.load=float(w.job.load))
	run(20.,func(): return w.job.state!="leave")
	return {"scoop":out.dig/maxi(1,out.scoops),"scoops":out.scoops,"dump":out.dump}

func old():
	var it=works.tech.book.harvester_cargo
	var w=worker(0)
	ok("old: the text speaks of the body",Study.title(it)=="Большой кузов" and Study.what(it)=="возит за раз на 20 % больше" and Study.what(it,true)=="кузов +20 %",Study.title(it)+": "+Study.what(it)+" / "+Study.what(it,true))
	var room:float=works.harvest.capacity(w)
	var a:=trip(w)
	works.tech.learn(0,"harvester_cargo")
	ok("old: a fifth more in the body",near(works.harvest.capacity(w),room*1.2),"%s -> %s"%[room,works.harvest.capacity(w)])
	var b:=trip(w)
	ok("old: digs and dumps as before",a.scoop>0. and a.dump>0. and near(works.harvest.pace(w),1.) and near(a.scoop,b.scoop,.1) and near(a.dump,b.dump,.1),"%s / %s"%[a,b])

func fixed():
	ok("new: the rules give a body that cannot grow",R2.fixed_cargo(sim.econ) and not R2.cargo_study_disabled(sim.econ))
	var it=works.tech.book.harvester_cargo
	var w=worker(0)
	var other=worker(1)
	other.job.auto=false
	ok("new: the text speaks of the loading",Study.title(it)=="Быстрая погрузка" and Study.what(it)=="копает и выгружает на 25 % быстрее" and Study.what(it,true)=="погрузка +25 %",Study.title(it)+": "+Study.what(it)+" / "+Study.what(it,true))
	var a:=trip(w)
	works.tech.learn(0,"harvester_cargo")
	var b:=trip(w)
	ok("new: the digging a quarter quicker",a.scoop>0. and near(a.scoop/maxf(b.scoop,.001),1.25,.06),"%s / %s"%[a,b])
	ok("new: the dump as much quicker",a.dump>0. and near(a.dump/maxf(b.dump,.001),1.25,.06),"%.2f -> %.2f s"%[a.dump,b.dump])
	w.job.rich=false
	var plain:float=works.harvest.capacity(w)
	w.job.rich=true
	ok("new: the body stays 80 / 160",near(plain,80.) and near(works.harvest.capacity(w),160.))
	w.job.rich=false
	ok("new: the rival's machine is not quicker",near(works.harvest.pace(other),1.))
	sim.objects.apply(0,"mining")
	ok("new: the point's buff lies on top",near(works.harvest.pace(w),2.5),str(works.harvest.pace(w)))
