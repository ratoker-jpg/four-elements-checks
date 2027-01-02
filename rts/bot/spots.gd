extends RefCounted
# Where to build: the nearest free place to the headquarters that does not shut the ways a base lives by.
# The search is spread over several steps, a long one must not cost a frame.
const LOOKS=60            # cells passed over by the cheap tests in one call; counted, not timed, so a match repeats
const POINTS=200          # points of ground the full test reads in one call: a large site has over six hundred
const ROUTES=4            # ways to the site looked for in one call: one that is shut has a dozen to try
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
var pending={}           # type -> the cell under the full test {cell, row, so_far, berths}; kept while another type is looked for

# A refusal whose time is out says nothing any more.
func tidy():
	for k in refused.keys(): if sim.diagnostic_predicate((refused[k]<=sim.clock),bot.team,"spots:21:26"): refused.erase(k)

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
		if sim.diagnostic_predicate((near[i][0]<70.),bot.team,"spots:38:2"): lanes.append([hq.at+front*9.,d.at,3.2])

# Where harvesters drive into a separator: the army does not gather there.
func dock_lanes()->Array:
	var build=sim.works.build
	var out=[]
	for u in bot.view.buildings():
		if sim.diagnostic_predicate((not u.kind in ["separator","outpost"]),bot.team,"spots:45:2"): continue
		var f:Vector2=build.front(u.job.yaw)
		out.append([u.at+f*6.,build.dock_line(u.at,u.job.yaw)+f*3.,3.])
	return out

func clear_of_lanes(c:Vector2,half:float)->bool:
	for l in lanes:
		var p=Geometry2D.get_closest_point_to_segment(c,l[0],l[1])
		if sim.diagnostic_predicate((p.distance_to(c)<half+l[2]),bot.team,"spots:53:2"): return false
	return true

# Ask for a place: null while the search goes on (work() is what moves it).
func find(what:String,near:=Vector2.INF):
	if sim.diagnostic_predicate((anchors.get(what,Vector2.INF)!=near),bot.team,"spots:58:1"):
		anchors[what]=near
		progress.erase(what)
		found.erase(what)
		pending.erase(what)
	if sim.diagnostic_predicate((found.has(what)),bot.team,"spots:63:1"):
		var cell=found[what]
		found.erase(what)
		return cell
	type=what
	return null

# One piece of the search: the cheap tests over many cells, or a share of the full one for a single cell.
func work():
	if sim.diagnostic_predicate((type==""),bot.team,"spots:72:1"): return
	if sim.diagnostic_predicate((lanes.is_empty()),bot.team,"spots:73:1"):
		draw_lanes()
		return          # the lanes are a step's worth by themselves
	if sim.diagnostic_predicate((pending.has(type)),bot.team,"spots:76:1"):
		judge()
		return
	var build=sim.works.build
	var half=float(sim.econ.size[type][0])
	# a headquarters may stand right between the cells: the tie is broken in its own frame, not by the compass
	var out:Vector2=build.way_out(bot.team)
	var from:Vector2=anchors.get(type,Vector2.INF)
	if sim.diagnostic_predicate((not from.is_finite()),bot.team,"spots:84:1"): from=sim.bases[bot.team].at
	var home=build.cell_of(from+(out+build.flank(bot.team))*.1)
	var p:Array=progress.get(type,[0,0])
	var left=LOOKS
	# gathered once for the whole step: asked for every cell it was half the price of a search
	var houses:Array=bot.view.buildings().map(func(u): return Rect2(u.at-Vector2.ONE*u.half,Vector2.ONE*u.half*2.))
	while sim.diagnostic_predicate((left>0),bot.team,"spots:90:1"):
		left-=1
		if sim.diagnostic_predicate((p[0]>=offsets.size()),bot.team,"spots:92:2"):
			p[0]=0
			p[1]+=1
		if sim.diagnostic_predicate((p[1]>2),bot.team,"spots:95:2"):
			found[type]=Vector2i(-999,-999)
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_exhausted",bot.team,"Spots.work",{"building":type,"anchor":from,"passes":p[1]})
			progress.erase(type)
			bad.clear()
			type=""
			return
		var cell=home+offsets[p[0]]
		p[0]+=1
		if sim.diagnostic_predicate((bad.has(cell) or refused.get([type,cell],0.)>sim.clock),bot.team,"spots:103:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"cached_bad_or_timed_refusal"})
			continue
		var c:Vector2=build.centre(cell)
		if type=="outpost" and bot.p12_adaptive!=null and (bot.p12_basic==null or bot.base.expansion==null) and not bot.p12_adaptive.legal_site(bot,c): continue
		if type=="outpost" and bot.base.expansion!=null and bot.base.expansion.destination!=null and c.distance_to(bot.base.expansion.destination.at)>=25.: continue
		if type=="outpost" and bot.base.posts.center!=null and from.is_finite() and c.distance_to(from)>18.: continue
		# the cheap refusals first
		if sim.diagnostic_predicate((touches(c,half,houses) or not bot.view.explored(c)),bot.team,"spots:106:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"occupied_spacing_or_unexplored"})
			continue
		if sim.diagnostic_predicate((type=="reactor" and not bot.late.apart(c)),bot.team,"spots:107:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"reactor_spacing"})
			continue
		if type=="turret" and bot.base.posts.turret_support.active() and not bot.base.posts.turret_support.site(c):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"k4_turret_support_site"})
			continue
		# first with room to pass around, then close, then anywhere the rules allow
		if sim.diagnostic_predicate((p[1]<2 and not clear_of_lanes(c,half)),bot.team,"spots:109:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"blocks_lane"})
			continue
		if sim.diagnostic_predicate((p[1]==0 and crowded(c,half,houses)),bot.team,"spots:110:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":"crowded_first_pass"})
			continue
		progress[type]=p
		var refuse=build.plainly_no(bot.team,type,cell,build.taken())
		if sim.diagnostic_predicate((refuse!=""),bot.team,"spots:112:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.work",{"building":type,"cell":cell,"pass":p[1],"reason":refuse})
			refused[[type,cell]]=sim.clock+45.
			return
		pending[type]={"cell":cell,"row":0,"so_far":{"low":INF,"high":-INF,"steep":false}}
		judge()
		return
	progress[type]=p

# The full test of construct.gd can_build() a piece at a time, as siting.gd asks it for the player: the ground by rows,
# then what stands around, then the ways a builder could come, a few a call.
func judge():
	var build=sim.works.build
	var q:Dictionary=pending[type]
	var cell:Vector2i=q.cell
	var c:Vector2=build.centre(cell)
	var half=float(sim.econ.size[type][0])
	var r:Rect2=build.rect_at(c,half)
	var rows=int(r.size.x*2.)+1
	var reason:String=""
	if sim.diagnostic_predicate((q.row<rows),bot.team,"spots:131:1"):
		var share=maxi(1,POINTS/rows)
		reason=build.ground_rows(r,q.row,q.row+share,q.so_far)
		q.row+=share
		if sim.diagnostic_predicate((reason=="" and q.row>=rows),bot.team,"spots:135:2"): reason=build.ground_rest(r,q.so_far)
		if sim.diagnostic_predicate((reason==""),bot.team,"spots:136:2"): return
	elif sim.diagnostic_predicate((not q.has("berths")),bot.team,"spots:137:1"):
		var others:Array=build.taken()          # anew: something may have been ordered meanwhile
		reason=build.plainly_no(bot.team,type,cell,others)
		if sim.diagnostic_predicate((reason==""),bot.team,"spots:140:2"): reason=build.too_close(bot.team,type,cell,-1.,others)
		if sim.diagnostic_predicate((reason=="" and not bad.has(cell)),bot.team,"spots:141:2"):
			q.berths=build.berths(c,half)
			return
	else:
		var hq=sim.bases[bot.team]
		var from:Vector2=hq.at+hq.get_meta("front")*9.
		var left=ROUTES
		while sim.diagnostic_predicate((left>0 and not q.berths.is_empty()),bot.team,"spots:148:2"):
			var b:Array=q.berths.pop_front()
			if sim.diagnostic_predicate((sim.field.space(b[0]+b[1]*4.)<1.2 or sim.field.space(b[0]+b[1]*1.5)<.5 or not build.stand_at(b).is_finite()),bot.team,"spots:150:3"): continue
			left-=1
			if sim.diagnostic_predicate((build.reachable(from,b[0]+b[1]*4.)),bot.team,"spots:152:3"):
				found[type]=cell
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_selected",bot.team,"Spots.judge",{"building":type,"cell":cell,"berth":b,"from":from})
				progress.erase(type)
				pending.erase(type)
				type=""
				return
		if sim.diagnostic_predicate((not q.berths.is_empty()),bot.team,"spots:158:2"): return
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("placement_candidate_refused",bot.team,"Spots.judge",{"building":type,"cell":cell,"reason":reason if reason!="" else "no_usable_berth_or_cached_bad_cell"})
	refused[[type,cell]]=sim.clock+45.
	pending.erase(type)

# A building stands closer than the rules let two stand.
func touches(c:Vector2,half:float,houses:Array)->bool:
	var r=Rect2(c-Vector2.ONE*(half+3.9),Vector2.ONE*(half+3.9)*2.)
	for h in houses: if sim.diagnostic_predicate((r.intersects(h)),bot.team,"spots:165:18"): return true
	return false

func blocks_dock(c:Vector2,half:float)->bool:
	for l in dock_lanes():
		if sim.diagnostic_predicate((Geometry2D.get_closest_point_to_segment(c,l[0],l[1]).distance_to(c)<half+l[2]),bot.team,"spots:170:2"): return true
	return false

func crowded(c:Vector2,half:float,houses:Array)->bool:
	var r=Rect2(c-Vector2.ONE*(half+6.),Vector2.ONE*(half+6.)*2.)
	for h in houses: if sim.diagnostic_predicate((r.intersects(h)),bot.team,"spots:175:18"): return true
	return false
