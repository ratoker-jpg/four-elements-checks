extends Control
# A tank is put by a click: while this lies over the field, under the plates of the game, the left button puts and the
# right one gives up. The wheel and the middle button go on to the game.
const Look=preload("res://rts/ui/skin.gd")
var dev
var on=false
var at=Vector2.ZERO

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	visible=false

func _gui_input(e):
	if dev.session==null: return
	var controls=dev.session.controls
	if e is InputEventMouse: at=e.position
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed: dev.place(controls.ground_at(e.position))
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
		if e.pressed: dev.act("place_off")
	else: controls._unhandled_input(e)
	accept_event()

func _process(_d): if visible: queue_redraw()

func _draw():
	if dev.session==null: return
	var p=dev.session.controls.ground_at(at)
	if p==null: return
	var why=dev.why_not(p)
	var c=Color(.35,1.,.45) if why=="" else Color(1.,.35,.3)
	var ring=PackedVector2Array()
	for i in 33:
		var q=p+Vector2.from_angle(TAU*i/32.)*2.2
		ring.append(dev.session.cam.project(dev.shell.world.place(q)))
	draw_polyline(ring,c,3.,true)
	var words=why if why!="" else "Щелчок: поставить"
	var spot=at+Vector2(22,30)
	var f=Look.font(700)
	draw_string_outline(f,spot,words,HORIZONTAL_ALIGNMENT_LEFT,-1,18,6,Color(0,0,0,.85))
	draw_string(f,spot,words,HORIZONTAL_ALIGNMENT_LEFT,-1,18,c)
