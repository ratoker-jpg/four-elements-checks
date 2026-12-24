extends Node3D
# A building goes down: a flash, it sinks, scraps fly and lie for a while. Parts are those of destroy.gd.
# What stays: its burnt square, the broken slab it stood on and a few places that smoulder. A new site there clears it all.
const Destroy=preload("res://destroy.gd")
const Burn=preload("res://rts/burn.gd")
const LIFE=16.             # of the scraps
const REST=46.             # of the slab, and of the ruin
const SMOKE=30.
const SOOT=95.
const PUFFS=52
var body:Node3D
var sim
var time=0.
var half=4.
var tall=5.
var power=1.               # of the blast: 1 is a factory, the headquarters 1.6, a turret .5
var debris=[]
var cloud=MultiMesh.new()
var light=OmniLight3D.new()
var rng=RandomNumberGenerator.new()
var rest:Vector3
var slab:MeshInstance3D
var embers=[]              # [place, size]
var owed=0.
var kind=""
var colour:=Color.WHITE
var turn:=0.
var mark:=-1
var own_mark:=Color()     # what was written there: the places go round, later it may be the mark of another fire
var torn:=false            # its smoke comes from vfx/touch.gd, not in balls
var gone:=false            # somebody builds here: it goes at once
var asked:=0.
var keep=false          # the node of the headquarters belongs to the stage

func start(u,match_):
	sim=match_
	body=u.body
	keep=u.kind=="hq"
	half=u.half
	tall=u.tall
	power=pow(half*half*tall/72.,1./3.)
	rest=body.position
	position=rest
	rng.seed=u.id
	kind=u.kind
	turn=rng.randf()*TAU
	colour=sim.ink(u.team)
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	cloud.mesh=Burn.quad()
	cloud.instance_count=PUFFS
	var batch=MultiMeshInstance3D.new()
	batch.multimesh=cloud
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin=24.
	add_child(batch)
	light.light_color=Color("ff8027")
	light.omni_range=half*5.5
	light.position.y=tall*.8
	add_child(light)
	for i in 34:
		var m=MeshInstance3D.new()
		m.mesh=piece(i)
		m.material_override=skin([colour.darkened(.38),Color("b9b2a3"),Color("45403d"),Color("7d766c")][[1,0,2,1,1 if i%2 else 0,2,3][i%7]])
		var size=rng.randf_range(1.3,2.3)*half/4.*(1.5 if i<8 else 1.)
		m.scale=Vector3.ONE*size
		m.rotation=Vector3(rng.randf()*TAU,rng.randf()*TAU,0)
		add_child(m)
		m.position=Vector3(rng.randf_range(-half,half)*.6,rng.randf_range(.5,tall*.7),rng.randf_range(-half,half)*.6)
		var out=Vector3(m.position.x,0,m.position.z).normalized()
		debris.append([m,out*rng.randf_range(2.5,8.)*sqrt(power)+Vector3.UP*rng.randf_range(4.,10.)*sqrt(power),0,size])
	draw()
	stay(u)

func drop():
	if not is_instance_valid(body): return
	body.hide()
	body.position=rest
	body.rotation.z=0.
	if not keep: body.queue_free()
	body=null
func _exit_tree(): drop()

# The blast: a white flash that breaks out of the house, one great ball of fire, then what is inside goes off a second time.
# Every ball keeps its own number: its shape hangs on it.
const NONE=Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3.ZERO)
const HEAT=[[0.,Color(5.4,3.6,1.3)],[.20,Color(4.4,1.65,.22)],[.52,Color(1.7,.33,.035)],[.74,Color(.26,.10,.06)],[1.,Color(.085,.075,.07)]]
func heat(age:float)->Color:
	for i in range(1,HEAT.size()):
		if age<=HEAT[i][0]: return HEAT[i-1][1].lerp(HEAT[i][1],(age-HEAT[i-1][0])/(HEAT[i][0]-HEAT[i-1][0]))
	return HEAT[-1][1]
func ball(i:int,p:Vector3,size:float,c:Color,left:float):
	cloud.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(size,size,1)),p))
	cloud.set_instance_custom_data(i,Color(c.r,c.g,c.b,left))
func draw():
	var eye=get_viewport().get_camera_3d() if is_inside_tree() else null
	var near:Vector3=eye.global_basis.z*half*1.1 if eye else Vector3.ZERO      # the flash is seen through the walls
	for i in 3:
		var q=time/(.10+.04*i)
		if q>=1.: cloud.set_instance_transform(i,NONE)
		else: ball(i,Vector3.UP*tall*(.35+.2*i)+near,half*(1.55+.75*sqrt(q))*(1.-.30*i),[Color(3.6,1.75,.42),Color(5.2,3.3,1.1),Color(7.,6.,3.8)][i],(1.-q*q)*[.62,.8,1.][i])
	var first:=mini(30,int(24*clampf(power,.45,1.25)))
	for i in PUFFS-3:
		var second:=i>=first
		if second and (power<.8 or i-first>int(12*power)):
			cloud.set_instance_transform(3+i,NONE)
			continue
		var start:=.03+.012*(i%6) if not second else .34+.05*((i-first)%5)
		var age:float=(time-start)/((.62 if not second else .46)*sqrt(power)+.10*(i%4))
		if age<0. or age>1.:
			cloud.set_instance_transform(3+i,NONE)
			continue
		var own:=fposmod(i*.618+turn,1.)
		var d:=Vector3.RIGHT.rotated(Vector3.UP,i*2.4+turn)
		var from:=.10+.085*(i%6) if not second else .30+.05*(i%4)
		var p:Vector3=d*half*from*(1.+1.35*sqrt(age))+Vector3.UP*(tall*(.15+.60*fposmod(i*.381,1.))+age*(1.2+2.6*own)*power)
		ball(3+i,p,half*(.42+.72*sqrt(age))*(.72+.55*own)*(1. if not second else .72),heat(age),1.-age*age*age)
	cloud.visible_instance_count=PUFFS if time<2. else 0
	light.light_energy=34.*exp(-time*11.)+9.*exp(-time*2.6)
	light.visible=time<1.8

func _process(dt):
	if sim.paused: return
	time+=dt
	if time<2.2: draw()
	if is_instance_valid(body):
		var sink=smoothstep(.04,.80,time)
		body.position=rest+Vector3(.12*sin(time*47.)*(1.-sink),-(tall+1.)*sink,0)
		body.rotation.z=.08*sink
		if sink>=1.:
			drop()
	for b in debris:
		var m=b[0]
		if time>LIFE-2.: m.scale=Vector3.ONE*b[3]*maxf(.001,(LIFE-time)/2.)
		if b[2]>=3: continue
		b[1].y-=dt*21.
		m.position+=b[1]*dt
		m.rotate_x(dt*8.)
		var h=sim.stage.map.height_at(Vector2(position.x+m.position.x,position.z+m.position.z))-position.y
		if m.position.y<h+.15 and b[1].y<0.:
			m.position.y=h+.15
			b[1]*=Vector3(.5,-.3,.5)
			b[2]+=1
			if b[2]==3: m.rotation=Vector3(rng.randf_range(-.12,.12),m.rotation.y,rng.randf_range(-.12,.12))
	last(dt)
	if time>=REST or gone and time>2.: queue_free()

# ---------- what stays ----------
func touch(): return sim.fight.fx.touch if sim.fight.fx else null
func stay(u):
	var t=touch()
	if t==null: return
	var yaw:float=body.rotation.y
	mark=t.burnt(rest,half*2.9,SOOT,-2.,yaw)
	if mark>=0: own_mark=t.marks.get_instance_custom_data(mark)
	slab=MeshInstance3D.new()
	slab.mesh=broken_slab(half,u.id%3)
	slab.material_override=concrete()
	slab.position.y=-.5
	slab.rotation.y=yaw
	add_child(slab)
	# the worst of it is where it burnt before
	var spots=Burn.places(kind)
	# a turret leaves one, a factory four, the headquarters seven, in the middle of it the largest
	for i in clampi(roundi(4.4*power*power*.62+.9),1,8):
		var p:=Vector3(rng.randf_range(-.62,.62)*half,0,rng.randf_range(-.62,.62)*half)
		if i<spots.size(): p=((body.global_transform*Vector3(spots[i][0],0,spots[i][2]))-rest)*.7
		embers.append([Vector3(p.x,.25,p.z),clampf(half/4.,.45,1.5)*rng.randf_range(.65,1.1)])

func last(dt:float):
	var t=touch()
	if t==null: return
	if slab:      # it comes to light while the house sinks, and is overgrown at the end
		var up:=smoothstep(.25,.80,time)*(1.-smoothstep(REST-5.,REST,time))
		slab.position.y=lerpf(-.5,0.,up)
	asked-=dt
	if asked<=0.:
		asked=.4
		for q in sim.units.values():
			if q.building() and q.alive and absf(q.at.x-rest.x)<q.half+half and absf(q.at.y-rest.z)<q.half+half:
				clear(t)
				return
	if not torn and time>.05:
		torn=true
		blast(t)
	if gone or time<.9 or time>SMOKE or not sim.on_screen(Vector2(rest.x,rest.z)): return
	var hot:=1.-smoothstep(2.,SMOKE,time)
	owed+=dt*t.near*lerpf(1.4,9.,hot*hot)*clampf(embers.size()/3.,.6,2.4)
	if t.under: t.under.column(-int(get_instance_id()%1000000007),rest,lerpf(2.8,6.6,hot),half*lerpf(.35,.95,hot),lerpf(.25,.9,hot))
	while owed>=1.:
		owed-=1.
		var q=embers[t.rng.randi()%embers.size()]
		t.plume(rest+q[0],q[1]*lerpf(.7,1.7,hot),lerpf(.35,1.,hot),lerpf(2.8,6.6,hot),hot)
		if t.rng.randf()<hot*1.3-.15: t.flame(rest+q[0]*rng.randf_range(.6,1.3),q[1]*(.6+1.1*hot))

# What the blast does to the ground and to the air: a wall of dust runs out in a ring, sparks, then the column.
func blast(t):
	var s:Dictionary=t.move.soil(Vector2(rest.x,rest.z))
	var low:Color=(s.dust as Color).lerp(Color(.60,.55,.47),.5)
	for i in 2 if power>.6 else 1:
		t.emit(8,rest+Vector3.UP*.2,Vector3.ZERO,(.75+.35*i)*sqrt(power),half*(5.6-1.5*i),Color(low,0.),.07*i,Vector2.RIGHT.rotated(t.rng.randf()*TAU))
	if t.under: t.under.cloud(rest+Vector3.UP*tall*.4,half*1.5,tall*1.1,3.4,.62)
	var n:int=t.many(22.*power)
	for i in n:
		var a:Vector2=Vector2.RIGHT.rotated((i+t.rng.randf())*TAU/n)
		t.emit(0,rest+Vector3(a.x*half*.75,.35,a.y*half*.75),Vector3(a.x,.10,a.y)*half*t.rng.randf_range(.8,1.5),t.rng.randf_range(.9,1.7)*sqrt(power),half*t.rng.randf_range(.30,.55),t.about(low,.08),.04+.10*t.rng.randf())
	for i in t.many(30.*power):
		var a:Vector2=Vector2.RIGHT.rotated(t.rng.randf()*TAU)
		t.emit(7,rest+Vector3(a.x*half*.4,tall*t.rng.randf_range(.3,.8),a.y*half*.4),Vector3(a.x*t.rng.randf_range(2.,8.),t.rng.randf_range(3.,9.),a.y*t.rng.randf_range(2.,8.))*sqrt(power),t.rng.randf_range(.5,1.1),t.rng.randf_range(.07,.13),Color(1.,.55,.14),.04)
	for i in t.many(58.*power):
		var q:float=t.rng.randf()
		var a:Vector2=Vector2.RIGHT.rotated(t.rng.randf()*TAU)*half*.55*t.rng.randf()
		t.plume(rest+Vector3(a.x,tall*.35*t.rng.randf(),a.y),half*t.rng.randf_range(.46,.72),1.-.22*q,(5.+6.5*t.rng.randf())*sqrt(power),.8*(1.-q),.16+1.35*q)

func clear(t):
	gone=true
	if slab: slab.hide()
	for b in debris: b[0].hide()
	if mark>=0 and t.marks.get_instance_custom_data(mark)==own_mark: t.marks.set_instance_transform(mark,t.NOWHERE)

# Plates of the foundation: some are missing, some stand askew. One mesh for a size and a kind of break.
static var slabs={}
static var stone:StandardMaterial3D
static func concrete()->StandardMaterial3D:
	if stone==null:
		stone=StandardMaterial3D.new()
		stone.vertex_color_use_as_albedo=true
		stone.roughness=1.
		stone.metallic_specular=.1
	return stone
static func broken_slab(half_:float,n:int)->ArrayMesh:
	var key=[half_,n]
	if slabs.has(key): return slabs[key]
	var dice:=RandomNumberGenerator.new()
	dice.seed=700+n+int(half_*10.)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side:=maxi(2,roundi(half_*.75))
	var step:=half_*1.72/side
	for x in side:
		for z in side:
			var rim:=x==0 or z==0 or x==side-1 or z==side-1
			if dice.randf()<(.30 if rim else .12): continue
			var at:=Vector3((x-(side-1)*.5)*step,.03+dice.randf()*.05,(z-(side-1)*.5)*step)
			var lean:=Basis.from_euler(Vector3(dice.randf_range(-.07,.07),dice.randf_range(-.05,.05),dice.randf_range(-.07,.07)))
			var tone:=dice.randf_range(.10,.19)
			# each plate is cracked its own way: pieces fanned round a point somewhere in it, a few are gone
			var heart:=Vector3(dice.randf_range(-.28,.28),0,dice.randf_range(-.28,.28))*step
			var ring=[]
			for k in 4:
				var corner:=Vector3([.5,-.5,-.5,.5][k],0,[.5,.5,-.5,-.5][k])*step*.97
				var next:=Vector3([.5,-.5,-.5,.5][(k+1)%4],0,[.5,.5,-.5,-.5][(k+1)%4])*step*.97
				ring.append(corner)
				if dice.randf()<.62: ring.append(corner.lerp(next,dice.randf_range(.25,.75))*(1. if not rim else dice.randf_range(.72,1.)))
			var from:=dice.randi()%ring.size()
			var k:=0
			while k<ring.size():
				var take:=mini(ring.size()-k,1+int(dice.randf()<.45))
				var piece=[heart]
				for m in take+1: piece.append(ring[(from+k+m)%ring.size()])
				k+=take
				if dice.randf()<(.24 if rim else .10): continue
				var c:=Vector3.ZERO
				for q in piece: c+=q/piece.size()
				var drift:=c.normalized()*dice.randf_range(.01,.07)*step
				var tilt:=Basis.from_euler(Vector3(dice.randf_range(-.09,.09),dice.randf_range(-.06,.06),dice.randf_range(-.09,.09)))
				shard(st,piece.map(func(q): return at+lean*(c+drift+tilt*((q-c)*.955))),.17,Color(tone*1.04,tone,tone*.94)*dice.randf_range(.82,1.22))
	st.generate_normals()
	slabs[key]=st.commit()
	return slabs[key]
# A broken piece: its outline from above, so thick.
static func shard(st:SurfaceTool,ring:Array,thick:float,c:Color):
	var mid:=Vector3.ZERO
	for p in ring: mid+=p/ring.size()
	ring.sort_custom(func(p,q): return atan2(p.z-mid.z,p.x-mid.x)<atan2(q.z-mid.z,q.x-mid.x))
	var up:=Vector3.UP*thick*.5
	for i in ring.size():
		var p:Vector3=ring[i]
		var q:Vector3=ring[(i+1)%ring.size()]
		var inner:=[p.lerp(mid,.07),q.lerp(mid,.07)]
		for v in [[mid+up,1.],[inner[0]+up,.94],[inner[1]+up,.94],      # the top
				[inner[0]+up,1.5],[p+up*.75,1.7],[inner[1]+up,1.5],[inner[1]+up,1.5],[p+up*.75,1.7],[q+up*.75,1.7],      # the worn edge
				[p+up*.75,.8],[p-up,.4],[q+up*.75,.8],[q+up*.75,.8],[p-up,.4],[q-up,.4]]:      # the side
			st.set_color(Color(c.r*v[1],c.g*v[1],c.b*v[1]))
			st.add_vertex(v[0])

# ---------- scraps ----------
# Torn sheets, bent beams, pieces of the roof with their ribs, a pipe. A profile drawn along a bent line; the ends are burnt.
static var pieces=[]
static var skins={}
static func skin(c:Color)->StandardMaterial3D:
	if not skins.has(c):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=c
		mat.vertex_color_use_as_albedo=true
		mat.roughness=.85
		skins[c]=mat
	return skins[c]
static func piece(i:int)->Mesh:
	if pieces.is_empty():
		var dice:=RandomNumberGenerator.new()
		dice.seed=105
		pieces=[bent(dice,.95,1.1,[[0.,0.,.27,.018]],.45),                                   # a sheet, rolled up
			bent(dice,1.05,.22,[[0.,0.,.31,.026],[-.17,.045,.022,.03],[.12,.045,.022,.03]],.30),      # a piece of the roof with two ribs
			bent(dice,1.35,.38,[[0.,.075,.065,.014],[0.,-.075,.065,.014],[0.,0.,.013,.075]],.0),       # a beam
			bent(dice,.62,-.75,[[0.,0.,.22,.018]],.55),                                      # a scrap of a wall
			bent(dice,.72,.50,[[0.,0.,.25,.026],[.02,.045,.022,.03]],.50),
			bent(dice,.95,-.85,[[0.,.06,.05,.012],[0.,-.06,.05,.012],[0.,0.,.011,.06]],.0),
			bent(dice,.85,.95,[[0.,0.,.045,.045]],.0)]                                       # a pipe
	return pieces[i%pieces.size()]
# profile: boxes [across, up, half width, half height]; torn: how ragged the outline is.
static func bent(dice:RandomNumberGenerator,long:float,bend:float,profile:Array,torn_:float)->ArrayMesh:
	const N=7
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var line=[]
	var p:=Vector2.ZERO
	var a:=-bend*.5
	for k in N+1:
		var edge:=absf(k/float(N)*2.-1.)
		line.append([p,Vector2(-sin(a),cos(a)),1.-torn_*dice.randf()*(.35+.65*edge),dice.randf_range(-1.,1.)*torn_*.10,(1.-.80*pow(edge,1.7))*dice.randf_range(.62,1.08)])
		p+=Vector2(cos(a),sin(a))*long/N
		a+=bend/N*dice.randf_range(.3,1.7)
	var mid:Vector2=(line[0][0]+line[N][0])*.5
	for box in profile:
		var rings=[]
		for q in line:
			var ring=[]
			for c in [[-1,1],[1,1],[1,-1],[-1,-1]]:
				var flat:Vector2=q[0]-mid+q[1]*(box[1]+box[3]*c[1])
				ring.append(Vector3(flat.x,flat.y,box[0]+box[2]*c[0]*q[2]+q[3]))
			rings.append(ring)
		for k in N:
			for e in 4:
				var f:=(e+1)%4
				quad(st,rings[k][e],rings[k][f],rings[k+1][f],rings[k+1][e],line[k][4],line[k+1][4],[1.,.8,.55,.8][e])
		quad(st,rings[0][3],rings[0][2],rings[0][1],rings[0][0],line[0][4],line[0][4],.7)
		quad(st,rings[N][0],rings[N][1],rings[N][2],rings[N][3],line[N][4],line[N][4],.7)
	st.generate_normals()
	return st.commit()
static func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,near:float,far:float,k:float):
	for v in [[a,near],[c,far],[b,near],[a,near],[d,far],[c,far]]:
		var g:float=clampf(v[1]*k,.05,1.1)
		st.set_color(Color(g,g*.98,g*.95))
		st.add_vertex(v[0])
