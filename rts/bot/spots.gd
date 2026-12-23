extends RefCounted
# Where to build: the nearest free place to the headquarters that does not shut the ways a base lives by.
# The search is spread over several steps, a long one must not cost a frame.
const LOOKS=60            # cells passed over by the cheap tests in one call; counted, not timed, so a match repeats
var bot
var sim
var offsets=[]
var lanes=[]              # [from, to, half width]
var type=""              # what is being looked for now
var found={}             # type -> cell, or Vector2i(-999,-999) when there is none
var progress={}          # type -> [next offset, pass]
var refused={}           # [type, cell] -> time until which it is not tested again
var bad={}               # cells an order was refused for
var anchors={}           # type -> the point to look round instead of the headquarters

func _init(bot_):
	bot=bot_
	sim=bot.sim
	for x in range(-11,12):
		for y in range(-11,12): offsets.append(Vector2i(x,y))

# The way out of the headquarters and the roads to the nearest ore stay open.
func draw_lanes():
	var hq=sim.bases[bot.team]
	var front:Vector2=hq.get_meta("front")
	offsets=sim.works.build.ring(offsets,bot.team)
	lanes=[[hq.at+front*6.,hq.at+front*24.,6.]]
	var near=sim.works.deposits.ranked(bot.team)
	for i in mini(5,near.size()):
		var d=near[i][1]
		if near[i][0]<70.: lanes.append([hq.at+front*9.,d.at,3.2])

# Where harvesters drive into a separator: the army does not gather there.
func dock_lanes()->Array:
	var build=sim.works.build
	var out=[]
	for u in bot.view.buildings():
		if not u.kind in ["separator","outpost"]: continue
		var f:Vector2=build.front(u.job.yaw)
		out.append([u.at+f*6.,build.dock_line(u.at,u.job.yaw)+f*3.,3.])
	return out

func clear_of_lanes(c:Vector2,half:float)->bool:
	for l in lanes:
		var p=Geometry2D.get_closest_point_to_segment(c,l[0],l[1])
		if p.distance_to(c)<half+l[2]: return false
	return true

# Ask for a place: null while the search goes on (work() is what moves it).
func find(what:String,near:=Vector2.INF):
	if anchors.get(what,Vector2.INF)!=near:
		anchors[what]=near
		progress.erase(what)
		found.erase(what)
	if found.has(what):
		var cell=found[what]
		found.erase(what)
		return cell
	type=what
	return null

# One piece of the search: the cheap tests over many cells, the full one for a single cell.
func work():
	if type=="": return
	if lanes.is_empty(): draw_lanes()
	var build=sim.works.build
	var half=float(sim.econ.size[type][0])
	# a headquarters may stand right between the cells: the tie is broken in its own frame, not by the compass
	var out:Vector2=build.way_out(bot.team)
	var from:Vector2=anchors.get(type,Vector2.INF)
	if not from.is_finite(): from=sim.bases[bot.team].at
	var home=build.cell_of(from+(out+build.flank(bot.team))*.1)
	var p:Array=progress.get(type,[0,0])
	var left=LOOKS
	while left>0:
		left-=1
		if p[0]>=offsets.size():
			p[0]=0
			p[1]+=1
		if p[1]>2:
			found[type]=Vector2i(-999,-999)
			progress.erase(type)
			bad.clear()
			type=""
			return
		var cell=home+offsets[p[0]]
		p[0]+=1
		if bad.has(cell) or refused.get([type,cell],0.)>sim.clock: continue
		var c:Vector2=build.centre(cell)
		# the cheap refusals first
		if touches(c,half) or not bot.view.explored(c): continue
		if type=="reactor" and not bot.late.apart(c,half): continue
		# first with room to pass around, then close, then anywhere the rules allow
		if p[1]<2 and not clear_of_lanes(c,half): continue
		if p[1]==0 and crowded(c,half): continue
		if build.can_build(bot.team,type,cell,-1.,false)!="":
			refused[[type,cell]]=sim.clock+45.
		else:
			found[type]=cell
			progress.erase(type)
			type=""
			return
		break
	progress[type]=p

func touches(c:Vector2,half:float)->bool:
	var r=Rect2(c-Vector2.ONE*(half+3.9),Vector2.ONE*(half+3.9)*2.)
	return bot.view.buildings().any(func(u): return r.intersects(Rect2(u.at-Vector2.ONE*u.half,Vector2.ONE*u.half*2.)))

func blocks_dock(c:Vector2,half:float)->bool:
	for l in dock_lanes():
		if Geometry2D.get_closest_point_to_segment(c,l[0],l[1]).distance_to(c)<half+l[2]: return true
	return false

func crowded(c:Vector2,half:float)->bool:
	var r=Rect2(c-Vector2.ONE*(half+6.),Vector2.ONE*(half+6.)*2.)
	for u in bot.view.buildings():
		if r.intersects(Rect2(u.at-Vector2.ONE*u.half,Vector2.ONE*u.half*2.)): return true
	return false
