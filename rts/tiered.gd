extends "res://structure.gd"
# A house with two models in one node (structure.gd, second_file): the newer one of assets/*_fine while its side is in T1,
# the one of its scene from T2 on. set_tier() changes only what stands: state, damage and colour stay (rts/house_looks.gd).
# The headquarters and the factory are such houses.
const CROWN=.45              # over the top of the newer house: the bar of health hangs there
var tier=1

# Which model stands, by house, side and tier: assets/<id>_fine while the side is in T1, for every side in its own colour,
# the model of the scene from T2 on. RTS_NEW_<ID>=0 keeps that one for comparison. A new house of this kind needs only
# `extends` of this file, its assets/<id>_fine.* and, if it has any, the two functions at the end.
func second_file()->String: return "" if OS.get_environment("RTS_NEW_"+id.to_upper())=="0" else id+"_fine"

func young()->bool: return plan.get("new",false)

func set_tier(n:int):
	tier=clampi(n,1,3)
	if spare.is_empty() or young()==(tier==1): return
	if young(): leave_young()
	keeps_near=false
	exchange()
	place_lamps()
	advance(0.)
	var s=get_node_or_null("States")
	if s: s.moved()

# As it was before the match: the young house, clean and whole.
func renew():
	load("res://rts/house_state.gd").clear(self)
	set_tier(1)
	wound=0.
	grime=0.
	chips=0.
	weathered=-1.
	flare=0.
	level=0.
	clock=0.
	if young(): leave_young()
	hold(false)
	shown_wear=Vector4.ZERO
	tell("wound",0.)
	tell("grime",Vector4.ZERO)
	advance(0.)

# The painted moving parts of the young house shine like the rest of it (the older house lights its own ones itself).
func shine_parts(names:Array):
	var shine:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	for k in names: moving[k].set_instance_shader_parameter("glow",shine)

func place_lamps(): pass
func leave_young(): pass        # what the young house alone moves goes back to rest
