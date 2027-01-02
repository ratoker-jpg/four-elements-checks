extends "res://rts/tiered.gd"
# Two houses in one node (rts/tiered.gd): the painted one (assets/separator_fine.*), whose drum turns and whose comb rocks, and
# the older one with the druse in its bowl. RTS_NEW_SEPARATOR=0 keeps the older one for comparison.
signal converted(raw:int, minerals:int, elements:int)
const Deposit=preload("res://deposit.gd")
const CYCLE=6.
const DOCK=Vector3(.18,0,6.34)
const THROW=1.9          # m/s the pour of a harvester comes onto the tray of the painted house with
const TRAY=[Vector2(3.90,.58),Vector2(3.12,.33)]     # its lip and its foot: metres from the middle towards the dock, height
const HOPPER_END=2.5     # where the ore that rode down the tray is gone, by the comb
const CENTER=Vector3(.18,0,-.15)
const FLOOR=1.945
const SPARKS=9
const TURN=8.            # seconds for one turn of the drum of the painted house
const RAKE=Vector2(-32.,5.)   # degrees of its comb, between which it touches nothing
const SIEVE=14.          # degrees the sieves in the windows of the tower of T3 swing to each side
const SIEVES=["SieveA","SieveB","SieveC"]     # bottom to top, a third of the swing apart
const OWN_LIGHT=.3       # how much the minerals and crystals in the tanks of T3 shine by themselves
const NOT_SEEN=["TubeL","TubeR","Pulse"]     # of the painted house: its accepted look is without them
var low=0.               # where its bar of health hangs, 0: by the rules
var druse:MeshInstance3D
var motes=[]
var heart:OmniLight3D
var ore=[]
var external_load=false
var cycles=0
var flash=0.

func setup_effects():
	var point=Marker3D.new()
	point.name="UnloadPoint"
	point.position=DOCK
	point.rotation.y=PI
	add_child(point)
	heart=beam(CENTER+Vector3.UP*(FLOOR+.75),2.7)
	var crystal=ShaderMaterial.new()
	crystal.shader=preload("res://mineral.gdshader")
	druse=MeshInstance3D.new()
	druse.mesh=Druse.mesh()
	druse.material_override=crystal
	druse.position=CENTER+Vector3.UP*FLOOR
	add_child(druse)
	var lump=ShaderMaterial.new()
	lump.shader=preload("res://ore.gdshader")
	for i in 15:
		var raw=Deposit.crystal(self,i,true)
		raw.material_override=lump
		raw.scale=Vector3.ONE*.115
		ore.append(raw)
	var dot=SphereMesh.new()
	dot.radius=.5
	dot.height=1.4
	dot.radial_segments=4
	dot.rings=1
	for i in SPARKS:
		var n=MeshInstance3D.new()
		n.mesh=dot
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light_up(n)
		add_child(n)
		motes.append(n)
	place_lamps()

func fit(file:String):
	super.fit(file)
	if not file.ends_with("_fine"): return
	for k in NOT_SEEN:
		if not moving.has(k): continue
		var n=moving[k]
		n.visible=false
		moving.erase(k)
		parts=parts.filter(func(p): return p[0]!=n)

# Where the pour of a harvester at the dock lands (as outpost.gd, tray()); the ore rides on into the bowl.
# Empty: the older house, the harvester pours as it did.
func tray()->Array:
	if not young(): return []
	return [THROW,DOCK.z-TRAY[0].x,TRAY[0].y,DOCK.z-TRAY[1].x,TRAY[1].y,DOCK.z-HOPPER_END]

# The drum, the comb and the sieves of T3 are not in the far model: they are seen as they are from any height.
func keeps_moving(part:String)->bool: return young() and (part in ["Drum","Comb"] or part in SIEVES)

# The older house has its own materials; the painted one carries its colour and light in its sheets.
func place_lamps():
	if young():
		heart.visible=false
		druse.visible=false
		for n in motes: n.visible=false
		low=plan.get("tall",2.7)+.6
		if moving.has("SieveA") and moving.CellL.material_override==paint:      # T3: deep blue and green were dark at night
			var own:ShaderMaterial=paint.duplicate()
			own.set_shader_parameter("self_light",OWN_LIGHT)
			for k in ["CellL","CellR"]: moving[k].material_override=own
		return
	low=0.
	if moving.Glass.material_override!=paint: return
	var glass=ShaderMaterial.new()
	glass.shader=preload("res://vessel.gdshader")
	for k in ["Glass","TubeL","TubeR"]:
		moving[k].material_override=glass
		moving[k].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in ["CellL","CellR","Halo"]: light_up(moving[k])
	var pulse=ShaderMaterial.new()
	pulse.shader=preload("res://conduit.gdshader")
	moving.Pulse.material_override=pulse

# One cycle, 6 s: the cluster charges (0.6-5), a patch of light runs down the pipe (2.9-5), soft flare (5-5.8).
func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var t=fposmod(clock,CYCLE)
	if int(clock/CYCLE)>cycles:
		cycles+=1
		converted.emit(15,10,1)
	if young():
		painted(on,t)
		return
	var fall=1.-smoothstep(5.3,6.9,t) if t>3. else (1.-smoothstep(5.3,6.9,t+CYCLE) if cycles>0 else 0.)
	var rise=maxf(smoothstep(.5,5.,t)*(fall if t>3. else 1.),fall if t<=3. else 0.)
	flash=smoothstep(4.98,5.34,t)*(1.-smoothstep(5.36,5.82,t))*on
	moving.Pulse.set_instance_shader_parameter("distance_along",lerpf(-1.3,6.4,clampf((t-2.7)/2.5,0.,1.)))
	moving.Pulse.set_instance_shader_parameter("power",on)
	moving.Pulse.set_instance_shader_parameter("faction",coat(color_index))
	tint(moving.Halo,(.50+.36*rise+.12*flash)*on)
	heart.visible=on>0.
	heart.light_color=coat(color_index)
	heart.light_energy=(.5+1.9*rise+.5*flash)*on
	moving.Glass.set_instance_shader_parameter("energy",(.35+.35*rise)*on)
	for k in ["L","R"]:
		tint(moving["Cell"+k],.92*on)
		moving["Tube"+k].set_instance_shader_parameter("energy",.5*on)
	moving.Status.set_instance_shader_parameter("glow",.6*on)
	druse.visible=progress==1.
	druse.rotation.y=.35+clock*TAU/48.
	druse.set_instance_shader_parameter("faction",coat(color_index))
	druse.set_instance_shader_parameter("charge",(.10+.86*rise)*on)
	druse.set_instance_shader_parameter("burst",flash)
	for i in SPARKS:
		var n=motes[i]
		var q=fposmod(clock/7.5+i*.381966,1.)
		var a=i*2.4+clock*.12
		var r=.75+.5*fposmod(i*.618,1.)
		n.visible=on>0.
		tint(n,on)
		n.position=CENTER+Vector3(cos(a)*r,FLOOR+.45+q*2.25,sin(a)*r)
		n.scale=Vector3.ONE*maxf(.001,.05*sin(PI*q)*(.7+.3*(i%3))*on)
	fall_ore(t)

func painted(on:float,t:float):
	heart.visible=false
	druse.visible=false
	for n in motes: n.visible=false
	shine_parts(["Drum","Comb","CellL","CellR","Glass","Halo","Status"]+SIEVES)
	if progress==1.:
		moving.Drum.rotation.z=clock*TAU/TURN
		moving.Comb.rotation.x=deg_to_rad(lerpf(RAKE.x,RAKE.y,.5+.5*sin(clock*TAU/3.)))
		seat(moving.Drum)
		seat(moving.Comb)
		for i in SIEVES.size():      # without energy the clock stands and `on` dies away: they come to rest in the middle
			var k:String=SIEVES[i]
			if not moving.has(k): continue
			moving[k].rotation.y=deg_to_rad(SIEVE)*on*sin(clock*TAU/1.6+i*TAU/3.)
			seat(moving[k])
	fall_ore(t)

func fall_ore(t:float):
	for i in ore.size():
		var q=(t-i*.052)/.48
		var n=ore[i]
		n.visible=active and not external_load and q>=0. and q<1.
		if n.visible: n.position=Vector3(.18+.58*sin(i*7.),1.33-1.11*q*q,3.54-.44*q)

func validate_motion():
	if druse.visible:
		for p in druse.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v=druse.transform*p-CENTER
			assert(v.y>1.80 and v.y<4.9 and Vector2(v.x,v.z).length()<1.77)
	for n in motes:
		if n.visible: assert(n.position.y<5. and Vector2(n.position.x-CENTER.x,n.position.z-CENTER.z).length()<1.5)
	for n in ore:
		if n.visible:
			assert(absf(n.position.x-.18)<.77 and n.position.z<3.65 and n.position.z>2.58 and n.position.y>.19)
	if level==0.: assert(flash==0.)
