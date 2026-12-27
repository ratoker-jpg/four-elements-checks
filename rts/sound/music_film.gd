extends Node
# The film of brief 88: RTS_MUSIC=1, auto/run.ps1 sound_film. The base under a calm track, a fight breaks out,
# the battle track comes in, the fight ends and after the quiet the calm one returns from where it stopped.
const FPS=30
const FIGHT_AT=18.
const PEACE_AT=50.
const ENDS_AT=86.
# work is heard up close only (sound.json "work"): the base is shown from near
const NEAR=16.
const HARVEST_AT=10.
var film
var sim
var cam
var music
var me:=0
var n:=0
var was:=""
var home:Vector2
var foes=[]
var ours=[]

func start(scene):
	film=scene
	sim=film.sim
	cam=film.session.cam
	me=sim.player
	music=film.shell.find_child("Music",false,false)
	home=sim.bases[me].at+sim.bases[me].get_meta("front")*8.
	cam.look_at_point(home,true)
	cam.size=NEAR
	cam.goal_size=NEAR
	sim.purses[me].earn(600.)
	film.title.text="Спокойная музыка: база"
	var builders=sim.units_of(me).filter(func(u): return u.kind=="builder")
	if builders:
		var works=sim.works
		var origin=works.build.cell_of(sim.bases[me].at+sim.bases[me].get_meta("front")*16.)
		for r in range(0,8):
			var spots=[]
			for x in range(-r,r+1):
				for y in range(-r,r+1):
					if works.build.can_build(me,"powerplant",origin+Vector2i(x,y),-1.,false)=="": spots.append(origin+Vector2i(x,y))
			if spots:
				sim.orders.issue(me,[builders[0]],{"type":"build","what":"powerplant","cell":spots[0]})
				home=works.build.centre(spots[0])
				cam.look_at_point(home,true)
				break
	film.title.position=Vector2(240,90)
	film.title.size=Vector2(800,42)
	set_process(true)

func fight():
	var across:Vector2=cam.right()
	var deep:Vector2=cam.down()
	var at:Vector2=film.field_
	for i in 4:
		var foe=sim.spawn_tank(1-me,["viking",["smoky","thunder","twins","smoky"][i],1,1],at+across*7.+deep*(i*4.-6.),-across)
		sim.drill.start(foe,{"type":"hold"})
		foe.body.max_hp=2500.
		foe.body.hp=2500.
		foes.append(foe)
		var u=sim.spawn_tank(me,["viking",["railgun","thunder","shotgun","ricochet"][i],1,1],at-across*7.+deep*(i*4.-6.),across)
		sim.drill.start(u,{"type":"hold"})
		u.body.max_hp=4000.
		u.body.hp=4000.
		ours.append(u)
	cam.look_at_point(at,false)
	cam.goal_size=26.
	film.title.text="Начался бой"

# the harvester digging, then back to it when the fight is over
func harvest():
	var found=sim.units_of(me).filter(func(u): return u.kind=="harvester")
	if found: cam.look_at_point(found[0].pos(),false)

func _process(_dt):
	var t:=float(n)/FPS
	n+=1
	if n==int(HARVEST_AT*FPS): harvest()
	if n==int(FIGHT_AT*FPS): fight()
	if n==int(PEACE_AT*FPS):
		for u in foes:
			if u.body.alive: sim.fight.damage(u.body,1e7,null)
		film.title.text="Бой кончился"
	if music.mood!=was:
		was=music.mood
		print("END mood ",was," at %.1f s, calm %.1f s, battle %.1f s"%[t,music.decks.calm.at,music.decks.battle.at])
		if t>FIGHT_AT and was=="battle": film.title.text="Боевая музыка"
		if t>PEACE_AT and was=="calm":
			film.title.text="Снова спокойная, с того же места"
			harvest()
			cam.goal_size=NEAR
	if n>=int(ENDS_AT*FPS):
		print("END music film, tracks ",JSON.stringify(music.history))
		get_tree().quit()
