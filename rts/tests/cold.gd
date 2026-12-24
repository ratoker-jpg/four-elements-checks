extends SceneTree
# What the first loading of a map is spent on: auto/run.ps1 map_cold <map>. The cache of that map must be absent or stale;
# the run leaves a fresh one behind.
const Match=preload("res://rts/match.gd")
class Timed extends "res://rts/world.gd":
	var marks=[]
	func mark(name:String): marks.append([name,Time.get_ticks_msec()])
	func meshes():
		mark("рельеф: поля расстояний, высоты")
		super()
		mark("заготовки деревьев и камней")
	func populate():
		mark("скалы, берега, мосты")
		super()
	func groups():
		mark("залежи, здания, камни")
		super()
		mark("рощи")
	func belts():
		super()
		mark("пояса леса")
	func thicket():
		super()
		mark("подлесок")
	func show_mesh(mesh,skin,shadow=true):
		if not marks.any(func(q): return q[0]=="сетка земли"): mark("сетка земли")
		return super(mesh,skin,shadow)
	func preserve(box,stamp_):
		mark("окрестности за краем карты")
		super(box,stamp_)
		mark("запись кэша")
	func warm():
		mark("эффекты")
		super()
		mark("прогрев танков и поле проходимости")

func _initialize(): go.call_deferred()
func go():
	var w=Timed.new()
	w.map_name=OS.get_cmdline_user_args()[0]
	root.add_child(w)
	var t=Time.get_ticks_msec()
	await w.build()
	var last=t
	for q in w.marks:
		if q[1]-last>150: print("COST %5.1f с  %s"%[(q[1]-last)/1000.,q[0]])
		last=q[1]
	print("COST %5.1f с  всего"%[(Time.get_ticks_msec()-t)/1000.])
	print("END cold ",w.map_name)
	await preload("res://rts/farewell.gd").leave(self)
