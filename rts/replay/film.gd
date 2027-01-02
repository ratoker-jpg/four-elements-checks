extends RefCounted
# A replay read into memory (brief 413): where every machine was at every look, what every house showed, who fired when.
# Everything is a function of the moment, so a jump forwards or back gives the same picture. The file is checked field by
# field: whatever is wrong in it is left out or refused with words, nothing of it is ever run or loaded by name unchecked.
const Tape=preload("res://rts/replay/tape.gd")
const Construct=preload("res://rts/construct.gd")
const STATES=["tier_2","tier_3","factory_m1","factory_m2","factory_belt","factory_temper","separator_elements","separator_minerals","fast","slow","refit","guns","hulls","buildings","workers"]
const WORKERS=["builder","harvester"]
# what follows the moment and the name of an event: i number, s words, d the states of a house
const FORM={"tank":"iissii","worker":"iis","house":"iisiiiii","gate":"iissii","drone":"iii","gone":"ii","mods":"iii","b":"iiiidiiisii",
	"shot":"iiii","charge":"i","jet":"iiii","tsh":"iii","late":"isiii","tree":"iiii","bush":"ii","ore":"ii",
	"kill":"iii","dealt":"ii","bank":"ii","work":"issii","ward":"ii","pad":"isiiii","buff":"isii"}      # since brief 424

class Track:
	var at:=PackedInt32Array()       # number of the look
	var v:=PackedInt32Array()        # Tape.FIELDS numbers for each
class Thing:
	var id:=0
	var kind:=""                     # tank | worker | house | gate | drone
	var team:=0
	var born:=0                      # ms
	var gone:=1<<40
	var killed:=false
	var info:=[]                     # the fields of the announcing event

var path:=""                          # the file it was read from
var head:Dictionary
var foot:Dictionary
var cut:=false
var times:=PackedInt32Array()        # ms of every look
var things:={}                       # id -> Thing
var order:=[]                        # things as they came
var tracks:={}                       # id -> Track
var states:={}                       # id -> [[ms, fields..]]: what a house showed
var gear:={}                         # id -> [[ms, hull, gun]]: levels taken
var jets:={}                         # id -> [[ms, Vector3]]
var shots:=[]                        # [ms, name, ...] what is only seen once, in time order
var trees:={}                        # i -> [[ms, down, way]]
var bushes:={}                       # i -> [[ms, flat]]
var ore:={}                          # i -> [[ms, left of 64]]
var money:=[]                        # [ms, rows]
var length:=0                        # ms
var marks:=[]                        # [ms, kind, team, words]
# ---------- since brief 424; empty in older records ----------
var exact:=false                     # who killed whom and did how much is in the record itself
var kills:=[]                        # [ms, victim, by (0: nobody's gun), side of the one who did it or -1]
var dealt:={}                        # tank id -> [[ms, harm done to the foe so far]]
var banks:={}                        # team -> [[ms, minerals earned so far]]
var pads:={}                         # object on the flank -> [[ms, buff, last owner, who is taking it, how far of 100, shut for ms]]
var buffs:={}                        # "team:buff" -> [[ms, runs for ms, by whom]]
var wards:={}                        # tank id -> [[ms, what is left of its shield of 200]]
var work:={}                         # house id -> [[ms, kind, what, share of 100, how many wait behind it]]

func load_file(from:String)->String:
	path=from
	var q:=Tape.read(from)
	if q.has("error"): return q.error
	head=q.head
	foot=q.foot
	cut=q.cut
	exact=head.get("detail",0) is int and head.get("detail",0)>=1
	var map:=str(head.map)
	var maps=preload("res://rts/maps.gd")
	if not map in maps.names() and not map in maps.pool().map(func(m): return m.id): return "В этой игре нет карты «%s»"%map.left(40)
	var last:={}
	for piece in q.pieces:
		if not take(piece,last): return "Повтор повреждён: кусок записи не сходится"
	if times.is_empty(): return "В повторе нет ни одного кадра"
	length=times[-1]
	return ""

func take(piece:Dictionary,last:Dictionary)->bool:
	var ends=piece.get("ends")
	var at=piece.get("times")
	var moves=piece.get("moves")
	var events=piece.get("events")
	var cash=piece.get("money")
	if not ends is PackedInt32Array or not at is PackedInt32Array or not moves is PackedByteArray or not events is Array or not cash is Array or ends.size()!=at.size(): return false
	for e in events: if not event(e): return false
	var i:=0
	var n:int=moves.size()
	for f in ends.size():
		var stop:int=ends[f]
		if stop<i or stop>n or (times and at[f]<times[-1]): return false
		var number:=times.size()
		times.append(at[f])
		while i<stop:
			var vals=[0,0]
			for k in 2:
				var shift:=0
				while i<stop and shift<=35:
					var b:int=moves[i]
					i+=1
					vals[k]|=(b&127)<<shift
					shift+=7
					if b<128: break
			var id:int=vals[0]
			var mask:int=vals[1]
			if id<=0 or id>=3000000 or mask>=1<<Tape.FIELDS or not things.has(id): return false
			var t:Track=tracks.get(id)
			if t==null:
				t=Track.new()
				tracks[id]=t
			var now=last.get(id)
			if now==null:
				now=PackedInt32Array()
				now.resize(Tape.FIELDS)
			var kind:String=things[id].kind
			for k in Tape.FIELDS:
				if not mask&(1<<k): continue
				var v:=0
				var shift:=0
				while i<stop and shift<=35:
					var b:int=moves[i]
					i+=1
					v|=(b&127)<<shift
					shift+=7
					if b<128: break
				var x:int=now[k]+Tape.zag(v)
				if k>=3 and k<=8 and (k<6 or kind in ["tank","gate"]): x=posmod(x,4096)
				now[k]=clampi(x,-0x7fffffff,0x7fffffff)
			last[id]=now
			t.at.append(number)
			t.v.append_array(now)
	for row in cash:
		if not row is Array or row.size()!=2 or not row[0] is int or not row[1] is Array or row[1].size()!=head.sides.size(): return false
		for r in row[1]:
			if not r is Array or r.size()!=7 or r.any(func(x): return not x is int): return false
		money.append(row)
	return true

# One event: checked against its form, then filed where the player asks for it.
func event(e)->bool:
	if not e is Array or e.size()<2 or not e[0] is int or not e[1] is String: return false
	var name:String=e[1]
	if not FORM.has(name): return true          # a newer detail of the same version: not shown
	var form:String=FORM[name]
	if e.size()!=form.length()+2: return false
	for i in form.length():
		var x=e[i+2]
		match form[i]:
			"i": if not x is int: return false
			"s": if not x is String or x.length()>40: return false
			"d": if not x is Dictionary: return false
	var ms:int=e[0]
	var sides:int=head.sides.size()
	match name:
		"tank","gate":
			if e[3]<0 or e[3]>=sides or not (e[4] in Tank.HULLS or e[4]=="hornet_xt") or not e[5] in Tank.TURRETS: return false
			if e[6]<0 or e[6]>3 or e[7]<0 or e[7]>3: return false
			add(e,name,e[3],ms)
		"worker":
			if e[3]<0 or e[3]>=sides or not e[4] in WORKERS: return false
			add(e,name,e[3],ms)
		"house":
			if e[3]<0 or e[3]>=sides or not (e[4]=="hq" or e[4] in Construct.TYPES): return false
			add(e,name,e[3],ms)
		"drone":
			if e[3]<0 or e[3]>=sides: return false
			add(e,name,e[3],ms)
		"gone":
			var t:Thing=things.get(e[2])
			if t:
				t.gone=ms
				t.killed=e[3]==1
				if t.killed: shots.append([ms,"gone",t.id])
		"mods": file_in(gear,e[2],[ms,clampi(e[3],0,3),clampi(e[4],0,3)])
		"b":
			var shown={}
			for k in e[6]:
				if not (e[6][k] is float or e[6][k] is int): return false
				if not k in STATES: continue      # a study the picture has no sign for
				shown[k]=float(e[6][k])
			# [ms, built of 200, strength of 200, lamps, states, tier, level, aim, lamp of the laboratory, factory, reactor]
			file_in(states,e[2],[ms,e[3],e[4],e[5],shown,e[7],e[8],e[9],e[10],e[11],e[12]])
		"jet": file_in(jets,e[2],[ms,Vector3(e[3],e[4],e[5])/8.])
		"shot": shots.append([ms,"shot",e[2],Vector3(e[3],e[4],e[5])/32.])
		"charge": shots.append([ms,"charge",e[2]])
		"tsh": shots.append([ms,"tsh",e[2],Vector2(e[3],e[4])/32.])
		"late": shots.append([ms,"late",e[4],e[3],e[2]])
		"tree": file_in(trees,e[2],[ms,e[3],Vector2(e[4],e[5])/100.])
		"bush": file_in(bushes,e[2],[ms,e[3]])
		"ore": file_in(ore,e[2],[ms,clampi(e[3],0,64)])
		"kill": kills.append([ms,e[2],e[3],e[4]])
		"dealt": file_in(dealt,e[2],[ms,float(e[3])])
		"bank": if e[2]>=0 and e[2]<sides: file_in(banks,e[2],[ms,float(e[3])])
		"pad": if e[2]>=0 and e[2]<32 and e[4]<sides and e[5]<sides: file_in(pads,e[2],[ms,e[3],maxi(-1,e[4]),maxi(-1,e[5]),clampi(e[6],0,100),maxi(0,e[7])])
		"buff":
			if e[2]>=0 and e[2]<sides:
				var key:="%d:%s"%[e[2],e[3]]
				if not buffs.has(key): buffs[key]=[]
				buffs[key].append([ms,maxi(0,e[5]),e[4]])
		"ward": file_in(wards,e[2],[ms,clampi(e[3],0,200)])
		"work": file_in(work,e[2],[ms,e[3],e[4],clampi(e[5],0,100),maxi(0,e[6])])
	return true

func add(e:Array,kind:String,team:int,ms:int):
	var t:=Thing.new()
	t.id=e[2]
	t.kind=kind
	t.team=team
	t.born=ms
	t.info=e
	things[t.id]=t
	order.append(t)
static func file_in(book:Dictionary,key:int,row:Array):
	if not book.has(key): book[key]=[]
	book[key].append(row)

# The last row of a series at this moment, -1 before the first.
static func index(rows:Array,ms:int)->int:
	var a:=0
	var b:=rows.size()
	while a<b:
		var mid:=(a+b)>>1
		if rows[mid][0]<=ms: a=mid+1
		else: b=mid
	return a-1

# An object of the flank at a moment: [buff, last owner, who is taking it, how far 0..1, seconds it stays shut].
func pad_at(i:int,ms:int)->Array:
	var rows:Array=pads.get(i,[])
	var j:=index(rows,ms)
	if j<0: return ["",-1,-1,0.,0.]
	var r:Array=rows[j]
	return [r[1],r[2],r[3],r[4]/100.,maxf(0.,r[5]-(ms-r[0]))/1000.]
func look_at(ms:int)->int: return clampi(times.bsearch(ms,false)-1,0,times.size()-1)

# The numbers of a machine at a moment: between two looks on the way, else as it stood.
func sample(id:int,ms:int,out:PackedInt32Array,next:PackedInt32Array)->float:
	var t:Track=tracks.get(id)
	if t==null: return -1.
	var f:=look_at(ms)
	var i:int=t.at.bsearch(f,false)-1
	if i<0: i=0
	var n:=Tape.FIELDS
	for k in n: out[k]=t.v[i*n+k]
	# on the way only when the next change is the very next look: else it stood still till then
	var j:=i
	if i+1<t.at.size() and t.at[i+1]==f+1: j=i+1
	for k in n: next[k]=t.v[j*n+k]
	if j==i or f+1>=times.size(): return 0.
	return clampf(float(ms-times[f])/maxf(1.,times[f+1]-times[f]),0.,1.)

# ---------- what is worth jumping to ----------
func find_marks():
	var names=preload("res://rts/ui/skin.gd").TITLES
	var who=func(team): return names[head.sides[team].faction]
	var economy=preload("res://rts/rules.gd").all().economy
	var seen={}
	var deaths:=[]
	for t in order:
		if t.kind=="tank":
			var need:=maxi(int(economy.tier.hull.get(t.info[4],1)),int(economy.tier.gun.get(t.info[5],1)))
			if need>=2 and not seen.has([t.team,need]):
				seen[[t.team,need]]=true
				marks.append([t.born,"tank",t.team,"%s: первый танк Т%d"%[who.call(t.team),need]])
			if t.killed and t.gone<=length: deaths.append(t.gone)
		elif t.kind=="house":
			var kind:String=t.info[4]
			if t.killed and t.gone<=length: marks.append([t.gone,"hq" if kind=="hq" else "raze",t.team,"%s: снесён %s"%[who.call(t.team),TITLE.get(kind,kind)]])
			if kind=="outpost":
				var built:int=built_at(t.id)
				if built>=0: marks.append([built,"outpost",t.team,"%s: форпост у залежей"%who.call(t.team)])
	var gifts:Dictionary=preload("res://rts/objects.gd").settled(preload("res://rts/rules.gd").all().objects.buffs,economy)
	for i in pads:
		for k in range(1,pads[i].size()):
			var q:Array=pads[i][k]
			if q[5]>0 and q[2]>=0 and pads[i][k-1][5]==0: marks.append([q[0],"pad",q[2],"%s: взята точка %s, %s"%[who.call(q[2]),"в центре" if pads.size()==1 else "на фланге","«%s»"%gifts[pads[i][k-1][1]].title if gifts.has(pads[i][k-1][1]) else "награда"]])
	var last_tier={}
	for row in money:
		for team in head.sides.size():
			var tier:int=row[1][team][4]
			if tier>last_tier.get(team,1): marks.append([row[0],"tier",team,"%s: штаб Т%d"%[who.call(team),tier]])
			last_tier[team]=tier
	# a big battle: six tanks or more within twenty seconds, told once for the whole fight
	deaths.sort()
	var i:=0
	while i<deaths.size():
		var j:=i
		while j+1<deaths.size() and deaths[j+1]-deaths[j]<12000: j+=1
		var count:=j-i+1
		if count>=6: marks.append([maxi(0,deaths[i]-3000),"battle",-1,"Большой бой: %d танков"%count])
		i=j+1
	marks.append([length,"end",int(foot.get("winner",-1)),winner_words()])
	marks.sort_custom(func(a,b): return a[0]<b[0])
const TITLE={"hq":"штаб","factory":"завод","separator":"сепаратор","powerplant":"генератор","laboratory":"лаборатория","turret":"турель","radar":"радар",
	"outpost":"форпост","workshop":"оружейный цех","market":"торговый центр","reactor":"реактор","shield":"щит"}
func built_at(id:int)->int:
	for row in states.get(id,[]): if row[1]>=200: return row[0]
	return -1
func winner_words()->String:
	var w:int=foot.get("winner",-1) if foot else -1
	if w<0 or w>=head.sides.size(): return "Конец записи" if foot else "Запись оборвана"
	return "Победа: "+preload("res://rts/ui/skin.gd").TITLES[head.sides[w].faction]
