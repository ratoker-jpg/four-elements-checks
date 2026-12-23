extends SceneTree
class World extends "res://main.gd":
	var sim
	func _ready():
		setup()
		stage("res://map_duel.json")
		effects=preload("res://vfx/movement.gd").new(self)
		if OS.get_cmdline_user_args()[2]=="keys29":
			set_process(false)
			check_input()
			return
		sim=preload("res://skirmish.gd").new()
		add_child(sim)
		sim.start(self,OS.get_cmdline_user_args()[2])
	func check_input():
		var fly=preload("res://fly.gd").new()
		add_child(fly)
		fly.start(self,"res://map_duel.json",true)
		var key=InputEventKey.new()
		key.pressed=true
		key.physical_keycode=KEY_B
		fly._input(key)
		var b=fly.battle
		var seen=[]
		b.died.connect(func(t): seen.append(t.get_instance_id()))
		var t=b.slots[0].t
		if b.drive.cars.size()!=24: push_error("population")
		b.move_to(t,Vector2(-54,-30))
		b.stop(t)
		if not b.drive.cars[t].hold: push_error("stop")
		b.attack(t,b.slots[12].t)
		if b.drive.cars[t].focus!=b.slots[12].t: push_error("attack")
		t.alive=false
		while b.tick<149: await get_tree().process_frame
		if seen.size()!=1 or b.slots[0].t!=null: push_error("death")
		while b.tick<152: await get_tree().process_frame
		if not is_instance_valid(b.slots[0].t): push_error("replacement")
		var lo=b.slots[0].t
		var hi=b.slots[12].t
		var scout=b.slots[1].t
		stand(lo,Vector2(-56,-31),Vector2.UP)
		stand(hi,Vector2(-56,-53),Vector2.DOWN)
		var prev=b.drive.cars
		b.drive.cars={lo:{},hi:{}}
		if b.combat.spotted(lo,hi): push_error("plateau visible without scout")
		stand(scout,Vector2(-47,-57),Vector2.LEFT)
		b.drive.cars[scout]={}
		if not b.combat.spotted(lo,hi): push_error("spotting failed")
		b.drive.cars=prev
		fly._input(key)
		if fly.battle!=null: push_error("B stop")
		await get_tree().process_frame
		fly._input(key)
		if fly.battle.drive.cars.size()!=24: push_error("B restart")
		fly._input(key)
		print("keys29 completed")
		get_tree().quit()

	func _process(_dt):
		if sim.film:
			for i in 12:
				sim.frame(1./60.)
				if sim.tick>2700: break
		else: sim.frame(1./30.)
func _initialize():
	root.add_child.call_deferred(World.new())
