extends "res://rts/ui/pane.gd"
# Three lines for the first match of a player: what to do and how it is won. A line that is done goes out by itself,
# the cross puts the plate away for good. shell.gd decides whether it is shown, see Options.goals.
# data: {"lines":[{id,text,how,done}]}
const STEP=30.
const STAY=4.               # seconds a done line still stands, ticked
const TANKS=5
signal closed
func _init(): rises=Vector2(-14,0)
func shown()->bool: return data!=null and data.lines.size()>0
func measure():
	var w=width("Как победить",15,800)+40
	for q in data.lines: w=maxf(w,width(q.text,14,600)+30)
	units=Vector2(w+30,data.lines.size()*STEP+44)
	plain()
func paint():
	plate(.2)
	say("Как победить",16,21,15,Look.TXT,800)
	var r=Rect2(units.x-36,7,28,28)
	button_face(r,KEY,"goals:close",false,false)
	icon("cancel",r.get_center(),14,Look.DIM)
	for i in data.lines.size():
		var q=data.lines[i]
		var y=54.+i*STEP
		var ready:bool=q.done
		var c=Vector2(24,y)
		if ready: icon("check",c,17,Look.own().lightened(.35))
		else: rim(Rect2(c-Vector2(6,6),Vector2(12,12)),6.,Color(Look.TXT,.75))
		say(q.text,42,y,14,Look.DIM if ready else Look.TXT,600)
		zone(Rect2(6,y-STEP*.5,units.x-12,STEP),"goal:"+q.id,q.text,"",Callable(),false,"",q.how)
	zone(r,"goals:close","Больше не показывать","",func(_e): closed.emit())

static func lines(sim,team:int)->Array:
	var foes=range(sim.sides.size()).filter(func(n): return sim.hostile(team,n)).size()
	var works=sim.works
	var made:int=works.stats[team].tanks
	return [
		{"id":"base","text":"Построй сепаратор и электростанцию","how":"Щёлкни по строителю, нажми B и выбери здание","done":not works.finished(team,"separator").is_empty() and not works.finished(team,"powerplant").is_empty()},
		{"id":"tanks","text":"Построй завод и собери танки: %d из %d"%[mini(made,TANKS),TANKS],"how":"Щёлкни по готовому заводу и нажми «Собрать»","done":made>=TANKS},
		{"id":"win","text":"Снеси штаб врага" if foes==1 else "Снеси штабы врагов","how":"F2 берёт всю армию, потом A и щелчок по карте","done":sim.winner>=0 and sim.won(team)}]

# What was done once stays done; time is the clock of the match.
var since={}
func renew(sim,team:int):
	var out=[]
	for q in lines(sim,team):
		if q.done and not since.has(q.id): since[q.id]=sim.clock
		q.done=since.has(q.id)
		if not q.done or sim.clock-since[q.id]<STAY: out.append(q)
	feed({"lines":out})
