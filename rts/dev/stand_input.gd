extends Control
# The mouse of the viewing platform, under the window: a click chooses a thing, a drag turns the camera round it,
# the wheel comes closer, the middle button shifts the view. Nothing of it gives orders in the match.
const DRAG=6.             # pixels: farther than this it is a drag, not a click
var stand
var from=Vector2.INF
var turned=false

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP

func _gui_input(e):
	if stand.dev.session==null: return
	var cam=stand.dev.session.cam
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
				if e.pressed:
					from=e.position
					turned=false
				else:
					if from!=Vector2.INF and not turned and e.button_index==MOUSE_BUTTON_LEFT:
						var key=stand.pick(e.position)
						if key!="": stand.choose(key)
					from=Vector2.INF
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					var step=1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
					cam.goal_size=clampf(cam.goal_size*pow(cam.book.zoom_step,step),cam.book.min_size,cam.book.max_size)
					cam.anchor=Vector3.INF
			MOUSE_BUTTON_MIDDLE:
				if e.pressed:
					stand.follow=false
					from=e.position
				else: from=Vector2.INF
	elif e is InputEventMouseMotion and from!=Vector2.INF:
		if e.button_mask&MOUSE_BUTTON_MASK_MIDDLE: cam.drag(-e.relative)
		elif turned or e.position.distance_to(from)>DRAG:
			turned=true
			stand.turn_by(e.relative)
	accept_event()
