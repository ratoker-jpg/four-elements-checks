extends "res://rts/tests/kit.gd"
# "Случайная карта" from the lobby to a running match: auto/run.ps1 check_random [players]. The generator really works.
const Shell=preload("res://rts/ui/shell.gd")
const Maps=preload("res://rts/maps.gd")

func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	var players=int(args[0]) if args.size()>0 and args[0]!="" else 2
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
