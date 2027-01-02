extends RefCounted
# "Случайная карта" of the lobby: tools/mapgen puts a new map together on another thread, the game goes on drawing.
#   var job=RandomMap.new(4,"ffa"); while not job.ready(): await frame; job.id ("random_123", empty: it did not work out)
# Python with numpy, scipy and Pillow makes a map that has never been. Without it (any computer but the developer's) one of
# the store (maps/pool.json, maps/pool_NN.json) is taken: the one that has not come up for the longest time. Both are checked beforehand.
# Three random maps are kept at most: the generator takes the oldest away together with its cache (forget() in __main__.py),
# of the store only the cache goes, the maps stay.
const Build=preload("res://rts/ui/build.gd")
const ID="random"
const RUN="import os,sys;os.chdir(sys.argv[1]);sys.path.insert(0,'.');from tools.mapgen.__main__ import main;main(sys.argv[2:])"
var id=""
var words=""              # what the generator said, for the journal
var task=-1
static var fixed=0        # a check sets the seed here to get the same map again

# mode: "1x1", "2x2", "1x2", "ffa" or anything else. In pairs both kinds of symmetry do; alone against all only the one
# where every neighbour is as far as any other.
func _init(players:int,mode:="",seed_:=0):
	if seed_==0: seed_=fixed
	if seed_==0: seed_=int(Time.get_unix_time_from_system())%100000000
	if not python():
		id=from_store(players,mode,seed_)
		return
	var args=["random",str(4 if players>2 else 2),str(seed_)]
	if players>2 and mode!="2x2": args.append("turn4")
	task=WorkerThreadPool.add_task(_work.bind(args),false,"random map")

func _work(args:Array):
	var out=[]
	OS.execute("python",["-B","-X","utf8","-c",RUN,ProjectSettings.globalize_path("res://")]+args,out,true)
	words="\n".join(out)
	for line in words.split("\n"):
		if line.begins_with("RANDOM random_"): id=line.get_slice(" ",1)

func ready()->bool:
	if task<0: return true
	if not WorkerThreadPool.is_task_completed(task): return false
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
	if id=="": push_warning("random map: "+words.right(400))
	return true

# ---------- the store ----------
const BOOK="user://random_maps.json"       # which of them came up, the last one first
const KEEP=3
static var book=null
static func used()->Array:
	if book==null:
		var q=JSON.parse_string(FileAccess.get_file_as_string(BOOK)) if FileAccess.file_exists(BOOK) else null
		book=q if q is Array else []
	return book
# Those the lobby shows beside the maps of the game.
static func recent()->Array: return [] if Build.friend() else used().slice(0,KEEP)

static func from_store(players:int,mode:String,seed_:int)->String:
	var maps=load("res://rts/maps.gd").pool().filter(func(q):
		if int(q.seats)!=(4 if players>2 else 2): return false
		return players<=2 or mode=="2x2" or q.layers[0]=="turn4")
	if maps.is_empty(): return ""
	var past=used()
	# never seen ones first, by lot; then the one seen longest ago
	var fresh=maps.filter(func(q): return not q.id in past)
	var pick=""
	if fresh: pick=str(fresh[seed_%fresh.size()].id)
	else:
		for q in past: if maps.any(func(m): return m.id==q): pick=q
	past.erase(pick)
	past.push_front(pick)
	FileAccess.open(BOOK,FileAccess.WRITE).store_string(JSON.stringify(past))
	tidy(past.slice(KEEP))
	return pick
# A map weighs about 100 MB once it has been loaded: only the last three keep that.
static func tidy(old:Array):
	for id_ in old:
		if not str(id_).begins_with("pool_"): continue
		for end in [".dat",".key",".scn"]: DirAccess.remove_absolute(ProjectSettings.globalize_path("res://cache/%s%s"%[id_,end]))
		for file in DirAccess.get_files_at("res://cache"):
			if file.begins_with("field_%s."%id_) or file.begins_with("field_%s_without_"%id_): DirAccess.remove_absolute(ProjectSettings.globalize_path("res://cache/"+file))

static func possible()->bool: return not Build.friend() and (python() or not load("res://rts/maps.gd").pool().is_empty())
# Asked once a run: it starts a process.
static var able=-1
static func python()->bool:
	if Build.friend(): return false
	if able<0:
		able=0
		if OS.get_environment("RTS_NO_PYTHON")!="": return false      # a check of the store
		if FileAccess.file_exists("res://tools/mapgen/compose.py"):
			able=1 if OS.execute("python",["-c","import importlib.util as u,sys;sys.exit(0 if all(u.find_spec(m) for m in ('numpy','scipy','PIL')) else 1)"])==0 else 0
	return able==1
