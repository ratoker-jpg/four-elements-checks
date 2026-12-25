extends SceneTree
# The relief of a map worked out by many threads against the same by one (an older land_map.gd), field by
# field and bit by bit: auto/run.ps1 check_relief <map[,map]>, RTS_OLD_RELIEF: path to it
func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	var good=0
	var bad=0
	var other=GDScript.new()
	other.source_code=FileAccess.get_file_as_string(OS.get_environment("RTS_OLD_RELIEF")).replace("class_name LandMap","")
	if other.reload()!=OK:
		quit(1)
		return
	for title in args[0].split(","):
		var file=preload("res://rts/maps.gd").path(title)
		# a file in maps/ may be only the header of a land kept elsewhere
		file=JSON.parse_string(FileAccess.get_file_as_string(file)).get("land",file)
		var t=Time.get_ticks_msec()
		var a=preload("res://land_map.gd").new(file)
		var fast=Time.get_ticks_msec()-t
		t=Time.get_ticks_msec()
		var b=other.new(file)
		var slow=Time.get_ticks_msec()-t
		var off=[]
		for k in ["hi","low","slope_h","slope_f","wet","wet_s","wet_t","dirt","dirt_top","rut","ao","shoal","solid","foot"]: if a.get(k)!=b.get(k): off.append(k)
		# two reckonings that both failed are no match
		if a.hi.is_empty(): off.append("nothing made")
		if off: bad+=1
		else: good+=1
		print("PASS " if off.is_empty() else "BAD ",title,": relief the same to the last bit, %.1f s instead of %.1f %s"%[fast/1000.,slow/1000.,str(off) if off else ""])
	# the same for the ground the machines drive by: RTS_OLD_FIELD is an older auto/field.gd
	if OS.has_environment("RTS_OLD_FIELD"):
		var before=GDScript.new()
		before.source_code=FileAccess.get_file_as_string(OS.get_environment("RTS_OLD_FIELD")).replace("class_name Field","")
		if before.reload()!=OK:
			quit(1)
			return
		for title in args[0].split(","):
			var w=load("res://rts/world.gd").new()
			root.add_child(w)
			w.mode="fly"
			w.setup()
			w.stage(preload("res://rts/maps.gd").path(title))
			var made=[]
			var spent=[]
			for kind in [load("res://auto/field.gd"),before]:
				var t=Time.get_ticks_msec()
				var one=kind.new(w.map,[],"compare %d"%Time.get_ticks_usec(),"res://cache/_compare.dat")
				spent.append((Time.get_ticks_msec()-t)/1000.)
				made.append([one.room,one.bare,one.cover,w.map.plain,w.map.ground_kind,w.map.fast])
			var same=range(6).all(func(i): return made[0][i]==made[1][i])
			if same: good+=1
			else: bad+=1
			print("PASS " if same else "BAD ",title,": the ground to drive by is the same to the last bit, %.1f s instead of %.1f %s"%[spent[0],spent[1],"" if same else str(range(6).map(func(i): return made[0][i]==made[1][i]))])
			w.strip()
			w.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path("res://cache/_compare.dat"))
	print("END PASS ",good," BAD ",bad)
	quit()
