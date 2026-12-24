extends "res://rts/tests/kit.gd"
# The buildings of a real match as the rules have made them: auto/run.ps1 look_shots -> results/59/look_*.png
var folder=""
func _initialize(): go.call_deferred()
func wait(n:int): for i in n: await process_frame
func shot(name:String,at:Vector2,size:=22.):
	s.cam.size=size
	s.cam.goal_size=size
	s.cam.look_at_point(at,true)
	await wait(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"look_"+name+".png")
	print("SHOT ",name)

func go():
	root.size=Vector2i(1920,1080)
	folder=ProjectSettings.globalize_path("res://results/59/")
	DirAccess.make_dir_recursive_absolute(folder)
	await stage()
	open("bare")
	var tech=works.tech
	tech.free=false
	s.text.get_parent().visible=false
	s.set_process(true)
	rich(0,9000.,900.)
	purse().tier=3
	while purse().plants<8: put(0,"powerplant",cell("powerplant"))
	var gate=put(0,"factory",cell("factory"))
	var sep=put(0,"separator",cell("separator"))
	var lab=put(0,"laboratory",cell("laboratory"))
	sep.job.store=1e5
	purse().mined+=1e5
	var all=[gate,sep,lab]
	await wait(90)
	for u in all: await shot(u.kind+"_plain",u.at)
	tech.learn(0,"factory_m1")
	await wait(100)
	await shot("factory_m1",gate.at)
	tech.learn(0,"factory_m2")
	await wait(100)
	await shot("factory_m2",gate.at)
	for pace in [1,-1]:
		for u in all: issue([u],{"type":"pace","to":pace})
		await wait(120)
		for u in all: await shot(u.kind+("_fast" if pace>0 else "_slow"),u.at)
	for u in all: issue([u],{"type":"pace","to":0})
	for of_ in ["factory","separator"]:
		var u=gate if of_=="factory" else sep
		var names=tech.book.values().filter(func(it): return it.kind=="pair" and it.of==of_).map(func(it): return it.id)
		for id in names:
			u.job.erase("fit")
			tech.sides[0].half[of_]=id
			issue([u],{"type":"refit"})
			if id==names[0]:
				await wait(60*10)
				await shot(of_+"_refit",u.at)
			while tech.refitting(u): await process_frame
			await wait(90)
			await shot(id,u.at)
	# all of it from the usual height
	await shot("base",gate.at.lerp(sep.at,.5),34.)
	print("END shots")
	quit()
