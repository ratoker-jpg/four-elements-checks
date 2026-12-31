extends "res://harvester.gd"
# Our own harvester (brief 262, into the match by 285): a machine of nodes, a mesh for every part that moves. A pose is three angles: the arms, the
# bucket (its own, not by the arms) and the hopper; the cylinders follow them. In a match the rig reads the work of its harvester itself (follow()):
# the arms and the bucket go by the scoop under way, the hopper by the unloading, so a stop, another deposit or a death are seen at once.
# With no harvester behind it (the old modes) mine() and unload() run by their own clock.
# Nose to -Z, right +X, metres, the middle of the machine on the ground at the origin.
const Machine=preload("res://machine_own.gd")
const ID := "own_sborshik_m0"
static var folder := "res://assets/models/machines/"          # the checks point it at nothing, as on a copy without the model
# What the machine covers on the screen, metres. The sizes of the rules stay those of the old one (vfx/worker.gd).
const HALF_WIDE := 1.01
const HALF_LONG := 2.10              # the teeth reach 2.49 m ahead of the middle, the stern 1.61 behind
const BELT_ARM := .8275              # middle of a track from the axis of the machine, its width, half of its length
const BELT_WIDE := .255
const BELT_LONG := 1.35
const LAMPS := [Vector3(-.29,1.29,-1.11),Vector3(.29,1.29,-1.11)]          # the two lamps of the cab, left and right
const SAG := .022                    # metres a full hopper presses the machine down: the shelf lies 2.6 cm over the links
const CURL := 60.                    # degrees the bucket turns as it takes the ore
const LIFTED := 76.                  # the bucket at the end of the lift, degrees from digging (the path of the drawing, blender/own/sborshik_m0/mech.py)
const HOPPER := 36                   # crystals of a full hopper
const SCOOP := 14                    # crystals of a full bucket
const GRAINS := 14                   # crystals in flight
const THROW := 1.6                   # m/s the crystals leave the rear lip with
# At the ore the picture alone goes ahead, so that the teeth bite into the edge of the deposit; the place of the rules stays.
const TEETH := 2.49                    # the tip of the teeth in the digging pose, ahead of the middle
const BITE := .25                      # how deep they go past the nearest stone or crystal
const LUNGE_MOST := 1.5
const REST := Vector3.ZERO           # a pose: arms, bucket, hopper, degrees from the road

static var radii := {}               # name of a wheel -> metres
var bed := []                        # what this dump pours onto (outpost.gd, tray()); empty: onto the ground
static var marks := {}               # pose of the model -> Vector3(arms, bucket, hopper)
var about: Dictionary
var road := {}                       # node -> transform as imported
var anchors := {}                    # name -> [node, place in the road pose]
var rolled := Vector2(INF,INF)
var sag := SAG
var shift := 0.                        # metres the picture stands ahead of its place now
var lunge := 0.                        # how far this scoop takes it
var shift_from := 0.
var shift_back := 0.
var shift_time := 0.
var wheels_at := 0.                    # the shift the wheels and belts were last put to
var posed_shift := 0.
var laid := Vector4(-1,0,0,0)      # what the crystals show now
var side := 0
var source: WeakRef                  # the harvester of the match this rig shows
var game                             # its match
var arm := Vector2.ZERO              # arms and bucket as they stand now
var tip := 0.                        # the hopper as it stands now
var mode := ""                       # "" | "dig" | "dump": the work shown
var seen := 0.                       # how far that work is shown, 0..1
var started := Vector2.ZERO          # where the arms were as this scoop began
var back_from := Vector2.ZERO        # the way of the arms back to the road
var back := 0.
var back_time := 0.
var tip_from := 0.                   # the way of the hopper back
var tip_back := 0.
var tip_time := 0.
var posed := Vector4(INF,0,0,0)
var held := 0.                       # percent of a full hopper shown in it
var scooped := 0.                    # share of a full bucket shown in it
var fading := 0.
var dead := false
var bucket := []                     # crystals of the bucket
var grains := []
var sizes := []                      # scale of each crystal of the hopper
var scoop_places := []                # places of the crystals of the bucket; of the hopper they are `rests`

static func usable()->bool: return Machine.usable(folder,ID)

static func info()->Dictionary: return Machine.info(folder,ID)

static func coat(of:int)->ShaderMaterial: return Machine.coat(info(),ID,of)

# The links of this belt show a broad flank: at the tone of the Raider they were a brown plank with a bright edge (brief 262).
static func belt()->ShaderMaterial: return Machine.belt(info(),ID,.8,.34,float(Tank.TREAD_GAP.reyder))

static func pitch()->float: return Machine.pitch(info())

# ---------- the poses ----------
static func angles()->Dictionary:
	if marks.is_empty():
		for pose in ["dig","carry","pour","dump"]:
			var q:Dictionary=info().poses[pose]
			marks[pose]=Vector3(turn_of(q.ArmR),turn_of(q.Bucket),turn_of(q.Hopper))
	return marks
static func turn_of(q:Dictionary)->float: return rad_to_deg(atan2(float(q.turn[2][1]),float(q.turn[1][1])))

# Arms and bucket at u of a scoop: back from the pour (or from where they were), the bucket takes, the lift over the cab, the pour.
# It ends as the ore is counted to the load: what is poured by then is in the hopper.
static func dig_arm(u:float,from:Vector2)->Vector2:
	var a:=angles()
	var dig:=Vector2(a.dig.x,a.dig.y)
	var curl:=dig+Vector2(0,CURL)
	var top:=Vector2(a.pour.x,dig.y+LIFTED)
	if u<.24: return from.lerp(dig,smoothstep(0.,.24,u))
	if u<.40: return dig.lerp(curl,smoothstep(.24,.40,u))
	if u<.74:
		var s:=smoothstep(.40,.74,u)
		var half:float=(a.carry.x-curl.x)/(top.x-curl.x)          # here the arms stand as in the pose "carry"
		return Vector2(lerpf(curl.x,top.x,s),lerpf(curl.y,a.carry.y,s/half) if s<half else lerpf(a.carry.y,top.y,(s-half)/(1.-half)))
	return top.lerp(Vector2(a.pour.x,a.pour.y),smoothstep(.74,.99,u))

static func filled(u:float)->float: return smoothstep(.27,.40,u)
static func poured(u:float)->float: return smoothstep(.76,.97,u)
static func dump_tip(u:float)->float: return angles().dump.z*(smoothstep(0.,.40,u)-smoothstep(.66,1.,u))
static func emptied(u:float)->float: return smoothstep(.24,.64,u)

# ---------- the machine ----------
func _ready():
	about=info()
	var model=load(folder+ID+".glb").instantiate()
	model.name="Model"
	add_child(model)
	for m in model.find_children("*","MeshInstance3D",true,false):
		var n:=str(m.name)
		parts[n]=m
		road[n]=m.transform
		if n.begins_with("Track"): m.set_surface_override_material(0,belt())
		elif n.begins_with("Wheel"): radii[n]=Machine.radius(m)
		# wheels and cylinders lie under and beside the body: their own shadows are not seen, and each costs a draw
		if n.begins_with("Wheel") or "Rod" in n or "Sleeve" in n: m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for key in about.anchor:
		var q:Array=about.anchor[key]
		var a:=Node3D.new()
		a.name=key
		add_child(a)
		parts[key]=a
		anchors[key]=[q[0],Vector3(q[1][0],q[1][1],q[1][2])]
	load_ore()
	set_color(1)
	set_pose(REST)
	lay()

func set_color(i):
	side=i
	var paint_:=coat(i)
	for n in road:
		if not n.begins_with("Track"): parts[n].set_surface_override_material(0,paint_)
	lamps.albedo_color=COLORS[i]
	lamps.emission_enabled=true
	lamps.emission=COLORS[i]

# The belts and wheels go by the road of the machine and by the way the picture has gone ahead of it.
func roll(dt):
	var way:=Vector2(shift,shift)
	travel+=way
	Machine.roll(self,dt,pitch())
	travel-=way

# The points of a mesh of a deposit, each once: taking them out of the mesh for every scoop of every harvester is waste.
static var points := {}               # instance id of a mesh -> its points
static func points_of(mesh:Mesh)->Array:
	var id:=mesh.get_instance_id()
	if not points.has(id):
		var once:={}
		for v in mesh.get_faces(): once[v]=true
		points[id]=once.keys()
	return points[id]

# Metres from the middle of the machine to the nearest point of a deposit in the way of the bucket; INF when there is none.
func gap_to_ore(ore:Node3D)->float:
	var into:=global_transform.affine_inverse()
	var near:=INF
	for m in ore.find_children("*","MeshInstance3D",true,false):
		if not m.visible or m.mesh==null: continue
		var t:Transform3D=into*m.global_transform
		for v in points_of(m.mesh):
			var p:Vector3=t*v
			if absf(p.x)<.85 and p.y>.1 and p.y<1.2 and p.z<0.: near=minf(near,-p.z)
	return near

# How far to go ahead for this scoop: nothing when the deposit is not in front or another machine stands there.
func lunge_for(u,dep)->float:
	if not dep.has("node") or not is_instance_valid(dep.node): return 0.
	var near:=gap_to_ore(dep.node)
	if near==INF: return 0.
	var far:=clampf(near-TEETH+BITE,0.,LUNGE_MOST)
	if far<=0.: return 0.
	for o in game.units.values():
		if o==u or not o.alive or o.get("m")==null: continue
		var rel:Vector2=o.m.p-u.m.p
		var ahead:float=rel.dot(u.m.dir)
		if ahead>0. and ahead<HALF_LONG+far+o.m.keep and absf(rel.cross(u.m.dir))<HALF_WIDE+o.m.keep*.6: return 0.
	return far

# Crystals as the old harvester carries them: in the hopper, in the bucket, in flight.
func load_ore():
	# floor of the hopper rises to the stern (blender/own/sborshik_m0/boxes.py, hopper()); crystals lie on it in three layers
	var bed:Vector3=anchors.CargoAnchor[1]
	var layers:=[[[.55,.73,.91,1.09],[-.45,-.15,.15,.45]],[[.57,.75,.93],[-.45,-.15,.15,.45]],[[.59,.77],[-.33,-.11,.11,.33]]]
	for level in layers.size():
		for z in layers[level][0]:
			for x in layers[level][1]:
				var i:int=cargo.size()
				var at:=Vector3(x+.019*sin(i),1.69-(1.565-z)*.601+.07+.12*level+.022*cos(i*4),z+.022*sin(i*7))-bed
				var g:=crystal(parts.CargoAnchor,i,Vector3(.122,.124+.018*sin(i),.117))
				cargo.append(g)
				sizes.append(g.scale)
				rests.append(at-g.basis.y)
	# rows on the floor of the bucket, from its axis: (height, way to the nose)
	var eye:Vector3=anchors.BucketAnchor[1]-road.Bucket.origin
	for row in [[-.39,-.31,5],[-.28,-.19,5],[-.17,-.17,4]]:
		for k in row[2]:
			var i:=bucket.size()
			var at:=Vector3((k-(row[2]-1)*.5)*.31+.02*sin(i*3),row[0]+.02*cos(i*5),row[1])-eye
			var g:=crystal(parts.BucketAnchor,i+HOPPER,Vector3(.11,.11,.11))
			bucket.append(g)
			scoop_places.append(at-g.basis.y)
	for i in GRAINS:
		var g:=crystal(self,i+HOPPER+SCOOP,Vector3.ONE*(.1 if i<8 else .03))
		g.hide()
		grains.append(g)

func crystal(parent:Node3D,i:int,size:Vector3)->MeshInstance3D:
	var g:MeshInstance3D=Deposit.crystal(parent,i)
	g.rotation=Vector3(.96*sin(7*i),2.4*i,.91*cos(i*4))
	g.scale=size
	g.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

func put(n:String,turn:Basis,at:Vector3):
	parts[n].transform=Transform3D(turn*road[n].basis,at)
	parts[n].set_instance_shader_parameter("rise",at.y)

# A cylinder of one side between its foot on the body and the eye it pushes: the sleeve and the rod turn with that line, the rod rides.
func ram(kind:String,s:String,eye:Vector3,drop:Vector3):
	var foot:Vector3=road[kind+"Sleeve"+s].origin
	var was:Vector3=road[kind+"Rod"+s].origin-foot
	var now:Vector3=eye-foot
	var turn:=Basis(Vector3.RIGHT,atan2(now.z,now.y)-atan2(was.z,was.y))
	put(kind+"Sleeve"+s,turn,foot-drop)
	put(kind+"Rod"+s,turn,eye-drop)

# q: arms, bucket, hopper in degrees from the road; kick: metres the sprung machine is down. The wheels and the tracks stay.
func set_pose(q:Vector3,kick:=0.):
	var key:=Vector4(q.x,q.y,q.z,kick)
	if key==posed and shift==posed_shift: return
	posed=key
	posed_shift=shift
	var arms:=Basis(Vector3.RIGHT,deg_to_rad(q.x))
	var drum:=Basis(Vector3.RIGHT,deg_to_rad(q.y))
	var bed:=Basis(Vector3.RIGHT,deg_to_rad(q.z))
	var drop:=Vector3(0,kick,shift)
	var pin:Vector3=road.ArmR.origin
	var hinge:Vector3=road.Hopper.origin
	var axis:Vector3=pin+arms*(road.Bucket.origin-pin)
	put("Hull",Basis.IDENTITY,road.Hull.origin-drop)
	put("Cab",Basis.IDENTITY,road.Cab.origin-drop)
	put("Bucket",drum,axis-drop)
	put("Hopper",bed,hinge-drop)
	for s in ["R","L"]:
		put("Arm"+s,arms,road["Arm"+s].origin-drop)
		for q_ in [["Lift",pin,arms],["Tip",hinge,bed]]:
			var eye:Vector3=road[q_[0]+"Rod"+s].origin
			var round_:=Vector3(eye.x,q_[1].y,q_[1].z)
			ram(q_[0],s,round_+q_[2]*(eye-round_),drop)
	var bodies:={"Bucket":[drum,axis],"Hopper":[bed,hinge]}
	for key_ in anchors:
		var node:String=anchors[key_][0]
		var by:Array=bodies[node]
		parts[key_].transform=Transform3D(by[0],by[1]+by[0]*(anchors[key_][1]-road[node].origin)-drop)

# ---------- the work ----------
func follow(u,match_):
	source=weakref(u)
	game=match_

# The dock says how to pour before the hopper rises: [throw, z and height of the near end of a slope behind, of the far end].
# With a sixth number the crystals do not go out on the slope: they ride down it and are gone that far behind the middle.
func aim(at:Array): bed=at

# Height under a crystal in flight that far behind the middle: the ground, or the slope of the tray once it is over it.
func under(z:float)->float:
	if bed.is_empty() or z<bed[1]: return .12
	return lerpf(bed[2],bed[4],clampf((z-bed[1])/(bed[3]-bed[1]),0.,1.))

func unit():
	return source.get_ref() if source else null

func set_load(percent):
	load_level=clampi(roundi(percent),0,100)
	# a harvester of a match is shown by its own steps; a rig of no harvester, or of a dead one, at once
	if cargo and (unit()==null or dead):
		held=load_level
		lay()

# The work under way: [mode, how far 0..1, parts of it a second, load of the hopper at its end in percent, share of a full bucket it brings].
func work_now()->Array:
	var u=unit()
	if u==null:
		if action!="" and elapsed>=CLIPS[action]:
			var last:String=action
			action=""
			set_load(initial+33.5 if last=="mine" else 0)
		if action=="mine": return ["dig",elapsed/CLIPS.mine,1./CLIPS.mine,minf(100.,initial+33.5),minf(1.,(100-initial)/33.)]
		if action=="unload": return ["dump",elapsed/CLIPS.unload,1./CLIPS.unload,0.,0.]
		return ["",0.,0.,0.,0.]
	var j=u.job
	var state:String=j.get("state","")
	var cfg=game.econ
	var mult:float=game.objects.mult(u.team,"mining")
	if state=="dig" and j.dep!=null:
		var harvest=game.works.harvest
		var room:float=harvest.capacity(u)
		if j.dep.endless and not j.rich: room*=float(cfg.endless_factor)          # the first scoop of it doubles the hopper
		var scoop:float=room/float(cfg.scoops)
		var got:=minf(scoop,room-j.load)
		if not j.dep.endless: got=minf(got,j.dep.left)
		return ["dig",j.t/float(cfg.scoop_time),mult/float(cfg.scoop_time),(j.load+got)/room*100.,clampf(got/scoop,0.,1.)]
	if state=="dump": return ["dump",j.t/float(cfg.dump_time),mult/float(cfg.dump_time),0.,0.]
	return ["",0.,0.,0.,0.]

func _process(dt):
	elapsed+=dt
	roll(dt)
	if dead: return
	var q:=work_now()
	var now:String=q[0]
	var u:=0.
	if now!="":
		# the match counts in steps: between two of them the machine goes on by itself, at most two steps ahead
		var real:=clampf(q[1],0.,1.)
		u=real
		if now==mode and source!=null:
			var ahead:=fposmod(seen+dt*q[2]-real+.5,1.)-.5
			u=minf(1.,real+clampf(ahead,0.,2.*game.tick*q[2]))
	var fresh:=now!=mode or u<seen-.5
	# the arms: by the scoop; after it (or a stop in the middle) softly back to the road
	if now=="dig":
		if fresh: started=arm
		arm=dig_arm(u,started)
		back_time=0.
	elif mode=="dig":
		back_from=arm
		back=0.
		back_time=clampf(maxf(absf(arm.x),absf(arm.y))/120.,.35,1.3)
	if now!="dig" and back<back_time:
		back+=dt
		arm=back_from*(1.-smoothstep(0.,back_time,back))
	# the way into the ore: there while the bucket takes, back as it goes up; a stop or a death leaves no jump
	if now=="dig" and unit()!=null:
		if fresh: lunge=lunge_for(unit(),unit().job.dep)
		shift=move_toward(shift,lunge*(smoothstep(0.,.25,u)-smoothstep(.45,.75,u)),dt*4.)
		shift_time=0.
	elif mode=="dig":
		shift_from=shift
		shift_back=0.
		shift_time=clampf(shift/2.,.35,1.2)
	if now!="dig" and shift_back<shift_time:
		shift_back+=dt
		shift=shift_from*(1.-smoothstep(0.,shift_time,shift_back))
	# the hopper: the same
	if mode=="dump" and now!="dump":
		tip_from=tip
		tip_back=0.
		tip_time=clampf(tip/60.,.3,1.2)
	var coming:=0.
	if tip_back<tip_time:
		tip_back+=dt
		coming=tip_from*(1.-smoothstep(0.,tip_time,tip_back))
	tip=maxf(dump_tip(u) if now=="dump" else 0.,coming)
	mode=now
	seen=u
	# the blows of the work shake the machine a little
	var kick:=0.
	if now=="dig": kick=.012*exp(-pow((u-.25)/.035,2.))+.010*exp(-pow((u-.78)/.04,2.))
	elif now=="dump": kick=.014*exp(-pow((u-.40)/.03,2.))
	set_pose(Vector3(arm.x,arm.y,tip),kick)
	if shift!=wheels_at:
		for n in road:
			if n.begins_with("Wheel") or n.begins_with("Track"): parts[n].position.z-=shift-wheels_at
		wheels_at=shift
		roll(0.)
	# the ore: what the hopper shows goes to what the match counts, never in a jump
	var want:=float(load_level)
	var full:=0.
	if now=="dig":
		want=lerpf(load_level,q[3],poured(u))
		full=filled(u)*(1.-poured(u))*q[4]
	elif now=="dump": want=load_level*(1.-emptied(u))
	held=move_toward(held,want,dt*200.)
	scooped=move_toward(scooped,full,dt*5.)
	lay()
	fly(dt,now,u,q)
	# the cab trembles on the running engine while the machine stands
	if arm==Vector2.ZERO and tip==0.:
		parts.Cab.position.y=road.Cab.origin.y-kick+(.002*sin(elapsed*TAU*4.) if now=="" and speed==Vector2.ZERO else 0.)

# The crystals of the hopper and of the bucket by how full they are; the last one grows, so none pops up.
func lay():
	# the heap is laid anew only when something of it changed: eight standing machines do not pay for 400 crystals a frame
	var key:=Vector4(held,scooped,tip,poured(seen) if mode=="dig" else 0.)
	if key==laid: return
	laid=key
	# tipped, the heap slides down the floor to the rear lip
	var slide:=Vector3(0,.515,.857)*.16*clampf(tip/68.,0.,1.)
	for i in cargo.size():
		var k:=clampf(held*HOPPER/100.-i,0.,1.)
		cargo[i].visible=k>.02
		if k<=.02: continue
		cargo[i].position=rests[i]+slide
		cargo[i].scale=sizes[i]*(.45+.55*k)
	# as the bucket turns over, what is left in it slides to its mouth
	var out:=poured(seen) if mode=="dig" else 0.
	for i in bucket.size():
		var k:=clampf(scooped*SCOOP-i,0.,1.)
		bucket[i].visible=k>.02 and not dead
		if k<=.02: continue
		bucket[i].position=scoop_places[i]+Vector3(0,-.02,-.12)*out
		bucket[i].scale=Vector3.ONE*.11*(.45+.55*k)

# Crystals in flight, a function of the work: chips as the bucket takes, the pour into the hopper, the unloading over the rear lip.
func fly(dt:float,now:String,u:float,q:Array):
	if now=="":
		if fading<=0.: return
		# cut short: what was in the air falls and is gone
		fading=move_toward(fading,0.,dt/.25)
		for g in grains:
			if not g.visible: continue
			g.position.y=maxf(.05,g.position.y-dt*3.)
			g.scale*=maxf(.2,1.-dt*6.)
			if fading<=0.: g.hide()
		return
	fading=1.
	var eye:Vector3=anchors.BucketAnchor[1]-road.Bucket.origin
	for i in grains.size():
		var g:MeshInstance3D=grains[i]
		var x:=((i*5)%7-3)*.17
		var size:=Vector3.ONE*(.1 if i<8 else .03)          # poured: about as big as they lie in the bucket
		g.visible=false
		if now=="dig" and q[4]>0.:
			if i<8:
				var k:=(u-(.76+i*.016))/.10
				if k<0. or k>=1.: continue
				var from:Vector3=parts.BucketAnchor.transform*(Vector3(x,-.30,-.32)-eye)
				var to:Vector3=parts.CargoAnchor.transform*Vector3(x*.8,.26+held*.002,.02+.2*sin(i*2.1))
				g.position=Vector3(lerpf(from.x,to.x,k),lerpf(from.y,to.y,k*k),lerpf(from.z,to.z,k))
			else:
				var k:=(u-(.25+(i-8)*.022))/.12
				if k<0. or k>=1.: continue
				var lip:Vector3=parts.BucketAnchor.transform*(Vector3(x*1.4,-.58,-.55)-eye)
				g.position=Vector3(lip.x+sin(i*4.)*.3*k,maxf(.04,lip.y+1.6*k*(.55-k)),lip.z-.35*k)
			g.visible=true
		elif now=="dump" and load_level>0:
			var at:=.24+i*.027
			var t:float=(u-at)/q[2]
			if t<0. or t>(.9 if bed.size()>5 else .6): continue
			# from the lip where it stood as the crystal left it
			var hinge:Vector3=road.Hopper.origin
			var lip:Vector3=hinge+Basis(Vector3.RIGHT,deg_to_rad(dump_tip(at)))*(anchors.DumpAnchor[1]-hinge)
			size=Vector3.ONE*.12          # as big as it lay in the hopper
			g.position=lip+Vector3(x,-4.9*t*t,(THROW if bed.is_empty() else bed[0])*t)
			g.visible=g.position.y>under(g.position.z)
			if bed.size()>5 and g.position.z>=bed[1]:
				g.position.y=maxf(g.position.y,under(g.position.z)+.04)
				g.visible=g.position.z<bed[5]
		if g.visible: g.scale=size

# Killed: the machine stands as it was caught, nothing stays in the air.
func die():
	dead=true
	action=""
	held=load_level          # ore of a scoop not yet counted goes with it
	scooped=0.
	lay()
	for g in grains+bucket: g.hide()
