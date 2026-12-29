extends "res://rts/tiered.gd"
# Outpost. A harvester backs up as it does at the separator (assets/outpost.json, "dock") and tips its load into the hopper;
# the belt takes the ore up lump by lump, the crusher eats it, what is crushed falls down the chute into the open bunker.
# No ore - the belt stands. For the rules: receive(raw) after or during the tipping, haul(amount) takes crushed ore out of the
# bunker, the signal crushed(amount) tells what the crusher has done. pile and bin are the amounts, in raw.
signal crushed(amount:float)
const PILE=100.            # raw in the hopper when it looks full
const BIN=120.             # and in the bunker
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

static func v(q)->Vector3: return Vector3(q[0],q[1],q[2])

# Three short crystals grown together.
static func make_lump()->ArrayMesh:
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
			for tri in [[p,q,top,Color("3f9fe6").lerp(Color("b4ecff"),tone)],[q,p,low,Color("1a62b4").lerp(Color("4bb0ee"),tone)]]:
				var n=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
				for w in 3:
					st.set_normal(n)
					st.set_color(tri[3])
					st.add_vertex(tri[w])
	return st.commit()

func setup_effects():
	working=true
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
	for i in ceili(a.distance_to(b)/GAP): slots.append(0.)
	ahead=a.distance_to(b)-.01      # the first lump goes on the belt at once
	for i in BITS: bits.append(-9.)
	all=MultiMesh.new()
	all.transform_format=MultiMesh.TRANSFORM_3D
	all.mesh=lump
	all.instance_count=slots.size()+HEAP+STOCK+BITS
	var n=MultiMeshInstance3D.new()
	n.multimesh=all
	n.material_override=ore
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,4,8))
	add_child(n)
	heart=beam(v(plan.jaws)+Vector3(.2,.75,.45),3.0)
	heart.light_color=Color(.16,.66,1.)
	glow=beam(Vector3((plan.bunker.min[0]+plan.bunker.max[0])*.5,1.5,(plan.bunker.min[2]+plan.bunker.max[2])*.5),2.8)
	glow.light_color=Color(.16,.60,1.)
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
func receive(raw:float,wait:=.9,over:=1.1):
	pours.append([wait,raw,over])

func haul(amount:float)->float:
	amount=minf(amount,bin)
	bin-=amount
	return amount

# The amounts at once, without the way between them: a saved match, a check.
func fill(raw:float,ready:float):
	pile=raw
	bin=ready
	shown=Vector2(share(pile/PILE),share(bin/BIN))
static func share(q:float)->float: return pow(clampf(q,0.,1.),.75)

func advance(dt:float):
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
	var go=active and (pile>.01 or full)
	pace=move_toward(pace,float(go),dt/.7)
	if pace>0.: carry(SPEED*smoothstep(0.,1.,pace)*dt*tempo)
	# it turns a little longer than it eats
	work=move_toward(work,float(active and full and slots[0]+slots[1]>0. or bits.any(func(t): return beat-t<.7)),dt/.8)
	spin+=dt*tempo*(1.1*smoothstep(0.,1.,pace)+1.7*work)
	shown=shown.lerp(Vector2(share(pile/PILE),share(bin/BIN)),1.-exp(-dt*3.))
	super.advance(dt)

func carry(way:float):
	run+=way
	ahead+=way
	var long=a.distance_to(b)
	while ahead>=long:
		ahead-=GAP
		var got:float=slots.pop_front()
		if got>0.:
			bin+=got
			crushed.emit(got)
			for i in 3:
				bits[next_bit]=beat+.45+i*.11
				next_bit=(next_bit+1)%BITS
		var part=minf(BITE,pile)
		pile-=part
		slots.append(part if part>.01 else 0.)

func animate():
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
	for q in slots: assert(q>=0. and q<=BITE)
