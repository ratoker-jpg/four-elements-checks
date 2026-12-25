extends Node
# Presses every key of the battle the way a person would and checks what happened.
var fly
func press(k):
	for on in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=k
		e.pressed=on
		Input.parse_input_event(e)
	for i in 3: if is_inside_tree(): await get_tree().process_frame
func ok(title,yes): print("PASS " if yes else "FAIL ",title)
func wait(s): await get_tree().create_timer(s).timeout
func run(f):
	fly=f
	await press(KEY_N)
	ok("N starts 12 on 12",fly.battle!=null and fly.battle.fight.crews.size()==24)
	await wait(1.)
	var c=fly.battle.fight.crews[0]
	var seen=[]
	fly.battle.died.connect(func(t): seen.append(t))
	c.tank.alive=false
	await wait(2.)
	ok("death is reported once",seen.size()==1)
	ok("no replacement before 5 s",fly.battle.fight.crews.size()<=23)
	await wait(4.)
	ok("replacement comes",fly.battle.made[0]+fly.battle.made[1]>24)
	await press(KEY_N)
	ok("N stops",fly.battle==null)
	await press(KEY_B)
	ok("B starts the battle of bases",fly.battle!=null and fly.battle.get("sides")!=null)
	await press(KEY_P)
	var t=fly.battle.clock
	await wait(.5)
	ok("P pauses",fly.battle.clock==t)
	await press(KEY_P)
	for i in 3: await press(KEY_BRACKETRIGHT)
	ok("] gives x4",fly.battle.rate==4.)
	await wait(5.)
	ok("time runs faster",fly.battle.clock-t>12.)
	for i in 6: await press(KEY_BRACKETLEFT)
	ok("[ gives x0.25",fly.battle.rate==.25)
	fly.battle.rate=4.
	var eco=fly.battle.sides[0].eco
	while fly.battle.clock<35.: await get_tree().process_frame
	ok("separator stands",eco.done("separator").size()==1)
	await press(KEY_C)
	ok("C follows",fly.chase)
	await press(KEY_C)
	ok("C again frees",not fly.chase)
	await press(KEY_T)
	ok("T hides the lines",not fly.loud)
	var h=fly.battle.sides[0].harvesters[0]
	h.w.destroy()
	await wait(4.)
	ok("a lost harvester is ordered again",fly.battle.sides[0].harvesters.size()==2 and not h in fly.battle.sides[0].harvesters)
	await press(KEY_N)
	ok("N switches the mode",fly.battle.get("sides")==null)
	await press(KEY_N)
	ok("the base is whole again",fly.main.works.all(func(w): return w.visible and (w.build_progress if w is Factory else w.progress)==1.))
	await press(KEY_R)
func _ready(): set_process(false)
