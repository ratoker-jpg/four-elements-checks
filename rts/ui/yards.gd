extends "res://rts/ui/pane.gd"
# Beside the small map: every factory and laboratory of one's own with what it makes, the same bar and seconds as over the houses
# (house_bars.gd), for the time the camera is in the fight (brief 474). A press picks the house, one more press shows it.
# data: [house_work.gd of a house + {id, kind, title, picked}]
const Work=preload("res://rts/house_work.gd")
const WIDE=112.
const HIGH=222.                      # as high as the small map
const PAD=5.

func _init(): rises=Vector2(-14,0)
func shown()->bool: return data!=null and data.size()>0
func columns()->int: return 1 if data.size()<=7 else 2
func lines()->int: return ceili(data.size()/float(columns()))
func step()->float: return clampf((HIGH-PAD*2.)/lines(),30.,42.4)
func measure():
	units=Vector2(WIDE*columns()+PAD*2.,lines()*step()+PAD*2.)
	plain()

# What the plate shows of this side; the order never changes while the houses stand.
static func read(sim,selection)->Array:
	var out:=[]
	for u in sim.units_of(selection.team):
		if not u.kind in ["factory","laboratory"] or u.progress<1.: continue
		var q:=Work.of(sim,u,selection.team)
		if q.is_empty(): q=Work.pack("idle",[u.kind],"",0.,0.,0,"")
		# only what is seen on the plate: it is drawn anew when this changes
		out.append({"id":u.id,"kind":u.kind,"what":q.what,"face":q.face,"name":q.name,"stop":q.stop,"more":q.more,"clock":Work.clock(q.left),"done":snappedf(q.done,.01),"picked":u in selection.picked})
	out.sort_custom(func(a,b): return a.id<b.id if a.kind==b.kind else a.kind<b.kind)
	return out

func paint():
	plate()
	var high:=step()
	for i in data.size(): cell(Rect2(PAD+(i/lines())*WIDE,PAD+(i%lines())*high,WIDE,high-2.),data[i])

func cell(r:Rect2,q:Dictionary):
	var id:="yard:%d"%q.id
	var idle:bool=q.what=="idle"
	if q.picked or hot==id or held==id: r=button_face(r,KEY,id,q.picked,false)
	else:
		soft(id+"over",0.)
		soft(id+"on",0.)
	var stands:bool=q.stop=="energy"
	var box:=Rect2(r.position+Vector2(3,2),Vector2(44,r.size.y-4))
	var tone:=Color(1,1,1,.5 if idle else (.6 if stands else 1.))
	var t=hud.portrait(q.face[0].trim_prefix("hull_"),q.face[1].trim_prefix("gun_"),0,0,Look.me) if q.what=="tank" else null
	if t:
		var size_:=Vector2(44,33)*minf(1.,(r.size.y+3.)/33.)
		picture(t,Rect2(box.get_center()-size_*.5,size_),tone)
	else: photo(q.face[0],box,-1,tone)
	var x:=r.position.x+51
	var to:=r.end.x-7
	var mid:=r.get_center().y
	if idle: say("стоит" if q.kind=="factory" else "свободна",x,mid,13,Look.ENERGY if q.kind=="factory" else Look.DIM,700,0.,to-x)
	else:
		var y:=mid-5.
		var from:=x
		if stands:
			art("energy",Vector2(x+6,y),15)
			from+=15
		say(q.clock,from,y,14,Look.ENERGY if stands else Look.TXT,800)
		if q.more>0: say("+%d"%q.more,to,y,13,Look.DIM,700,1.)
		bar(x,mid+6.,to-x,q.done,Look.ENERGY.darkened(.28) if stands else (Look.ENERGY if q.what=="refit" else Look.own()),5)
	var words:String="Без дела" if idle else q.name+(", в очереди ещё %d"%q.more if q.more else "")
	zone(r,id,"Завод" if q.kind=="factory" else "Лаборатория","",func(_e): hud.pick_house(q.id),false,"Нет энергии: работа стоит" if stands else "",words+". Клик выберет, ещё раз покажет")
