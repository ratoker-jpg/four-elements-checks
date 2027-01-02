extends Control
# The mouse of the viewing platform, under the window: a click chooses a thing, a drag turns the camera round it,
# the wheel comes closer, the middle button shifts the view. Nothing of it gives orders in the match.
const Look=preload("res://rts/ui/skin.gd")
const DRAG=6.             # pixels: farther than this it is a drag, not a click
var stand
var from=Vector2.INF
var turned=false

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP

# Over a thing that still has its look of before, a word says so.
func _draw():
	if not stand.on or stand.dev.session==null: return
	var screen=stand.dev.session.cam.screen()
	var k=screen.y/1080.
	var font=Look.font(700)
	var high=int(17.*k)
	var plate=StyleBoxFlat.new()
	plate.bg_color=Color(.05,.08,.09,.78)
	plate.set_corner_radius_all(int(9.*k))
	for t in stand.things:
		var words:String=stand.old(t) if t.hidden.is_empty() else ""
		if words=="": continue
		var at:Vector2=stand.top_of(t)-Vector2(0,10.*k)
		var wide=font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,high).x+20.*k
		var box=Rect2(at.x-wide*.5,at.y-28.*k,wide,28.*k)
		if box.end.x>screen.x-stand.taken() or box.position.x<0. or box.position.y<0. or box.end.y>screen.y: continue
		draw_style_box(plate,box)
		draw_string(font,Vector2(box.position.x+10.*k,box.position.y+20.*k),words,HORIZONTAL_ALIGNMENT_LEFT,-1,high,Color("f3f9fa"))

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
					cam.goal_size=clampf(cam.goal_size*pow(cam.book.zoom_step,step),minf(cam.goal_size,stand.nearest()),cam.book.max_size)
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
