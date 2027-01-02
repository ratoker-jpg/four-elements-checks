extends RefCounted
# What a replay tells about the match (brief 424): who leads and by how much, what every fight cost, which tanks did the most.
# Reckoned once from the record, second by second, so any moment answers the same whichever way it was come to. It only reads.
# What the record has not got is NONE, never a guess; what is reckoned roundabout is said so (rough_income, by_log).
const Film=preload("res://rts/replay/film.gd")
const Worth=preload("res://rts/replay/worth.gd")
const Log=preload("res://rts/replay/log.gd")
const NONE=-1.
const SPAN=120                 # seconds the income of a minute is the average of: ore comes in by the lorry, one minute jumps
const FIRST_INCOME=15          # earlier there is nothing to divide
# what counts as a fight, tried on real matches (reports/424): losses follow one another closer than GAP
const GAP=15000                # ms
const QUIET=5000               # ms without a shot: what was before is no part of it
const LEAD_IN=30000            # ms before the first loss that may still belong to it
const TAIL=3000                # ms after the last loss
const LEAST=120.               # minerals lost by all together
const LONGEST=180000           # ms: two fights with no silence between them are one, but a siege is told in parts
const EVEN=.05                 # armies closer than this are called even

var film:Film
var worth:Worth
var teams:=0
var camps:=[]                  # team -> the lowest team of its alliance
var count:=0                   # seconds kept
var army:=[]                   # team -> PackedFloat32Array by seconds; so are the rest
var iron:=[]                   # of it minerals
var green:=[]                  # of it elements
var tanks:=[]
var diggers:=[]                # harvesters
var lost:=[]
var fallen:=[]                 # tanks lost
var killed:=[]                 # tanks of the foe; null where nobody can tell whose they were
var income:=[]
var rough_income:=false
var leader:=PackedInt32Array() # the camp that is ahead: it stays so until another has more
var even:=PackedByteArray()
var since:=PackedInt32Array()  # the second it took the lead
var fights:=[]                 # {from,to,lost:[team -> minerals],tanks, houses:[team -> how many]}
var feats:={}                  # tank id -> {"kills":[ms..],"dealt":[[ms,total]..]}
var by_log:=false              # the feats are out of the journal, not out of the record
var has_feats:=false

func _init(film_:Film,economy:Dictionary):
	film=film_
	worth=Worth.new(economy)
	teams=film.head.sides.size()
	for n in teams:
		var mine:int=film.head.sides[n].ally
		var first:=n
		for m in n: if int(film.head.sides[m].ally)==mine:
			first=m
			break
		camps.append(first)
	count=ceili(film.length/1000.)+1
	for book in [army,iron,green,tanks,diggers,lost,fallen]:
		for n in teams:
			var row:=PackedFloat32Array()
			row.resize(count)
			book.append(row)
	read_feats()
	count_things()
	count_money()
	find_leader()
	find_fights()

# ---------- the numbers ----------
func slot(ms:int)->int: return clampi(ceili(ms/1000.),0,count-1)
# The second whose numbers stand at this moment.
func second(ms:float)->int: return count-1 if ms>=film.length else clampi(int(ms/1000.),0,count-1)
func tier_at(team:int,ms:int)->int:
	var i:=Film.index(film.money,ms)
	return film.money[maxi(0,i)][1][team][4] if film.money else 1
func foe(a:int,b:int)->bool: return camps[a]!=camps[b]

# The price of a tank at its end or at this moment.
func price_of(t,ms:int)->Vector2:
	var h:int=t.info[6]
	var g:int=t.info[7]
	var v:=worth.tank(t.info[4],t.info[5],h,g,tier_at(t.team,t.born))
	for row in film.gear.get(t.id,[]):
		if row[0]>ms: break
		v+=worth.retrofit(h,g,row[1],row[2],tier_at(t.team,row[0]))
		h=row[1]
		g=row[2]
	return v

var losses:=[]                 # [ms, team, minerals, tank | worker | house]
# What goes up by itself is nobody's work: all that stands when a side gives up, and what it leaves behind when its headquarters
# has fallen (rules.json "out"). team -> [the moment, whether it gave up: then the headquarters went by itself as well].
const AFTERMATH=8000
var ended:={}
func find_ends():
	for t in film.order:
		if t.kind!="house" or t.info[4]!="hq" or not t.killed or t.gone>film.length: continue
		ended[t.team]=[t.gone,film.order.any(func(o): return o.kind=="house" and o.team==t.team and o.id!=t.id and o.killed and o.gone==t.gone)]
func by_itself(t)->bool:
	if not ended.has(t.team): return false
	var q:Array=ended[t.team]
	return q[1] if t.kind=="house" and t.info[4]=="hq" else t.gone>=q[0] and t.gone<=q[0]+AFTERMATH
func count_things():
	find_ends()
	for t in film.order:
		var a:=slot(t.born)
		var died:bool=t.killed and t.gone<=film.length and not by_itself(t)
		var left:bool=t.gone<=film.length
		var b:=slot(mini(t.gone,film.length))
		match t.kind:
			"tank":
				var h:int=t.info[6]
				var g:int=t.info[7]
				var v:=worth.tank(t.info[4],t.info[5],h,g,tier_at(t.team,t.born))
				add(iron,t.team,a,v.x)
				add(green,t.team,a,v.y)
				add(tanks,t.team,a,1.)
				for row in film.gear.get(t.id,[]):
					if row[0]>=t.gone: break
					var more:=worth.retrofit(h,g,row[1],row[2],tier_at(t.team,row[0]))
					add(iron,t.team,slot(row[0]),more.x)
					add(green,t.team,slot(row[0]),more.y)
					v+=more
					h=row[1]
					g=row[2]
				if left:
					add(iron,t.team,b,-v.x)
					add(green,t.team,b,-v.y)
					add(tanks,t.team,b,-1.)
				if died:
					add(fallen,t.team,b,1.)
					loss(t.gone,t.team,worth.one(v),"tank")
			"worker":
				if t.info[4]=="harvester":
					add(diggers,t.team,a,1.)
					if left: add(diggers,t.team,b,-1.)
				if died: loss(t.gone,t.team,worth.one(worth.thing(t.info[4])),"worker")
			"house": if died: loss(t.gone,t.team,worth.one(worth.thing(t.info[4])),"house")
	for book in [iron,green,tanks,diggers,lost,fallen]: for n in teams: pile(book[n])
	for n in teams: for i in count: army[n][i]=iron[n][i]+green[n][i]*worth.rate
	count_kills()
static func add(book:Array,team:int,at:int,v:float): book[team][at]+=v
static func pile(row:PackedFloat32Array): for i in range(1,row.size()): row[i]+=row[i-1]
func loss(ms:int,team:int,v:float,kind:String):
	losses.append([ms,team,v,kind])
	add(lost,team,slot(ms),v)

# One against one: every tank the other lost. More sides: only where it is known who shot.
func count_kills():
	for n in teams:
		if teams==2 and camps[0]!=camps[1]:
			killed.append(fallen[1-n])
			continue
		if not has_feats:
			killed.append(null)
			continue
		var row:=PackedFloat32Array()
		row.resize(count)
		for id in feats:
			var t=film.things.get(id)
			if t and t.team==n: for ms in feats[id].kills: row[slot(ms)]+=1.
		pile(row)
		killed.append(row)

# New records have the income itself. Old ones only the purse, and computers spend in the very second they earn: what was added
# to the purse from second to second alone comes to two thirds of the truth. So each thing that was made is looked up at the
# second it was paid for, and that second earned its price less what the purse lost (tried against exact records, reports/424).
func count_money():
	rough_income=film.banks.is_empty()
	income=earnings(rough_income)
func earnings(rough:bool)->Array:
	var out:=[]
	for n in teams:
		var all:=PackedFloat32Array()       # earned from the start
		all.resize(count)
		if not rough:
			var rows:Array=film.banks.get(n,[])
			var i:=0
			var now:=0.
			for s in count:
				while i<rows.size() and rows[i][0]<=s*1000:
					now=rows[i][1]
					i+=1
				all[s]=now
		else:
			var gap:=PackedFloat32Array()    # what the purse lost in a second and nothing explains yet
			gap.resize(count)
			for i in range(1,film.money.size()):
				var d:float=film.money[i][1][n][0]-film.money[i-1][1][n][0]
				var at:=slot(film.money[i][0])
				if d>0.: all[at]+=d
				else: gap[at]-=d
			for q in bought(n): pay(q[0],q[1],q[2],gap,all)
			pile(all)
		var row:=PackedFloat32Array()
		row.resize(count)
		for s in count:
			var from:=maxi(0,s-SPAN)
			row[s]=(all[s]-all[from])*60./(s-from) if s>=FIRST_INCOME else NONE
		out.append(row)
	return out

# [second it is seen at, minerals, seconds before that it may have been paid] of everything this side made, in order.
func bought(team:int)->Array:
	var out:=[]
	var halls:=[]                  # tanks are paid before they stand in the hall: the hall is nearer to the payment than the gate
	for t in film.order:
		if t.team!=team or t.born<=1000: continue
		var at:=slot(t.born)
		match t.kind:
			"gate":
				halls.append(t)
				out.append([at,worth.tank(t.info[4],t.info[5],0,0,1).x,60])
			"tank":
				var i:=-1
				for k in halls.size(): if halls[k].gone<=t.born+1000 and halls[k].info[4]==t.info[4] and halls[k].info[5]==t.info[5]: i=k
				if i>=0: halls.remove_at(i)
				else: out.append([at,worth.tank(t.info[4],t.info[5],0,0,1).x,60])
			"worker": out.append([at,worth.thing(t.info[4]).x,60])
			"house": out.append([at,worth.thing(t.info[4]).x,90])
	for id in film.states:
		var t=film.things.get(id)
		if t==null or t.team!=team: continue
		var going:=false
		var level:=1
		for row in film.states[id]:
			var on:bool=row[4].has("refit")
			if on and not going:
				level+=1
				out.append([slot(row[0]),worth.level(t.info[4],level),3])
			going=on
	var last:=1
	for row in film.money:
		var tier:int=row[1][team][4]
		if tier>last: out.append([slot(row[0]),worth.research(tier),150])
		last=tier
	out.sort_custom(func(a,b): return a[0]<b[0])
	return out
# Finds the second this was paid in: where the purse lost nearly as much; else where it lost more, with other things beside.
static func pay(at:int,price:float,back:int,gap:PackedFloat32Array,all:PackedFloat32Array):
	if price<=0.: return
	var best:=-1
	for s in range(mini(at+1,gap.size()-1),maxi(0,at-back)-1,-1):
		if gap[s]>0. and gap[s]<=price and (best<0 or gap[s]>gap[best]): best=s
	if best>=0:
		all[best]+=price-gap[best]
		gap[best]=0.
		return
	for s in range(mini(at+1,gap.size()-1),maxi(0,at-back)-1,-1):
		if gap[s]>price:
			gap[s]-=price
			return

# ---------- who leads ----------
# One second of it, for a live match too: `was` is [camp, second it took the lead], forces is camp -> strength.
# Returns [camp, second, even, by, times]; camp -1 while nobody has an army.
static func lead_step(was:Array,forces:Dictionary,s:int)->Array:
	var best:=-1
	var top:=0.
	var next:=0.
	for c in forces:
		var v:float=forces[c]
		if v>top or best<0:
			next=top
			top=v
			best=c
		elif v>next: next=v
	var first:int=was[0]
	var from:int=was[1]
	if top<=0.:
		if first>=0: from=s
		first=-1
	elif (first<0 and top>next) or (first>=0 and top>forces[first]):      # two equal armies at the start: nobody yet
		if best!=first: from=s
		first=best
	return [first,from,first<0 or top-next<=top*EVEN,top-next,top/next if next>0. else INF]
func forces_at(s:int)->Dictionary:
	var out:={}
	for n in teams: out[camps[n]]=out.get(camps[n],0.)+army[n][s]
	return out
func find_leader():
	leader.resize(count)
	even.resize(count)
	since.resize(count)
	var q:=[-1,0]
	for s in count:
		q=lead_step(q,forces_at(s),s)
		leader[s]=q[0]
		since[s]=q[1]
		even[s]=int(q[2])
# {"camp": -1 when nobody, "even", "by": minerals, "times", "since": second}
func lead(ms:float)->Dictionary:
	var s:=second(ms)
	var q:=lead_step([leader[s],since[s]],forces_at(s),s)
	return {"camp":q[0],"even":q[2],"by":q[3],"times":q[4],"since":q[1]}

# ---------- the fights ----------
func find_fights():
	losses.sort_custom(func(a,b): return a[0]<b[0])
	var noise:=PackedInt32Array()           # every shot, in time order
	for e in film.shots: if e[1] in ["shot","tsh"]: noise.append(e[0])
	for id in film.jets: for row in film.jets[id]: noise.append(row[0])
	noise.sort()
	var i:=0
	while i<losses.size():
		var j:=i
		while j+1<losses.size() and losses[j+1][0]-losses[j][0]<GAP: j+=1
		var q:={"from":losses[i][0],"to":mini(losses[j][0]+TAIL,film.length),"lost":[],"tanks":[],"houses":[]}
		for n in teams:
			q.lost.append(0.)
			q.tanks.append(0)
			q.houses.append(0)
		var sum:=0.
		for k in range(i,j+1):
			q.lost[losses[k][1]]+=losses[k][2]
			q.tanks[losses[k][1]]+=int(losses[k][3]=="tank")
			q.houses[losses[k][1]]+=int(losses[k][3]=="house")
			sum+=losses[k][2]
		# it began with the first shot of that exchange, not with the first wreck
		var k:=noise.bsearch(q.from,false)-1
		var at:int=q.from
		while k>=0 and at-noise[k]<=QUIET and q.from-noise[k]<=LEAD_IN:
			at=noise[k]
			k-=1
		i=j+1
		var was=fights[-1] if fights else null
		if was!=null and at<=was.to and q.to-was.from<=LONGEST:      # the guns never fell silent since the one before
			was.to=q.to
			for n in teams:
				was.lost[n]+=q.lost[n]
				was.tanks[n]+=q.tanks[n]
				was.houses[n]+=q.houses[n]
			continue
		if sum<LEAST: continue
		q.from=maxi(at,was.to if was!=null else 0)
		fights.append(q)
# The fight that stands at this moment, null outside of them.
func fight_at(ms:float):
	for q in fights: if ms>=q.from and ms<=q.to: return q
	return null

# ---------- who did the most ----------
func feat(id:int)->Dictionary:
	if not feats.has(id): feats[id]={"kills":[],"dealt":[]}
	return feats[id]
func read_feats():
	if film.exact:
		has_feats=true
		for row in film.kills:      # [ms, victim, by]
			var v=film.things.get(row[1])
			var t=film.things.get(row[2])
			if v and t and v.kind=="tank" and foe(v.team,t.team): feat(row[2]).kills.append(row[0])
		for id in film.dealt: feat(id).dealt=film.dealt[id]
		return
	var path:=Log.beside(film.path)
	if not FileAccess.file_exists(path): return
	read_log(FileAccess.get_file_as_string(path))
# The journal beside the replay: lines "выстрел" and "урон" say who took how much from whom; the last blow before the end is the kill.
func read_log(text:String):
	var top:=text.left(400)
	if not "| зерно=%d |"%int(film.head.seed) in top or not "| карта=%s |"%str(film.head.map) in top: return      # the journal of another match
	by_log=true
	has_feats=true
	var last:={}              # victim -> [[ms, by]..]
	for what in ["| выстрел | №=","| урон | от="]:
		var at:=text.find(what)
		while at>=0:
			var from:=text.rfind("\n",at)+1
			var to:=text.find("\n",at)
			if to<0: to=text.length()
			var ms:=roundi(text.substr(from+2,at-from-3).to_float()*1000.)
			var by:=text.substr(at+what.length(),12).get_slice(" ",0).to_int() if text.unicode_at(at+what.length())<58 else 0      # to_int() swallows the digits of the next word too
			if by>0 and ms<=film.length+1000:
				if what.ends_with("№="):
					var p:=text.find("попал: ",at)
					if p>=0 and p<to:
						for part in text.substr(p+7,to-p-7).split("), "):      # "№10 −12 (осталось 98"
							var words:=part.split(" ")
							if words.size()>1: blow(ms,by,words[0].substr(1).to_int(),words[1].substr(1).to_float(),last)
				else:
					var row:=text.substr(at,to-at)
					blow(ms,by,row.get_slice("по=",1).get_slice(" ",0).to_int(),row.get_slice("за_секунду=",1).to_float(),last)
			at=text.find(what,to)
	for id in feats: feats[id].dealt.sort_custom(func(a,b): return a[0]<b[0])
	for id in feats:
		var sum:=0.
		for row in feats[id].dealt:
			sum+=row[1]
			row[1]=sum
	for t in film.order:
		if t.kind!="tank" or not t.killed or not last.has(t.id): continue
		var who:=0
		var when:=-1
		for row in last[t.id]:
			if row[0]<=t.gone+1100 and row[0]>=when:      # harm of a second is told at its end
				when=row[0]
				who=row[1]
		if who: feat(who).kills.append(t.gone)
func blow(ms:int,by:int,to:int,taken:float,last:Dictionary):
	var t=film.things.get(by)
	var v=film.things.get(to)
	if t==null or v==null or t.kind!="tank" or not foe(t.team,v.team): return
	feat(by).dealt.append([ms,taken])
	if not last.has(to): last[to]=[]
	last[to].append([ms,by])

# [{id, team, hull, gun, mods, kills, dealt, alive, gone}] at this moment, the best first.
func best(ms:float,most:=10)->Array:
	var out:=[]
	for id in feats:
		var t=film.things.get(id)
		if t==null or t.born>ms: continue
		var kills:int=feats[id].kills.filter(func(x): return x<=ms).size()
		var i:=Film.index(feats[id].dealt,int(ms))
		var dealt:float=feats[id].dealt[i][1] if i>=0 else 0.
		if kills==0 and dealt<1.: continue
		out.append({"id":id,"team":t.team,"hull":t.info[4],"gun":t.info[5],"mods":mods_at(t,ms),"kills":kills,"dealt":dealt,"alive":ms<t.gone,"gone":t.gone})
	out.sort_custom(func(a,b): return a.kills>b.kills or a.kills==b.kills and (a.dealt>b.dealt or a.dealt==b.dealt and a.id<b.id))
	return out.slice(0,most)
func mods_at(t,ms:float)->Array:
	var rows:Array=film.gear.get(t.id,[])
	var i:=Film.index(rows,int(ms))
	return [rows[i][1],rows[i][2]] if i>=0 else [t.info[6],t.info[7]]

# ---------- what is being made ----------
# team -> [{kind: tank | worker | house | study | tier | refit, id, hull, gun, mods, part: 0..1 or NONE, more: how many wait}]
func doing(ms:float)->Array:
	var out:=[]
	for n in teams: out.append([])
	var at:=int(ms)
	for t in film.order:
		if at<t.born or at>=t.gone: continue
		if t.kind=="gate" and film.work.is_empty(): out[t.team].append({"kind":"tank","id":"","hull":t.info[4],"gun":t.info[5],"mods":[t.info[6],t.info[7]],"part":NONE,"more":0})
		if t.kind!="house": continue
		var rows:Array=film.states.get(t.id,[])
		var i:=Film.index(rows,at)
		var r=rows[i] if i>=0 else null
		if r!=null and r[1]<200:
			out[t.team].append({"kind":"house","id":t.info[4],"part":r[1]/200.,"more":0})
			continue
		if not film.work.is_empty():
			var list:Array=film.work.get(t.id,[])
			var j:=Film.index(list,at)
			if j<0 or list[j][1]=="": continue
			var q:Array=list[j]                # [ms, kind, what, share, waiting]
			var line:={"kind":q[1],"id":q[2],"part":q[3]/100.,"more":q[4]}
			if q[1]=="tank":
				var k:PackedStringArray=q[2].split(" ")
				if k.size()!=4: continue
				line.merge({"hull":k[0],"gun":k[1],"mods":[k[2].to_int(),k[3].to_int()]})
			out[t.team].append(line)
			continue
		if r==null: continue
		var shown:Dictionary=r[4]
		for k in ["tier_2","tier_3"]: if shown.get(k,1.)<1.: out[t.team].append({"kind":"tier","id":k.right(1),"part":shown[k],"more":0})
		if shown.has("refit"): out[t.team].append({"kind":"refit","id":t.info[4],"part":shown.refit,"more":0})
		elif t.info[4]=="laboratory" and r[8]!="": out[t.team].append({"kind":"section","id":r[8],"part":NONE,"more":0})
		elif t.info[4]=="factory" and r[9]==1: out[t.team].append({"kind":"worker","id":"","part":NONE,"more":0})
	return out
