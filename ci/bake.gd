extends "res://rts/tests/kit.gd"
# One map built once with no picture, so that the checks find its numbers in cache/: ci/run_checks.py bake.
func _initialize(): go.call_deferred()

func go():
	await stage()
	open("duel")
	await close()
	print("END bake ",map_name)
	quit()
