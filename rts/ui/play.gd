extends Node

func _ready():
	preload("res://rts/ui/game.gd").start.call_deferred(get_tree(),true)
