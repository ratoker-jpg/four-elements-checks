extends "res://rts/tests/kit.gd"
# The hours: how far everybody sees, the same evening for the same seed, the flash of a shot, always-day is the old game.
# auto/run.ps1 check_day [hours|eyes|flash|same|botcomma separated]
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Day=preload("res://rts/day.gd")
const STEP=.04
var parts=["hours","eyes","flash","same","bot"]

func _initialize(): go.call_deferred()
func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		print("  ---- ",name)
		await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

# title: the hours of this match
func begin(title:String,kind:="bare"):
	s=Session.new()
	root.add_child(s)
	s.day_mode=title
	s.start(world,kind)
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	Senses.headless(sim)

func put_hour(name:String,share:float):
	var d=sim.day
	var t=0.
	for p in d.PHASES:
		if p==name: break
		t+=float(d.rules.length[p])
	d.clock=t+float(d.rules.length[name])*share-float(d.rules.start)
	while d.clock<0.: d.clock+=d.round_
	sim.daylight=d.daylight()

func check_hours():
	begin("")
	var d=sim.day
	ok("a circle of ten minutes: 1, 5, 1, 3",d.mode=="cycle" and d.round_==600. and d.rules.length=={"dawn":60.,"day":300.,"dusk":60.,"night":180.},str(d.rules.length))
	ok("the match starts in the morning",d.title()=="Рассвет" and sim.daylight>=.5,"daylight %.2f"%sim.daylight)
	var told=[]
	sim.note.connect(func(team,text): if "ночь" in text: told.append([team,d.left()]))
	var most=0.
	var was=sim.daylight
	var time={}
	var bounds=true
	for i in 12000:
		d.step(.05)
		time[d.title()]=time.get(d.title(),0.)+.05
		most=maxf(most,absf(sim.daylight-was)/.05)
		was=sim.daylight
		bounds=bounds and was>=0. and was<=1. and (d.title()!="День" or was==1.) and (d.title()!="Ночь" or was==0.)
	ok("each time lasts as long as it should",absf(time["День"]-300.)<.2 and absf(time["Ночь"]-180.)<.2 and absf(time["Закат"]-60.)<.2 and absf(time["Рассвет"]-60.)<.2,str(time))
	ok("the light glides and never jumps",most<.05 and bounds,"at most %.3f a second"%most)
	ok("one quiet warning 20 s before the night, to the player alone",told.size()==1 and told[0][0]==sim.player and absf(told[0][1]-20.)<.2,str(told))
	await close()

func reach(team:int,at:Vector2)->float:
	var v=sim.vision
	var far=0.
	while v.sees(team,at+Vector2(far+1.,0)) and far<60.: far+=1.
	return far

func check_eyes():
	begin("cycle")
	var flat=sim.field.settle(Vector2(0,-60),4.)
	for q in [["tank",["viking","twins",0,0],5.],["wasp",["wasp","smoky",0,0],7.]]:
		var u=sim.spawn_tank(0,q[1],flat,Vector2.RIGHT)
		var got=[]
		for h in [["day",.5],["dusk",.5],["night",.5],["dawn",.5]]:
			put_hour(h[0],h[1])
			got.append(sim.day.sight(q[2])/q[2])
		ok("%s sees 1, 0.85, 0.65 and 0.85 of its range"%q[0],absf(got[0]-1.)<.001 and absf(got[1]-.85)<.001 and absf(got[2]-.65)<.001 and absf(got[3]-.85)<.001,str(got))
		sim.fight.damage(u.body,1e9,null)
		sim.step(STEP)
	put_hour("night",.5)
	ok("nobody sees less than 3 cells",sim.day.sight(4.)==3. and sim.day.sight(2.)==2.,"worker %.2f"%sim.day.sight(4.))
	# measured on the map, not only in the numbers
	var u=sim.spawn_tank(0,["viking","twins",0,0],flat,Vector2.RIGHT)
	var senses=sim.parts[-1]
	var seen={}
	for h in ["day","night"]:
		put_hour(h,.5)
		senses.eyes()
		sim.vision.refresh()
		var n=0
		for x in range(-24,25): for y in range(-24,25): if sim.vision.sees(0,u.pos()+Vector2(x,y)): n+=1
		seen[h]=n
	ok("the field in sight shrinks with the range",absf(float(seen.night)/seen.day-.65*.65)<.09,"%s, share %.2f"%[str(seen),float(seen.night)/seen.day])
	# the floor of the faction is seen whole
	var plates=sim.vision.territory
	plates.step(40.)
	senses.eyes()
	sim.vision.refresh()
	var cells=plates.owned(0)
	var lit=cells.filter(func(c): return sim.vision.sees(0,(Vector2(c)+Vector2(.5,.5))*4.))
	ok("painted land is seen whole by night",cells.size()>20 and lit.size()==cells.size(),"%d of %d"%[lit.size(),cells.size()])
	ok("ranges of guns do not change",u.body.weapon_range==sim.make_tank(0,["viking","twins",0,0]).weapon_range)
	await close()

# A shooter 17 m away: hidden by night, in sight by day for a tank (20 m).
func duel(hour:String,gap:float)->Dictionary:
	begin("cycle")
	put_hour(hour,.5)
	var at=sim.field.settle(Vector2(0,-60),4.)
	var me=sim.spawn_tank(0,["viking","twins",0,0],at,Vector2.RIGHT)
	var foe=sim.spawn_tank(1,["viking","smoky",0,0],at+Vector2(gap,0),Vector2.LEFT)
	for u in [me,foe]:
		u.body.max_hp=1e6
		u.body.hp=1e6
	var senses=sim.parts[-1]
	senses.eyes()
	sim.vision.refresh()
	return {"me":me,"foe":foe,"senses":senses,"far":me.pos().distance_to(foe.pos())}

func look(q)->bool:
	q.senses.eyes()
	sim.vision.refresh()
	return sim.vision.sees(0,q.foe.pos())

func check_flash():
	var q=duel("day",16.)
	ok("by day a tank 16 m away is in sight",look(q),"%.1f m"%q.far)
	await close()
	q=duel("night",16.)
	ok("by night it is not",not look(q))
	sim.day.step(.04)
	q.foe.c.shots+=1
	sim.day.step(.04)
	ok("its shot shows it",look(q))
	for i in 10: sim.vision.step(.1)
	ok("still shown a second later",look(q))
	for i in 7: sim.vision.step(.1)
	ok("and hidden again after 1.5 s",not look(q))
	q.foe.body.heat=.5
	sim.day.clock+=1.
	sim.day.step(.04)
	ok("a burning tank shows itself too",look(q))
	await close()
	q=duel("night",26.)
	q.foe.c.shots+=1
	sim.day.step(.04)
	ok("no flash farther than the eyes reach by day",not look(q),"%.1f m"%q.far)
	await close()
	q=duel("day",26.)
	q.foe.c.shots+=1
	sim.day.step(.04)
	ok("by day a shot adds nothing",not look(q) and sim.vision._reveals.is_empty())
	await close()
	# through the real gun: fire at the other tank by order of the fight
	q=duel("night",12.)
	var n=0
	for i in 200:
		sim.step(STEP)
		n=maxi(n,sim.vision._reveals.size())
	ok("a real shot of the fight is noticed",q.foe.c.shots+q.me.c.shots>0 and n>0,"shots %d, flashes at once %d"%[q.foe.c.shots+q.me.c.shots,n])
	await close()

# Two bots for a while; the trace of everybody's places.
func trace(title:String,seconds:float,eyes_as_old:=false)->Array:
	begin(title,"duel")
	if eyes_as_old:
		# the game as it was before the hours: nobody asks the time
		sim.parts.erase(sim.day)
		sim.day.rules=sim.day.rules.duplicate(true)
		sim.day.rules.sight={"night":1.,"dusk":1.,"day":1.}
	for t in 2: Bot.join(sim,t,"medium",7,"rush")
	sim.hurt(hq(1),1e12)
	var out=[]
	while sim.clock<seconds and sim.winner<0:       # a match that is won stands still: waiting for its clock never ends
		sim.step(STEP)
		if int(sim.clock/STEP)%50==0:
			for u in sim.units.values(): out.append([u.id,u.team,u.pos().snappedf(.001),snappedf(u.hp(),.01)])
	if sim.winner>=0: ok("%s: nobody wins while the match is traced"%title,false,"side %d at %.0f s of %.0f"%[sim.winner,sim.clock,seconds])
	var light=sim.daylight
	await close()
	return [out,light]

func check_same():
	# the first match of the process is compared like any other
	var a=await trace("cycle",120.)
	var b=await trace("cycle",120.)
	ok("the same seed gives the same match with the same hours, the first of the process too",a[0]==b[0] and a[1]==b[1],"%d places"%a[0].size())
	var c=await trace("day",120.)
	var d=await trace("day",120.,true)
	ok("always day is the old game to the last step",c[0]==d[0] and c[1]==1.,"%d places"%c[0].size())

func check_bot():
	begin("night","duel")
	var bot=Bot.join(sim,0,"medium",3,"rush")
	ok("always night: the bot has the dark in its view",bot.view.daylight()==0. and sim.day.left()==INF)
	ok("the medium one is careful before anybody has looked",bot.war.blind_night())
	bot.war.scouted[1]=sim.clock
	ok("fresh news from a scout calms it",not bot.war.blind_night())
	bot.war.scouted.clear()
	sim.daylight=1.
	ok("by day there is nothing to fear",not bot.war.blind_night())
	var easy=Bot.join(sim,1,"easy",3)
	sim.daylight=0.
	ok("the easy one does not think of it",not easy.war.blind_night())
	await close()
