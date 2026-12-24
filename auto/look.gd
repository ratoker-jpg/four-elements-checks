extends Node
# Stills for checking: view look <seed> <game speed> t:x:z:size[:yaw];t:x:z:size...   (metres)
var fly
var battle
var list=[]
func start(f,b):
	fly=f
	battle=b
	process_priority=100
	var a=OS.get_cmdline_user_args()
	battle.rate=float(a[4])
	for q in a[5].split(";"): list.append(Array(q.split(":")).map(func(v): return float(v)))
	aim()
func aim():
	var q=list[0]
	fly.hint=false
	fly.focus=fly.main.place(Vector2(q[1],q[2]))
	fly.size=q[3]
	fly.goal_size=q[3]
	fly.yaw=q[4] if q.size()>4 else 35.
var wait=-1
func _process(_dt):
	if wait<0:
		if battle.clock<list[0][0]: return
		battle.rate=1.
		wait=4
		return
	wait-=1
	if wait>0: return
	wait=-1
	get_viewport().get_texture().get_image().save_jpg("res://_work/d30/look_%d.jpg"%int(list[0][0]),.88)
	list.pop_front()
	if list.is_empty(): get_tree().quit()
	else:
		battle.rate=float(OS.get_cmdline_user_args()[4])
		aim()
