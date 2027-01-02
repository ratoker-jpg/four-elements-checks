extends "res://rts/tests/kit.gd"
# The minimap drags the camera only while the left button is really held.
class Hud extends RefCounted:
	var k:=1.
	var looks:=0
	func map_look(_p): looks+=1
	func map_order(_p,_shift): return false
	func tip(_pane,_data): pass
class Map extends RefCounted:
	var org:=Vector2.ZERO
	var gx:=10
	var gz:=10
func _initialize(): go.call_deferred()
func go():
	var m=preload("res://rts/ui/minimap.gd").new()
	var hud=Hud.new()
	m.hud=hud
	m.map=Map.new()
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=m.centre
	m._gui_input(click)
	ok("a click moves the camera",hud.looks==1 and m.dragging)
	var move=InputEventMouseMotion.new()
	move.position=m.centre+Vector2(20,0)
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	m._gui_input(move)
	ok("with the button held it drags",hud.looks==2)
	move.button_mask=0
	m._gui_input(move)
	ok("released outside the window: the camera stays",hud.looks==2 and not m.dragging,str(hud.looks))
	for key in ["land","marks","tokens","frame","ping","blips","ears"]:
		if not m.get(key).get_parent(): m.get(key).free()
	m.free()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
