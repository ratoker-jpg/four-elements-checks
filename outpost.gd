extends "res://rts/tiered.gd"
# Outpost. A harvester backs up as it does at the separator (assets/outpost.json, "dock") and tips its load into the hopper;
# the belt takes the ore up lump by lump, the crusher eats it, what is crushed falls down the chute into the open bunker.
# No ore - the belt stands.
# The painted house of T2 and T3 (young(), docs/passports/форпост_зелёный.md): up the tray belt, a hop onto the cross belt, right
# into the mouth of the receiver; the grate turns, a ring of light runs along the hose, the windows of the tanks show the ready
# ore, the flag keeps across the look of the camera. RTS_NEW_OUTPOST=0 keeps the older house.
# The house of T3 (docs/passports/форпост_т3_зелёный.md, "skip" in its .json) has no belts: the ore rides up the rollers of
# the tray, drops into the bucket at the foot of the rails, the bucket goes up, tips over the funnel and the crusher turns.
# The rules count it where the tray ends, as on T2: the bucket only shows it.
# For the rules: receive(raw) after or during the tipping, haul(amount) takes crushed ore out of the
# bunker, the signal crushed(amount) tells what the crusher has done. pile and bin are the amounts, in raw.
signal crushed(amount:float)
const PILE=100.            # raw in the hopper when it looks full
const BIN=120.             # and in the bunker
const KEEP=40.             # what the rules leave in the bunker (works.gd): the windows of the painted house are full at it
const THROW=2.8            # m/s the pour of a harvester needs to come down on the belt of the tray of the painted house
const BITE=5.              # raw in one lump
const GAP=.46              # metres between lumps on the belt
const SPEED=.74            # m/s
const HEAP=20              # lumps of every heap in the one multimesh
const STOCK=44
const BITS=10
const PUFFS=10
static var lump:ArrayMesh
static var ore:ShaderMaterial
static var rubber:ShaderMaterial
var pile=0.
var bin=0.
var shown=Vector2.ZERO     # both heaps as they are seen, 0..1
var pours=[]               # [seconds to wait, raw, seconds it takes]
var run=0.                 # metres of the belt
var pace=0.                # 0 stands .. 1 full speed
var slots=[]               # what lies on the belt: raw of every lump, the first one has gone the furthest
var ahead=0.               # how far the first slot is
var work=0.                # of the crusher, 0..1
var spin=0.
var beat=0.                # own time: goes on while something still falls
var bits=[]                # when each bit left the chute
var next_bit=0
var tip=9.                 # seconds since a load came down
var all:MultiMesh
var heart:OmniLight3D
var glow:OmniLight3D
var mist=[]
var last=Vector2(-1,-1)
var a:Vector3
var b:Vector3
var long=0.                # metres of the way of a lump
# the painted house: where its moving parts rest, the angle of the grate, the portion on the hose
const YOUNG=["BeltUp","BeltX","RollA","RollB","Grate","Pulse","LevelL","LevelM","Flag","MastLight","DomeLight","TrayLight"]
const NEAR=1.5             # seconds after the last of a load has come down the harvester still counts as standing there
static var tray_skin:ShaderMaterial
static var grey:ArrayMesh
# the bucket of T3: raw in a lump of the tray, metres between them, their speed; raw that fills the bucket; seconds of
# the way up, at the funnel, down, and without a lump before it leaves half full. A full delivery (80, 96) is tipped about
# 9 s after the harvester began to pour: before the next one can stand there.
const T3={"bite":10.,"gap":.32,"speed":1.3,"full":100.,"up":1.8,"hold":.4,"down":1.5,"wait":.4}
var rigged=""              # the model the moving parts and the lumps are set up for
var lift="fill"            # of the bucket: fill, brake (the rollers stop), up, hold, down
var lt=0.                  # seconds of that
var d=0.                   # metres of rope
var go=0.                  # 0 without energy .. 1, soft
var idle=0.                # seconds since a lump fell into the bucket
var inside=0.              # raw in the bucket
var taken=0.               # raw it left with
var cargo=0                # lumps to be seen in it
var left=[]                # when each of them flew out, -9: it lies there
var stored=0.              # raw the windows show: what the bucket still holds is not in them yet
var crushing=0.            # seconds the crusher still turns
var cpace=0.
var cturn=0.               # degrees
var rest={}
var crown=0.               # metres the marks of the match have to stay above, 0: the height of the rules will do
var grate=0.               # degrees
var portion=0.             # 0 none .. 1 it has come to the box
var stay=0.                # seconds the harvester is still at the tray
var near_=0.               # 0 .. 1, soft

static func v(q)->Vector3: return Vector3(q[0],q[1],q[2])

# T3: the ore goes up in a bucket.
func bucket()->bool: return plan.has("skip")
func gap()->float: return T3.gap if bucket() else GAP
func bite()->float: return T3.bite if bucket() else BITE
func ore_mesh()->ArrayMesh:
	if not bucket(): return lump
	if grey==null:
		var c=func(q): return Color(q[0],q[1],q[2])
		var dark:Color=c.call(plan.ore.dark)
		var light:Color=c.call(plan.ore.light)
		grey=make_lump(dark,light,dark.darkened(.4),dark)
	return grey
var lumps:MultiMeshInstance3D

# Three short crystals grown together.
static func make_lump(top0:=Color("3f9fe6"),top1:=Color("b4ecff"),low0:=Color("1a62b4"),low1:=Color("4bb0ee"))->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var tilt=Basis(Vector3.UP,k*2.1)*Basis(Vector3.RIGHT,[.35,1.05,1.2][k])
		var at=tilt*Vector3(0,.04,0)
		var r:float=[.17,.13,.12][k]
		var h:float=[.34,.30,.26][k]
		var ring=[]
		for i in 5: ring.append(at+tilt*Vector3(cos(i*TAU/5.)*r,h*.45,sin(i*TAU/5.)*r))
		var top=at+tilt*Vector3(.03,h,0)
		var low=at-tilt*Vector3(0,h*.25,0)
		for i in 5:
			var p=ring[i]
			var q=ring[(i+1)%5]
			var tone=[.25,.85,.45,1.,.1][(i+k)%5]
			for tri in [[p,q,top,top0.lerp(top1,tone)],[q,p,low,low0.lerp(low1,tone)]]:
				var n=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
				for w in 3:
					st.set_normal(n)
					st.set_color(tri[3])
					st.add_vertex(tri[w])
	return st.commit()

func setup_effects():
	working=true
	if young():
		setup_young()
		return
	a=v(plan.belt.from)
	b=v(plan.belt.to)
	var point=Marker3D.new()
	point.name="UnloadPoint"
	point.position=v(plan.dock.point)
	point.rotation.y=PI
	add_child(point)
	if lump==null:
		lump=make_lump()
		ore=ShaderMaterial.new()
		ore.shader=preload("res://ore.gdshader")
		rubber=ShaderMaterial.new()
		rubber.shader=preload("res://conveyor.gdshader")
	moving.Belt.material_override=rubber
	for name in ["Belt","RollA","RollB","Shaker"]: moving[name].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moving.RollB.mesh=moving.RollA.mesh
	long=a.distance_to(b)
	make_ore()
	heart=beam(v(plan.jaws)+Vector3(.2,.75,.45),3.0)
	heart.light_color=Color(.16,.66,1.)
	glow=beam(Vector3((plan.bunker.min[0]+plan.bunker.max[0])*.5,1.5,(plan.bunker.min[2]+plan.bunker.max[2])*.5),2.8)
	glow.light_color=Color(.16,.60,1.)
	make_mist()

# The lumps of the belt, the heaps and what flies, in one multimesh.
func make_ore():
	slots=[]
	bits=[]
	for i in ceili(long/gap()): slots.append(0.)
	ahead=long-.01      # the first lump goes on the belt at once
	for i in BITS: bits.append(-9.)
	last=Vector2(-1,-1)
	all=MultiMesh.new()
	all.transform_format=MultiMesh.TRANSFORM_3D
	all.mesh=ore_mesh()
	all.instance_count=slots.size()+HEAP+STOCK+BITS
	var n=MultiMeshInstance3D.new()
	n.multimesh=all
	n.material_override=ore
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,7 if bucket() else 4,8))
	if lumps: lumps.queue_free()
	lumps=n
	add_child(n)

func make_mist():
	var quad=QuadMesh.new()
	quad.material=ShaderMaterial.new()
	quad.material.shader=preload("res://steam.gdshader")
	quad.material.set_shader_parameter("grain",grain())
	for i in PUFFS:
		var p=MeshInstance3D.new()
		p.mesh=quad
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.set_instance_shader_parameter("seed",i*3.7+1.3)
		add_child(p)
		mist.append(p)

static var noise:ImageTexture
static func grain()->ImageTexture:
	if noise==null:
		var field=FastNoiseLite.new()
		field.seed=5
		field.frequency=.018
		var img=field.get_seamless_image(128,128)
		img.generate_mipmaps()
		noise=ImageTexture.create_from_image(img)
	return noise

# wait and over fit the tipping of the harvester: call it when the hopper of the machine starts to rise.
func receive(raw:float,wait:=-1.,over:=-1.):
	if wait<0.: wait=float(plan.pour.wait) if young() else .9
	if over<0.: over=float(plan.pour.over) if young() else 1.1
	stay=maxf(stay,wait+over+NEAR)
	pours.append([wait,raw,over])

func haul(amount:float)->float:
	amount=minf(amount,bin)
	bin-=amount
	return amount

# The amounts at once, without the way between them: a saved match, a check.
func fill(raw:float,ready:float):
	pile=raw
	bin=ready
	inside=0.
	stored=ready
	shown=Vector2(share(pile/PILE),share(bin/full()))
# What the bunker shows as full: the heap of the older house, the windows of the painted one.
func full()->float: return KEEP if young() else BIN
# Where the pour of a harvester at the dock lands: [its throw, and in its own frame the near end of the tray belt
# (metres behind its middle, height), the far end (the same)]. Empty: the older house, the harvester pours as it did.
func tray()->Array:
	if not young(): return []
	var s:Array=plan.hopper.slope
	var dock:float=plan.dock.point[2]
	return [THROW,dock-float(s[0][0]),float(s[0][1]),dock-float(s[1][0]),float(s[1][1])]
static func share(q:float)->float: return pow(clampf(q,0.,1.),.75)

func advance(dt:float):
	if young() and rigged!=look: rig()      # another level stands (rts/tiered.gd)
	beat+=dt
	for p in pours.duplicate():
		p[0]-=dt
		if p[0]>0.: continue
		if p[0]>-dt: tip=0.
		var part=minf(p[1],PILE*2.*dt if p[2]<=0. else p[1]*dt/maxf(dt,p[2]))
		pile+=part
		p[1]-=part
		p[2]-=dt
		if p[1]<.001: pours.erase(p)
	tip+=dt
	var full=slots.any(func(q): return q>0.)
	var roll=active and (pile>.01 or full) and (not young() or not bucket() or lift=="fill")
	pace=move_toward(pace,float(roll),dt/.7)
	if pace>0.: carry((T3.speed if young() and bucket() else SPEED)*smoothstep(0.,1.,pace)*dt*tempo)
	# it turns a little longer than it eats
	work=move_toward(work,float(active and full and slots[0]+slots[1]>0. or bits.any(func(t): return beat-t<.7)),dt/.8)
	spin+=dt*tempo*(1.1*smoothstep(0.,1.,pace)+1.7*work)
	if young():
		advance_young(dt)
		if bucket(): advance_bucket(dt)
	if inside<=0.: stored=bin
	else: stored=minf(stored,bin)
	shown=shown.lerp(Vector2(share(pile/PILE),share(stored/full())),1.-exp(-dt*3.))
	super.advance(dt)

func carry(way:float):
	run+=way
	ahead+=way
	while ahead>=long:
		ahead-=gap()
		var got:float=slots.pop_front()
		if got>0.:
			bin+=got
			crushed.emit(got)
			if young() and bucket():
				inside+=got
				idle=0.
			else: for i in 3:
				bits[next_bit]=beat+.45+i*.11
				next_bit=(next_bit+1)%BITS
		var part=minf(bite(),pile)
		pile-=part
		slots.append(part if part>.01 else 0.)

func animate():
	if young():
		animate_young()
		return
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var whole=progress==1.
	moving.Belt.set_instance_shader_parameter("run",run)
	for q in [["RollA",1.],["RollB",-1.]]:
		var n=moving[q[0]]
		n.transform.basis=Basis(Vector3.RIGHT,spin*q[1]+(0. if q[1]>0. else .39))
		n.set_instance_shader_parameter("glow",on*(.16+.62*work))      # the teeth are hot with light while they eat
	var base=plan.parts.filter(func(d): return d.name=="Shaker")[0] if shake_at==null else null
	if base: shake_at=v(base.at)
	moving.Shaker.position=shake_at+Vector3(sin(beat*43.),sin(beat*37.)*.7,cos(beat*51.))*.011*work
	moving.Shaker.set_instance_shader_parameter("glow",.64*on)
	heart.visible=on>0.
	heart.light_energy=on*(1.6+4.*work+.3*sin(beat*2.1)*work)
	glow.visible=whole and shown.y>.02
	glow.light_energy=1.3*shown.y*(.35+.65*on)
	place_lumps(whole)
	dust(whole)
var shake_at=null

func hide_from(i:int,to:int):
	for k in range(i,to): all.set_instance_transform(k,Transform3D(Basis.from_scale(Vector3.ONE*.0001),Vector3(0,.1,0)))

func place_lumps(whole:bool):
	if not whole:
		if last.x>=0. or last==Vector2(-1,-1): hide_from(0,all.instance_count)
		last=Vector2(-2,-2)
		return
	var up=(b-a).normalized()
	var out=Vector3(0,up.z*-1.,up.y).normalized()
	if out.y<0.: out=-out
	var long=a.distance_to(b)
	for i in slots.size():
		var s=ahead-i*GAP
		var on=slots[i]>0. and s>0.
		var k=smoothstep(0.,.25,s)*(1.-smoothstep(long-.10,long,s))*(.75+.25*slots[i]/BITE)
		if not on or k<=0.:
			hide_from(i,i+1)
			continue
		var id=int(roundf((run-s)/GAP))
		var side=.24*sin(id*2.4)
		all.set_instance_transform(i,Transform3D(Basis(Vector3.UP,id*1.9).scaled(Vector3.ONE*1.28*k),a+up*s+out*.05+Vector3(side,0,0)))
	var from=slots.size()
	if shown.distance_to(last)>.0004:
		last=shown
		heap(from,4,5,v(plan.hopper.min),v(plan.hopper.max),shown.x,1.42,.62)
		heap(from+HEAP,4,11,v(plan.bunker.min),v(plan.bunker.max),shown.y,1.25,1.)
	from+=HEAP+STOCK
	# from the chute into the bunker
	var c=v(plan.chute)
	var top=lerpf(plan.bunker.min[1],plan.bunker.max[1],shown.y)
	for i in BITS:
		var t:float=beat-bits[i]
		var fly=Vector3(c.x+.55*t,c.y-.3*t-4.9*t*t,c.z+.16*sin(i*2.4))
		if t<0. or fly.y<top: hide_from(from+i,from+i+1)
		else: all.set_instance_transform(from+i,Transform3D(Basis(Vector3(.5,.7,.5).normalized(),i*1.3+t*7.).scaled(Vector3.ONE*.62),fly))

# A heap that rises: lumps on a grid, each a little out of its place, higher in the middle. narrow: how much of the width is left at the bottom.
func heap(from:int,nx:int,nz:int,low:Vector3,high:Vector3,level_:float,size:float,narrow:float):
	var mid=(low+high)*.5
	var half=(high-low)*.5
	var y=lerpf(low.y-.34,high.y-.22,level_)
	for i in nx*nz:
		var gx=(i%nx+.5)/nx*2.-1.
		var gz=(i/nx+.5)/nz*2.-1.
		var j=Vector2(sin(i*12.9898),sin(i*78.233))
		var w=lerpf(narrow,1.,level_)
		var hill=(1.-gx*gx)*(1.-.6*gz*gz)
		var p=Vector3(mid.x+half.x*w*(gx*.86+.14*j.x),y+(.22*hill+.07*j.y)*smoothstep(0.,.4,level_)-.06,mid.z+half.z*(gz*.92+.05*j.y))
		var k=size*(.84+.22*absf(j.x))*smoothstep(low.y-.34,low.y-.12,p.y)
		all.set_instance_transform(from+i,Transform3D(Basis(Vector3.UP,i*2.4)*Basis(Vector3.RIGHT,.4*j.y)*Basis.from_scale(Vector3.ONE*maxf(.0001,k)),p))

func dust(whole:bool):
	var spots=[v(plan.puffs[0]),v(plan.puffs[1])]
	var pour=smoothstep(0.,.25,tip)*(1.-smoothstep(1.1,2.4,tip))
	for i in PUFFS:
		var n=mist[i]
		var strong=(work if i<6 else pour)
		n.visible=whole and strong>.01
		if not n.visible: continue
		var life=2.3+.3*(i%3)
		var q=fposmod(beat/life+i*.37,1.)
		var at:Vector3=spots[i%2] if i<6 else v(plan.hopper.max)*Vector3(0,1,0)+Vector3(a.x-.6+.4*(i-6),0,2.7)
		n.position=at+Vector3(.35*sin(i*2.1)*q+.25*q,.15+.95*q,.25*cos(i*1.7)*q)
		n.scale=Vector3.ONE*(.55+1.15*sqrt(q))
		n.set_instance_shader_parameter("fade",smoothstep(0.,.2,q)*(1.-smoothstep(.35,1.,q))*strong*(.85 if i<6 else 1.3))
		n.set_instance_shader_parameter("age",q)

func validate_motion():
	assert(pile>=0. and bin>=0.)
	for q in slots: assert(q>=0. and q<=bite())
	if young():
		assert(portion>=0. and portion<=1. and near_>=0. and near_<=1.)
		assert(inside>=0. and d>=0. and (not bucket() or d<=plan.skip.full+.001))
		for n in ["LevelL","LevelM"]: assert(moving[n].scale.y<=1.0001)

# ---------- the painted house ----------
func setup_young():
	# this house is the same on all tiers: the one of the scene is not needed any more; the newer ones stay (T2 and T3)
	if spares.has(id):
		spares[id].node.queue_free()
		spares.erase(id)
	spare={}
	var point=Marker3D.new()
	point.name="UnloadPoint"
	point.position=v(plan.dock.point)
	point.rotation.y=PI
	add_child(point)
	if lump==null: lump=make_lump()
	if ore==null:
		ore=ShaderMaterial.new()
		ore.shader=preload("res://ore.gdshader")
	heart=beam(v(plan.heart.at),plan.heart.range)
	heart.light_color=Color(.16,.66,1.)
	make_mist()
	rig()

# What belongs to the model that stands.
func rig():
	rigged=look
	rest={}
	for a in parts: rest[String(a[0].name)]=a[1]
	if bucket():
		for n in plan.rolls.names: moving[n].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		if tray_skin==null:
			tray_skin=ShaderMaterial.new()
			tray_skin.shader=preload("res://conveyor.gdshader")
			tray_skin.set_shader_parameter("rubber_col",v(plan.belts.rubber))
			tray_skin.set_shader_parameter("cleat_col",v(plan.belts.cleat))
		for n in ["BeltUp","BeltX"]: moving[n].material_override=tray_skin
		for n in ["BeltUp","BeltX","RollA","RollB","Pulse"]: moving[n].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	heart.position=v(plan.heart.at)
	heart.omni_range=plan.heart.range
	long=plan.way.length
	make_ore()
	one_box()
	crown=common.end.y+CROWN

# From afar the belts, the tanks and the flag stay: the far view has only what never moves. The ring of light is too small.
func keeps_moving(part:String)->bool: return young() and part!="Pulse" and not part.begins_with("TrayRoll")      # the rollers are in the far view

# The flag swings about its mast, it must stay in the one box of the house.
func swung(box:AABB)->AABB:
	if not young(): return box
	if bucket() and moving.has("Skip"):
		for q in [0.,float(plan.skip.straight),float(plan.skip.full)]: box=box.merge(skip_at(q)*moving.Skip.mesh.get_aabb())
	var at=v(plan.flag.axis)
	var r=float(plan.flag.length)+.1
	return box.merge(AABB(at+Vector3(-r,3.9,-r),Vector3(2.*r,1.05,2.*r)))

func leave_young():
	grate=0.
	portion=0.
	stay=0.
	near_=0.
	# what rode on the tray goes back onto the heap of it, the bucket is empty and at the foot of the rails
	for i in slots.size():
		pile+=slots[i]
		slots[i]=0.
	pace=0.
	work=0.
	lift="fill"
	lt=0.
	d=0.
	inside=0.
	cargo=0
	left=[]
	crushing=0.
	cpace=0.

func advance_young(dt:float):
	stay=maxf(0.,stay-dt)
	near_=move_toward(near_,float(stay>0. and active),dt/.45)
	if bucket(): return
	grate=fposmod(grate+float(plan.grate.degrees_per_second)*dt*tempo*work,360.)
	# a ring of light for the ore that has gone in; the one on the way is finished
	if active and (portion>0. or work>.5): portion+=dt*tempo/float(plan.pulse.seconds)
	if portion>=1.: portion=0.

# The bucket: waits under the tray, goes up with what it has caught, tips it into the funnel, comes back.
func advance_bucket(dt:float):
	go=move_toward(go,float(active),dt/.7)
	var t:float=dt*tempo*smoothstep(0.,1.,go)
	lt+=t
	match lift:
		"fill":
			if inside>0.:
				idle+=t
				var coming=pile>.01 or not pours.is_empty() or slots.any(func(q): return q>0.)
				if inside>=T3.full-.01 or (idle>=T3.wait and not coming):
					lift="brake"
					lt=0.
		"brake":
			if pace<=0.:
				lift="up"
				lt=0.
				taken=inside
				cargo=clampi(roundi(inside/T3.full*plan.load.points.size()),1,plan.load.points.size())
				left=[]
				for i in cargo: left.append(-9.)
		"up":
			d=plan.skip.full*smoothstep(0.,1.,lt/T3.up)
			if lt>=T3.up:
				lift="hold"
				lt=0.
		"hold":
			if lt>=T3.hold:
				lift="down"
				lt=0.
		"down":
			d=plan.skip.full*(1.-smoothstep(0.,1.,lt/T3.down))
			if lt>=T3.down:
				lift="fill"
				lt=0.
				d=0.
				idle=0.
				cargo=0
				left=[]
	var tilt=rad_to_deg(tip_of(d))
	for i in left.size():
		if left[i]<0. and tilt>=float(plan.load.leave[i]):
			left[i]=beat
			inside=maxf(0.,inside-taken/cargo)
			if left.all(func(q): return q>=0.): inside=0.
			crushing=float(plan.crush.after)+.3
	crushing=maxf(0.,crushing-t)
	cpace=move_toward(cpace,float(active and crushing>0.),dt/.5)
	cturn=fposmod(cturn+float(plan.crush.degrees_per_second)*dt*tempo*cpace,360.)
	work=cpace

# How far the bucket has turned over at d metres of rope, radians.
func tip_of(q:float)->float:
	var k:Dictionary=plan.skip
	if q<=k.straight: return 0.
	return deg_to_rad(float(k.tilt)*(1.-pow(1.-minf((q-k.straight)/k.tip,1.),k.power)))

# Where the bucket stands at d metres of rope.
func skip_at(q:float)->Transform3D:
	var k:Dictionary=plan.skip
	if q<=k.straight: return Transform3D(Basis.IDENTITY,v(k.rest)+v(k.along)*q)
	var b=Basis(Vector3.RIGHT,-tip_of(q))
	return Transform3D(b,v(k.nose)+b*v(k.arm))

# The way of a lump, s metres from the foot of the tray belt.
func way_at(s:float)->Vector3:
	var pts:Array=plan.way.points
	var i=clampi(int(s/float(plan.way.step)),0,pts.size()-2)
	return v(pts[i]).lerp(v(pts[i+1]),clampf(s/float(plan.way.step)-i,0.,1.))

# Where the flag turns: across the look of the camera, to the right of the frame. Without a camera as drawn.
func flag_turn()->float:
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	var a:=deg_to_rad(float(plan.flag.turn))
	if cam!=null:
		var r:Vector3=global_basis.inverse()*cam.global_basis.x
		a=atan2(-r.z,r.x)
	# T3: a flag that looks to -X would cut the rail and the crusher
	if plan.flag.get("keep_right",false) and cos(a)<0.: a+=PI
	return a

func animate_young():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var whole=progress==1.
	var parts_glow=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	var lamps=parts_glow+.9*near_*on
	for n in ["MastLight","DomeLight","TrayLight"]: moving[n].set_instance_shader_parameter("glow",lamps)
	if whole:
		if bucket(): pose_bucket()
		else: pose_belts()
		for n in ["LevelL","LevelM"]:
			var r:Transform3D=rest[n]
			moving[n].transform=Transform3D(r.basis*Basis.from_scale(Vector3(1,maxf(.001,shown.y),1)),r.origin)
		var swing=.07*sin(beat*2.6)+.035*sin(beat*4.3+1.)
		moving.Flag.transform=Transform3D(Basis(Vector3.UP,flag_turn()+swing),rest.Flag.origin)
		for n in ["LevelL","LevelM","Flag"]: seat(moving[n])
	for n in ["LevelL","LevelM"]: moving[n].set_instance_shader_parameter("glow",parts_glow if shown.y>.02 else 0.)
	if bucket(): shine_parts(["Skip","Rope","Winch","CrushA","CrushB","Flag"]+plan.rolls.names)
	else:
		shine_parts(["RollA","RollB","Grate","Flag"])
		for n in ["BeltUp","BeltX"]: moving[n].set_instance_shader_parameter("run",run)
		ring_of_light(whole,on)
	heart.visible=on>0.
	# T3: its ore is grey, the light in the funnel is that of the side
	heart.light_color=coat(color_index) if bucket() else Color(.16,.66,1.)
	heart.light_energy=on*(.6+2.4*work+.3*sin(beat*2.1)*work)
	place_ore(whole)
	dust_young(whole)

func pose_belts():
	for q in [["RollA",Vector3.RIGHT],["RollB",Vector3.BACK]]:
		var r:Transform3D=rest[q[0]]
		moving[q[0]].transform=Transform3D(Basis(q[1],fposmod(run*float(plan.rolls[q[0]].radian_per_metre),TAU))*r.basis,r.origin)
	var g:Transform3D=rest.Grate
	moving.Grate.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(grate))*g.basis,g.origin)
	for n in ["RollA","RollB","Grate"]: seat(moving[n])

func turned(n:String,angle:float):
	var r:Transform3D=rest[n]
	moving[n].transform=Transform3D(Basis(Vector3.RIGHT,angle)*r.basis,r.origin)
	seat(moving[n])

# Rollers, bucket, ropes, winch and crusher, all by the numbers of the .json (as fab/pose.py of the model).
func pose_bucket():
	for n in plan.rolls.names: turned(n,fposmod(run*float(plan.rolls.radian_per_metre),TAU))
	var at:=skip_at(d)
	moving.Skip.transform=at
	var from:=v(plan.rope.from)
	var r:Vector3=at.origin+at.basis*v(plan.skip.ear)-from
	moving.Rope.transform=Transform3D(Basis(Vector3.RIGHT,atan2(-r.z,-r.y))*Basis.from_scale(Vector3(1,r.length(),1)),from)
	turned("Winch",-(float(plan.rope.rest)-r.length())/float(plan.winch.radius))
	for n in ["CrushA","CrushB"]: turned(n,deg_to_rad(cturn)*float(plan.crush[n].sign))
	for n in ["Skip","Rope"]: seat(moving[n])

func ring_of_light(whole:bool,on:float):
	var ring=moving.Pulse
	ring.visible=whole and portion>.001 and portion<.999 and on>.02
	if ring.visible:
		var path:Array=plan.pulse.points
		var u=portion*(path.size()-1)
		var i=mini(int(u),path.size()-2)
		var p:Array=path[i]
		var q:Array=path[i+1]
		ring.transform=Transform3D(Basis(Vector3.RIGHT,deg_to_rad(lerpf(p[3],q[3],u-i))),v(p).lerp(v(q),u-i))
		ring.set_instance_shader_parameter("glow",1.2*on)
		seat(ring)

func place_ore(whole:bool):
	if not whole:
		if last.x>=0. or last==Vector2(-1,-1): hide_from(0,all.instance_count)
		last=Vector2(-2,-2)
		return
	var w=plan.way
	for i in slots.size():
		var s=ahead-i*gap()
		var k=smoothstep(0.,.25,s)*(1.-smoothstep(long-.10,long,s))*(.75+.25*slots[i]/bite())
		if slots[i]<=0. or s<=0. or k<=0.:
			hide_from(i,i+1)
			continue
		var id=int(roundf((run-s)/gap()))
		var lean=sin(id*2.4)
		var edge:float=w.edge
		var off=Vector3(float(w.side[0])*lean*clampf((edge+.3-s)/.6,0.,1.),0,float(w.side[1])*lean*clampf((s-edge+.3)/.6,0.,1.))
		all.set_instance_transform(i,Transform3D(Basis(Vector3.UP,id*1.9).scaled(Vector3.ONE*float(w.lump)*k),way_at(s)+off))
	var from=slots.size()
	if shown.distance_to(last)>.0004:
		last=shown
		heap_tray(from,shown.x)
		hide_from(from+HEAP,all.instance_count)
	if bucket(): place_cargo(from+HEAP)

# The lumps in the bucket, and out of it into the funnel. Before it leaves they lie there as they are caught.
func place_cargo(from:int):
	for i in plan.load.points.size():
		var t=cargo_at(i)
		if t==null: hide_from(from+i,from+i+1)
		else: all.set_instance_transform(from+i,t)

# Where lump i of the bucket is now; null: it is not seen (none, or gone into the crusher).
func cargo_at(i:int):
	var q:Dictionary=plan.load
	var n:int=q.points.size()
	var seen:int=cargo
	if lift in ["fill","brake"]: seen=clampi(roundi(inside/T3.full*n),1 if inside>0. else 0,n)
	if i>=seen: return null
	var at:=skip_at(d)
	var turn:float=q.yaw[i]
	var p:Vector3=at*v(q.points[i])
	var b:Basis=at.basis*Basis(Vector3.UP,turn)
	if i<left.size() and left[i]>=0.:
		var t:float=beat-left[i]
		var over=Basis(Vector3.RIGHT,-deg_to_rad(float(q.leave[i])))
		p=v(plan.skip.nose)+over*(v(plan.skip.arm)+v(q.lip))+Vector3(float(q.points[i][0])*.8,-4.9*t*t,-float(q.speed)*t)
		b=Basis(Vector3.UP,turn+7.*t)
		if p.y<float(q.die): return null
	return Transform3D(b.scaled_local(Vector3.ONE*float(q.size[i])),p)

# The heap in the tray lies on the slope of the belt: the lowest row by the gate comes first.
func heap_tray(from:int,fill_:float):
	var h=plan.hopper
	var low:Array=h.slope[0]
	var high:Array=h.slope[1]
	for i in HEAP:
		var nx:int=h.nx
		var gx=(i%nx+.5)/nx*2.-1.
		var gz=(i/nx+.5)/float(h.nz)
		var z=lerpf(h.max[2],h.min[2],gz*.9+.03)
		var y=lerpf(low[1],high[1],(low[0]-z)/(low[0]-high[0]))
		var x=(h.min[0]+h.max[0])*.5+gx*(h.max[0]-h.min[0])*.5
		var size=clampf(fill_*HEAP*1.25-i,0.,1.)*(.84+.22*absf(sin(i*12.9898)))
		all.set_instance_transform(from+i,Transform3D(Basis(Vector3.UP,i*2.4)*Basis.from_scale(Vector3.ONE*maxf(.0001,size)),Vector3(x,y-.05+.10*fill_*(1.-gx*gx),z)))

func dust_young(whole:bool):
	var pour=smoothstep(0.,.25,tip)*(1.-smoothstep(1.1,2.4,tip))
	for i in PUFFS:
		var n=mist[i]
		var strong=(work*(.9 if bucket() else .6) if i<6 else pour)
		n.visible=whole and strong>.01
		if not n.visible: continue
		var life=2.3+.3*(i%3)
		var q=fposmod(beat/life+i*.37,1.)
		var at:Vector3=v(plan.puffs[0 if i<6 else 1])+(Vector3.ZERO if i<6 else Vector3(-.6+.4*(i-6),0,0))
		n.position=at+Vector3(.25*sin(i*2.1)*q+.15*q,.1+.8*q,.2*cos(i*1.7)*q)
		n.scale=Vector3.ONE*(.45+.9*sqrt(q))
		n.set_instance_shader_parameter("fade",smoothstep(0.,.2,q)*(1.-smoothstep(.35,1.,q))*strong*(.7 if i<6 else 1.))
		n.set_instance_shader_parameter("age",q)
