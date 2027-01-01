extends "res://rts/tests/kit.gd"
# Brief 333, group 4: what the player sees, before and after. auto/run.ps1 fix333_shots <tag> [part,part] [folder]
# (a folder with slashes as an argument breaks the name of the log in run.ps1)
# A real match with its interface; the bots are sent away and the scene is set by hand.
const Shell=preload("res://rts/ui/shell.gd")
const Shield=preload("res://rts/shield.gd")
const Overload=preload("res://rts/overload.gd")
var shell
var folder=""
var tag=""
var gens=[]

func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame

# part of the screen round its middle, or all of it
func shot(name:String,part:=Rect2i(660,270,600,480)):
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if part.size.x>0: img=img.get_region(part)
	img.save_png("%s/%s_%s.png"%[folder,tag,name])
	print("SHOT ",name)

func look(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size

func begin():
	await shell.begin()
	await wait(30)
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not str(p.get_script().resource_path).ends_with("bot/bot.gd"))
	for u in sim.units_of(1): if u.combat():
		u.body.hp=0.
		u.body.alive=false
	for team in 2:
		purse(team).tier=3
		rich(team,5000,500)
	sim.explored=func(_team,_p): return true
	sim.eyes_open=true
	await wait(30)

# A point before the own headquarters: `far` out of the gate, `off` to the side.
func at_(far:float,off:float)->Vector2:
	var home=hq(0)
	var front:Vector2=home.get_meta("front")
	return home.at+front*far+Vector2(-front.y,front.x)*off
func house(type:String,far:float,off:float): return put(0,type,cell(type,0,at_(far,off)))
func tank(team:int,p:Vector2,dir:Vector2):
	var t=sim.spawn_tank(team,["hunter","smoky",1,1],sim.field.settle(p,2.5),dir)
	sim.drill.start(t,{"type":"hold"})
	return t
func tough(u):
	if u.c:
		u.body.max_hp=1e7
		u.body.hp=1e7
	else:
		u.full=1e7
		u.hp_left=1e7
	u.seen_hp=1e7

# A6: the shield of one generator is shot through and another gives a shield at once.
func a6():
	var one=house("shield",10.,-22.)
	var two=house("shield",10.,22.)
	var t=tank(0,at_(34.,0.),-hq(0).get_meta("front"))
	await wait(30)
	look(t.pos(),16.)
	issue([one],{"type":"ward","targets":[t]})
	await wait(60)
	sim.fight.damage(t.body,works.late.ward.on[t.c].left+1.,null)
	issue([two],{"type":"ward","targets":[t]})
	await wait(75)
	print("  a6: protected ",works.late.ward.on.has(t.c),", shell ",Shield.of(t.body)!=null)
	await shot("a6")
	t.body.hp=0.
	t.body.alive=false

# A8: the second gun is being fitted, 7.2 of 10 seconds gone.
func a8():
	var gun=house("turret",30.,-12.)
	await wait(90)
	look(gun.at,14.)
	issue([gun],{"type":"upgrade","part":"gun"})
	await wait(432)
	print("  a8: model rank ",gun.body.rank,", still to do by the rules ",snappedf(gun.job.growing,.1))
	await shot("a8")
	await wait(150)

# A9 and A16: a target abeam, the gun is fitted, the first shot after it; then the turret falls with the flash.
func a9():
	var gun=house("turret",40.,8.)
	tough(gun)
	var front:Vector2=gun.get_meta("front")
	var spot:=Vector2.ZERO
	for turn_ in [90.,-90.,110.,-110.,135.,-135.,70.,-70.]:
		var p:Vector2=sim.field.settle(gun.at+front.rotated(deg_to_rad(turn_))*11.,2.5)
		if spot==Vector2.ZERO and [Vector2.ZERO,Vector2(1.5,0),Vector2(-1.5,0),Vector2(0,1.5),Vector2(0,-1.5)].all(func(q): return sim.posts.clear(gun,p+q)) and absf(front.angle_to(p-gun.at))>1.: spot=p
	var foe=tank(1,spot,(gun.at-spot).normalized())
	tough(foe)
	foe.c.manual=true
	await wait(200)
	look(gun.at.lerp(foe.pos(),.5),17.)
	issue([gun],{"type":"upgrade","part":"gun"})
	while gun.job.get("growing",0.)>0.: await process_frame
	var hp:float=foe.body.hp
	while foe.body.hp>=hp: await process_frame
	var muzzle:Transform3D=gun.body.muzzle(gun.body.shot)
	var to:Vector3=foe.body.global_position-muzzle.origin
	print("  a9: the barrel is ",roundi(rad_to_deg(Vector2(muzzle.basis.z.x,muzzle.basis.z.z).angle_to(Vector2(to.x,to.z)))),"° off the target at the first shot")
	await shot("a9",Rect2i(460,240,1000,600))
	# A16: a later shot, and the turret falls in the same moment
	await wait(60)
	hp=foe.body.hp
	while foe.body.hp>=hp: await process_frame
	look(gun.at,11.)
	sim.hurt(gun,1e9)
	await wait(48)          # 0.8 s: a flash lives 0.13 s, so one that is seen now has stopped with its turret
	await shot("a16",Rect2i(560,240,800,600))
	foe.body.hp=0.
	foe.body.alive=false

# A10: the game is paused as a shield bursts; the picture is taken a second and a half later.
func a10():
	var t=tank(0,at_(34.,-14.),hq(0).get_meta("front"))
	await wait(30)
	look(t.pos(),14.)
	Shield.on(t.body,sim.color(0))
	await wait(60)
	Shield.of(t.body).pop()
	await wait(5)
	sim.paused=true
	await wait(90)
	print("  a10: the shell after 1.5 s of pause: ","there" if Shield.of(t.body)!=null else "gone")
	await shot("a10")
	sim.paused=false
	await wait(60)
	t.body.hp=0.
	t.body.alive=false

# A17: the card of the rival's headquarters on T3.
func a17():
	await wait(30)
	look(hq(1).at,30.)
	await wait(90)
	s.selection.set_units([hq(1)])
	await wait(40)
	shell.hud.settle()
	await wait(5)
	await shot("a17",Rect2i(0,780,1920,300))
	s.selection.set_units([])

# A18: a half of a pair is ordered in the very second the pair comes within reach.
func a18():
	var lab=house("laboratory",10.,30.)
	await wait(90)
	shell.hud.news.clear()
	var id=""
	for k in works.tech.book: if id=="" and works.tech.book[k].kind=="perk" and works.tech.book[k].of=="smoky": id=k
	works.tech.since_=0.
	works.tech.sides[0].best["smoky"]=2
	var r=issue([lab],{"type":"study","what":id})
	await wait(120)
	print("  a18: ordered ",r.done.size(),", news ",shell.hud.news.map(func(q): return q.data.text))
	shell.hud.settle()
	await wait(3)
	await shot("a18",Rect2i(0,0,0,0))

# A11: the reactor drives the headquarters, the match is left, the next one begins on the same map.
func a11():
	var home:Vector2=hq(0).at
	var reactor=put(0,"reactor",cell("reactor",0,home))
	var r=issue([reactor],{"type":"ignite"})
	look(home,22.)
	await wait(180)
	print("  a11: reactor lit ",r.done.size(),", the headquarters strained ",Overload.of(hq(0).body)!=null," ",hq(0).body.get_meta("driven",""))
	await shot("a11_match",Rect2i(560,240,800,600))
	await shell.begin()          # the very start of it: the strain cools by itself within two seconds
	s=shell.session
	sim=s.sim
	works=sim.works
	look(hq(0).at,22.)
	await wait(8)
	print("  a11: the headquarters of the next match is driven: ",Overload.of(hq(0).body)!=null)
	await shot("a11_next",Rect2i(560,240,800,600))

func go():
	var args=OS.get_cmdline_user_args()
	tag=args[0] if args.size()>0 and args[0]!="" else "after"
	folder=args[2] if args.size()>2 and args[2]!="" else "D:/Temp/rts/333/shots"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	root.size=Vector2i(1920,1080)
	world=World.new()
	root.add_child(world)
	await world.build()
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	shell.kind="duel"
	for i in shell.lobby.maps.size(): if shell.lobby.maps[i].id=="duel": shell.lobby.map=i
	await begin()
	for k in 6: house("powerplant",-12.-6.*(k/3),-16.+16.*(k%3))
	await wait(60)
	# a11 leaves the match and starts the next: it goes last
	var parts=Array(args[1].split(",",false)) if args.size()>1 and args[1]!="" else ["a6","a8","a9","a10","a17","a18","a11"]
	for p in parts:
		await call(p)
		print("  part ",p)
	print("END")
	quit()
