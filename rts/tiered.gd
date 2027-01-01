extends "res://structure.gd"
# A house with several models in one node (structure.gd, spares): which one stands goes by the level of its side.
# set_tier() changes only what stands: state, damage and colour stay (rts/house_looks.gd).
#
# HOW A NEW HOUSE GETS INTO THE GAME (brief 312). Put its files into assets/ and nothing else has to be switched:
#   level T1   assets/<id>_fine.*        level T2   assets/<id>_t2_fine.*        level T3   assets/<id>_t3_fine.*
#   of each:   .glb .json _paint.png _orm.png _normal.png and the far view _far.glb _far_paint.png _far_orm.png _far_normal.png
#   <id> is the name of the scene (hq, factory, separator, laboratory, turret, radar, outpost, workshop, market, reactor,
#   shield); of the power plant it is `generator`. "new": true and "fine": true in the .json, as in factory_fine.json.
# Which one stands on level N of the side:
#   1. its own, assets/<id>_tN_fine; 2. the nearest newer model of a lower level (_t2_fine, then _fine);
#   3. the nearest one of a higher level: a laboratory has none for T1; 4. the model of the scene, assets/<id>.*
#   The headquarters alone does not take the one of T1 on T2 and T3 (first_from): its older house stands there until
#   hq_t2_fine is made, so that one sees it grow; with hq_t2_fine alone, that one stands on T3 as well.
# The model of T2 and T3 may keep the names of the moving parts of the one before it: then the script of the house moves
# them as they are. What moves otherwise is told apart by `look` (the file that stands) or by moving.has("Name").
# After that the pictures of the buttons: auto/run.ps1 ui_pictures <id>   (hq2, hq3: the headquarters of T2 and T3).
# RTS_NEW_<ID>=0 (HQ, FACTORY, POWERPLANT ...) keeps the model of the scene for comparison.
const CROWN=.45              # over the top of the newer house: the bar of health hangs there
var tier=1
var have=[]                  # levels a newer model is here for

func stem()->String: return id                # of the names of its files
func first_from()->int: return 1              # from this level on the models of the levels below it are not taken

func name_of(n:int)->String: return stem()+("_fine" if n==1 else "_t%d_fine"%n)
func file_for(n:int)->String:
	var low:=first_from() if n>=first_from() else 1
	for k in range(n,low-1,-1): if k in have: return name_of(k)
	if first_from()==1: for k in range(n+1,4): if k in have: return name_of(k)
	return id

# The public copy of the project goes without the newer houses: the model of the scene stands there alone.
func newer_files()->Array:
	have=[] if OS.get_environment("RTS_NEW_"+id.to_upper())=="0" else [1,2,3].filter(func(n): return ResourceLoader.exists("res://assets/"+name_of(n)+".glb"))
	var out=have.map(name_of)
	var first:=file_for(tier)
	if not first in out: return []
	out.erase(first)         # the one that stands first is the last on the list
	out.append(first)
	return out

# One of the newer models stands.
func young()->bool: return plan.get("new",false)

# True if another model stands now.
func set_tier(n:int)->bool:
	tier=clampi(n,1,3)
	var want:=file_for(tier)
	if want==look or not spares.has(want): return false
	if young(): leave_young()
	keeps_near=false
	exchange(want)
	place_lamps()
	advance(0.)
	var s=get_node_or_null("States")
	if s: s.moved()
	return true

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
	for k in names: if moving.has(k): moving[k].set_instance_shader_parameter("glow",shine)

func place_lamps(): pass
func leave_young(): pass        # what the young house alone moves goes back to rest
