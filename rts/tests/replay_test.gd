extends SceneTree
# Brief 413: a replay against the journal of its own match, jumps back and forth, broken files. No picture.
#   godot --headless --path . --script rts/tests/replay_test.gd -- <replay> [<journal of botwar>] [<folder for broken ones>]
const World=preload("res://rts/world.gd")
const Film=preload("res://rts/replay/film.gd")
const Deck=preload("res://rts/replay/deck.gd")
const Tape=preload("res://rts/replay/tape.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
var passed:=0
var failed:=0

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func _initialize(): go.call_deferred()

func tanks_at(film,team:int,ms:int)->int:
	var n:=0
	for t in film.order: if t.kind=="tank" and t.team==team and ms>=t.born and ms<t.gone: n+=1
	return n

# Everything that is to be seen, in words: equal words, equal picture.
func digest(deck)->String:
	var out:=PackedStringArray()
	var ids:Array=deck.sim.units.keys()
	ids.sort()
	for id in ids:
		var u=deck.sim.units[id]
		var b=u.body
		if u.combat(): out.append("%d %s %s %s %.2f %.2f %.1f %d %d"%[id,u.kind,b.position.snappedf(.01),b.basis.get_euler().snappedf(.01),b.turret.rotation.y,b.visual.position.y,b.hp,b.hull_mod,b.turret_mod])
		elif u.m!=null: out.append("%d %s %s %.1f"%[id,u.kind,b.position.snappedf(.01),u.hp_left])
		else:
			var states=load("res://rts/house_state.gd").of(b).keys()
			states.sort()
			out.append("%d %s %.3f %.1f %s"%[id,u.kind,u.progress,u.hp_left,states])
	for d in deck.sim.drones.list: out.append("drone %d %d %s"%[d.team,d.seat,d.at.snappedf(.01)])
	for p in deck.sim.purses: out.append("purse %d %d %d"%[p.minerals,p.elements,p.tier])
	out.append("trees %d"%deck.felled.values().count(true))
	out.append("ore %s"%str(deck.sim.works.deposits.list.map(func(d): return d.dead)))
	return "\n".join(out)

func go():
	var args=OS.get_cmdline_user_args()
	var path:String=args[0]
	var film=Film.new()
	var t0:=Time.get_ticks_msec()
	var error:String=film.load_file(path)
	if error=="":
		RulesMode.use(str(film.head.rules))
		film.find_marks()
	ok("повтор открывается",error=="",error)
	if error!="":
		quit(1)
		return
	var size:=FileAccess.open(path,FileAccess.READ).get_length()
	print("INFO head ",JSON.stringify(film.head))
	print("INFO foot winner ",film.foot.get("winner")," length ",film.foot.get("length")," frames ",film.times.size()," size ",size," bytes (",snappedf(size/1048576.,.01)," MB) load ",Time.get_ticks_msec()-t0," ms things ",film.order.size()," shots ",film.shots.size())
	print("INFO marks ",film.marks.size()," ",film.marks.slice(0,12).map(func(m): return "%d:%02d %s"%[m[0]/60000,(m[0]/1000)%60,m[3]]))
	if args.size()>1 and args[1]!="":
		var j=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		ok("победитель как в журнале",int(j.winner)==film.foot.winner,"%d / %d"%[int(j.winner),film.foot.winner])
		ok("длина как в журнале",absf(float(j.seconds)-film.foot.length)<.15,"%.1f / %.1f"%[float(j.seconds),film.foot.length])
		for team in j.sides.size():
			var made:=0
			for v in j.sides[team].made.values(): made+=int(v)
			ok("сторона %d: сделано и осталось танков"%team,made==film.foot.tanks[team][0] and j.sides[team].left.size()==film.foot.tanks[team][1],"журнал %d/%d, повтор %s"%[made,j.sides[team].left.size(),film.foot.tanks[team]])
			var wrong:=[]
			var minutes:Array=j.sides[team].minutes
			for k in minutes.size():
				var want:=int(minutes[k][7])
				var at:int=60000*(k+1)
				var found:=false
				for d in range(-200,1400,100): if tanks_at(film,team,at+d)==want: found=true
				if not found: wrong.append([k+1,want,tanks_at(film,team,at)])
			ok("сторона %d: танков по минутам (%d минут)"%[team,minutes.size()],wrong.is_empty(),str(wrong.slice(0,6)))
	# ---------- jumps ----------
	var world=World.new()
	world.map_name=film.head.map
	root.add_child(world)
	await world.build()
	var deck=Deck.new()
	root.add_child(deck)
	deck.open(world,film)
	deck.set_process(false)
	var points:=[film.length*.2,film.length*.5,film.length*.8]
	var first:=[]
	for p in points:
		deck.seek(p)
		first.append(digest(deck))
	ok("в середине партии есть что смотреть",first[1].count("\n")>15,str(first[1].count("\n")+1)+" строк")
	deck.seek(film.length)
	for i in [2,0,1]:
		deck.seek(points[i])
		var now:=digest(deck)
		ok("перемотка назад: %d%% то же самое"%[[20,50,80][i]],now==first[i],difference(first[i],now))
	# played forward frame by frame comes to the same picture as a jump
	deck.seek(points[0]-20000.)
	deck.speed=8.
	deck.playing=true
	while deck.now<points[0]-1.:
		deck.speed=minf(8.,(points[0]-deck.now)/100.)
		deck.advance(.1)
		if deck.speed<=.001: break
	deck.show_moment(int(points[0]),0.)
	var played:=digest(deck)
	ok("проигранное вперёд равно прыжку",played==first[0],difference(first[0],played))
	t0=Time.get_ticks_msec()
	deck.seek(0.)
	deck.seek(film.length)
	print("INFO jump to the end ",Time.get_ticks_msec()-t0," ms")
	# the whole match run through once, every 200 ms of it
	t0=Time.get_ticks_msec()
	deck.seek(0.)
	deck.speed=1.
	var steps:=0
	while deck.now<film.length and steps<20000:
		deck.now+=200.
		deck.show_moment(int(minf(deck.now,film.length)),.2)
		steps+=1
	print("INFO run through ",steps," steps ",Time.get_ticks_msec()-t0," ms")
	deck.clear_passing()
	deck.finish()
	await process_frame
	await process_frame
	if args.size()>2: broken(path,args[2])
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

static func difference(a:String,b:String)->String:
	if a==b: return ""
	var x:=a.split("\n")
	var y:=b.split("\n")
	for i in mini(x.size(),y.size()): if x[i]!=y[i]: return "строка %d: «%s» стала «%s»"%[i,x[i],y[i]]
	return "строк %d стало %d"%[x.size(),y.size()]

# Files that are not what they say: each gives words or a shorter match, none gives a crash.
func broken(good:String,dir:String):
	DirAccess.make_dir_recursive_absolute(dir)
	var bytes:=FileAccess.get_file_as_bytes(good)
	var head:=12+bytes.decode_u32(8)
	var cases:={}
	cases["empty"]=PackedByteArray()
	cases["text"]="это не повтор".to_utf8_buffer()
	cases["version"]=bytes.duplicate()
	cases["version"].encode_u32(4,99)
	cases["head_cut"]=bytes.slice(0,20)
	cases["only_head"]=bytes.slice(0,head)
	cases["half"]=bytes.slice(0,bytes.size()/2)
	cases["flipped"]=bytes.duplicate()
	cases["flipped"][head+40]=cases["flipped"][head+40]^255
	cases["huge"]=bytes.duplicate()
	cases["huge"].encode_u32(head+1,0x7fffffff)
	var noise:=bytes.slice(0,12)
	var rng:=RandomNumberGenerator.new()
	rng.seed=413
	for i in 4000: noise.append(rng.randi()&255)
	cases["noise"]=noise
	# a file of the right shape with wrong things inside: a map by a path, a house that is a script
	cases["path_map"]=forged({"map":"C:/Windows/win"},[])
	cases["wrong_house"]=forged({},[[0,"house",1,0,"../rts/run",0,0,0,0,0]])
	cases["wrong_types"]=forged({},[["a","tank"]])
	cases["object"]=forged({},[[0,"tank",1,0,"wasp","smoky",0,"x"]])
	for name in cases:
		var path:=dir.path_join(name+".r4e")
		var f:=FileAccess.open(path,FileAccess.WRITE)
		f.store_buffer(cases[name])
		f.close()
		var film=Film.new()
		var words:String=film.load_file(path)
		var fine:bool=words!="" if name!="half" else words=="" and film.cut
		ok("битый файл %s"%name,fine,words if words!="" else "открылся, длина %d с"%(film.length/1000))
		Tape.read(path,true)
	var missing=Film.new()
	ok("нет файла",missing.load_file(dir.path_join("no_such.r4e"))!="")

func forged(over:Dictionary,events:Array)->PackedByteArray:
	var head:={"map":"duel","mode":"duel","seed":1,"date":"2027-01-01","who":"боты","commit":"","build":"","rules":"","sides":[{"faction":"green","hq":0,"ally":-1,"who":""},{"faction":"purple","hq":1,"ally":-2,"who":""}]}
	head.merge(over,true)
	var path:String="user://forged.tmp"
	var f:=FileAccess.open(path,FileAccess.WRITE)
	Tape.write_head(f,head)
	Tape.append(f,Tape.PIECE,{"from":0,"ends":PackedInt32Array([0]),"times":PackedInt32Array([0]),"moves":PackedByteArray(),"events":events,"money":[]})
	f.close()
	var out:=FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return out
