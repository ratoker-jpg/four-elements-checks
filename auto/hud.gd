extends CanvasLayer
# What the spectator sees over the picture: one line a side, health of the damaged, a card under the cursor.
var battle
var fly
var canvas=Control.new()
var lines=[]
var card=Label.new()
var font
const INK=[Color("7dff6e"),Color("cf9bff")]
const HULL_NAMES=preload("res://rts/names.gd").HULLS
const GUN_NAMES=preload("res://rts/names.gd").GUNS
var fps=60.
var left=0.

func start(b,f):
	battle=b
	fly=f
	layer=3
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(bars)
	add_child(canvas)
	var k=get_window().size.y/1080.
	for i in 3: lines.append(Label.new())
	for l in lines+[card]:
		add_child(l)
		l.add_theme_font_size_override("font_size",int(19*k))
		l.add_theme_color_override("font_outline_color",Color(0,0,0,.8))
		l.add_theme_constant_override("outline_size",int(6*k))
	for i in 3:
		lines[i].set_anchors_and_offsets_preset([Control.PRESET_TOP_LEFT,Control.PRESET_TOP_RIGHT,Control.PRESET_CENTER_TOP][i])
		lines[i].grow_horizontal=[Control.GROW_DIRECTION_END,Control.GROW_DIRECTION_BEGIN,Control.GROW_DIRECTION_BOTH][i]
		lines[i].position.y=10*k
	lines[0].offset_left=18*k
	lines[1].offset_right=-18*k
	lines[0].add_theme_color_override("font_color",INK[0])
	lines[1].add_theme_color_override("font_color",INK[1])

func _process(dt):
	fps=lerpf(fps,1./maxf(dt,.0001),.04)
	canvas.queue_redraw()
	left-=dt
	if left>0.: return
	left=.2
	visible=fly.loud
	if not visible: return
	for team in 2:
		var tanks=battle.fight.crews.filter(func(c): return c.team==team).size()
		var t="%s   танки %d"%[["ЗЕЛЁНЫЕ","ФИОЛЕТОВЫЕ"][team],tanks]
		if battle.get("sides"):
			var s=battle.sides[team]
			t+="   рабочие %d   минералы %d   элементы %d"%[s.harvesters.size()+int(s.builder!=null),s.eco.minerals,s.eco.elements]
		t+="   подбито врагов %d"%battle.losses[1-team]
		lines[team].text=t
	lines[2].text="%d:%02d%s%s   %d к/с"%[int(battle.clock)/60,int(battle.clock)%60,"" if battle.rate==1. else "   ×"+str(battle.rate).trim_suffix(".0"),"   ПАУЗА" if battle.paused else "",roundi(fps)]
	if battle.mode=="film": lines[2].text=lines[2].text.get_slice("   %d к/с"%roundi(fps),0)
	var c=under() if battle.mode!="film" else null
	card.visible=c!=null
	if c==null: return
	card.position=(fly.mouse+Vector2(22,14)).clamp(Vector2.ZERO,Vector2(get_window().size)-Vector2(350,125))
	card.add_theme_color_override("font_color",INK[c.team])
	card.text="%s M%d\n%s M%d\nпрочность %d из %d · подбил %d"%[HULL_NAMES[c.tank.hull_type],c.tank.hull_mod,GUN_NAMES[c.tank.turret_type],c.tank.turret_mod,ceili(c.tank.hp),c.tank.max_hp,c.kills]
	card.text+="\nЗапас %d%%   Температура %+d%%"%[roundi(c.tank.ammo()*100.),roundi(c.tank.temperature()*100.)]

func under():
	var best=null
	var near=54.*get_window().size.y/1080.*clampf(26./fly.size,.45,2.)
	for c in battle.fight.crews:
		var v=c.tank.position+Vector3.UP
		if fly.cam.is_position_behind(v): continue
		var d=fly.cam.unproject_position(v).distance_to(fly.mouse)
		if d<near:
			near=d
			best=c
	return best

func bars():
	if not visible: return
	var screen=Rect2(Vector2(-60,-60),canvas.size+Vector2(120,120))
	var k=canvas.size.y/1080.
	for c in battle.fight.crews:
		var share=c.tank.hp/c.tank.max_hp
		if share<=0.: continue
		var v=c.tank.position+Vector3.UP*2.5
		if fly.cam.is_position_behind(v): continue
		var p=fly.cam.unproject_position(v)
		if not screen.has_point(p): continue
		var w=clampf(1150./fly.size if not fly.flight else 1500./fly.cam.position.distance_to(v),28.,90.)*k
		var h=clampf(w*.09,3.,5.)
		if battle.mode=="parade":
			w=205.
			h=11.
		canvas.draw_rect(Rect2(p-Vector2(w*.5+1,h+1),Vector2(w+2,h+2)),Color(0,0,0,.6))
		canvas.draw_rect(Rect2(p-Vector2(w*.5,h),Vector2(w*share,h)),Color("ff5246"))
		canvas.draw_rect(Rect2(p-Vector2(w*.5+4,h+1),Vector2(3,h+2)),INK[c.team])
		if c.team!=0: continue
		var at=p+Vector2(-w*.5,2)
		canvas.draw_rect(Rect2(at-Vector2.ONE,Vector2(w+2,h+1)),Color("19140d"))
		canvas.draw_rect(Rect2(at,Vector2(w*c.tank.ammo(),h-1)),Color("ffda32"))
		if c.tank.turret_type=="shotgun":
			for i in [1,2]: canvas.draw_rect(Rect2(at+Vector2(roundf(w*i/3.),0),Vector2(2,h)),Color("19140d"))
