extends "res://rts/tests/hardbot_test.gd"
func go():
	var seed_:=int(OS.get_cmdline_user_args()[0])
	await stage()
	var first:=true
	for level in ["hard","hard-eager"]:
		if not first:
			world.queue_free()
			await process_frame
			await process_frame
			await stage()
		first=false
		var q:Dictionary=await household(level,seed_)
		print("  EAG ",level," seed %d idle %.2f time %d held %d tanks %d"%[seed_,100.*q.idle/maxf(1.,q.time),int(q.time),int(q.held),q.tanks])
		print("  EAGM ",level," seed ",seed_," ",q.banked)
	print("END PASS ",passed," BAD ",failed)
	quit()
