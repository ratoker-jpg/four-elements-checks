extends SceneTree
const D=preload("res://rts/tests/bot_diagnostics.gd")
class Purse:
	var minerals=100.
	var elements=3.25
	var tier=1
	var diagnostic_ledger:Callable
	var stock=80.
	var mined=80.
	var brought=80.
	var dock_wait=0.
	var sep_wait=0.
	func used(): return 10
	func supply(): return 20
	func cap(): return 65
	func spare(): return 10
	func deficit(): return false
class View:
	var purse=Purse.new()
	var seen=[]
	var ghosts={}
	func of(_kind): return []
	func done(_kind): return []
	func known_power(): return 0.
class B:
	var diagnostic_note:Callable
	var diagnostic_order:Callable
	var team=0
	var view=View.new()
	var war={"state":"hold","wave":{},"aim":-1,"chosen":-1,"scout":-1,"raiders":{},"grab":{"pad":-1}}
	var base={"saving":70.,"energy_hold":0,"worker_hold":1,"stage":"no_room factory","why_":"opening","no_room":{"factory":30.},"tried":{},"spots":{"bad":{},"refused":{},"progress":{}}}
	var study={"title":"test","tastes":{}}
	var style="rush"
	var styles=[[0.,"rush"]]
	var level="medium"
class S:
	var clock=0.1
	var ticks=1
	var diagnostic_hq:Callable
	var diagnostic_worker:Callable
	var diagnostic_full:Callable
	var diagnostic_tank:Callable
	var diagnostic_isida:Callable
	var diagnostic_order_id=-1
	var diagnostic_bot_attempt_id=-1
	var purses=[Purse.new()]
	var units={}
	var sides=[{"faction":"green"}]
	var winner=-1
	var bases=[{"hp_left":3000.}]
	var fight={"aims":{},"diagnostic_full_tactics":Callable(),"diagnostic_maneuver":Callable()}
	var works={"build":{"plans":[]},"research":[null]}
	func units_of(_team): return []
func _initialize():
	var s=S.new()
	var b=B.new()
	var d=D.new(s,[b],OS.get_environment("DIAG_TEST_PATH"),{"seed":7,"sha":"1c575e3c9f91f56536fff123a20daa67574fc4fd"})
	b.diagnostic_note.call("make",["reserve","wasp","smoky",25,70])
	b.diagnostic_note.call("make",["reserve","wasp","smoky",25,70])
	b.diagnostic_note.call("make",["queue"])
	b.diagnostic_note.call("make_candidate",["Не хватает 2 элементов","viking","railgun",12])
	b.diagnostic_note.call("make_candidate",["Не хватает 2 элементов","viking","railgun",12])
	b.diagnostic_note.call("make_candidate",["allowed","viking","railgun",12])
	b.diagnostic_note.call("study_candidate",["conditions","open_viking",[{"what":"tier"}]])
	b.diagnostic_order.call([],{"type":"research"},false,{"done":[],"reason":""},"apm",{"minerals":100.})
	b.diagnostic_order.call([],{"type":"research"},false,{"done":[],"reason":""},"apm",{"minerals":100.})
	s.diagnostic_bot_attempt_id=1
	s.diagnostic_full.call("bot_order_attempt",0,"test",{"command":{"type":"train"}})
	s.diagnostic_order_id=1
	s.diagnostic_full.call("engine_order_request",0,"test",{"command":{"type":"train"}})
	s.diagnostic_full.call("engine_order_result",0,"test",{"done":[],"reason":"test"})
	s.diagnostic_order_id=-1
	s.diagnostic_full.call("bot_order_outcome",0,"test",{"accepted":[],"reason":"test"})
	s.diagnostic_bot_attempt_id=-1
	s.diagnostic_full.call("predicate",0,"test",{"site":"bot:192:1","result":false})
	s.diagnostic_full.call("predicate",0,"test",{"site":"bot:192:1","result":false})
	var target={"id":1,"team":0,"hp_left":2980.}
	s.diagnostic_hq.call("damage",target,20.,null)
	s.clock=0.2
	s.ticks=2
	target.hp_left=2970.
	s.diagnostic_hq.call("damage",target,10.,null)
	s.clock=1.2
	s.ticks=3
	target.hp_left=2972.
	s.diagnostic_hq.call("repair",target,2.,{"team":0,"seat":0})
	d.finish()
	quit()
