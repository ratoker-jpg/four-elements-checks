extends Node
var main
var fleet=[]
var n=0
var index=-1
var hits=0
var started
var times=[]
var last
var sample_at=5
var minimum=9999
var second_frames=0
var second=1
const CUT=[0,147,291,465,621,777,921,1065,1440]

func start(stage):
	main=stage
	for u in main.units: u.hide()
	for h in Tank.HULLS:
		var u=main.add_tank([h,"smoky" if h in ["wasp","hunter","hornet"] else "thunder"])
		fleet.append(u)
	for kind in ["harvester","builder"]:
		var u=main.add_worker(kind,2800. if kind=="harvester" else 1850.)
		u.rig.position.y=u.rest_y
		if kind=="harvester": u.rig.set_load(100)
		fleet.append(u)
	fleet.append(main.units[0])
	for u in fleet: u.hide()
	if main.mode=="audit27":
		set_process(false)
		audit()
	elif main.mode=="bench27":
		for i in 10: place(i,Vector2(-10.+i%5*5,-6.+floori(i/5.)*6))
		main.view(Vector3(0,1,-3),24)
	else: cut(0)

func place(i,p,dir=Vector2(.6,.8)):
	var u=fleet[i]
	u.remove_meta("wreck")
	main.stand(u,p,dir)
	u.show()

func cut(i):
	index=i
	for fx in get_tree().get_nodes_in_group("blast27"):
		fx.free()
	main.map.wrecks.clear()
	for child in main.get_children():
		if child is Decal: child.queue_free()
	for u in fleet: u.hide()
	var p=Vector2(-6,3+i*1.35)
	var dir=Vector2.from_angle(1.05+i*.46)
	if i==4: dir=Vector2(.94,.34)
	if i==5:
		p=main.map.fords[0].at
		dir=main.map.fords[0].dir
	if i==6:
		p=Vector2(-6,21.4)
		dir=Vector2.RIGHT
	if i==7:
		for j in 3: place([2,4,5][j],Vector2(-6,1+j*5))
		main.view(Vector3(-6,1,6),18.,-35.,60.)
	else:
		var id=[0,3,6,7,8,1,9][i]
		place(id,p,dir)
		print("shot ",i," ",fleet[id].position)
		main.view(fleet[id].position+Vector3.UP*1.35,7.6 if i<5 else 11.,-29.,[65,85,110,52,68,135,205][i])

func _process(_dt):
	if main.mode=="bench27":
		bench()
		return
	if n>=1440:
		get_tree().quit()
		return
	if n==CUT[index+1]: cut(index+1)
	var f=n-CUT[index]
	if index<7: main.cam.position-=main.cam.basis.z*.002
	if index<7: main.cam.size-=.005
	if index<7 and f==23: fleet[[0,3,6,7,8,1,9][index]].destroy()
	if index==7 and f in [25,58,98]: fleet[[2,4,5][[25,58,98].find(f)]].destroy()
	if main.mode=="preview27" and f in [18,25,32,43,64,101,135,240,330]:
		var img=get_viewport().get_texture().get_image()
		img.resize(480,270)
		img.save_jpg("res://_work/d27/p%d_%03d.jpg"%[index,f])
	n+=1

func bench():
	var now=Time.get_ticks_usec()
	if n==60:
		started=now
		last=now
	if n>=60:
		var sec=(now-started)*.000001
		second_frames+=1
		if sec>=second:
			minimum=mini(minimum,second_frames)
			second_frames=0
			second+=1
		if sec>=sample_at:
			print("recovery ",sample_at," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," bytes ",OS.get_static_memory_usage()," gpu ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)," minfps ",minimum)
			if not main.map.wrecks.is_empty() or not get_tree().get_nodes_in_group("blast27").is_empty(): push_error("orphaned wreck")
			for u in fleet:
				if u.visible: push_error("still visible")
			sample_at+=6
		if sec>=hits*.6 and hits<100:
			for u in fleet:
				u.remove_meta("wreck")
				u.show()
				u.destroy()
			hits+=10
			print("wave ",hits," mem ",OS.get_static_memory_usage()," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if sec<4.: times.append(now-last)
		last=now
		if sec>=60.:
			times.sort()
			print("minfps ",minimum," fps ",(n-60)/sec," burst ",times.size()/4.," p99 us ",times[int(times.size()*.99)]," remaining ",get_tree().get_nodes_in_group("wrecks").size())
			get_tree().quit()
	n+=1
func audit():
	for i in fleet.size():
		place(i,Vector2(-6.,-15.+i*3.5))
	await get_tree().process_frame
	var baseline=get_tree().get_node_count()
	for u in fleet: u.destroy()
	for i in 60: await get_tree().process_frame
	var active=get_tree().get_nodes_in_group("blast27")
	if active.size()!=10: push_error("missing wreck")
	for fx in active:
		if absf(fx.unit.position.y-fx.rest.origin.y)>.01: push_error("hull height")
		if main.map.passable(Vector2i((fx.ground/4.).floor())): push_error("unblocked")
	active.clear()
	for i in 200: await get_tree().process_frame
	if not main.map.wrecks.is_empty() or not get_tree().get_nodes_in_group("wrecks").is_empty(): push_error("blocked after fade")
	for u in fleet:
		if u.visible: push_error("vehicle visible after fade")
	print("released all 10, extra nodes at 4.33s ",get_tree().get_node_count()-baseline)
	for i in 1220: await get_tree().process_frame
	print("nodes before ",baseline," after 24.67s ",get_tree().get_node_count())
	if get_tree().get_node_count()!=baseline: push_error("node leak")
	get_tree().quit()
