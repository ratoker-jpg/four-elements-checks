extends "res://rts/tests/vision_scene.gd"
# Proving ground of the factory floor: four factions, buildings come and go, tanks drive over.
#   auto/run.ps1 ground shots [name part]  - stills into results/41
#   auto/run.ps1 ground film | bench
const FACTIONS=["cyan","green","yellow","purple"]
const TANK_COAT=["green","purple","green","purple"]
var kinds=[1,3,2,0]          # side -> faction

class Yard extends Demo:
	var kinds
	var lit=true             # everything in sight
	func house(id:String,kind:String,side:int,want:Vector2,instant:=true,shown:=1.):
		super.house(id,kind,side,want,instant,shown)
		houses[id].node.set_color(kinds[side])
	func feed():
		if not lit:
			super.feed()
			return
		var eye=PackedVector4Array([Vector4(0,0,200,50)])
		for i in 2: view.vision.set_sources(i,eye)
		for h in houses.values(): if h.gone: h.node.hide()
	var pace=1               # how many times faster the ground lives
	var act:Callable         # what happens in the running take
	func script():
		for i in pace-1: view.territory.step(DT)
		if act.is_valid(): act.call(time)
	func _process(dt):
		super._process(dt)
		if running: main.surface_step(DT)
	func clear():
		for m in movers: main.units.erase(m.tank)
		super.clear()

func run():
	var args=OS.get_cmdline_user_args()
	var mode=args[0] if args else "shots"
	out="res://results/41/"
	await process_frame
	stage=Stage.new()
	root.add_child(stage)
	view=preload("res://rts/fog_view.gd").new()
	stage.add_child(view)
	var from=Time.get_ticks_msec()
	view.setup(stage,0,kinds)
	print("BENCH setup ",Time.get_ticks_msec()-from," ms")
	demo=Yard.new()
	demo.kinds=kinds
	demo.main=stage
	demo.view=view
	demo.map=stage.map
	stage.add_child(demo)
	stage.effects=preload("res://vfx/movement.gd").new(stage)
	stage.cam.environment.background_color=Color("9db7c9")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	if mode=="film": await film()
	elif mode=="bench": await bench()
	else: await shots(args[1] if args.size()>1 else "")
	quit()

# Let the ground live for some seconds without drawing them.
func skip(seconds:float):
	demo.feed()
	for i in int(seconds*20): view.territory.step(.05)
	view._tiles_wait=1.
	await frames(12)

const HOME=Vector2(-17.5,-18.)
const QUARTERS=[Vector2(-21.5,-20.5),Vector2(-13.5,-20.),Vector2(-13.5,-13.),Vector2(-20.5,-13.5)]
var marks=preload("res://rts/marks.gd").new()
var rings=[]

func ring(m,colour:Color):
	var n=MeshInstance3D.new()
	n.mesh=marks.band(maxf(m.tank.length_z,m.tank.width)+.35,.14)
	n.material_override=marks.flat(colour)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position=Vector3.UP*.16
	m.tank.add_child(n)

func shots(only:String):
	await frames(10)
	var parts=only.split(",")
	for f in 4:
		if only=="" or "look" in parts or FACTIONS[f] in parts: await stages(f,"look" in parts)
	if only=="" or "meet" in parts: await meet()
	if only=="" or "base" in parts: await base()

func stages(f:int,short:bool):
	demo.clear()
	var side=kinds.find(f)
	await frames(5)
	demo.house("a","powerplant",side,demo.at(HOME.x,HOME.y),false)
	var home=demo.houses.a.pos
	var t=0.
	for q in [["1",7.],["2",13.],["3",23.],["4",42.]]:
		if short and q[0]!="4": continue
		await skip(q[1]-t)
		t=q[1]
		await shot("%s_grow%s"%[FACTIONS[f],q[0]],home,36.)
	await shot("%s_edge"%FACTIONS[f],home+Vector2(9,9),17.)
	if short: return
	demo.demolish("a")
	await skip(4.)
	await shot("%s_fade1"%FACTIONS[f],home,36.)
	await skip(4.5)
	await shot("%s_fade2"%FACTIONS[f],home,36.)

# Four factions side by side; a closer look at the border of the green and the purple.
func meet():
	demo.clear()
	await frames(5)
	for i in 4: demo.house("q%d"%i,["powerplant","factory","separator","powerplant"][i],i,demo.at(QUARTERS[i].x,QUARTERS[i].y),false)
	await skip(45.)
	await shot("four",demo.at(-17.3,-16.8),52.)
	var line=(demo.houses.q0.pos+demo.houses.q1.pos)*.5
	await shot("border",line,22.)

func army():
	demo.unit("hunter","smoky",0,[demo.at(-20,-15.6),demo.at(-14.2,-16.6)],5.)
	demo.unit("viking","railgun",0,[demo.at(-21.4,-16.5),demo.at(-15.5,-17.7)],5.)
	demo.unit("wasp","smoky",0,[demo.at(-13,-19),demo.at(-17,-15.3)],6.)
	demo.unit("titan","thunder",1,[demo.at(-12.5,-12.6),demo.at(-14.8,-15.6)],3.5)
	demo.unit("dictator","smoky",1,[demo.at(-22,-12.6),demo.at(-19.4,-14.6)],3.5)
	for m in demo.movers: ring(m,marks.INK[m.side])

# A whole base from the height of the game, tanks on the floor, then the fog.
func base():
	demo.clear()
	await frames(5)
	demo.house("hq","hq",0,demo.at(-18.5,-19.5))
	demo.house("factory","factory",0,demo.at(-13.5,-20.5))
	demo.house("sep","separator",0,demo.at(-22.5,-15.5))
	demo.house("plant","powerplant",0,demo.at(-17,-13))
	await skip(1.)
	await shot("base",demo.at(-17.2,-17.),46.)
	army()
	await play(3.2)
	await shot("tanks",demo.at(-17.2,-16.2),30.)
	demo.lit=false
	view.vision.forget()
	for id in ["hq","sep"]: demo.demolish(id)
	view.reset()
	demo.clear()
	await frames(5)
	# a purple base seen by a scout that has left
	demo.house("foe","powerplant",1,demo.at(HOME.x,HOME.y))
	var scout=demo.unit("wasp","smoky",0,[demo.at(-14.5,-15.5),demo.at(-14.5,-15.4)],.01)
	await play(1.)
	scout.path=PackedVector2Array([demo.at(-12.5,-22),demo.at(-12.5,-22.1)])
	scout.s=0.
	demo.pose(scout)
	await play(1.)
	await shot("fog",demo.at(-17.2,-17.5),46.)
	demo.lit=true

# ---------- the movie ----------
var words:Label
func say(text:String): words.text=text
func take(seconds:float,pace:int,text:String,act:Callable):
	say(text)
	demo.time=0.
	demo.pace=pace
	demo.act=act
	demo.running=true
	for i in int(seconds*60): await process_frame
	demo.running=false
func look(from:Vector2,to:Vector2,a:float,b:float,long:float)->Callable:
	return func(t):
		var k=smoothstep(0.,long,t)
		var p=from.lerp(to,k)
		stage.view(Vector3(p.x,4,p.y),lerpf(a,b,k))

func film():
	var layer=CanvasLayer.new()
	root.add_child(layer)
	words=Label.new()
	words.position=Vector2(48,980)
	words.add_theme_font_size_override("font_size",30)
	words.add_theme_color_override("font_outline_color",Color(0,0,0,.7))
	words.add_theme_constant_override("outline_size",8)
	layer.add_child(words)
	demo.filming=true
	stage.view(Vector3(-70,4,-72),30.)
	await frames(5)
	# 1. real time, close
	demo.house("a","powerplant",0,demo.at(HOME.x,HOME.y),false)
	var home=demo.houses.a.pos
	for i in 110: view.territory.step(.05)
	await take(8.,1,"настоящий темп",look(home+Vector2(5,5),home+Vector2(3,6),20.,23.,8.))
	await take(5.5,6,"в 6 раз быстрее",look(home+Vector2(3,6),home,23.,38.,3.))
	# 2. four factions
	demo.clear()
	for i in 4: demo.house("q%d"%i,["powerplant","factory","separator","powerplant"][i],i,demo.at(QUARTERS[i].x,QUARTERS[i].y),false)
	await take(7.5,6,"четыре фракции, в 6 раз быстрее",look(demo.at(-17.3,-17.4),demo.at(-17.3,-16.8),58.,50.,7.))
	# 3. tanks
	army()
	await take(6.,1,"настоящий темп",look(demo.at(-17.3,-16.8),demo.at(-17.,-16.),50.,30.,3.5))
	# 4. two buildings are lost
	demo.demolish("q0")
	demo.demolish("q2")
	await take(9.5,1,"здания снесены, настоящий темп",look(demo.at(-17.,-16.),demo.at(-19.5,-18.8),30.,34.,3.))

# ---------- speed ----------
func bench():
	for i in 4: demo.house("q%d"%i,["powerplant","factory","separator","powerplant"][i],i,demo.at(QUARTERS[i].x,QUARTERS[i].y))
	await skip(1.)
	view.fog.enabled=false
	# the same picture with the floor on every plate that fits: the whole screen under it
	var t=view.territory
	for k in t.fill.size():
		view.look[k]=[k%4,-100.,Territory.NEVER,Territory.NEVER]
		view.plating.show(k,1+2*(int(k%56>18)),-100.,Territory.NEVER,Territory.NEVER,Vector2.ZERO,func(_d): return true)
	view.plating.step(t.clock)
	for h in demo.houses.values(): h.node.hide()
	var spot=demo.at(-17.3,-16.8)
	for size in [24.,40.]:
		stage.view(Vector3(spot.x,4,spot.y),size)
		await frames(60)
		if size==24.:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out+"bench.png")
		var sum=[0.,0.]
		for turn in 8:
			for on in [0,1]:
				stage.ground.set_shader_parameter("floor_on",on==1)
				await frames(30)
				var from=Time.get_ticks_usec()
				for i in 250: await process_frame
				sum[on]+=(Time.get_ticks_usec()-from)/250000.
		print("BENCH zoom %d: clean %.3f ms (%.0f fps), floor %.3f ms (%.0f fps), loss %.1f %%"%[size,sum[0]/8.,8000./sum[0],sum[1]/8.,8000./sum[1],(1.-sum[0]/sum[1])*100.])
