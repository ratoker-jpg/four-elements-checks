extends "res://rts/tests/kit.gd"
# The plates of Profile S on a live match without a picture (brief 446): every word stays inside its plate, no two words lie on
# each other, and what each button answers. auto/run.ps1 check_s_plates
# For every state a line "  PLATE {json}" with the words, their places and the hints: a sheet can be drawn of it (GitHub has no models,
# so a real picture of a match cannot be taken there).
const Shell=preload("res://rts/ui/shell.gd")
const SIZES=[Vector2i(1920,1080),Vector2i(1280,720)]
const SHOWN=["card","actions","lab","pace","fit","resources","warning"]
var shell
var hud

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func choose(list:Array):
	s.controls.set_mode("")
	s.selection.set_units(list)
	s.ui.refresh()

# Both sizes of one state: the words are judged, the larger one is written down.
func look(name:String):
	for size in SIZES:
		root.size=size
		await wait(3)
		s.ui.refresh()
		hud.refresh()
		await wait(2)
		hud.settle()
		await wait(2)
		var out=[]
		var bad=[]
		for id in SHOWN:
			var p=hud.get(id)
			if p==null or not p.visible: continue
			var words=[]
			for t in p.texts:
				var r:Rect2=t[0]
				words.append([snappedf(r.position.x,.1),snappedf(r.position.y,.1),snappedf(r.size.x,.1),snappedf(r.size.y,.1),t[1],t[2].to_html(false)])
				if r.position.x<-1. or r.end.x>p.units.x+1.: bad.append("%s: «%s» %.0f..%.0f of %.0f"%[id,t[1],r.position.x,r.end.x,p.units.x])
			for i in p.texts.size():
				for k in range(i+1,p.texts.size()):
					var over:Rect2=p.texts[i][0].intersection(p.texts[k][0])
					if over.size.x>3. and over.size.y>3. and p.texts[i][1]!=p.texts[k][1]: bad.append("%s: «%s» on «%s»"%[id,p.texts[i][1],p.texts[k][1]])
			var hints=[]
			for z in p.zones:
				if z.title!="": hints.append([z.id,z.title,z.get("about",""),z.get("reason",""),z.get("more","")])
			out.append({"id":id,"at":[roundi(p.position.x/p.k()),roundi(p.position.y/p.k())],"size":[roundi(p.units.x),roundi(p.units.y)],"words":words,"hints":hints})
		ok("%s %dx%d: the words keep to their places"%[name,size.x,size.y],bad.is_empty(),"; ".join(bad.slice(0,6)))
		if size==SIZES[0]: print("  PLATE ",JSON.stringify({"name":name,"plates":out}))

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=SIZES[0]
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
	await shell.begin()
	await wait(6)
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	ok("the match is played by the rules S",preload("res://rts/rules.gd").profile=="s")
	rich(0,3000.,300.)
	var builder=of("builder")[0]
	choose([builder])
	s.controls.set_mode("build")
	await look("стройка, начало")
	for i in 4: put(0,"powerplant",cell("powerplant"))
	var gate=put(0,"factory",cell("factory"))
	var sep=put(0,"separator",cell("separator"))
	var lab=put(0,"laboratory",cell("laboratory"))
	var radar=put(0,"radar",cell("radar"))
	choose([gate])
	await look("завод, T1")
	choose([lab])
	s.controls.lab_section="guns"
	await look("лаборатория, пушки, T1")
	works.tech.learn(0,"tier2")
	choose([lab])
	s.controls.lab_section="buildings"
	await look("лаборатория, здания, T2")
	choose([gate])
	await look("завод, T2")
	choose([hq()])
	await look("штаб")
	works.produce.order_worker(hq(),"harvester")
	works.produce.order_worker(hq(),"builder")
	choose([hq()])
	await look("штаб, очередь")
	var post=put(0,"outpost",cell("outpost",0,sim.stage.map.pt([-21.5,-4.5])))
	choose([post])
	await look("форпост")
	put(0,"turret",works.build.cell_of(post.at+Vector2(0,14)))      # straight there: what is judged is the card, the rules of the place are in check_s_review
	choose([post])
	ok("the card of the outpost counts its turret",works.build.turrets_at(post)==1,str(works.build.turrets_at(post)))
	await look("форпост с турелью")
	choose([put(0,"turret",cell("turret"))])
	await look("турель")
	var shop=put(0,"workshop",cell("workshop"))
	choose([shop])
	await look("цех")
	choose([lab])
	s.controls.lab_section="guns"
	s.ui.refresh()
	hud.refresh()
	await wait(3)
	hud.lab.choose("smoky")
	await look("лаборатория, Гвоздь")
	lab.job.level=2
	choose([lab])
	await look("лаборатория 2 уровня")
	choose([sep])
	await look("сепаратор")
	choose([radar])
	await look("радар")
	var t=sim.spawn_tank(0,["wasp","smoky",0,0],hq().at+hq().get_meta("front")*22.,Vector2.DOWN)
	choose([t])
	await look("танк")
	works.tech.learn(0,"smoky_crit")
	choose([t])
	await look("танк с перком")
	choose([builder])
	s.controls.set_mode("build")
	s.controls.command("build_turret")
	await look("место для турели")
	purse().reserve("test",400)
	choose([gate])
	await look("нет энергии")
	purse().release("test")
	purse().plants=9
	choose([builder])
	s.controls.set_mode("build")
	await look("стройка, потолок энергии")
	print("END PASS ",passed," BAD ",failed)
	quit()
