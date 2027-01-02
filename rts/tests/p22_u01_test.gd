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
	for i in 3:
		if house("powerplant")==null: return
	var first=house("factory")
	var second=house("factory")
	if first==null or second==null: return
	first.job.fit="factory_temper"
	ok("S staged temper gives native free M1",works.tech.free_gun(first)==1 and works.tech.free_gun(second)==0)
	ok("native order fills first queue once",works.produce.order_tank(first,"wasp","smoky")=="" and first.job.queue.size()==1)
	s.selection.set_units([first,second])
	s.controls.kit={"hull":"wasp","gun":"smoky"}
	s.controls.paid_kit={"hull":0,"gun":0}
	var c=card("assemble")
	var q=works.produce.tank_offer(second,"wasp","smoky",0,0)
	ok("card quote the actual empty plain gate",not c.is_empty() and c.enabled and c.gun_mod==q.gun_mod and c.price==q.minerals and c.elements==q.elements and c.time==q.time,str(c))
	s.controls.command("assemble")
	ok("native control chooses plain and queues M0",second.job.queue.size()==1 and int(second.job.queue[0].get("gun_mod",-1))==0)
	works.produce.cancel(first)
	c=card("assemble")
	q=works.produce.tank_offer(first,"wasp","smoky",0,0)
	ok("queue reversed: card quotes temper M1",not c.is_empty() and c.enabled and c.gun_mod==q.gun_mod and c.price==q.minerals and c.elements==q.elements)
	s.controls.command("assemble")
	ok("native control chooses temper and queues M1",first.job.queue.size()==1 and int(first.job.queue[0].get("gun_mod",-1))==1)
