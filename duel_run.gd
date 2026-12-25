extends Node
var host
var land
var fly
var frame=0
var timer
const OUT="res://_work/d26/"

func start(scene):
	host=scene
	land=scene.map
	if host.mode=="audit26":
		audit()
		get_tree().quit()
		return
	print(RenderingServer.get_video_adapter_name())
	fly=preload("res://fly.gd").new()
	add_child(fly)
	fly.start(scene,"map_duel.json",true)
	fly.set_process(false)
	fly.layer.visible=false
	camera(0)
	if host.mode=="views26": check_trees()

func camera(i):
	host.apron.visible=not i in [8,9]
	if i==8: host.view(Vector3.ZERO,232.,-90.,0.)
	elif i==9: host.view(Vector3.ZERO,202.,-35.,35.)
	elif i>10:
		# the rim seen by the widest allowed camera, then both banks of the shallows
		var q=[[Vector3(-60,4,-60),70.,35.],[Vector3(100,0,-70),44.,35.],[Vector3(-108,2,-20),40.,120.],[Vector3(-17,-.5,-9),13.,35.],[Vector3(-18,-.5,17),13.,35.]][i-11]
		fly.focus=q[0]
		fly.size=q[1]
		fly.yaw=q[2]
		fly.keep_focus()
		host.view(fly.focus,q[1],-35.,q[2])
	elif i==10: host.view(Vector3.UP*5.,23.,-31.,24.)
	else: host.view(host.place(land.pt(land.data.views[i])),[42.,42.,32.,26.,19.,27.,33.,33.][i],-35.,-145. if i==1 else 35.)

func _process(dt):
	if not fly: return
	frame+=1
	if host.mode=="film26":
		# Stage each pass at its cut.
		if frame==601: cue(0,6.,5.2)
		if frame==901: cue(0,82.,5.5)
		for pass_ in [[1261,1,-23.,5.],[1741,5,-24.,4.6]]:
			if frame!=pass_[0]: continue
			var line=fly.drivers[pass_[1]].line
			var index=0
			for i in line.size():
				if absf(line[i].y)<absf(line[index].y): index=i
			cue(pass_[1],index*.8+pass_[2],pass_[3])
	var step=clampf(dt,.001,.05) if host.mode=="bench26" else 1./60.
	fly.patrol(step)
	host.surface_step(step)
	if host.mode=="views26":
		var i=(frame-1)/5
		if i>15: return
		camera(i)
		if frame%5==0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OUT+str(i)+".png")
			if i==15: get_tree().quit()
	elif host.mode=="film26": film((frame-1)/60.)
	else: bench()

func audit():
	print("width ",host.units[0].width)
	var rows=[]
	var heights=[]
	for z in range(-28,28):
		var row=""
		var level=[]
		for x in range(-28,28):
			var cell=Vector2i(x,z)
			row+="." if land.passable(cell) else "#"
			level.append(land.height_at((Vector2(cell)+Vector2.ONE*.5)*4.))
		rows.append(row)
		heights.append(level)
	var edges=[]
	for z in range(-28,28):
		for x in range(-28,28):
			if rows[z+28][x+28]=="#": continue
			for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1)]:
				var end=Vector2i(x,z)+dir
				if end.x< -28 or end.x>=28 or end.y>=28 or rows[end.y+28][end.x+28]=="#": continue
				var a=(Vector2(x,z)+Vector2.ONE*.5)*4.
				var b=a+Vector2(dir)*4.
				if corridor(a,b) and corridor(-a,-b): edges.append([x,z,end.x,end.y])
	var hits=0
	for q in land.stones:
		var p=Vector2(q[0],q[2])
		if land.sample(land.dirt,p)<q[3]: hits+=1
	for p in host.planted:
		if land.sample(land.dirt,p)<3.5: hits+=1
	var invalid=0
	for spec in land.data.patrols:
		var line=land.spline(spec.line)
		for j in range((line.size()-2)*4):
			var q=host.walk(line,j*.2)
			var bad=false
			for offset in [-1.67,-.56,0.,.56,1.67]:
				var p=q[0]+q[1].orthogonal()*offset
				if not land.open_at(p) or land.surface_at(p)=="water" or absf(land.height_at(p)-land.height_at(q[0]))>.65:
					print("patrol blocked ",spec.kind," ",spec.team," at ",p/4.," surface ",land.surface_at(p)," solid ",land.solid[land.nearest(p)])
					bad=true
					break
			if bad:
				invalid+=1
				break
	print("blocked patrols ",invalid)
	print("ores ",land.ores.size()," trees within reach ",land.ores.filter(func(o): return o.big and land.trees.any(func(t): return o.at.distance_to(Vector2(t[0],t[1]))<o.r+3.)).size())
	var woods=0
	var pool=[]
	for z in range(-28,28):
		for x in range(-28,28):
			var c=(Vector2(x,z)+Vector2.ONE*.5)*4.
			var tree=false
			for u in 8:
				for v in 8: tree=tree or land.solid[land.nearest(c+Vector2(u-3.5,v-3.5)*.5)]==2
			woods+=int(tree)
			if land.ford_at(c): pool.append([x,z])
	print("forest cells ",woods," = ",snappedf(woods/31.36,.1)," %")
	print("road hits ",hits," edges ",edges.size())
	var f=FileAccess.open(OUT+"audit.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows":rows,"heights":heights,"edges":edges,"pool":pool,"road_hits":hits,"invalid":invalid}))
	f.close()
	drain_all()

# Work out every deposit: none may keep its place shut or stay behind.
func drain_all():
	var tally={}
	for o in land.ores.duplicate():
		var title=o.node.klass
		if not tally.has(title): tally[title]=[0,0,0,0.]
		var row=tally[title]
		var cell=Vector2i((o.at/4.).floor())
		row[0]+=1
		row[1]+=int(not land.passable(cell))
		if o.node.endless: continue
		var node=o.node
		var full=node.stock
		row[3]=node.mine(full*.4)+node.mine(1e9)
		for i in 130: if node.dying>=0. and node.is_processing(): node._process(1./60.)
		row[2]+=int(o.gone and land.passable(cell))
	print("class: places, shut when full, open when worked out, mined from one ",tally)
	# one tree alone: its own nodes free again, the neighbours' kept
	var opened=0
	for i in range(0,land.trees.size(),7):
		var t=land.trees[i]
		var p=Vector2(t[0],t[1])
		var cell=Vector2i((p/4.).floor())
		var before=land.solid.duplicate()
		for z in gz_range(p.y,land.org.y,land.gz):
			for x in gz_range(p.x,land.org.x,land.gx):
				var q=land.org+Vector2(x,z)*.5
				if q.distance_to(p)>=t[2]: continue
				if not land.trees.any(func(u): return u!=t and q.distance_to(Vector2(u[0],u[1]))<u[2]): land.solid[z*land.gx+x]=0
		opened+=int(land.solid[land.nearest(p)]==0)
		land.solid=before
	print("single trees cleared ",opened," of ",ceili(land.trees.size()/7.))
func gz_range(v,o,n): return range(maxi(0,int((v-o)*2.)-3),mini(n-1,int((v-o)*2.)+4))

func corridor(a,b):
	var side=(b-a).normalized().orthogonal()*host.units[0].width
	for signum in [-1,0,1]:
		var last=land.height_at(a+side*signum)
		for j in range(1,13):
			var p=a.lerp(b,j/12.)+side*signum
			var h=land.height_at(p)
			if not land.open_at(p) or absf(h-last)>.22: return false
			last=h
	return true

# Needs a real renderer: without one a MultiMesh remembers nothing.
func check_trees():
	# each tree can be found again and is the only thing that shuts its place
	var lost=0
	for t in land.trees:
		var mm=host.scenery.get_node(t[3]).multimesh
		var at=mm.get_instance_transform(t[4]).origin
		if Vector2(at.x,at.z).distance_to(Vector2(t[0],t[1]))>.01 or land.solid[land.nearest(Vector2(t[0],t[1]))]!=2: lost+=1
	print("trees ",land.trees.size()," not found ",lost)

func cue(i,s,speed):
	var d=fly.drivers[i]
	d.turn=-1.
	d.way=1.
	d.v=speed
	d.speed=speed
	d.s=s

func bench():
	var i=(frame-1)/300
	var step=(frame-1)%300
	if i>=6: return
	if step==0:
		camera([0,2,9][i%3])
		if i==3:
			for n in 42:
				var d=fly.drivers[[0,1,4,5][n%4]].duplicate()
				d.tank=host.add_tank(["wasp","smoky"],"purple" if n%4>=2 else "green")
				d.s=d.b*(n/4+.25)/11.
				fly.drivers.append(d)
	if step==59: timer=Time.get_ticks_usec()
	if step==299:
		print(i," vehicles ",fly.drivers.size()," fps ",snappedf(240e6/(Time.get_ticks_usec()-timer),.1)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," size ",get_viewport().get_texture().get_size())
		if i==5:
			stress_limits()
			get_tree().quit()

func stress_limits():
	var prints=host.effects.prints
	var profile=host.effects.cfg.grass
	for x in [-111.,111.]:
		for z in [-111.,111.]:
			var p=Vector2(x,z)
			prints.stamp(p,Vector2.RIGHT,.45,0.,72.,profile,1.,0.)
			var pixel=Vector2i((p-land.org)*16.)
			var tile=(pixel.y/128)*prints.grid.x+pixel.x/128
			if prints.tiles[tile].get_pixel(pixel.x%128,pixel.y%128).r!=72.: push_error("missing print "+str(p))
	prints.flush(72.)
	while land.ores.size()<96:
		var i=land.ores.size()
		land.add_ore(Vector2((i%12)*18-99,(i/12)*28-98),2.)
	var spots=host.ground.get_shader_parameter("spots")
	if host.ground.get_shader_parameter("spot_count")!=96 or spots[95].x!=99.: push_error("ore capacity")
	print("limits ",prints.grid," tiles, spots ",spots.size())

const CUTS=[0.,5.,10.,15.,21.,29.,39.,43.,48.]
func film(t):
	var shot=0
	while shot<7 and t>=CUTS[shot+1]: shot+=1
	var u=smoothstep(0.,1.,(t-CUTS[shot])/(CUTS[shot+1]-CUTS[shot]))
	host.apron.visible=shot>0
	match shot:
		0: host.view(Vector3.ZERO,lerpf(205.,180.,u),-37.,lerpf(23.,37.,u))
		1: host.view(Vector3(-86+10*u,5,-88+9*u),40.-6.*u,-35.,28.+13.*u)
		2: host.view(Vector3(-54,2,-50+18*u),26.-5.*u,-34.,49.-24.*u)
		3: host.view(Vector3(-54,0,27+16*u),27.-5.*u,-29.,56.-23.*u)
		4: host.view(Vector3(-3.*u,1.,0),44.-12.*u,-34.,8.+36.*u)
		5:
			var p=fly.drivers[5].tank.position
			host.view(Vector3(lerpf(p.x,4.,.45),1.5,p.z*.55),30.-3.*sin(PI*u),-32.,62.-34.*u)
		6: host.view(Vector3(-4.+16.*u,0,-32.-47.*u),36.,-35.,35.)
		_: host.view(Vector3(78+4*u,5,80+3*u),34.+10.*u,-35.,-137.-20.*u)
