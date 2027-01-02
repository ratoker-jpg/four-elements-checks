extends "res://rts/tests/kit.gd"
# The household of a match and its map do not outlive it: auto/run.ps1 check_memory [matches] [same] [seconds of each]. Matches
# of two bots one after another, a new map each time as the menu changes them ("same": on one map). A pair of objects that hold
# each other keeps everything they know, and with it the old map: that was 18 MB a match (finding 54 of review 98).
# The bots, the laboratory, the buildings of T3 and the machines still hold themselves: some 0.6 MB a match, printed below.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const LANDS=["canyon","duel"]
const GONE=["works","works.blocks","works.blocks.field","works.blocks.field.map","works.deposits","works.harvest","works.build","works.produce","works.looks"]
func _initialize(): go.call_deferred()

# Everything counted by references that can be reached from o: path -> weak reference.
func watch(o,path:String,out:Dictionary,seen:Dictionary,deep:int):
	if o.get_script()==null or seen.has(o.get_instance_id()): return
	seen[o.get_instance_id()]=true
	if not o is Node: out[path]=weakref(o)
	if deep<=0: return
	for q in o.get_property_list():
		if not q.usage&PROPERTY_USAGE_SCRIPT_VARIABLE: continue
		var v=o.get(q.name)
		for w in (v if v is Array else v.values() if v is Dictionary else [v]):
			if w is Object and is_instance_valid(w) and (w is RefCounted or w==sim): watch(w,path+"."+q.name,out,seen,deep-1)

func go():
	var args=OS.get_cmdline_user_args()
	var many=int(args[0]) if args.size()>0 and args[0]!="" else 5
	var same=args.size()>1 and args[1]=="same"
	var long=float(args[2]) if args.size()>2 and args[2].is_valid_float() else 30.
	await stage()
	var room=[]
	var missed={}
	var left={}
	for i in many:
		open("duel")
		Senses.headless(sim)
		var bots=[]
		for k in 2: bots.append(Bot.join(sim,k,["medium","hard"][k],3+k))
		put(0,"factory",cell("factory"))
		run(long,func(): return sim.winner>=0)
		var out={}
		watch(s,"session",out,{},5)
		var count=out.size()
		for k in GONE: if not out.has("session.sim."+k): missed[k]=true
		bots.clear()
		sim=null
		works=null
		await close()
		s=null
		if not same: await world.change(LANDS[i%2])
		for j in 4: await process_frame
		for k in out: if out[k].get_ref()!=null: left[k]=left.get(k,0)+1
		room.append(OS.get_static_memory_usage()/1048576.)
		print("  match %d: %.1f MB, objects %d, alive %d of %d"%[i+1,room[-1],Performance.get_monitor(Performance.OBJECT_COUNT),out.keys().filter(func(k): return out[k].get_ref()!=null).size(),count])
	ok("the check has seen all it asks about",missed.is_empty(),str(missed.keys()))
	# on one map the field and the map serve the next match as well
	var kept=GONE.filter(func(k): return left.has("session.sim."+k) and not (same and k.begins_with("works.blocks.field")))
	ok("the household of a match is gone with it, and the old map too",kept.is_empty(),str(kept))
	print("  still alive: ",left.keys().map(func(k): return k.trim_prefix("session.sim.")))
	# from the third on: the first ones load what stays for good
	if room.size()>4: ok("the memory does not grow from match to match",room[-1]-room[-3]<3.,"%s MB"%[room.map(func(x): return snappedf(x,.1))])
	print("END PASS ",passed," BAD ",failed)
	quit()
