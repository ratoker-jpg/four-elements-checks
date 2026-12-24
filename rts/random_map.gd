extends RefCounted
# "Случайная карта" of the lobby: tools/mapgen puts a new map together on another thread, the game goes on drawing.
#   var job=RandomMap.new(4,"ffa"); while not job.ready(): await frame; job.id ("random_123", empty: it did not work out)
# Python with numpy, scipy and Pillow is needed for it, as for every other tool of the project. Without them possible() says no.
# Three random maps are kept at most: the generator takes the oldest away together with its cache (forget() in __main__.py).
const ID="random"
const RUN="import os,sys;os.chdir(sys.argv[1]);sys.path.insert(0,'.');from tools.mapgen.__main__ import main;main(sys.argv[2:])"
var id=""
var words=""              # what the generator said, for the journal
var task=-1

# mode: "1x1", "2x2", "1x2", "ffa" or anything else. In pairs both kinds of symmetry do; alone against all only the one
# where every neighbour is as far as any other.
func _init(players:int,mode:="",seed_:=0):
	if seed_==0: seed_=int(Time.get_unix_time_from_system())%100000000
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

# Asked once a run: it starts a process.
static var able=-1
static func possible()->bool:
	if able<0:
		able=0
		if FileAccess.file_exists("res://tools/mapgen/compose.py"):
			able=1 if OS.execute("python",["-c","import importlib.util as u,sys;sys.exit(0 if all(u.find_spec(m) for m in ('numpy','scipy','PIL')) else 1)"])==0 else 0
	return able==1
