extends RefCounted
# Leaving the game. While the engine still builds programs for the card on its worker threads (the first launch, an empty cache)
# it hangs for ever on the way out. Nothing tells when they are ready: the counters grow when one is ordered, not when it is
# done. So the exit fills every worker thread with a task of its own that waits for the others: once all of them stand
# together, nobody is building anything. With a warm cache that takes a few frames.
const QUIET=.4            # seconds without a new program
const MOST=20.
static func built()->int:
	var n:=0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]: n+=RenderingServer.get_rendering_info(k)
	return n
static func leave(tree:SceneTree):
	if DisplayServer.get_name()!="headless":
		var from:=Time.get_ticks_msec()
		var last:=built()
		var since:=from
		while Time.get_ticks_msec()-since<QUIET*1000. and Time.get_ticks_msec()-from<MOST*1000.:
			await tree.process_frame
			var now:=built()
			if now!=last:
				last=now
				since=Time.get_ticks_msec()
		for urgent in [false,true]: await muster(tree,urgent,MOST-(Time.get_ticks_msec()-from)/1000.)
		print("T farewell ms ",Time.get_ticks_msec()-from," programs ",last)
	tree.quit()

# As many tasks as the pool runs at once; each stays until all have come (or for half a second, then they try again).
static func muster(tree:SceneTree,urgent:bool,seconds:float):
	var most:int=OS.get_processor_count()
	if not urgent: most=maxi(1,int(most*float(ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio",.3))))
	var till:=Time.get_ticks_msec()+int(seconds*1000.)
	while Time.get_ticks_msec()<till:
		var here:=[0]
		var lock:=Mutex.new()
		var all:=[false]
		var come=func():
			lock.lock()
			here[0]+=1
			lock.unlock()
			var from:=Time.get_ticks_msec()
			while Time.get_ticks_msec()-from<500:
				lock.lock()
				var together:bool=here[0]>=most
				if together: all[0]=true
				lock.unlock()
				if together: return
				OS.delay_msec(2)
		var tasks=[]
		for i in most: tasks.append(WorkerThreadPool.add_task(come,urgent))
		while tasks.any(func(t): return not WorkerThreadPool.is_task_completed(t)): await tree.process_frame
		for t in tasks: WorkerThreadPool.wait_for_task_completion(t)
		if all[0]: return
