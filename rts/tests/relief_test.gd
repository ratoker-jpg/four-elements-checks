extends SceneTree
# The relief of a map worked out by many threads against the same by one (an older land_map.gd), field by
# field and bit by bit: auto/run.ps1 check_relief <map[,map]>, RTS_OLD_RELIEF: path to it
func _initialize():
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
		var t=Time.get_ticks_msec()
		var a=preload("res://land_map.gd").new(file)
		var fast=Time.get_ticks_msec()-t
		t=Time.get_ticks_msec()
		var b=other.new(file)
		var slow=Time.get_ticks_msec()-t
		var off=[]
		for k in ["hi","low","slope_h","slope_f","wet","wet_s","wet_t","dirt","dirt_top","rut","ao","shoal","solid","foot"]: if a.get(k)!=b.get(k): off.append(k)
		if off: bad+=1
		else: good+=1
		print("PASS " if off.is_empty() else "BAD ",title,": relief the same to the last bit, %.1f s instead of %.1f %s"%[fast/1000.,slow/1000.,str(off) if off else ""])
	print("END PASS ",good," BAD ",bad)
	quit()
