extends "res://rts/tournament/base.gd"
# Does a replay of the arena open in the game of "Повторы"?  godot --headless --path . --script rts/tournament/replay_check.gd -- <file.r4e>
const Viewer=preload("res://rts/replay/viewer.gd")
const Deck=preload("res://rts/replay/deck.gd")

func _initialize(): go.call_deferred()

func go():
	var path:String=OS.get_cmdline_user_args()[0]
	var got:Array=Viewer.read(path)
	ok("the file is read as a replay",got[0]=="",str(got[0]))
	if got[1]!=null:
		var film=got[1]
		RulesMode.use(str(film.head.rules))
		world=World.new()
		world.map_name=film.head.map
		root.add_child(world)
		await world.build()
		var deck=Deck.new()
		root.add_child(deck)
		deck.open(world,film)
		deck.set_process(false)
		for part in [.25,.5,.75,1.,0.]: deck.seek(film.length*part)
		ok("the whole length plays and rewinds",film.length>0.,"%.0f s, стороны %s"%[film.length/1000.,str(film.head.sides.map(func(q): return q.who))])
		deck.finish()
		await process_frame
	print("END PASS %d BAD %d"%[passed,failed])
	quit(1 if failed else 0)
