extends "res://rts/tests/kit.gd"
# Pictures of what a scout can read: auto/run.ps1 tech_shots -> results/59/*.png
var folder=""
func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String,at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	s.cam.size=size
	s.cam.goal_size=size
	await wait(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",name)

func go():
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("res://results/59/")
	DirAccess.make_dir_recursive_absolute(folder)
	await stage()
	open("bare")
	works.tech.free=false
	s.set_process(true)
	rich()
	purse().tier=2
	var home=hq(0)
	for k in 3:
		purse().tier=k+1
		await wait(150)
		await shot("hq_t%d"%(k+1),home.at,26.)
	purse().tier=2
	issue([home],{"type":"research"})
	await wait(60*20)
	await shot("hq_studies_t3",home.at,26.)
	var lab=put(0,"laboratory",cell("laboratory"))
	for q in [["guns","open_twins"],["hulls","open_hunter"],["buildings","factory_m1"]]:
		issue([lab],{"type":"study","what":q[1]})
		await wait(190)
		await shot("lab_"+q[0],lab.at,20.)
		issue([lab],{"type":"cancel"})
	await wait(150)
	await shot("lab_dark",lab.at,20.)
	# the usual camera, a builder at work
	var b=sim.spawn_worker(0,"builder",home.at+Vector2(12,12),Vector2.RIGHT)
	var c=cell("laboratory")
	issue([b],{"type":"build","what":"laboratory","cell":c})
	for i in 60*40:
		await process_frame
		if of("laboratory").any(func(u): return u.progress>.55 and u.progress<1.): break
	await shot("lab_built",works.build.centre(c),34.)
	print("END shots")
	quit()
