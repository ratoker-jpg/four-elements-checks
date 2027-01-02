extends SceneTree
# Сторож по готовым записям (бриф 455): повтор match.r4e и журнал match.журнал.txt рядом с ним, без мира и без партии.
#   godot --headless --path . --script rts/watch/hunt_tape.gd -- <папка с партиями или папка партии> [ещё папки]
# Видит меньше, чем живой сторож (rts/watch/hunt.gd): тумана и линии огня в записи нет, поэтому «танк молчит» считается
# только когда по нему самому бьют с дальности его пушки (линия, значит, есть).
const Film=preload("res://rts/replay/film.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Traits=preload("res://rts/traits.gd")
const STREAMS:=["flamethrower","freeze","isida"]
const SILENT_S:=8
const STUCK_S:=12
const HARVEST_S:=30
const SITE_S:=45
const QUEUE_S:=30
const MOST_LINES:=3

var ranges:={}
var film
var tally:={}
var total:={}
var examples:={}
var guns:={}              # "gun M" -> [стоит видел, стрелял, едет видел, стрелял]
var match_name:=""
var by_side:={}
var trace_:=PackedStringArray()      # trace=№[,№]:с_секунды:по_секунду — где машина была, что ей велено, кто рядом

func _initialize(): go.call_deferred()

func go():
	var dirs:=[]
	for arg in OS.get_cmdline_user_args():
		if FileAccess.file_exists(arg.path_join("match.r4e")): dirs.append(arg)
		else:
			var subs:=Array(DirAccess.get_directories_at(arg))
			subs.sort()
			for d in subs: if FileAccess.file_exists(arg.path_join(d).path_join("match.r4e")): dirs.append(arg.path_join(d))
	var done:=0
	var skipped:=[]
	for arg in OS.get_cmdline_user_args(): if arg.begins_with("trace="): trace_=arg.substr(6).split(":")
	for dir in dirs:
		match_name=dir.get_file()
		var why:=one(dir)
		if why!="": skipped.append(match_name+": "+why)
		else: done+=1
	for rule in total:
		print("  HUNTTOTAL %s: %d тревог в %d партиях"%[rule,total[rule][0],total[rule][1].size()])
	var sides:=by_side.keys()
	sides.sort()
	for k in sides: if by_side[k]>=3: print("  HUNTSIDE %s: %d"%[k,by_side[k]])
	var keys:=guns.keys()
	keys.sort()
	for k in keys:
		var q:Array=guns[k]
		print("  HUNTSTAT %s | по стоящей: под обменом %d с, стрелял %.0f%% | по едущей: %d с, стрелял %.0f%%"%[k,q[0],100.*q[1]/maxi(1,q[0]),q[2],100.*q[3]/maxi(1,q[2])])
	print("  HUNTTAPE партий %d, пропущено %d %s"%[done,skipped.size(),str(skipped.slice(0,6))])
	print("END PASS 1 BAD 0")
	quit()

func raise(rule:String,id:int,from:int,till:int,detail:String):
	if not total.has(rule): total[rule]=[0,{}]
	total[rule][0]+=1
	total[rule][1][match_name]=true
	tally[rule]=tally.get(rule,0)+1
	var side:=who(id) if film.things.has(id) else "-"
	by_side[rule+" | "+side]=by_side.get(rule+" | "+side,0)+1
	if tally[rule]<=MOST_LINES:
		print("  HUNT %s | %s | №%d %s | с %d:%02d по %d:%02d (%d с) | %s"%[rule,match_name,id,who(id) if film.things.has(id) else "",from/60,from%60,till/60,till%60,till-from,detail])

func range_of(gun:String,rules:String)->float:
	var k:=rules+gun
	if not ranges.has(k):
		RulesMode.use(rules)
		var t1:Dictionary=Traits.rule("t1_guns")
		Tank.tune(t1.set if t1.on else {})
		var spec:Dictionary=Tank.rules.types[gun]
		var ref:Dictionary=spec.levels[3]
		ranges[k]=Tank.rules.scale*ref.get("range_min_damage",ref.get("range",0.))+spec.adjust
	return ranges[k]

# ---------- запись ----------
var now_:=PackedInt32Array()
var next_:=PackedInt32Array()
func where(id:int,sec:int)->Vector3:
	var k:float=film.sample(id,sec*1000,now_,next_)
	if k<0.: return Vector3.INF
	return Vector3(lerpf(now_[0],next_[0],k),lerpf(now_[1],next_[1],k),lerpf(now_[2],next_[2],k))/32.
func flags(id:int,sec:int)->int:
	return now_[11] if film.sample(id,sec*1000,now_,next_)>=0. else 0
func alive(t,sec:int)->bool: return t.born<=sec*1000 and t.gone>sec*1000

# ---------- журнал ----------
var hits:={}          # жертва -> {секунда: [стрелки]}
var fired:={}         # стрелок -> {секунда: true}
var orders:={}        # машина -> [[секунда, приказ, Vector2 цели]]
var friendly:={}      # стрелок -> [секунда, жертва, сколько раз]

static func field_of(row:String,key:String)->String:
	var i:=row.find("| "+key+"=")
	if i<0: return ""
	return row.substr(i+key.length()+3).get_slice(" |",0)

func hit(from:int,to:int,sec:int,real:bool):
	var a=film.things.get(from)
	var b=film.things.get(to)
	if a==null or b==null or from==to: return
	if a.team==b.team and real:
		if not friendly.has(from): friendly[from]=[sec,to,0]
		friendly[from][2]+=1
		return
	if not hits.has(to): hits[to]={}
	if not hits[to].has(sec): hits[to][sec]=[]
	hits[to][sec].append(from)

func read_journal(path:String)->bool:
	hits.clear()
	fired.clear()
	orders.clear()
	friendly.clear()
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null: return false
	while f.get_position()<f.get_length():
		var row:=f.get_line()
		if not row.begins_with("t="): continue
		var word:=row.get_slice(" | ",1)
		var sec:=int(row.substr(2,row.find(" ",2)-2).to_float())
		if word=="выстрел":
			var from:=field_of(row,"№").to_int()
			var out:=field_of(row,"исход")
			if not out.begins_with("попал"): continue
			var bits:=out.split("№")
			for i in range(1,bits.size()): hit(from,bits[i].get_slice(" ",0).to_int(),sec,true)      # to_int склеил бы все цифры строки
		elif word=="урон":
			var from:=field_of(row,"от").to_int()
			if from<=0: continue
			var to:=field_of(row,"по").to_int()
			if not fired.has(from): fired[from]={}
			fired[from][sec]=true
			if field_of(row,"за_секунду").to_int()>0: hit(from,to,sec,true)
		elif word=="машина":
			var id:=field_of(row,"№").to_int()
			var at:=Vector2.INF
			var q:=field_of(row,"куда")
			if q!="": at=Vector2(q.get_slice(",",0).substr(1).to_float(),q.get_slice(",",1).to_float())
			if not orders.has(id): orders[id]=[]
			orders[id].append([sec,field_of(row,"приказ"),at])
	return true

func who(id:int)->String:
	var t=film.things.get(id)
	return "?" if t==null else "сторона %d (%s)"%[t.team,film.head.sides[t.team].who]

func order_at(id:int,sec:int)->Array:
	var out:=[0,"",Vector2.INF]
	for q in orders.get(id,[]):
		if q[0]>sec: break
		out=q
	return out

func trace(id:int,from:int,till:int):
	var t=film.things.get(id)
	if t==null: return
	print("  TRACE %s №%d %s %s, %s"%[match_name,id,t.kind,str(t.info.slice(3)),who(id)])
	for sec in range(from,till+1):
		var p:=where(id,sec)
		var state:=flags(id,sec)
		var yaw:float=now_[3]*360./4096.
		var near:=[]
		for o in film.order:
			if o.id==id or not alive(o,sec): continue
			if o.kind=="house":
				var at:=Vector2(o.info[5],o.info[6])/32.
				if at.distance_to(Vector2(p.x,p.z))<o.info[8]/32.+5.: near.append("%s%d@%.0f"%[o.info[4],o.id,at.distance_to(Vector2(p.x,p.z))])
			elif o.kind!="drone":
				var q:=where(o.id,sec)
				if q.is_finite() and Vector2(q.x-p.x,q.z-p.z).length()<6.: near.append("%s%d/%d@%.1f"%[o.kind,o.id,o.team,Vector2(q.x-p.x,q.z-p.z).length()])
		var order:=order_at(id,sec)
		print("  TRACE %d (%.1f,%.1f) y%.1f курс %.0f флаги %d | %s %s с %d | рядом %s"%[sec,p.x,p.z,p.y,yaw,state,order[1],str(order[2]),order[0],str(near)])

# ---------- одна партия ----------
func one(dir:String)->String:
	film=Film.new()
	var why:String=film.load_file(dir.path_join("match.r4e"))
	if why!="": return why
	now_.resize(16)
	next_.resize(16)
	if not read_journal(dir.path_join("match.журнал.txt")): return "нет журнала"
	var rules:=str(film.head.rules)
	RulesMode.use(rules)
	tally={}
	var length:int=film.length/1000
	if trace_:
		for id in trace_[0].split(","): trace(id.to_int(),trace_[1].to_int(),trace_[2].to_int())
		return ""
	for s in film.shots:
		if s[1]!="shot": continue
		if not fired.has(s[2]): fired[s[2]]={}
		fired[s[2]][int(s[0]/1000)]=true
	var tanks:Array=film.order.filter(func(t): return t.kind=="tank")
	for t in tanks: silent_and_guns(t,rules,length)
	for t in film.order:
		if t.kind=="tank" or t.kind=="worker":
			stuck(t,length)
			flapping(t)
		if t.kind=="worker" and t.info[4]=="harvester": idle(t,tanks,length)
	houses(length)
	books(length)
	for id in friendly:
		raise("friendly_fire",id,friendly[id][0],friendly[id][0],"по своему №%d, раз: %d"%[friendly[id][1],friendly[id][2]])
	if not tally.is_empty(): print("  HUNTMATCH %s %s (%s): %s"%[match_name,film.head.map,rules,str(tally)])
	return ""

# По танку бьют с дальности его пушки (значит, линия есть), а он не стреляет. Заодно: доля стрельбы по стоящей и едущей.
func silent_and_guns(t,rules:String,length:int):
	var gun:String=t.info[5]
	if gun=="isida": return
	var reach:float=range_of(gun,rules)
	var mine:Dictionary=fired.get(t.id,{})
	var under:Dictionary=hits.get(t.id,{})
	if under.is_empty(): return
	var spec:Dictionary=Tank.rules.types[gun].levels[int(t.info[7])]
	var cycle:=int(ceilf(float(spec.get("reload",0.))+float(spec.get("shot_delay",0.))))+1
	if gun=="shotgun": cycle=int(ceilf(float(spec.get("charge",3.))))+1
	if gun=="ricochet": cycle=int(ceilf(float(spec.get("energy_per_shot",1.))/maxf(1.,float(spec.get("energy_recharge",1.)))))+1
	if gun=="railgun": cycle=int(ceilf(float(spec.get("charge",4.))+float(spec.get("shot_delay",1.))))+1      # у рельсы перезарядка в "charge"
	var need:=maxi(SILENT_S,cycle+3)
	var since:=-1
	var last:=-10
	var seen_by:=0
	var end:=mini(length,int(t.gone/1000))
	for sec in range(int(t.born/1000)+1,end):
		for d in 3:
			for a in under.get(sec-d,[]):
				var other=film.things.get(a)
				if other==null or not alive(other,sec) or other.kind!="tank": continue
				var pa:=where(a,sec)
				var pb:=where(t.id,sec)
				if not pa.is_finite() or not pb.is_finite() or Vector2(pa.x-pb.x,pa.z-pb.z).length()>reach*.9 or pa.y-pb.y>3.: continue
				last=sec
				seen_by=a
		var engaged:=sec-last<=0
		var shooting:=false
		for d in cycle+1: if mine.has(sec-d): shooting=true
		if gun in STREAMS and flags(t.id,sec)&8: shooting=true
		if engaged:
			var pa:=where(seen_by,sec)
			var pw:=where(seen_by,sec-1)
			var moving:=pw.is_finite() and Vector2(pa.x-pw.x,pa.z-pw.z).length()>1.5
			var k:="%s M%d"%[gun,int(t.info[7])]
			if not guns.has(k): guns[k]=[0,0,0,0]
			guns[k][2 if moving else 0]+=1
			if shooting: guns[k][3 if moving else 1]+=1
		var bad:=sec-last<=2 and not shooting and not (flags(t.id,sec)&1) and not (gun=="vulcan" and flags(t.id,sec)&2)      # 1: лежит на боку, 2: нагрет
		if bad:
			if since<0: since=sec
		elif since>=0:
			if sec-since>=need: quiet(t,gun,since,sec,seen_by,reach)
			since=-1
	if since>=0 and end-since>=need: quiet(t,gun,since,end,seen_by,reach)

func quiet(t,gun:String,from:int,till:int,foe:int,reach:float):
	var mid:=(from+till)/2
	var pa:=where(foe,mid)
	var pb:=where(t.id,mid)
	var pw:=where(foe,mid-1)
	var q:=order_at(t.id,mid)
	var other=film.things.get(foe)
	film.sample(t.id,mid*1000,now_,next_)
	var way:float=(now_[3]+now_[6])*TAU/4096.      # корпус и башня
	var off:=rad_to_deg(absf(Vector2(-sin(way),-cos(way)).angle_to(Vector2(pa.x-pb.x,pa.z-pb.z))))
	raise("silent",t.id,from,till,"%s+%s M%s молчит, а по нему бьёт №%d %s с %.1f м (его дальность %.1f, враг едет %.1f м/с), ствол мимо на %.0f°, приказ %s"%[t.info[4],gun,t.info[7],foe,other.info[5] if other else "?",Vector2(pa.x-pb.x,pa.z-pb.z).length(),reach,Vector2(pa.x-pw.x,pa.z-pw.z).length() if pw.is_finite() else 0.,off,q[1]])

# Толкутся на месте: приказ переписывают снова и снова, а машина никуда не уезжает.
func flapping(t):
	var rows:Array=orders.get(t.id,[])
	var j:=0
	var quiet_till:=0
	for i in rows.size():
		var sec:int=rows[i][0]
		while sec-rows[j][0]>15: j+=1
		if i-j<8 or sec<quiet_till or not alive(t,sec) or not alive(t,rows[j][0]+1): continue
		var a:=where(t.id,rows[j][0]+1)
		var b:=where(t.id,sec)
		var shooting:=false
		for d in 15: if fired.get(t.id,{}).has(sec-d): shooting=true
		if shooting or Vector2(a.x-b.x,a.z-b.z).length()>6.: continue
		quiet_till=sec+60
		var goals:={}
		for k in range(j,i+1): goals["%s %s"%[rows[k][1],str(rows[k][2])]]=true
		raise("order_flapping",t.id,rows[j][0],sec,"%d смен приказа за %d с, сдвиг %.0f м в (%.0f,%.0f), приказы: %s"%[i-j,sec-rows[j][0],Vector2(a.x-b.x,a.z-b.z).length(),b.x,b.z,str(goals.keys().slice(0,3))])

# Приказ ехать есть, а машина не двигается.
func stuck(t,length:int):
	if not orders.has(t.id): return
	var end:=mini(length,int(t.gone/1000))
	var at:=Vector3.INF
	var since:=0
	var told:=false
	var was:=[0,"",Vector2.INF]
	for sec in range(int(t.born/1000)+1,end):
		var q:=order_at(t.id,sec)
		var p:=where(t.id,sec)
		var going:bool=q[1] in ["move","attack_move","patrol"] and q[2]!=Vector2.INF and Vector2(p.x,p.z).distance_to(q[2])>12.
		if going:
			for d in 4: if fired.get(t.id,{}).has(sec-d) or hits.get(t.id,{}).has(sec-d): going=false
		if q[0]>since and (q[1]!=was[1] or q[2]!=was[2]): going=false      # приказ сменили: отсчёт заново
		was=q
		if not going or not at.is_finite() or p.distance_to(at)>1.5:
			if told: told=false
			at=p
			since=sec
			continue
		if sec-since>=STUCK_S and not told:
			told=true
			raise("stuck",t.id,since,sec,"%s, приказ %s к %s, стоит в (%.0f,%.0f), до цели %.0f м"%[t.info[5] if t.kind=="tank" else t.info[4],q[1],str(q[2]),p.x,p.z,Vector2(p.x,p.z).distance_to(q[2])])

func ore_left(sec:int)->bool:
	for i in film.ore:
		var rows:Array=film.ore[i]
		var j:=Film.index(rows,sec*1000)
		if j<0 or rows[j][1]>0: return true
	return film.ore.is_empty()

func idle(t,tanks:Array,length:int):
	var end:=mini(length,int(t.gone/1000))
	var at:=Vector3.INF
	var load_:=-1
	var since:=0
	var told:=false
	for sec in range(int(t.born/1000)+1,end):
		var p:=where(t.id,sec)
		var state:=flags(t.id,sec)
		var cargo:int=now_[6]
		var busy:=state==6 or state==7
		if busy or not at.is_finite() or p.distance_to(at)>1. or cargo!=load_:
			at=p
			load_=cargo
			since=sec
			told=false
			continue
		if sec-since<HARVEST_S or told: continue
		var danger:=false
		for e in tanks:
			if e.team!=t.team and alive(e,sec):
				var pe:=where(e.id,sec)
				if pe.is_finite() and pe.distance_to(p)<30.:
					danger=true
					break
		if danger or not ore_left(sec): continue
		told=true
		var q:=order_at(t.id,sec)
		raise("idle_harvester",t.id,since,sec,"сборщик стоит в (%.0f,%.0f), приказ %s, груз %d%%"%[p.x,p.z,q[1],cargo])

func houses(length:int):
	for t in film.order:
		if t.kind!="house": continue
		var end:=mini(length,int(t.gone/1000))
		var rows:Array=film.states.get(t.id,[])
		var since:=-1
		var built:=-1
		var i:=0
		var told:=false
		for sec in range(int(t.born/1000)+1,end):
			while i<rows.size() and rows[i][0]<=sec*1000:
				if rows[i][1]!=built:
					built=rows[i][1]
					since=sec
					told=false
				i+=1
			if built>=0 and built<200 and since>=0 and sec-since>=SITE_S and not told:
				told=true
				var men:=[]
				for w in film.order:
					if w.kind=="worker" and w.info[4]=="builder" and w.team==t.team and alive(w,since+SITE_S/2):
						var p:=where(w.id,sec)
						var q:=order_at(w.id,sec)
						men.append("№%d %s в %.0f м"%[w.id,q[1],Vector2(p.x-t.info[5]/32.,p.z-t.info[6]/32.).length()])
				raise("site",t.id,since,sec,"%s: стройка стоит на %d%%, строители: %s"%[t.info[4],built/2,str(men) if men else "нет ни одного"])
		var line:Array=film.work.get(t.id,[])
		for j in line.size():
			var q:Array=line[j]
			if not q[1] in ["tank","worker","study"]: continue
			var till:int=int(line[j+1][0]/1000) if j+1<line.size() else end
			var from:=int(q[0]/1000)
			if till-from<QUEUE_S: continue
			var short:=0
			for row in film.money:
				var s:int=row[0]/1000
				if s>=from and s<=till and row[1][t.team][2]>row[1][t.team][3]: short+=1
			if short*2<till-from: raise("queue",t.id,from,till,"%s: %s «%s» застрял на %d%% при энергии в порядке"%[t.info[4],q[1],q[2],q[3]])

func books(length:int):
	var bad:=false
	for row in film.money:
		for team in film.head.sides.size():
			if (row[1][team][0]<0 or row[1][team][1]<0) and not bad:
				bad=true
				raise("money_negative",team,row[0]/1000,row[0]/1000,"минералы %d, элементы %d"%[row[1][team][0],row[1][team][1]])
	for t in film.order:
		if t.kind=="house" and t.info[4]=="hq" and t.killed and t.gone<film.length-10000 and film.head.sides.size()==2:
			raise("match_not_ended",t.id,t.gone/1000,length,"штаб стороны %d пал, а партия шла дальше"%t.team)
