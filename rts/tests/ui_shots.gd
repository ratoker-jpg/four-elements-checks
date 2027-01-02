extends SceneTree
# Pictures of every state and page: auto/run.ps1 ui_shots [names,comma] [height] [width, 16:9 without it] -> results/42/<height>/*.png
# The states of the game screen are made up (mock_state.gd); the match behind them is real.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Look=preload("res://rts/ui/skin.gd")
const Mock=preload("res://rts/ui/mock_state.gd")
const PAGES=["menu","setup","pause","settings","credits","keys","win","lose"]
var shell
var folder=""

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String):
	await wait(3)
	if shell.hud: shell.hud.settle()
	shell.screens.settle()
	await wait(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)
	# where every word stands and its colour: contrast.py measures what is behind it
	var words=[]
	for p in ([shell.screens] if shell.screens.visible else shell.hud.panes):
		if not p.visible: continue
		for t in p.texts: words.append([p.position.x+t[0].position.x*p.k(),p.position.y+t[0].position.y*p.k(),t[0].size.x*p.k(),t[0].size.y*p.k(),t[1],t[2].to_html()])
	var f=FileAccess.open(folder+name+".json",FileAccess.WRITE)
	f.store_string(JSON.stringify(words))

# Another tank is chosen: the plate frame by frame, one strip.
func swap(hud):
	hud.mock=Mock.make("factory")
	hud.mock.factory=Mock.factory(3,"wasp","smoky",400,[])
	hud.mock.tier=3
	hud.refresh()
	await wait(40)
	hud.mock=hud.mock.duplicate()
	hud.mock.factory=Mock.factory(3,"titan","thunder",400,[])
	hud.refresh()
	var strip=Image.create(860,188*4,false,Image.FORMAT_RGB8)
	var done=0
	for i in 4:
		var to=[3,8,14,40][i]
		await wait(to-done)
		done=to
		await RenderingServer.frame_post_draw
		var im=root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		strip.blit_rect(im,Rect2i(Vector2i(hud.card.home),Vector2i(860,188)),Vector2i(0,188*i))
	strip.save_png(folder+"swap.png")
	print("SHOT swap")

# The whole side in the colours of another faction: interface, houses, workers, tanks and the floor.
var worn="green"
func wear(f:String):
	if f==worn: return
	worn=f
	var sim=shell.session.sim
	var rest=["purple","cyan","yellow","green"].filter(func(q): return q!=f)
	var all=[f]+rest
	Look.dress(all,0)
	for team in sim.sides.size():
		sim.sides[team].faction=all[team]
		for u in sim.units_of(team):
			if u.building(): u.body.set_color(sim.color(team))
			elif u.worker(): u.body.rig.set_color(sim.color(team))
			elif u.combat():
				var t=u.body
				var facing=t.turret.rotation
				t.lean.get_parent().remove_child(t.lean)
				t.lean.queue_free()
				t.meshes.clear()
				t._muzzle_anchor=null
				t.setup(t.hull_type,t.turret_type,all[team],t.hull_mod,t.turret_mod)
				t.turret.rotation=facing
				t.equip()
	var view=shell.sight.view
	view.factions=sim.sides.map(func(q): return sim.book.factions.find(q.faction))
	view.watch(0)
	for p in shell.hud.panes: p.queue_redraw()

# A made-up match for the charts.
func story(won:bool)->Dictionary:
	var h={"time":[],"income":[[],[]],"army":[[],[]]}
	var n=120
	for i in n+1:
		var t=float(i)/n
		h.time.append(t*(1122. if won else 788.))
		for s in 2:
			var good=(s==0)==won
			h.income[s].append(maxf(0.,(210. if good else 170.)*smoothstep(0.,.55,t)*(1.-(.0 if good else .7)*smoothstep(.72,1.,t))+14.*sin(i*.5+s*2.)*smoothstep(.02,.2,t)))
			h.army[s].append(roundf(maxf(1.,(19. if good else 14.)*smoothstep(.1,.8,t)*(1.-(0. if good else .95)*smoothstep(.75,1.,t))-(5. if fposmod(t*5.+s*.4,1.)>.7 else 0.)*smoothstep(.3,.5,t))))
	return {"history":h,"best":{"hull":"viking","gun":"twins","hull_mod":3,"gun_mod":2,"xp":2140. if won else 860.,"alive":won}}

func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	var names=Array(args[0].split(",")) if args and args[0]!="all" else Mock.NAMES+["live","fog","labels","tip","cyan","yellow","purple","gain","swap","crew","plain","t2","t3","lobby4","lobby_yellow","tip_raw","tip_energy","tip_half","news","lab_news"]+Mock.LABS+PAGES
	var tall=int(args[1]) if args.size()>1 else 1080
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(int(args[2]) if args.size()>2 else tall*16/9,tall)
	folder=ProjectSettings.globalize_path("res://results/61/ui_%d/"%tall)
	DirAccess.make_dir_recursive_absolute(folder)
	var land=OS.get_environment("RTS_MAP") if OS.has_environment("RTS_MAP") else "duel"
	if land!="duel":
		folder=folder.path_join(land)+"/"
		DirAccess.make_dir_recursive_absolute(folder)
	var world=World.new()
	world.map_name=land
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	for n in ["menu","setup"]: if n in names:
		shell.options.last="победа, 18:42"
		shell.screens.open(n,"menu")
		await wait(20)
		await shot(n)
	for n in ["maps2","maps4","maps_all"]: if n in names:
		var l=shell.lobby
		l.preset("ffa" if n=="maps4" else "1x1")
		shell.screens.open("setup","menu")
		shell.screens.act("maps")
		if n=="maps_all": l.seats_shown=0
		await wait(60)
		shell.screens.point("take:%d"%l.shown()[4])
		await wait(20)
		await shot(n)
		shell.screens.act("back")
		l.preset("1x1")
	if names.all(func(q): return q in ["menu","setup","maps2","maps4","maps_all"]):
		print("END shots")
		quit()
		return
	for n in ["lobby4","lobby_yellow"]: if n in names:
		var l=shell.lobby
		l.preset("2x2" if n=="lobby4" else "ffa")
		if n=="lobby_yellow": l.set_faction(0,"yellow")
		shell.chosen()
		shell.screens.open("setup","menu")
		await wait(20)
		await shot(n)
		l.set_faction(0,"green")
		l.preset("1x1")
		shell.chosen()
	shell.kind="sandbox" if land=="duel" else "duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id==land: shell.lobby.map=i
	shell.begin()
	var hud=shell.hud
	var cam=shell.session.cam
	cam.edge_scroll=false
	var sim=shell.session.sim
	if land!="duel":
		var out=sim.bases[0].get_meta("front")
		for i in 10: sim.spawn_tank(0,[["viking","twins",2,2],["hunter","flamethrower",1,1],["wasp","railgun",0,0]][i%3],sim.bases[0].at+out*(26.+i/5*7.)+Vector2(-out.y,out.x)*(i%5-2)*6.,out)
	var army=sim.units_of(0).filter(func(u): return u.combat())
	var mid=Vector2.ZERO
	for u in army: mid+=u.pos()/army.size()
	var home=sim.bases[0].at+Vector2(4,6)
	await wait(60)
	for n in names:
		if n in PAGES or n.begins_with("lobby"): continue
		shell.options.glass=n!="plain"
		shell.apply()
		hud.show_labels(false)
		hud.card.point("")
		hud.tip(hud.card,null)
		cam.look_at_point(mid if n in ["army","alert","tank","many","live","labels","fog","tip_raw","tip_energy","tip_half"] else home,true)
		if n=="swap":
			await swap(hud)
			continue
		if n in ["live","fog"]:
			hud.mock=null
			if n=="live":
				shell.session.selection.set_units(army)
				shell.session.controls.group(1,true,false)
				shell.session.controls.command("attack_move")
			else:
				shell.session.controls.set_mode("")
				shell.session.selection.set_units([army[0]])
			hud.dirty=true
		else:
			hud.mock=Mock.make({"labels":"army","tip":"factory","cyan":"factory","yellow":"army","purple":"hq","green":"army","gain":"factory","t2":"factory","t3":"factory","crew":"factory","plain":"army","tip_raw":"army","tip_energy":"army","tip_half":"build","news":"idle","lab_news":"lab_all","longest":"army","longest_one":"tank","tesla":"factory","lab_tesla":"lab_all"}.get(n,n))
			if n in ["t2","t3"]:
				hud.mock.tier=int(n[1])
				hud.mock.factory=Mock.factory(int(n[1]),"viking" if n=="t2" else "mammoth","twins" if n=="t2" else "thunder",400,[])
			# the longest names there are, and the hint of the gun that heals
			if n=="longest": hud.mock.selected=Mock.tanks(10,12,"titan","twins",[2,2],.9,.6,3,true)+Mock.tanks(30,12,"mammoth","shotgun",[3,3],.8,.5,0)+Mock.tanks(50,12,"dictator","flamethrower",[0,0],.9,1.,12)
			if n=="longest_one": hud.mock.selected=Mock.tanks(10,1,"titan","twins",[3,3],.9,1.,1,true)
			if n=="tesla":
				hud.mock.tier=3
				hud.mock.factory=Mock.factory(3,"titan","isida",400,[])
			# "lab_real_<gun or hull>[_taken]": the branch of the real laboratory of the match, with the halves of the rules; _taken: with the
			# left half studied, the percents under it
			if n.begins_with("lab_real_"):
				var of=n.trim_prefix("lab_real_").trim_suffix("_taken")
				var tech=shell.session.sim.works.tech
				tech.free=false
				tech.sides[0]=tech.fresh(tech.GUNS+tech.HULLS)
				tech.percents.taken[0]={}
				shell.session.sim.purses[0].tier=3
				shell.session.sim.purses[0].elements=64.
				tech.sides[0].best[of]=2
				if n.ends_with("_taken"): for id in tech.book: if tech.book[id].kind=="perk" and tech.book[id].of==of and not tech.sides[0].half.has(of): tech.learn(0,id)
				hud.mock=Mock.make("lab_done")
				hud.mock.tech=tech.view(0)
				hud.mock.lab_section="guns" if of in tech.GUNS else "hulls"
				hud.mock.elements=64
			wear(n if n in Look.FACTIONS else "green")
			hud.lab.chosen={"guns":"smoky"} if n in ["lab_all","lab_done"] else ({"guns":"railgun"} if n=="lab_poor" else ({"guns":"isida"} if n=="lab_tesla" else ({"guns":n.trim_prefix("lab_of_"),"hulls":n.trim_prefix("lab_of_")} if n.begins_with("lab_of_") else {})))
			if n.begins_with("lab_real_"): hud.lab.chosen={"guns":n.trim_prefix("lab_real_").trim_suffix("_taken"),"hulls":n.trim_prefix("lab_real_").trim_suffix("_taken")}
			# the first match with everything there is to tell on the left and on top
			if n=="first":
				hud.mock=Mock.make("alert")
				hud.mock.objects=Mock.objects("army")
				hud.mock.goals={"lines":load("res://rts/ui/goals.gd").lines(sim,0)}
			hud.refresh()
		await wait(40)
		if n=="labels": hud.show_labels(true)
		if n=="lab_news":
			var made=preload("res://rts/ui/mock_tech.gd").new().view(0).items
			hud.news.clear()
			hud.tell_tech("unlocked",made.railgun_quick)
			hud.tell_tech("studied",made.open_hunter)
			hud.tell()
			hud.settle()
		if n=="news":
			for i in 3: hud.ready_made(army[i])
			hud.tell()
			hud.settle()
			await wait(3)
			hud.actions.point("cmd:idle_worker")
		if n=="tip": hud.card.point("cmd:gun_twins")
		if n=="tesla": hud.card.point("cmd:gun_isida")
		if n=="lab_tesla": hud.lab.point("node:isida")
		hud.resources.point("" if not n.begins_with("tip_") else ("energy" if n=="tip_energy" else "raw"))
		if n=="gain": hud.card.point("cmd:gun_smoky")
		await shot(n)
	wear("green")
	shell.options.glass=true
	shell.apply()
	hud.mock=null
	cam.look_at_point(mid,true)
	if "pause" in names:
		shell.session.controls.command("menu")
		await wait(5)
		await shot("pause")
		shell.resume()
	for n in ["settings","credits","keys"]: if n in names:
		hud.visible=false
		shell.screens.open(n,"pause")
		await shot(n)
	for n in ["win","lose"]: if n in names:
		var won=n=="win"
		hud.visible=false
		shell.screens.result={"won":won,"text":"Штаб фиолетовых разрушен" if won else "Твой штаб разрушен","time":1122. if won else 788.,
			"rows":[["Танков собрано",41,36],["Танков потеряно",22,36],["Минералов добыто",2140,1720],["Зданий разрушено",5,1],["Опыт: танков M3",3,0]] if won else [["Танков собрано",19,34],["Танков потеряно",19,15],["Минералов добыто",980,1610],["Зданий разрушено",1,5],["Опыт: танков M3",0,2]]}
		shell.screens.result.merge(story(won))
		shell.screens.open("result")
		await wait(12)
		await shot(n)
	print("END shots")
	quit()
