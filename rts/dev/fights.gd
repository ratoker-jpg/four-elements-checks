extends RefCounted
# Where they shoot now: the alarms of the last seconds of the match, gathered into heaps. It only listens.
const Names=preload("res://rts/names.gd")
const SPAN=4.               # seconds of the match
const REACH=35.             # metres: hits nearer than this are one fight
const FORGET=12000          # ms with no press: the round over the fights starts anew
var sim
var cells={}                # Vector4i(second, x, z, team) -> [clock, point, hits]
var shown=[]                # where the camera has already been in this round
var asked=-1000000

func hook(match_):
	sim=match_
	cells={}
	shown=[]
	if not sim.alarm.is_connected(on_alarm): sim.alarm.connect(on_alarm)

# A scout or a radar that noticed somebody is no fight.
static func is_fire(text:String)->bool:
	return text in Names.UNDER_FIRE.values() or text==Names.alarm("") or text.begins_with("Сборщик уходит")

func on_alarm(team:int,p:Vector2,text:String):
	if not is_fire(text): return
	var key=Vector4i(int(sim.clock),floori(p.x/8.),floori(p.y/8.),team)
	var c=cells.get(key)
	if c==null:
		if cells.size()>300: prune()
		cells[key]=[sim.clock,p,1]
	else:
		c[2]+=1
		c[1]+=(p-c[1])/c[2]

func prune():
	for key in cells.keys(): if sim.clock-cells[key][0]>SPAN: cells.erase(key)

# [[middle, hits]], the hottest first. "may" (team, point) leaves out what the one at the screen must not know.
func heaps(may:=Callable())->Array:
	prune()
	var list=[]
	for key in cells:
		if not may.is_valid() or may.call(key.w,cells[key][1]): list.append(cells[key])
	list.sort_custom(func(a,b): return a[2]>b[2])
	var out=[]
	for c in list:
		var near=null
		for h in out:
			if near==null and h[0].distance_to(c[1])<REACH: near=h
		if near==null: out.append([c[1],c[2]])
		else:
			near[1]+=c[2]
			near[0]+=(c[1]-near[0])*(float(c[2])/near[1])
	out.sort_custom(func(a,b): return a[1]>b[1])
	return out

# The next fight to look at: [point, its number, fights in all], [] when nobody shoots.
func next(may:=Callable())->Array:
	var list=heaps(may)
	var now=Time.get_ticks_msec()
	if list.is_empty() or now-asked>FORGET: shown=[]
	asked=now
	if list.is_empty(): return []
	var pick=-1
	for i in list.size():
		if pick<0 and not shown.any(func(p): return p.distance_to(list[i][0])<REACH): pick=i
	if pick<0:
		shown=[]
		pick=0
	shown.append(list[pick][0])
	return [list[pick][0],pick+1,list.size()]
