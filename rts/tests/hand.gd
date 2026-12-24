extends "res://rts/ui/game.gd"
# The game as the player has it, with a hand on the mouse and the keys: auto/run.ps1 hand.
# The hand waits for small programs do_<n>.gd (the body of a function) in the folder RTS_HAND, plays them on
# rts/tests/hand_kit.gd and stops the world until the next one. Nothing is called past the input of the engine.
var folder=OS.get_environment("RTS_HAND")
var at=1
var kit
func _initialize():
	if folder=="":
		print("BAD no RTS_HAND")
		quit(1)
		return
	var code=load("res://rts/tests/hand_kit.gd")
	if code==null or not code.can_instantiate():
		print("BAD hand_kit.gd does not compile")
		quit(1)
		return
	kit=code.new()
	super()
	serve.call_deferred()
func serve():
	for i in 90: await process_frame
	while root.get_children().filter(func(n): return n.get_script()==Shell).is_empty(): await process_frame
	kit.shell=root.get_children().filter(func(n): return n.get_script()==Shell)[0]
	kit.folder=folder
	root.add_child(kit)
	var idle=0
	while true:
		var file=folder+"/do_%d.gd"%at
		if not FileAccess.file_exists(file):
			# the world stands while nobody plays
			DisplayServer.process_events()
			OS.delay_msec(50)
			idle+=1
			if idle>20*600: break
			continue
		idle=0
		var text=FileAccess.get_file_as_string(file)
		if text.strip_edges()=="quit": break
		var code=GDScript.new()
		code.source_code="extends RefCounted\nvar h\nfunc go():\n"+"\n".join(Array(text.split("\n")).map(func(q): return "\t"+q))+"\n\tpass\n"
		var good=code.reload()==OK
		if good:
			var one=code.new()
			one.h=kit
			kit.last=Time.get_ticks_usec()
			await one.go()
		else: kit.tell("BAD the program does not parse")
		kit.flush(at)
		print("MARK program ",at)
		at+=1
	Farewell.leave(self)
