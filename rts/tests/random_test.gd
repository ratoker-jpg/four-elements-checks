extends "res://rts/tests/kit.gd"
# "Случайная карта" from the lobby to a running match: auto/run.ps1 check_random [players|store] [seed]. The generator really works.
# store: as on a computer without Python, four times in a row, no map twice.
# The seed is printed; given again it brings the same map.
const Shell=preload("res://rts/ui/shell.gd")
const Maps=preload("res://rts/maps.gd")

func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	if args.size()>0 and args[0]=="store":
		await store()
		return
	var players=int(args[0]) if args.size()>0 and args[0]!="" else 2
	var seed_=int(args[1]) if args.size()>1 and args[1]!="" else int(Time.get_unix_time_from_system())%100000000
	preload("res://rts/random_map.gd").fixed=seed_
	print("T seed ",seed_)
	world=World.new()
	root.add_child(world)
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	var l=shell.lobby
	var last=l.maps.size()-1
	ok("the lobby ends with the random map and has a picture of it",l.maps[last].id=="random" and l.preview(last)!=null,"%d maps"%l.maps.size())
	l.map=last
	l.preset({2:"1x1",3:"1x2",4:"ffa"}[players])
	ok("the choice survives the number of players",l.is_random() and l.reason()=="" and l.seating().is_empty(),l.reason())
	var before=DirAccess.get_files_at("res://maps")
	var t=Time.get_ticks_msec()
	await shell.begin()
	var ms=Time.get_ticks_msec()-t
	var id=l.maps[l.map].id
	var made=Array(DirAccess.get_files_at("res://maps")).filter(func(f): return f.begins_with("random_") and f.ends_with(".json"))
	ok("a new map was put together and is chosen in the lobby",id.begins_with("random_") and not (id+".json") in before,"%s «%s», %.0f s with the first loading"%[id,l.maps[l.map].name,ms/1000.])
	ok("its picture and its line are there",l.preview(l.map)!=null and l.maps[l.map].note!="" and int(l.maps[l.map].seats)>=players,l.maps[l.map].note)
	ok("no more than three are kept",made.size()<=3,str(made))
	var m=shell.session.sim if shell.session else null
	ok("the match runs on it with everybody in place",m!=null and m.bases.filter(func(b): return b!=null).size()==players and world.map_name==id,"")
	if m:
		for i in 300: m.step(DT)
		ok("ten seconds go by, the harvesters work",m.units_of(0).any(func(u): return u.kind=="harvester" and u.job.dep!=null),"")
		ok("the bots play it too",m.parts.any(func(p): return "style" in p),"")
	shell.close_match()
	await process_frame
	print("END PASS ",passed," BAD ",failed)
	quit()

func store():
	const R=preload("res://rts/random_map.gd")
	R.able=0
	R.book=[]
	var all=Maps.pool()
	ok("the store holds enough for two and for four",all.filter(func(q): return int(q.seats)==2).size()>=15 and all.filter(func(q): return int(q.seats)==4).size()>=15,"%d maps"%all.size())
	var broken=all.filter(func(q): return not FileAccess.file_exists(Maps.path(q.id)) or Maps.preview(q.id)==null or q.places.size()!=int(q.seats) or Maps.info(q.id).is_empty())
	ok("every one has its land, its picture and its places",broken.is_empty(),str(broken.map(func(q): return q.id)))
	world=World.new()
	root.add_child(world)
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world)
	var l=shell.lobby
	var got=[]
	for turn in 4:
		l.read_maps()
		l.map=l.maps.size()-1
		ok("the button is there without Python (%d)"%(turn+1),l.is_random())
		l.preset("1x1" if turn<3 else "ffa")
		await shell.begin()
		var id=str(l.maps[l.map].id)
		got.append(id)
		var m=shell.session.sim if shell.session else null
		var seats=2 if turn<3 else 4
		ok("a match runs on a map of the store",id.begins_with("pool_") and m!=null and m.bases.filter(func(b): return b!=null).size()==seats and world.map_name==id,"%s «%s»"%[id,l.maps[l.map].name])
		shell.close_match()
		await process_frame
	ok("no map came twice",got[0]!=got[1] and got[1]!=got[2] and got[0]!=got[2],str(got))
	var left=Array(DirAccess.get_files_at("res://cache")).filter(func(f): return f.begins_with(got[0]+".") or f.begins_with("field_"+got[0]))
	ok("the lobby keeps the last three, the cache of the first is gone",R.recent()==[got[3],got[2],got[1]] and left.is_empty(),"%s, left %s"%[str(R.recent()),str(left)])
	print("END PASS ",passed," BAD ",failed)
	quit()
