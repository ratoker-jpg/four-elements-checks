extends CanvasLayer
# The board of rts/ui/score.gd over a live match of bots that is only watched (brief 424). It counts what the board of a
# replay counts, by the same prices (rts/replay/worth.gd) and the same rule of who leads (story.gd). It only reads the match.
const Score=preload("res://rts/ui/score.gd")
const Story=preload("res://rts/replay/story.gd")
const Worth=preload("res://rts/replay/worth.gd")
const Paint=preload("res://rts/paint.gd")
const Look=preload("res://rts/ui/skin.gd")
const TOP=70.                 # under the plates of the match
var shell
var sim
var worth:Worth
var score:=Score.new()
var names:=[]                 # team -> {name, sub, short, emblem}
var bought:={}                # tank id -> [minerals, elements, hull level, gun level]
var lost:=[]
var fallen:=[]
var killed:=[]
var quitters:={}              # team -> it gave up: what goes up then is nobody's work
var earned:=[]                # team -> [income at each of the last seconds]
var leading:=[-1,0]
var told:=[]                  # what lead_step() said last
var due:=0.
var room:Callable             # how far to the right the board may go, in units of the screen; none: as far as there is

func start(shell_,sim_,names_:Array):
	shell=shell_
	sim=sim_
	names=names_
	worth=Worth.new(sim.econ)
	layer=5
	score.hud=shell.screens
	add_child(score)
	for n in sim.sides.size():
		lost.append(0.)
		fallen.append(0)
		killed.append(0)
		earned.append([])
	sim.unit_added.connect(func(u): if u.kind=="tank": price(u))
	sim.unit_gone.connect(gone)
	sim.surrendered.connect(func(team): quitters[team]=true)
	sim.wounded.connect(func(v,by,_taken,left): if left<=.001 and by!=null and v!=null and v.kind=="tank" and sim.hostile(by.team,v.team): killed[by.team]+=1)
	for u in sim.units.values(): if u.kind=="tank": price(u)
	count()

func price(u):
	var b=u.body
	var v:=worth.tank(str(b.hull_type),str(b.turret_type),b.hull_mod,b.turret_mod,sim.purses[u.team].tier)
	bought[u.id]=[v.x,v.y,b.hull_mod,b.turret_mod]
func gone(u):
	var dead:bool=(not u.body.alive or u.body.hp<=0.) if u.c else u.hp_left<=.001
	if quitters.has(u.team) or (u.kind!="hq" and sim.written_off(u.team)): dead=false      # by itself, as in story.gd
	var v:=Vector2.ZERO
	if bought.has(u.id):
		v=Vector2(bought[u.id][0],bought[u.id][1])
		bought.erase(u.id)
		fallen[u.team]+=int(dead)
	elif u.kind!="tank": v=worth.thing(u.kind)
	if dead: lost[u.team]+=worth.one(v)

func camp(n:int)->int:
	for m in n: if not sim.hostile(m,n): return m
	return n
func count():
	var s:=int(sim.clock)
	var rows:=[]
	var forces:={}
	var shares:=[]
	for n in sim.sides.size():
		var sum:=Vector2.ZERO
		var tanks:=0
		var diggers:=0
		for u in sim.units.values():
			if u.team!=n: continue
			if u.kind=="harvester": diggers+=1
			if not bought.has(u.id): continue
			var q:Array=bought[u.id]
			if u.body.hull_mod!=q[2] or u.body.turret_mod!=q[3]:      # levels bought since
				q[1]+=worth.retrofit(q[2],q[3],u.body.hull_mod,u.body.turret_mod,sim.purses[n].tier).y
				q[2]=u.body.hull_mod
				q[3]=u.body.turret_mod
			sum+=Vector2(q[0],q[1])
			tanks+=1
		var p=sim.purses[n]
		earned[n].append([sim.clock,p.income])
		while earned[n].size()>1 and earned[n][0][0]<sim.clock-Story.SPAN-.5: earned[n].pop_front()
		var first:Array=earned[n][0]
		var army:=worth.one(sum)
		shares.append(army)
		forces[camp(n)]=forces.get(camp(n),0.)+army
		rows.append({"team":n,"name":names[n].name,"sub":names[n].sub,"emblem":names[n].emblem,"buffs":Score.buffs_of(sim,n),"ink":sim.ink(n),"army":army,"iron":sum.x,"green":sum.y,"tanks":tanks,
			"killed":fallen[1-n] if sim.sides.size()==2 and sim.hostile(0,1) else killed[n],"lost":lost[n],"income":(p.income-first[1])*60./(sim.clock-first[0]) if sim.clock-first[0]>=Story.FIRST_INCOME else -1.,
			"rough":false,"diggers":diggers,"tier":int(p.tier),"minerals":int(p.minerals),"elements":int(p.elements)})
	told=Story.lead_step(leading,forces,s)
	leading=told.slice(0,2)
	var c:int=told[0]
	var title:=" и ".join(range(names.size()).filter(func(n): return camp(n)==c).map(func(n): return names[n].short)) if c>=0 else ""
	score.feed({"rows":rows,"lead":{"name":title,"ink":sim.ink(c) if c>=0 else Color.WHITE,"even":told[2],"by":told[3],"times":told[4],"since":told[1],"shares":shares},"on":-1,"rate":worth.rate})

func showing()->bool: return shell.options.board and shell.screens.page=="" and not shell.building and shell.onlooker()
func _process(_d):
	visible=showing()
	if sim.clock>=due:            # once a second of the match, seen or not: the income is a sum over a minute
		due=sim.clock+1.
		count()
	if not visible or score.data==null: return
	var wide:float=score.get_viewport_rect().size.x/score.k()
	var to:float=minf(wide-12.,room.call()/score.k() if room.is_valid() else INF)
	score.put(Vector2(clampf((wide-score.units.x)*.5,0.,maxf(0.,to-score.units.x)),top()))
# The plates of the match may be drawn larger by the settings: under them in any case.
func top()->float: return TOP*(shell.hud.k if shell.hud else 1.)/maxf(.01,score.k())
# Where what stands under the board may begin.
# `unit`: pixels in a unit of whoever asks.
func foot(unit:float)->float: return (top()+score.units.y+10.)*score.k()/unit if showing() and score.data!=null else 124.
