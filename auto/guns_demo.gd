extends SceneTree
# Fixed stands keep the targets still. Gun timing, damage, bars and particles
# use the same path as auto battle. Preview samples each scene without recording.
class World extends "res://main.gd":
	const KEYS=["flamethrower","freeze","isida","shotgun","twins","ricochet","smoky","thunder","vulcan","railgun"]
	const TITLES=["Пламя","Стужа","Тесла","Картечь","Близнецы","Рикошет","Гвоздь","Фугас","Шквал","Рельса"]
	const NOTES=["За шесть секунд баллон пустеет. Пауза возвращает заряд.","Стужа тушит союзника. У противника нарастает иней.","Половина нанесённого урона возвращается зелёному танку.","Три выстрела. Обойма заряжается только после третьего.","Шары гаснут на пределе дальности. Замедленная съёмка.","Снаряд огибает укрытие с отскоком от скалы. Замедленная съёмка.","После обычного попадания шанс критического выстрела растёт.","Взрыв задевает стрелка и обе цели. Союзник в безопасности.","После семи секунд огня танк перегревается и теряет прочность.","Один выстрел пробивает оба корпуса. Затем пушка перезаряжается."]
	var sim
	var fight
	var hud
	var title
	var note
	var readout
	var plate
	var centre
	var shooter
	var target_unit
	var other
	var key
	var index=-1
	var tick_no=0
	var preview=false
	var bank_only=false
	var rocks=[]
	var base_cover
	var samples=[]
	func label_at(parent,pos,font_size,ink):
		var l=Label.new()
		parent.add_child(l)
		l.position=pos
		l.add_theme_font_size_override("font_size",font_size)
		l.add_theme_color_override("font_color",Color(ink))
		l.add_theme_constant_override("outline_size",5)
		l.add_theme_color_override("font_outline_color",Color("101915cf"))
		return l
	func _ready():
		preview="preview" in OS.get_cmdline_user_args()
		bank_only="bank_only" in OS.get_cmdline_user_args()
		setup()
		mode="fly"
		stage("res://map_duel.json")
		effects=preload("res://vfx/movement.gd").new(self)
		sim=preload("res://auto/battle.gd").new()
		add_child(sim)
		sim.start(self,"parade")
		fight=sim.fight
		base_cover=sim.field.cover.duplicate()
		var best=-INF
		for x in range(-65,66,2):
			for z in range(-65,66,2):
				var p=Vector2(x,z)
				var room=sim.field.space(p)
				if room>best and map.height_at(p)<1. and map.height_at(p)>=0.:
					centre=Vector3(x,map.height_at(p),z)
					best=room
		print("SET ",centre," room ",best)
		hud=preload("res://auto/hud.gd").new()
		add_child(hud)
		hud.start(sim,{"cam":cam,"size":10.,"flight":false})
		hud.set_process(false)
		var layer=CanvasLayer.new()
		layer.layer=5
		add_child(layer)
		plate=ColorRect.new()
		layer.add_child(plate)
		plate.position=Vector2(0,904)
		plate.size=Vector2(1920,176)
		plate.color=Color("111c20ed")
		title=label_at(layer,Vector2(76,921),43,"ffda46")
		note=label_at(layer,Vector2(76,991),34,"f7f7ef")
		readout=label_at(layer,Vector2(75,44),32,"ffffff")
		next()
	func unit(k,x,z,team=1):
		var t=sim.make_tank(team,["hunter",k,3,3])
		t.max_hp=850.
		t.hp=t.max_hp
		var c=sim.enlist(t,team,Vector2(centre.x+x,centre.z+z),Vector2.RIGHT if team==0 else Vector2.LEFT)
		c.hold=true
		return c
	func stone(x,z,r):
		var n=MeshInstance3D.new()
		n.mesh=Shapes.stone(0)
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		n.material_override=mat
		add_child(n)
		n.position=centre+Vector3(x,0,z)
		n.scale=Vector3.ONE*r
		rocks.append(n)
		var g=sim.field
		for i in range(-3,4):
			for j in range(-3,4):
				var ix=roundi((n.position.x-g.ox)*2)+i
				var iz=roundi((n.position.z-g.oz)*2)+j
				if absf(i)*.5<r and absf(j)*.5<r: g.cover[iz*g.gx+ix]=centre.y+r*1.35
	func next():
		if index>=0: print("SCENE ",key," hp ",shooter.tank.hp," target ",target_unit.tank.hp," heat ",shooter.tank.heat)
		for c in fight.crews.duplicate():
			fight.remove(c)
			sim.fleet.remove(c.m)
			c.tank.queue_free()
		for r in rocks: r.queue_free()
		rocks.clear()
		samples.clear()
		sim.field.cover=base_cover.duplicate()
		index=5 if bank_only else index+1
		tick_no=0
		if index==KEYS.size():
			key="samples"
			title.text="Температура корпуса"
			note.text="Слева направо — от слабого эффекта до полного нагрева и заморозки."
			for sign_value in [1,-1]:
				for i in 6:
					var v=unit("smoky",(i-2.5)*3.95,-sign_value*2.,0)
					v.tank.rotation.y=-PI*.7
					v.tank.heat=sign_value*(i+1)/6.
					samples.append(v)
					fight.thermal(v,0.)
			shooter=samples[0]
			target_unit=samples[1]
			readout.text="Нагрев    /    Охлаждение"
			return
		if index>KEYS.size():
			get_tree().quit()
			return
		key=KEYS[index]
		title.text="%02d   /   10      %s    ·    M3"%[index+1,TITLES[index]]
		note.text=NOTES[index]
		var span=2.2 if key=="thunder" else (5. if key in ["railgun","ricochet"] else 3.6)
		var z=2. if key=="ricochet" else 0.
		readout.modulate=Color.WHITE
		shooter=unit(key,-span,z,0)
		target_unit=unit("smoky",span,z,0 if key=="freeze" else 1)
		var t=shooter.tank
		other=null
		match key:
			"freeze":
				target_unit.tank.heat=1.
				target_unit.tank.burn_rate=Tank.rules.self_dps
				target_unit.tank.rotation.y=PI*.5
				other=unit("smoky",span,-3.6)
				other.tank.heat=-.75
			"isida": t.hp=240.
			"twins": target_unit.tank.position.z-=3.7
			"thunder":
				other=unit("smoky",span,-3.)
				unit("smoky",-span,-3.,0)
				t.max_hp=360.
				t.hp=t.max_hp
			"vulcan":
				t.max_hp=210.
				t.hp=t.max_hp
				target_unit.tank.max_hp=1200.
				target_unit.tank.hp=1200.
			"railgun": other=unit("smoky",0,0)
			"ricochet":
				stone(0,2.,1.4)
				stone(0,-3.5,1.8)
	func _process(dt):
		super._process(dt)
		if index>KEYS.size(): return
		var reps=6 if preview else 1
		for i in reps:
			simulate()
			tick_no+=1
		hud.canvas.queue_redraw()
		if preview and tick_no in [60,300,522]:
			var file="D:/Temp/rts30/scene%d_%d.jpg"%[index,tick_no]
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(file,.9)
		if tick_no>=(360 if key=="samples" else 540):
			if bank_only:
				print("BANK target HP ",target_unit.tank.hp)
				get_tree().quit()
			else: next()
	func simulate():
		var sec=tick_no/60.
		var dt=1./60.
		if key=="samples":
			fight.fx._process(dt)
			view(centre,15.2-sec*.1,-48.,0.)
			return
		if key in ["twins","ricochet"]: dt*=.105
		if key=="vulcan": dt*=1.24
		var t=shooter.tank
		var heal=key=="freeze" and sec<2.6
		var u=other.tank if key=="freeze" and not heal else target_unit.tank
		var aim=fight.body(u)
		if key=="ricochet": aim=centre+Vector3(0,t.height,-1.85)
		if key=="twins" and sec<4.5: aim=centre+Vector3(12,t.height,0)
		var local=t.visual.global_basis.orthonormalized().inverse()*(aim-t.turret.global_position)
		t.turret.rotation.y=atan2(-local.x,-local.z)
		t.turret.rotation.x=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
		if key in ["railgun","ricochet","twins"]: t.turret.rotation.x=-.035
		for c in fight.crews:
			c.tank.advance_gun(dt)
			fight.thermal(c,dt)
		var on=sec>.34 and u.alive
		if key=="flamethrower" and sec>6.42: on=false
		if key=="vulcan" and sec>8.35: on=false
		if key=="railgun": u=other.tank
		if key=="shotgun" and sec>6.: on=false
		if key=="smoky" and t.crit==100.: readout.modulate=Color("ffda46")
		fight.fire_at(shooter,u,on,heal,dt)
		fight.advance(dt)
		fight.fx._process(dt)
		effects.finish(dt)
		var size=11.6 if key in ["ricochet","railgun","twins"] else 9.
		view(centre+Vector3(0,.35,(-1.35 if key in ["thunder","freeze","twins"] else 0.)),size-.42*sec/9.,-43.,9.-sec*1.6)
		readout.text="Прочность  %d / %d      •      Запас  %d%%      •      Температура  %+d%%"%[ceili(t.hp),t.max_hp,roundi(t.ammo()*100.),roundi(t.heat*100.)]
func _initialize(): root.add_child.call_deferred(World.new())
