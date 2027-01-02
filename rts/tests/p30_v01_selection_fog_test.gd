extends "res://rts/tests/kit.gd"
# Native session/UI/marks; controlled sight callback, no match simulation.
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()

func go():
	await stage()
	open("duel")
	var own_hq=hq(0)
	var other=hq(1)
	var blocked=[false]
	sim.eyes_open=false
	sim.sight=func(_team,_u): return not blocked[0]
	s.selection.set_units([own_hq])
	s.selection.assign(2)
	s.selection.set_units([other])
	ok("visible foreign card and ring",s.selection.picked==[other] and s.ui.state.selected.size()==1 and s.marks.rings.has(other))
	var ring=s.marks.rings.get(other)
	blocked[0]=true
	# UI refreshed before another display tick: no live card, and the ring is hidden now.
	s.ui.refresh()
	ok("hidden foreign cleared before card read",s.selection.picked.is_empty() and s.selection.sub=="" and s.ui.state.selected.is_empty())
	ok("hidden ring detached and hidden",not s.marks.rings.has(other) and (not is_instance_valid(ring) or not ring.visible))
	s.selection.set_units([other])
	ok("hidden foreign cannot be selected directly",s.selection.picked.is_empty())
	blocked[0]=false
	s.selection.set_units([other])
	blocked[0]=true
	s.marks.update(0.)
	ok("marks tick clears foreign and UI",s.selection.picked.is_empty() and not s.marks.rings.has(other) and s.ui.state.selected.is_empty())
	ok("own saved group preserved",s.selection.recall(2) and s.selection.picked==[own_hq])
	s.ui.refresh()
	ok("own selection stays in fog",s.selection.picked==[own_hq] and s.ui.state.own)
	sim.eyes_open=true
	s.selection.set_units([other])
	s.ui.refresh()
	ok("explicit open view still inspects foreign",s.selection.picked==[other] and s.ui.state.selected.size()==1)
	sim.eyes_open=false
	s.ui.refresh()
	ok("closing open view clears foreign",s.selection.picked.is_empty())
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
