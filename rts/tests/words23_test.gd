extends "res://rts/tests/kit.gd"
# The words of brief 458: what the player reads is what the game does. Each part stands on a live match of the rules S with the
# real plates, without a picture. auto/run.ps1 check_words23 [part,part]
const Shell=preload("res://rts/ui/shell.gd")
const Feed=preload("res://rts/ui/feed.gd")
const EconomyFeed=preload("res://rts/ui/economy_feed.gd")
const Study=preload("res://rts/ui/study.gd")
const Loading=preload("res://rts/ui/page_loading.gd")
const Score=preload("res://rts/ui/score.gd")
const UiObjects=preload("res://rts/ui/objects.gd")
const Rules=preload("res://rts/rules.gd")
const PARTS=["perks","percents","texts","refund","card","pace","fit","plates","flow","reactor"]
var shell
var hud

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func choose(list:Array):
	s.controls.set_mode("")
	s.selection.set_units(list)
	s.ui.refresh()
func draw(list:Array):
	choose(list)
	hud.refresh()
	await wait(3)
	hud.settle()
	await wait(2)
func shown()->Dictionary:
	s.ui.refresh()
	return Feed.live(s.ui.state,sim,s.selection,s.controls)
func up(type:String,team:=0,near=null):
	var c:=cell(type,team,near)
	# a house with a condition of its own: the ground of a station does, put() asks nothing
	if c==Vector2i(-999,-999): c=cell("powerplant",team,near)
	if c==Vector2i(-999,-999):
		ok("a place for "+type,false)
		return null
	return put(team,type,c)
func command(id:String)->Dictionary:
	var found=s.ui.commands().filter(func(q): return q.id==id)
	return found[0] if found else {}
# Every word on the plate is whole: pane.gd puts "…" on what it had to cut.
func whole(name_:String,pane):
	var cut=pane.texts.filter(func(t): return str(t[1]).ends_with("…"))
	ok("nothing is cut: "+name_,pane.visible and cut.is_empty(),"; ".join(cut.map(func(t): return str(t[1]))) if pane.visible else "the plate is not shown")

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	root.size=Vector2i(1920,1080)
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.options.saving=false
	shell.options.motion=false
	shell.options.rules="s"
	shell.apply()
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="duel": shell.lobby.map=i
	for name_ in parts:
		await shell.begin()
		await wait(6)
		hud=shell.hud
		s=shell.session
		sim=s.sim
		works=sim.works
		s.cam.edge_scroll=false
		sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
		rich(0,5000.,500.)
		for i in 5: put(0,"powerplant",cell("powerplant"))
		await call("test_"+name_)
		shell.leave() if shell.has_method("leave") else null
		await wait(3)
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- the halves of the pairs ----------
func test_perks():
	var book:Dictionary=works.tech.book
	var perk:Dictionary=Rules.all().tech.perk
	var crit:=Study.what(book.smoky_crit)
	ok("crit: the chance grows till the heavy blow","растёт" in crit,crit)
	var ram:=Study.what(book.viking_ram)
	ok("ram: the damage is a base, with a pause from the rules","основа" in ram and "раз в %d с"%int(perk.ram.pause) in ram,ram)
	var cover:=Study.what(book.titan_cover)
	var felt:=roundi(float(perk.titan.titan_cover.share)*float(perk.cover.felt)*100.)
	ok("cover: the Titan itself takes only a part","сама получает %d %%"%felt in cover and "%d м"%int(perk.cover.radius) in cover,cover)
	var rover:=Study.what(book.hornet_rover,true)
	ok("rover: water gives no speed","вода +" not in rover,rover)
	var plot:=Study.what(book.outpost_plot)
	ok("plot: a radius, not a count of cells","радиусом" in plot,plot)
	var belt:=Study.what(book.factory_belt)
	ok("belt: the assembly is shorter, the tanks are no faster","сборка танка" in belt,belt)
	for id in ["smoky_crit","viking_ram","titan_cover","hornet_rover","outpost_plot","factory_belt"]:
		for brief in [false,true]:
			var words:=Study.what(book[id],brief)
			ok("no holes and no braces: "+id,words!="" and "{" not in words,words)

func test_percents():
	var book:Dictionary=works.tech.book
	var it:Dictionary=book.isida_plus_vampire
	var grown:=roundi(((1.+float(it.gives.damage))*(1.+float(it.gives.vampire))-1.)*100.)
	var words:=Study.what(it)
	ok("vampire: the healing grows twice and is told so","%d %%"%grown in words and "{" not in words,words)
	for of in ["isida","freeze","flamethrower"]:
		var r:=Study.what(book[of+"_plus_refill"])
		ok("refill: the time is shorter, not the speed higher: "+of,"время меньше" in r,r)

# ---------- plain lines ----------
func test_texts():
	ok("role of the Vulcan: it overheats","перегрев" in Feed.ROLES.vulcan,Feed.ROLES.vulcan)
	var tips:=" | ".join(Loading.tips())
	ok("loading: without energy the turrets stand","турели стоят" in tips)
	ok("loading: a heap of raw is not answered with one more separator only","уровень сепаратора" in tips)
	ok("board: the income is all that comes in","обмен" in Score.TIPS.income,Score.TIPS.income)
	var places:Array=UiObjects.read(sim.objects,0,[0]).places
	ok("point: the seconds of the capture come from the rules",not places.is_empty() and int(places[0].get("capture",0))==int(sim.objects.cfg.capture))
	var sep=up("separator")
	purse().stock=2000.
	var care:=EconomyFeed.care(sim,0).filter(func(q): return q.id=="separator")
	ok("care: the heap may be answered by a level","уровень" in care[0].more if care else false,str(care[0].more if care else "no reminder"))
	var said:={}
	for p in works.build.dock_lines():
		var why:String=works.build.too_close(0,"powerplant",works.build.cell_of(p),-1.,[])
		if why.begins_with("Перекроет"): said[why]=true
	ok("building: the way it would shut is the way of the raw",not said.is_empty() and said.keys().all(func(w): return "сырья" in w),str(said.keys()))
	hud.ore=null
	var at:Dictionary=Feed.card({"selected":[],"deposit":{"title":"Залежь","left":100,"full":200,"endless":false,"busy":2,"slots":4}})
	ok("deposit: the places taken, not who digs now",at.note=="занято мест: 2 из 4",at.note)
	sim.daylight=0.
	var night:Dictionary=hud.hours()
	ok("night: the eyes never shrink below the least","не меньше %d клеток"%int(sim.day.rules.least_cells) in night.more,night.more)

# ---------- money back ----------
func back_of(row:Dictionary)->int: return int(row.get("back",75 if row.get("begun",false) else 100))
# What cancel() really gives for the order i of this house, in percent.
func paid_back(b,i:int)->int:
	var price:float=b.job.queue[i].cost
	var was:float=purse().minerals
	works.produce.cancel(b,i)
	return roundi((purse().minerals-was)/price*100.)
func test_refund():
	var home=hq()
	works.produce.order_worker(home,"harvester")
	run(3.)
	# a builder goes to the head of the line, as produce.hurry puts it: the harvester begun stands behind it
	works.produce.order_worker(home,"builder")
	home.job.queue.push_front(home.job.queue.pop_back())
	var line:=EconomyFeed.line(home,works,0)
	var i:=-1
	for n in home.job.queue.size(): if home.job.queue[n].get("kind","")=="harvester": i=n
	ok("refund: the harvester begun stands second",i==1,str(i))
	var told:=back_of(line[i])
	var real:=paid_back(home,i)
	ok("refund: a begun order that was put back tells what comes back",told==real and real<100,"told %d, real %d"%[told,real])
	var gate=up("factory")
	works.produce.order_tank(gate,"wasp","smoky")
	sim.step(DT)
	var first:=EconomyFeed.line(gate,works,0)
	told=back_of(first[0])
	real=paid_back(gate,0)
	ok("refund: the first tick of a tank is begun already",told==real and real<100,"told %d, real %d"%[told,real])
	works.produce.order_tank(gate,"wasp","smoky")
	works.produce.order_tank(gate,"wasp","smoky")
	var second:=EconomyFeed.line(gate,works,0)
	told=back_of(second[1])
	real=paid_back(gate,1)
	ok("refund: an order not begun gives all",told==100 and real==100,"told %d, real %d"%[told,real])
	home.job.queue[0].rescue=true
	var free:=EconomyFeed.line(home,works,0)
	ok("refund: the free worker is not offered to be cancelled",str(free[0].get("cancel","x"))=="",str(free[0].get("cancel")))
	await draw([home])
	var tiles=hud.card.zones+hud.actions.zones
	ok("refund: and its tile says why",tiles.any(func(z): return "бесплатного" in str(z.get("reason","")).to_lower()),str(tiles.map(func(z): return z.get("reason",""))))

# ---------- the card of the factory ----------
func test_card():
	var gate=up("factory")
	works.tech.learn(0,"factory_temper")
	gate.job.fit="factory_temper"
	choose([gate])
	var make:=command("assemble")
	ok("card: a tempering factory names the gun it gives to any gun",int(make.get("gun_free",0))==works.tech.free_gun(gate) and works.tech.free_gun(gate)>0,str(make.get("gun_free")))
	ok("card: and the plate gets it",int(shown().factory.choice.get("gun_free",0))==works.tech.free_gun(gate))
	await draw([gate])
	var shift=hud.card.zones.filter(func(z): return str(z.title).begins_with("Собрать"))
	ok("card: Shift takes up to so many, not always five",not shift.is_empty() and "пока хватает" in str(shift[0].more),str(shift[0].more if shift else ""))

# ---------- faster and slower ----------
func test_pace():
	var gate=up("factory")
	ok("pace: the factory goes slow",works.tech.set_pace(gate,-1)=="")
	purse().reserve("test",purse().spare())
	choose([gate])
	var pace:Dictionary=shown().pace
	ok("pace: back to the usual takes energy too, and the stop is shut",pace.get("short",[false,false,false])[1],str(pace.get("short")))
	ok("pace: with the reason",str(pace.reason).begins_with("Не хватает"),str(pace.reason))
	purse().release("test")

# ---------- rebuilding ----------
func test_fit():
	works.tech.sides[0].half.reactor="reactor_long"
	var core=up("reactor")
	var refused:String=works.late.drive.ignite(core)
	choose([core])
	var fit=shown().fit
	ok("fit: a burning reactor is not offered for rebuilding",works.late.drive.burning(core) and fit!=null and fit.state=="short" and "форсаж" in fit.reason,str(fit.state if fit else "no card")+" "+str(fit.reason if fit else "")+" "+refused)
	var stops:Dictionary=load("res://rts/ui/fit.gd").get_script_constant_map().get("STOPS",{})
	ok("fit: each house says what stands",stops.size()>=6 and stops.get("outpost","")!=stops.get("factory",""))

# ---------- the plates themselves ----------
func test_plates():
	var gate=up("factory")
	var lab=up("laboratory")
	up("workshop")
	works.tech.learn(0,"tier2")
	works.tech.learn(0,"tier3")
	s.controls.lab_section="guns"
	await draw([lab])
	for id in ["smoky","isida","vulcan"]:
		hud.lab.choose(id)
		await wait(3)
		hud.settle()
		await wait(2)
		whole("laboratory, "+id,hud.lab)
	s.controls.lab_section="hulls"
	await draw([lab])
	for id in ["viking","titan","hornet"]:
		hud.lab.choose(id)
		await wait(3)
		hud.settle()
		await wait(2)
		whole("laboratory, "+id,hud.lab)
	works.tech.learn(0,"factory_belt")
	s.controls.lab_section="buildings"
	await draw([lab])
	for id in ["factory","outpost"]:
		hud.lab.choose(id)
		await wait(3)
		hud.settle()
		await wait(2)
		whole("laboratory, "+id,hud.lab)
	hud.lab.choose("factory")
	await wait(3)
	var said=hud.lab.zones.map(func(z): return str(z.get("more","")))
	ok("laboratory: a studied pair of a house still asks to rebuild each",said.any(func(w): return w.begins_with("Изучено.")),str(said))
	works.tech.learn(0,"isida_vampire")
	works.tech.learn(0,"isida_plus_vampire")
	s.controls.lab_section="guns"
	await draw([lab])
	hud.lab.choose("isida")
	await wait(3)
	hud.settle()
	await wait(2)
	whole("laboratory, the percent taken",hud.lab)
	works.tech.sides[0].half.factory="factory_belt"
	await draw([gate])
	whole("the factory",hud.card)
	whole("the rebuilding of the factory",hud.fit)
	var shield=up("shield")
	await draw([shield])
	whole("the shield",hud.card)
	purse().reserve("test",400)
	var view:Dictionary=works.late.ward.view(shield)
	ok("shield: without energy it is not called ready",view.get("stopped","")=="Нет энергии",str(view.get("stopped")))
	await draw([shield])
	whole("the shield without energy",hud.card)
	ok("shield: the card says so",hud.card.texts.any(func(t): return str(t[1])=="Нет энергии"))
	purse().release("test")

# ---------- the raw of the side ----------
func test_flow():
	var sep=up("separator")
	sep.job.refit={"id":"level","level":2,"left":10.,"time":20.,"minerals":0.,"elements":0.}
	var raw:Dictionary=s.ui.flow.raw(0)
	ok("flow: a separator that grows goes on working and is counted",int(raw.could)>0,str(raw.could))

# ---------- the reactor of the rival ----------
func test_reactor():
	var core=up("reactor",1)
	rich(1,5000.,500.)
	for i in 3: put(1,"powerplant",cell("powerplant",1))
	var no:String=works.late.drive.ignite(core)
	sim.eyes_open=true      # the rival house is in sight
	s.selection.team=0
	hud.burning={}
	hud.news=[]
	hud.rivals_fire()
	var words:=str(hud.news.map(func(q): return q.data.get("text","")))
	ok("news: the reactor of the rival is not said to blow up",works.late.drive.burning(core) and "форсаж" in words and "взрыв" not in words,"%s burning=%s seen=%s hostile=%s %s"%[words,works.late.drive.burning(core),sim.seen(0,core),sim.hostile(0,core.team),no])
