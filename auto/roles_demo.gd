extends SceneTree
const Stand=preload("res://auto/roles_test.gd")
class Film extends Stand.World:
	const TAKES=[
		["flamethrower","wasp",3.,19,"Пламя   /   Налёт","После опустошения баллона Рейдер отходит и возвращается в бой."],
		["freeze","wasp",2.5,9,"Стужа   /   Круг","Следите за башней противника. Она отстаёт от лёгкого корпуса."],
		["isida","hunter",5.,8,"Тесла   /   Поддержка","Тесла держится за тяжёлым союзником и восстанавливает его прочность."],
		["railgun","hornet",7.,11,"Рельса   /   Выстрел от угла","После выстрела Корсар разрывает линию огня."],
		["shotgun","hunter",3.,10,"Картечь   /   Три выстрела","После третьего выстрела Страж отходит на перезарядку."],
		["ricochet","hunter",5.,8,"Рикошет   /   Отскок","Прямой путь закрыт. Снаряд летит к дальней скале."],
		["thunder","mammoth",8.,8,"Монолит   /   Первая линия","Тяжёлый танк держит позицию перед Рейдером."],
		["","",0.,30,"Автобой   /   Центр карты","Два отряда по 25 танков. Решения принимает игровой ИИ."]]
	var follow=Vector3.ZERO
	var zoom=12.
	func tests():
		hud=preload("res://auto/hud.gd").new()
		add_child(hud)
		hud.start(sim,{"cam":cam,"size":12.,"flight":false})
		hud.set_process(false)
		var layer=CanvasLayer.new()
		layer.layer=5
		add_child(layer)
		plate=ColorRect.new()
		layer.add_child(plate)
		plate.position=Vector2(0,916)
		plate.size=Vector2(1920,164)
		plate.color=Color("111c20ef")
		title=label_at(layer,Vector2(68,930),41,"ffda46")
		note=label_at(layer,Vector2(68,995),31,"f7f7ef")
		readout=label_at(layer,Vector2(65,40),30,"ffffff")
		next_take()
	func next_take():
		index+=1
		tick_no=0
		if index>=TAKES.size():
			get_tree().quit()
			return
		var row=TAKES[index]
		title.text="%02d   %s"%[index+1,row[4]]
		note.text=row[5]
		print("TAKE ",index)
		if index<7:
			scene(row[0],row[1],row[2],"twins" if index==1 else "smoky")
		else:
			for c in fight.crews.duplicate():
				fight.remove(c)
				sim.fleet.remove(c.m)
				c.tank.queue_free()
			for r in rocks: r.queue_free()
			sim.field.cover=base_cover
			sim.queue_free()
			sim=preload("res://auto/battle.gd").new()
			add_child(sim)
			sim.start(self,"bench",2)
			fight=sim.fight
			hud.battle=sim
	func _process(dt):
		super._process(dt)
		if index>=TAKES.size(): return
		if index==7:
			sim.frame(dt)
			zoom=36.-5.*sin(tick_no*PI/1800.)
			view(Vector3.ZERO,zoom,-53.,-22.+tick_no*.018)
			readout.text="Потери     зелёные  %d     фиолетовые  %d"%[sim.losses[0],sim.losses[1]]
		else:
			tick(dt)
			sim.clock+=dt
			sim.ticks+=1
			sim.flames(dt)
			sim.trail(dt)
			effects.finish(dt)
			var a=shooter.tank.position
			var b=target_unit.tank.position
			var mid=(a+b)*.5
			if other: mid=(a+b+other.tank.position)/3.
			if index==5: mid=centre
			var size=maxf(12.,maxf(absf(a.x-b.x)*.78+5.,absf(a.z-b.z)*1.25+7.))
			if index==6: size=maxf(19.,size)
			follow=mid if not tick_no else follow.lerp(mid,.075)
			zoom=size if not tick_no else lerpf(zoom,size,.085)
			view(follow+Vector3.UP*.15,zoom,-48.,5.)
			readout.text="Запас   %d%%"%roundi(shooter.tank.ammo()*100.)
		hud.fly.size=zoom
		hud.canvas.queue_redraw()
		tick_no+=1
		if tick_no>=TAKES[index][3]*60: next_take()
func _initialize(): root.add_child.call_deferred(Film.new())
