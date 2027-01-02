extends Node
# One running duel as the player has it: the match, the camera, the controls, the feedback.
const Match=preload("res://rts/match.gd")
const Selection=preload("res://rts/selection.gd")
const Camera=preload("res://rts/camera.gd")
const Pick=preload("res://rts/pick.gd")
const Controls=preload("res://rts/controls.gd")
const Marks=preload("res://rts/marks.gd")
const UiState=preload("res://rts/ui_state.gd")
const Ghost=preload("res://rts/ghost.gd")
var ghost
var stage
var sim
var selection
var cam
var controls
var marks
var ui
var text:Label
var left=0.
var camera_apart=false    # the window of the developer moves the camera by real seconds, whatever the speed of the match
var day_mode=""           # "cycle", "day", "night"; empty: as the rules say. Set before start()
var sky                   # the light of the hours, only with a picture
var headless=DisplayServer.get_name()=="headless"

# `sides`: who plays (see match.gd); empty leaves every seat of the map to the rules.
func start(main,kind:String,seed_add:=0,sides:=[]):
	stage=main
	sim=Match.new()
	sim.day_mode=day_mode
	add_child(sim)
	if not sides.is_empty(): sim.sides=sides
	sim.start(main,kind,seed_add)
	var keys=Controls.load_keys()
	cam=Camera.new()
	add_child(cam)
	cam.start(main,sim.book.camera,keys)
	if not headless:
		sky=preload("res://rts/sky.gd").new()
		add_child(sky)
		sky.start(main,sim)
		var spots=preload("res://rts/contact.gd").new()
		add_child(spots)
		spots.start(sim)
		preload("res://rts/dressing/dressing.gd").follow(main,sim)      # what tanks crush on the way
		preload("res://rts/perk_parts.gd").listen(sim)      # what the halves of the laboratory look like on the tanks
	selection=Selection.new(sim,sim.player)
	controls=Controls.new()
	add_child(controls)
	controls.start(sim,selection,cam,Pick.new(sim,cam),keys)
	marks=Marks.new()
	add_child(marks)
	marks.start(sim,selection,controls,cam)
	ghost=Ghost.new()
	add_child(ghost)
	ghost.start(sim,selection,controls)
	ui=UiState.new(sim,selection,controls)
	preload("res://rts/sound/match_sound.gd").attach(self)
	selection.changed.connect(ui.refresh)
	controls.mode_changed.connect(func(_m): ui.refresh())
	bottom_line()
	# the line at the bottom is for a match without plates: with them nobody sees it
	ui.changed.connect(func(_state): if text.get_parent().visible: text.text=ui.line())
	var hq=sim.bases[sim.player]
	var front:Vector2=hq.get_meta("front")
	var army=sim.units_of(sim.player).filter(func(u): return u.combat())
	var at=hq.at+front*10.
	if sim.sandbox and army:
		at=Vector2.ZERO
		for u in army: at+=u.pos()
		at/=army.size()
	cam.look_at_point(at,true)
	ui.refresh()

# Temporary: the real interface is made by another brief and reads ui_state.
func bottom_line():
	var layer=CanvasLayer.new()
	layer.layer=3
	add_child(layer)
	text=Label.new()
	layer.add_child(text)
	var k=get_window().size.y/1080.
	text.add_theme_font_size_override("font_size",int(maxf(12.,18*k)))
	text.add_theme_color_override("font_color",Color(1,1,.95))
	text.add_theme_color_override("font_outline_color",Color(0,0,0,.8))
	text.add_theme_constant_override("outline_size",int(6*k))
	text.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	text.grow_vertical=Control.GROW_DIRECTION_BEGIN
	text.offset_bottom=-12*k
	text.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.offset_left=60*k
	text.offset_right=-60*k

# A bot of the tournament that has not answered yet slows or holds the match (rts/tournament/live.gd); the picture goes on.
func paced(dt:float)->float:
	if sim.paused: return dt
	for bot in sim.get_meta("bots",[]): dt=bot.allow(dt,sim.rate,Engine.time_scale)
	return dt
func close_bots():
	if sim:
		for bot in sim.get_meta("bots",[]): bot.close_bot()
func _exit_tree(): close_bots()

func advance(dt:float):
	sim.frame(paced(dt))
	if not camera_apart: cam.update(minf(dt,.1))
	controls.tick(dt)
	marks.update(dt)
	ghost.update()
	left-=dt
	if left<=0.:
		left=.1
		ui.refresh()

func _process(dt):
	if sim: advance(dt)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and controls: controls.release()

func finish():
	preload("res://rts/perk_parts.gd").deaf()
	set_process(false)          # what it moves is freed below, a last frame must not touch it
	if controls and controls.siting: controls.siting.stop()
	if sky: sky.finish()
	close_bots()
	sim.finish()
	queue_free()
