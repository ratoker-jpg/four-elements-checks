extends "res://rts/tests/kit.gd"
# Isolated virtual game command-card check. No full match, no simulation clock advancement.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func card(id:String)->Dictionary:
	for x in s.ui.commands():
		if x.id==id: return x
	return {}
func house(kind:String,ready:=true):
	var c=cell(kind)
	ok("legal staging cell: "+kind,c.x!=-999)
	if c.x==-999: return null
	return put(0,kind,c) if ready else works.raise_building(0,kind,works.build.centre(c),maxf(0.,works.build.auto_yaw(0,kind,c)),purse().price(kind))
func go():
	RulesMode.use("s")
	await stage()
	open("bare")
	rich(0,20000.,1000.)
	await check_card()
	await close()
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func check_card():
	for i in 5:
		if house("powerplant")==null: return
	var a=house("factory")
	var b=house("factory")
	if a==null or b==null: return
	for i in int(sim.econ.queue):
		ok("fill first native factory queue "+str(i),works.produce.order_tank(a,"wasp","smoky")=="")
	s.selection.set_units([a,b])
	s.controls.kit={"hull":"wasp","gun":"smoky"}
	s.controls.paid_kit={"hull":0,"gun":0}
	var c=card("assemble")
	ok("full first factory: group card enabled",not c.is_empty() and c.enabled,str(c))
	s.controls.command("assemble")
	ok("full first factory: actual second queue accepted",b.job.queue.size()==1)
	var unready=house("factory",false)
	var ready=house("factory")
	if unready==null or ready==null: return
	s.selection.set_units([unready,ready])
	c=card("assemble")
	ok("unfinished first: ready factory remains enabled",not c.is_empty() and c.enabled,str(c))
	s.controls.command("assemble")
	ok("actual ready factory accepted, foundation empty",ready.job.queue.size()==1 and unready.job.queue.is_empty())
	var p=house("outpost")
	var q=house("outpost")
	if p==null or q==null: return
	for i in int(sim.econ.queue):
		ok("fill first native outpost worker queue "+str(i),works.produce.order_worker(p,"harvester")=="")
	s.selection.set_units([p,q])
	c=card("train_harvester")
	ok("full first outpost: group workers enabled",not c.is_empty() and c.enabled,str(c))
	s.controls.command("train_harvester")
	ok("actual second outpost accepted",q.job.queue.size()==1)
	var site=house("outpost",false)
	var post=house("outpost")
	if site==null or post==null: return
	s.selection.set_units([site,post])
	c=card("train_harvester")
	ok("unfinished first post: group worker remains enabled",not c.is_empty() and c.enabled,str(c))
	s.controls.command("train_harvester")
	ok("actual ready post accepted, foundation empty",post.job.queue.size()==1 and site.job.queue.is_empty())
