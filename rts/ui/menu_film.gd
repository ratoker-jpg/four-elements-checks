extends CanvasLayer
# Behind the menu: the film shot in the game (rts/film), over the whole screen, edges cut when the screen is not 16:9.
# The engine decodes a film on the main thread, and a frame of this quality does not fit into a frame of a 120 Hz screen.
# So the players are not processed by the tree: threads of our own do it, and the menu never waits for them.
# The film is nine strips, one under another, shared out between the threads. menu_film.gdshader puts them together and
# changes the picture only when all of them show the same frame.
# The last frame of the film is followed by the first one; the second reel stands ready on it and takes over at the end.
# While the film is up nothing of the 3D stage is drawn. Without the files (they are not in git) one frame stays.
const STRIPS=9
const HANDS=9
const RATE=60.
const FILM="res://rts/ui/film/menu_%d.ogv"
const STILL="res://rts/ui/film/menu.jpg"
const SIZE=Vector2i(1920,1080)
const SHAPE=16./9.
const FIRST=.03            # seconds: enough for the first picture, there the waiting reel stands
var files=range(STRIPS).map(func(i): return FILM%i)
var reels=[]
var hands=[]
var now=0
var screen=TextureRect.new()
var still=TextureRect.new()
var loops=0
var rewind=-1              # the strip of the old reel to be rewound next, one in a screen frame
var lent=0.
var steps={}               # how many film frames went by between two pictures -> how often, for menu_bench
var worst=0                # ms the slowest round of the threads took
var rung=0

class Reel extends SubViewport:
	var strips=[]
	var goal=FIRST          # where the film should be, seconds
	var target=0.           # the same for the threads: the middle of a film frame, it stands still while they work
	var sheet=ColorRect.new()
	func _init(files:Array):
		size=SIZE
		disable_3d=true
		render_target_clear_mode=SubViewport.CLEAR_MODE_NEVER
		render_target_update_mode=SubViewport.UPDATE_ALWAYS
		sheet.size=SIZE
		sheet.material=ShaderMaterial.new()
		sheet.material.shader=preload("res://rts/ui/menu_film.gdshader")
		add_child(sheet)
		for file in files:
			var film=VideoStreamTheora.new()
			film.file=file
			var p=VideoStreamPlayer.new()
			p.stream=film
			p.visible=false
			p.volume=0.
			strips.append(p)
			add_child(p)
	func wind(i:int):
		strips[i].play()
		strips[i].set_process_internal(false)
		sheet.material.set_shader_parameter("strip%d"%i,strips[i].get_video_texture())
	func over()->bool: return strips.all(func(p): return not p.is_playing())
	func begun()->bool: return strips.all(func(p): return p.stream_position>0.)

# A thread and its strips of both reels. It sleeps until told; while it is not busy the players belong to the main thread.
class Hand:
	var thread=Thread.new()
	var bell=Semaphore.new()
	var busy=false
	var stop=false
	var mine=[]             # [reel, player]
	func work():
		# players complain of being woken outside the main thread, though a hidden one touches nothing but its own picture
		Thread.set_thread_safety_checks_enabled(false)
		while true:
			bell.wait()
			if stop: return
			for q in mine:
				var p=q[1]
				var gap=q[0].target-p.stream_position
				var dt=p.get_process_delta_time()
				if gap<=.0001 or dt<=0. or not p.is_playing(): continue
				# the player adds the length of a screen frame times its speed: this brings it right to the goal
				p.speed_scale=gap/dt
				p.notification(Node.NOTIFICATION_INTERNAL_PROCESS)
			busy=false

func start(live:bool):
	layer=1
	for r in [still,screen]:
		r.mouse_filter=Control.MOUSE_FILTER_IGNORE
		r.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		add_child(r)
	var im=Image.new()
	if im.load_jpg_from_buffer(FileAccess.get_file_as_bytes(STILL))==OK: still.texture=ImageTexture.create_from_image(im)
	get_viewport().disable_3d=true
	get_viewport().size_changed.connect(fit)
	play(live)
	fit()

# The setting "living picture of the menu": off leaves one frame.
func play(live:bool):
	if live==not reels.is_empty(): return
	dismiss()
	still.modulate=Color.WHITE
	if not live or DisplayServer.get_name()=="headless" or not files.all(func(f): return FileAccess.file_exists(f)): return
	for i in HANDS: hands.append(Hand.new())
	for i in 2:
		var r=Reel.new(files)
		add_child(r)
		for n in files.size():
			r.wind(n)
			hands[n%HANDS].mine.append([r,r.strips[n]])
		reels.append(r)
	for h in hands: h.thread.start(h.work)
	still.modulate=Color.BLACK      # not a glimpse of another take before the first one

func dismiss():
	for h in hands:
		h.stop=true
		h.bell.post()
	for h in hands: h.thread.wait_to_finish()
	for r in reels: r.queue_free()
	hands.clear()
	reels.clear()
	now=0
	rewind=-1
	screen.texture=null

func _process(dt):
	if reels.is_empty(): return
	var r=reels[now]
	var next=reels[1-now]
	if screen.texture==null:
		if r.begun(): lent+=dt
		if lent>.05: screen.texture=r.get_texture()
	else: r.goal+=minf(dt,.1)
	if hands.any(func(h): return h.busy): return
	if rung: worst=maxi(worst,ceili((Time.get_ticks_usec()-rung)/1000.))
	rung=0
	if r.over():
		loops+=1
		now=1-now
		screen.texture=next.get_texture()
		next.goal+=dt
		lent=0.
		rewind=0
	elif rewind>=0:
		# a second after the joint, so that opening the files does not fall on it
		lent+=dt
		if lent>1.:
			next.goal=FIRST
			next.wind(rewind)
			rewind=rewind+1 if rewind<files.size()-1 else -1
	var fresh=false
	for q in reels:
		# after a hitch the film goes on from where it was instead of jumping
		if q.begun(): q.goal=minf(q.goal,q.target+2.4/RATE)
		var to=(floorf(q.goal*RATE)+.5)/RATE
		fresh=fresh or to!=q.target or not q.begun()
		if q==r and to!=q.target:
			var n=roundi((to-q.target)*RATE)
			steps[n]=steps.get(n,0)+1
		q.target=to
	if not fresh and not r.over(): return
	rung=Time.get_ticks_usec()
	for h in hands:
		h.busy=true
		h.bell.post()

func _exit_tree(): dismiss()

func fit():
	var room=get_viewport().get_visible_rect().size
	var size=Vector2(maxf(room.x,room.y*SHAPE),0.)
	size.y=size.x/SHAPE
	for p in [still,screen]:
		p.position=(room-size)*.5
		p.size=size

func finish():
	get_viewport().disable_3d=false
	queue_free()
