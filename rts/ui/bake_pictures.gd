extends SceneTree
# Pictures of our own models for the interface, one light and one angle for all: auto/run.ps1 ui_pictures
# -> rts/ui/pictures/atlas.png and atlas.json. Run again after a model changes.
# Our own tanks go under names of their own (own_hull_wasp_green), beside those of the reference game; which are shown: skin.gd, picture().
# They are drawn with RTS_OWN_TANKS=1 and only by name: hull_wasp hull_hornet gun_smoky gun_railgun.
# auto/run.ps1 ui_pictures hq,hq2: only the things named are drawn anew, every other picture of the atlas stays to the pixel.
const ART="res://rts/ui/pictures/"
const TILE=Vector2i(192,144)
const FINE=3                      # drawn so many times larger, then brought down
const ACROSS=10
const SIDES=["cyan","green","yellow","purple"]
var room:SubViewport
var cam=Camera3D.new()

func _initialize(): go.call_deferred()

func light(turn:Vector3,colour:Color,power:float,shadow:=false):
	var l=DirectionalLight3D.new()
	l.rotation_degrees=turn
	l.light_color=colour
	l.light_energy=power
	l.shadow_enabled=shadow
	l.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	l.directional_shadow_max_distance=40.
	room.add_child(l)

func studio():
	room=SubViewport.new()
	room.size=TILE*FINE
	room.own_world_3d=true
	room.transparent_bg=true
	room.msaa_3d=Viewport.MSAA_8X
	room.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(room)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees=Vector3(-24,0,0)
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color(0,0,0,0)
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("a9bccb")
	e.ambient_light_energy=.42
	cam.environment=e
	room.add_child(cam)
	# key from the upper left, a cold edge from behind on the right
	light(Vector3(-46,-42,0),Color("fff1dc"),1.45,true)
	light(Vector3(-18,150,0),Color("a8d4ff"),1.1)

func boxes(n:Node,out:Array):
	if n is Node3D and not n.visible: return
	if n is MeshInstance3D and n.mesh: out.append([n.global_transform,n.get_aabb()])
	for c in n.get_children(): boxes(c,out)

# The camera takes the whole thing in with a small margin, whatever its size.
func fit(n:Node3D,margin:=1.06):
	var list=[]
	boxes(n,list)
	var back=cam.global_basis.inverse()
	var low=Vector3.INF
	var high=-Vector3.INF
	for q in list:
		for i in 8:
			var p=back*(q[0]*q[1].get_endpoint(i))
			low=low.min(p)
			high=high.max(p)
	var size=high-low
	cam.size=maxf(size.y,size.x*TILE.y/TILE.x)*margin
	var mid=(low+high)*.5
	cam.position=cam.basis*Vector3(mid.x,mid.y,high.z+10.)
	cam.near=.1
	cam.far=size.z+24.

# The picture comes mixed with the black behind it: the edge gets its own colour back, or it would have a dark rim.
func unmix(im:Image):
	for y in im.get_height():
		for x in im.get_width():
			var c=im.get_pixel(x,y)
			if c.a>.004 and c.a<.996: im.set_pixel(x,y,Color(minf(1.,c.r/c.a),minf(1.,c.g/c.a),minf(1.,c.b/c.a),c.a))
	im.fix_alpha_edges()

func things()->Array:
	var out=[]
	for h in Tank.HULLS: out.append("hull_"+h)
	for g in Tank.TURRETS: out.append("gun_"+g)
	return out+["hq","hq2","hq3","factory","separator","powerplant","builder","harvester","laboratory","turret","turret2","radar","drone","outpost","workshop","market","reactor","shield"]

func make(name:String,side:int)->Node3D:
	if name=="deposit":
		var d=preload("res://deposit.gd").new()
		d.of_class("medium")
		return d
	if name.begins_with("hull_") or name.begins_with("gun_"):
		var hull=name.begins_with("hull_")
		var t=Tank.new()
		t.setup(name.trim_prefix("hull_") if hull else "hunter","smoky" if hull else name.trim_prefix("gun_"),SIDES[side],0,0)
		if hull: t.turret.hide()
		else: for c in t.visual.get_children(): if c!=t.turret: c.hide()
		return t
	if name=="drone": return preload("res://rts/drone.gd").new().build(mini(side,3))
	if name in ["hq2","hq3"]:          # what the headquarters is on T2 and on T3
		var h=load("res://hq.tscn").instantiate()
		h.ready.connect(h.set_tier.bind(int(name.right(1))))
		return h
	if name=="turret2":      # what the turret grows into
		var t=load("res://turret.tscn").instantiate()
		t.ready.connect(t.set_level.bind(2))
		return t
	if name in ["builder","harvester"]:      # the machine of the match, ours
		var own=load("res://"+name+"_own.gd")
		if own.usable(): return own.new()
	return load("res://"+name+".tscn").instantiate()

func go():
	studio()
	var list=things()
	var only=Array(",".join(OS.get_cmdline_user_args()).split(",")).filter(func(a): return a in list)
	var total=list.size()*4+1
	var sheet=Image.create(TILE.x*ACROSS,TILE.y*ceili(float(total)/ACROSS),false,Image.FORMAT_RGBA8)
	var where={}
	var n=0
	if only:
		sheet=Image.load_from_file(ProjectSettings.globalize_path(ART+"atlas.png"))
		sheet.convert(Image.FORMAT_RGBA8)
		where=JSON.parse_string(FileAccess.get_file_as_string(ART+"atlas.json")).at
		for q in where.values(): n=maxi(n,int(q[1])/TILE.y*ACROSS+int(q[0])/TILE.x+1)
	for side in (4 if only else 5):
		for name in (only if only else list if side<4 else ["deposit"]):
			var node=make(name,side)
			room.add_child(node)
			node.process_mode=Node.PROCESS_MODE_DISABLED
			if node.has_method("set_color"): node.set_color(side)
			if node.has_method("set_working"):
				node.set_working(true)
				node.advance(1.5)
				if name=="reactor":
					node.ignite()
					for i in 90: node.advance(.05)
				if name=="shield": for i in 60: node.advance(.05)
				if name=="outpost":
					node.fill(70.,100.)
					for i in 60: node.advance(.05)
			node.rotation_degrees.y={"builder":-128.,"harvester":-128.,"hq":38.,"hq2":-24.,"hq3":-24.,"factory":-34.,"separator":-34.,"powerplant":-34.,"laboratory":-24.,"turret":-24.,"turret2":-24.,"radar":-24.,"drone":-24.,"outpost":-34.,"workshop":-34.,"market":-24.,"reactor":-35.,"shield":-24.}.get(name,-128.)
			if name in ["hq2","hq3"] and node.young(): node.rotation_degrees.y=38.      # the newer one has its gate in front, as that of T1
			for i in 2: await process_frame
			fit(node)
			room.render_target_update_mode=SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var im=room.get_texture().get_image()
			im.convert(Image.FORMAT_RGBA8)
			im.resize(TILE.x,TILE.y,Image.INTERPOLATE_BILINEAR if FINE==2 else Image.INTERPOLATE_TRILINEAR)
			unmix(im)
			var key:String=name+("_"+SIDES[side] if side<4 else "")
			if node is Tank and (node.hull_file if name.begins_with("hull_") else node.turret_file).begins_with("own_"): key="own_"+key
			# a picture drawn anew goes back into its own tile, a new one into the next free tile
			var slot=n
			if only and where.has(key): slot=int(where[key][1])/TILE.y*ACROSS+int(where[key][0])/TILE.x
			else: n+=1
			var at=Vector2i(slot%ACROSS,slot/ACROSS)*TILE
			if at.y+TILE.y>sheet.get_height(): sheet.crop(sheet.get_width(),at.y+TILE.y)
			sheet.fill_rect(Rect2i(at,TILE),Color(0,0,0,0))
			sheet.blit_rect(im,Rect2i(Vector2i.ZERO,TILE),at)
			var tight=im.get_used_rect().grow(1).intersection(Rect2i(Vector2i.ZERO,TILE))
			where[key]=[at.x+tight.position.x,at.y+tight.position.y,tight.size.x,tight.size.y]
			node.queue_free()
			await process_frame
	sheet.save_png(ProjectSettings.globalize_path(ART+"atlas.png"))
	var f=FileAccess.open(ART+"atlas.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"tile":[TILE.x,TILE.y],"at":where}," "))
	f.close()
	print("END pictures ",n)
	quit()
