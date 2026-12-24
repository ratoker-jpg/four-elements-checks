extends SceneTree
const Stand=preload("res://auto/roles_test.gd")
class Film extends Stand.World:
	const GUNS=["flamethrower","freeze","isida","railgun"]
	const NAMES=["Огнемёт","Фриз","Изида","Рельса"]
	var subject
	var focus=Vector3.ZERO
	var previous=-1
	var last_fire=-100
	func _ready():
		setup()
		mode="fly"
		stage("res://map_duel.json")
		effects=preload("res://vfx/movement.gd").new(self)
		sim=preload("res://auto/battle.gd").new()
		add_child(sim)
		sim.start(self,"bench",2)
		fight=sim.fight
		var layer=CanvasLayer.new()
		add_child(layer)
		plate=ColorRect.new()
		layer.add_child(plate)
		plate.position=Vector2(50,892)
		plate.size=Vector2(930,138)
		plate.color=Color("111c20e8")
		title=label_at(layer,Vector2(80,903),37,"ffda46")
		note=label_at(layer,Vector2(80,960),31,"f7f7ef")
		readout=label_at(layer,Vector2(943,432),42,"ffda46")
		readout.text="▼"
	func action(c):
		if c.state=="withdraw": return "Уходит в укрытие"
		if c.state=="reload": return "Восстанавливает запас"
		if index==3 and c.tank.charge>=0.: return "Заряжает выстрел"
		if c.firing: last_fire=tick_no
		if c.friend and tick_no-last_fire<10: return "Лечит союзника" if index==2 else "Помогает союзнику"
		if c.friend and index==2: return "Заходит за союзника"
		if c.foe and c.clear:
			if index==3 and c.tank.cooldown>0.: return "Перезаряжается"
			if c.tank.position.distance_to(c.foe.position)>c.tank.weapon_range: return "Сближается с целью"
			return "Ведёт огонь" if tick_no-last_fire<10 else "Целится"
		return "Ищет цель"
	func _process(dt):
		super._process(dt)
		sim.frame(dt)
		index=tick_no/780
		if index!=previous or not subject or not fight.crews.has(subject):
			previous=index
			last_fire=-100
			subject=null
			var best=-INF
			for c in fight.crews:
				if c.tank.turret_type!=GUNS[index]: continue
				var score=c.tank.hp/c.tank.max_hp+(2. if c.clear else 0.)-c.m.p.length()*.025
				if score>best:
					subject=c
					best=score
			if subject: focus=subject.tank.position
			print("FOLLOW ",index," ",tick_no," ",subject!=null)
		if subject:
			var t=subject.tank
			focus=focus.lerp(t.position,.14)
			view(focus,15.5,-50.,-18.)
			readout.position=cam.unproject_position(t.position+Vector3.UP*t.height)-Vector2(21,69)
			title.text="%s    /    %s    ·    М%d"%[NAMES[index],t.hull_type.capitalize(),t.turret_mod]
			note.text="%s     ·     Прочность %d%%"%[action(subject),roundi(t.hp*100./t.max_hp)]
		else:
			view(Vector3.ZERO,32.,-55.,-18.)
			title.text=NAMES[index]
			note.text="Ожидание подкрепления"
		readout.visible=subject!=null
		tick_no+=1
		if tick_no>=3120: get_tree().quit()
func _initialize(): root.add_child.call_deferred(Film.new())
