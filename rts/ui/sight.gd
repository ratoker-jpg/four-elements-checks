extends Node
# Joins the fog of war to a match: eyes of both sides, who is seen, what is remembered.
const FogView=preload("res://rts/fog_view.gd")
const Senses=preload("res://rts/senses.gd")
var senses
var view
var sim
var me=0                    # the side whose eyes the screen has
var stage
var ghosts={}               # id -> body of a foreign building that fell out of sight and is still remembered

func start(main,match_): for part in pieces(main,match_): part.call()
# As in fog_view.gd: the loading page draws a frame between them.
func pieces(main,match_)->Array:
	stage=main
	sim=match_
	view=FogView.new()
	add_child(view)
	me=sim.player
	return view.pieces(main,me,sim.sides.map(func(q): return sim.book.factions.find(q.faction)),sim.camps)+[look]
func look():
	# the same feeding as without a picture, so both fogs behave alike
	senses=Senses.new(sim,view.vision,view.territory,view.rules)
	var sky=sim.get_parent().get("sky")       # the light of the session, when it has one
	if sky:
		sky.fog=view.fog
		sky.lamps.join()
		sky.paint(true)
	show_units()
	sim.unit_added.connect(func(_u): fresh=true)
	process_priority=50

func eyes(): senses.eyes()

func show_units():
	var known=view.vision.remembered(me)
	for u in sim.units.values():
		if sim.eyes_open or not sim.hostile(me,u.team):
			u.body.visible=true
			continue
		u.body.visible=known.has(u.id) if u.building() else senses.sees(me,u)

# A tank driving out of the gate of a factory is no unit of its side yet, so nobody else asks whether it is seen.
func show_gates():
	for u in sim.units.values():
		if u.kind!="factory" or sim.eyes_open or not sim.hostile(me,u.team) or u.job.get("mover")==null or not is_instance_valid(u.job.tank): continue
		u.job.tank.visible=view.vision.lit(me,u.job.mover.p)>=Senses.PART
var fresh=true              # somebody new has come: his body must not flash in the fog
var wait=0.
func _process(dt):
	view.pace=0. if sim.paused else sim.rate
	if sim.paused: return
	view.hold=sim.heavy
	if not view.hold and view.vision.wants_eyes(dt+view.wait_dt): eyes()
	senses.note()
	show_gates()
	wait-=dt
	if wait<=0. or fresh:
		wait=1./30.
		fresh=false
		show_units()

func finish():
	set_process(false)          # the land under it may be gone before the node is
	view.set_process(false)
	sim.sight=Callable()
	sim.explored=Callable()
	sim.vision=null
	stage.cam.compositor=null
	for u in sim.units.values(): u.body.visible=true
	queue_free()
