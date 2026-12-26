extends Node
# The sounds of the interface, in the menu and in a match: UiSound.play("ui_press"). Its own few voices.
const Bank=preload("res://rts/sound/bank.gd")
const Voices=preload("res://rts/sound/voices.gd")
static var node:Node
var voices

static func get_node_()->Node:
	if not is_instance_valid(node):
		var tree=Engine.get_main_loop() as SceneTree
		if tree==null: return null
		node=(load("res://rts/sound/ui_sound.gd") as GDScript).new()
		tree.root.add_child.call_deferred(node)
	return node

static func play(name:String):
	var n=get_node_()
	if n==null: return
	if n.is_inside_tree(): n.sound(name)
	else: n.sound.call_deferred(name)

func _init():
	name="UiSound"
	process_mode=Node.PROCESS_MODE_ALWAYS
	Bank.buses()
	voices=Voices.new(int(Bank.cfg().voices.interface))
	add_child(voices)

func sound(what:String): voices.play(what)
func _process(dt): voices.tick(dt)
