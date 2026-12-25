extends RefCounted
# Where the ghost of a building stands: the pointed cell when it fits, else the nearest one that does. The same rules as
# construct.gd can_build(), asked a piece at a time: a frame gives the search BUDGET microseconds and no more. Until the
# search has ended the ghost stays where it was. A place once found is kept while the pointer wanders near it: another one
# has to be a whole cell nearer to win. The way from the headquarters is looked for once, the rest start where it ended.
const Construct=preload("res://rts/construct.gd")
const BUDGET=1000
const AGAIN=500          # ms: the world changes, a finished answer is looked at anew
const NOBODY="Строителю не подъехать к площадке"
signal go_on
var sim
var build
var shown={}             # {type, cell, yaw, reason}: the last whole answer
var asked=[]             # team, type, cell, yaw of the search under way or finished
var told=[]              # what the shown answer was given to
var waits=0              # frames the search for another one has taken since then
const PATIENT=4          # and this many of them nobody notices
var number=0             # of the search: an older one that wakes up sees that it is over
var busy=false
var done_at=0
var from_=0              # when this frame's share began
var share=0
var anchor=Vector2.INF   # a place known to be reached from the headquarters
var lost={}              # nodes of the path grid that cannot be
var longest=0            # microseconds of the longest share, for the checks
var tried=0

func _init(match_):
	sim=match_
	build=sim.works.build

# What to draw now. The match without a picture gets a whole answer at once.
func ask(team:int,type:String,cell:Vector2i,yaw:float)->Dictionary:
	var what=[team,type,cell,yaw]
	if shown and shown.type!=type: shown={}
	if what!=asked or (not busy and Time.get_ticks_msec()-done_at>AGAIN):
		asked=what
		start()
	if sim.blind and busy:
		share=1<<60
		go_on.emit()
	return shown
# Nothing to show yet, or what is shown belongs to a place the pointer has left: then a grey one stands under it.
func waiting()->bool: return busy and told!=asked and (shown.is_empty() or waits>PATIENT)
# Once a frame.
func step():
	if not busy: return
	if told!=asked: waits+=1
	from_=Time.get_ticks_usec()
	share=BUDGET
	go_on.emit()
	longest=maxi(longest,Time.get_ticks_usec()-from_)
func stop():
	number+=1
	busy=false
	shown={}
	asked=[]
	told=[]
	waits=0
	go_on.emit()         # whoever still waits sees that it is over and leaves
func start():
	number+=1
	busy=true
	share=0
	anchor=Vector2.INF
	lost={}
	seek(number)
func over()->bool: return share<1<<59 and Time.get_ticks_usec()-from_>=share

func seek(me:int):
	await go_on
	if me!=number: return
	tried=0
	var team:int=asked[0]
	var type:String=asked[1]
	var want:Vector2i=asked[2]
	var yaw:float=asked[3]
	var others=build.taken()
	var first=await judge(me,team,type,want,yaw,others)
	if me!=number: return
	if first=="":
		answer(want,yaw,"")
		return
	var limit=INF
	var keep=null
	if shown and shown.reason=="" and shown.cell!=want:
		var far=Vector2(shown.cell-want).length()
		if far<=float(sim.traits.rule("build_zone").search)+.5:
			var still=await judge(me,team,type,shown.cell,yaw,others)
			if me!=number: return
			if still=="":
				keep=shown.cell
				limit=far-1.
	for off in build.around(team):
		if Vector2(off).length()>limit: break
		if keep!=null and want+off==keep: continue
		var reason=await judge(me,team,type,want+off,yaw,others)
		if me!=number: return
		if reason=="":
			answer(want+off,yaw,"")
			return
	if keep!=null: answer(keep,yaw,"")
	else: answer(want,yaw,first)
func answer(cell:Vector2i,yaw:float,reason:String):
	shown={"type":asked[1],"cell":cell,"yaw":yaw if yaw>=0. else maxf(0.,build.auto_yaw(asked[0],asked[1],cell)),"reason":reason}
	told=asked
	waits=0
	busy=false
	done_at=Time.get_ticks_msec()

func judge(me:int,team:int,type:String,cell:Vector2i,yaw:float,others:Array)->String:
	tried+=1
	if over(): await go_on
	if me!=number: return "-"
	var reason:String=build.plainly_no(team,type,cell,others)
	if reason!="": return reason
	var c:Vector2=build.centre(cell)
	var half=float(sim.econ.size[type][0])
	var r:Rect2=build.rect_at(c,half)
	var so_far={"low":INF,"high":-INF,"steep":false}
	var n=int(r.size.x*2.)+1
	for i in n:
		if over(): await go_on
		if me!=number: return "-"
		reason=build.ground_rows(r,i,i+1,so_far)
		if reason!="": return reason
	reason=build.ground_rest(r,so_far)
	if reason!="": return reason
	if over(): await go_on
	if me!=number: return "-"
	reason=build.too_close(team,type,cell,yaw,others)
	if reason!="": return reason
	for b in build.berths(c,half):
		if sim.field.space(b[0]+b[1]*4.)<1.2 or sim.field.space(b[0]+b[1]*1.5)<.5 or not build.stand_at(b).is_finite(): continue
		if over(): await go_on
		if me!=number: return "-"
		if near(team,b[0]+b[1]*4.): return ""
	return NOBODY
# Can a builder get there from the headquarters?
func near(team:int,p:Vector2)->bool:
	var node:Vector2i=sim.field.node_near(p)
	if lost.has(node): return false
	var hq=sim.bases[team]
	var yes:bool=build.reachable(anchor if anchor.is_finite() else hq.at+hq.get_meta("front")*9.,p)
	if yes: anchor=p
	else: lost[node]=true
	return yes
