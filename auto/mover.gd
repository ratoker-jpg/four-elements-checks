extends RefCounted
# Driving state of one machine: a tank or a worker.
var body:Node3D
var tank:Tank          # null for a worker
var team=0
var p:Vector2
var dir:=Vector2.DOWN
var v:Vector2          # ground velocity of the last step
var half_w:=1.
var half_l:=1.4
var keep:=1.4           # clearance to walls
var mass:=3000.
var top:=6.             # speed limits
var turn:=2.
var accel:=5.
var speed:=0.           # of a worker, signed
var spin:=0.
# orders
var goal:=Vector2.INF
var arrive:=1.5
var arrived:=true
var lane:=0.            # -1 left edge of the corridor .. 1 right edge
var slow:=1.            # cruise factor
var path:PackedVector2Array
var at=0
var due:=true           # a path is wanted
var pinned:=false       # docking: moved only by its owner, others give way
# steering, refreshed several times a second
var left:=0.
var wish:=Vector2.ZERO
var aim:=Vector2.ZERO     # the same, smoothed: what the hull really turns to
var cap:=0.
var back:=false
var near=[]
var anchor:Vector2
var ahead:=Vector2.INF   # the point it steers for, smoothed
var wait:=0.
var detour:=0.
var detour_to:Vector2
var jammed:=false
var convoy=null           # drives in a column
var onward=[]             # what was left of the road when it fell apart
var face:=Vector2.ZERO  # where to look while standing
var why:=""
var held:=false            # waits at a dock for the way to clear
var anchored:=false        # holds its position: nobody shoves it, it steps aside for nobody
var diagnostic_motion:Callable
var stake:=Vector2.ZERO    # the place an anchored one holds

func go(to:Vector2,close:=1.5):
	if arrived and p.distance_squared_to(to)<close*close: return
	if goal.is_finite() and goal.distance_squared_to(to)<1. and not arrived:
		arrive=close
		return
	if diagnostic_motion.is_valid(): diagnostic_motion.call("goal_changed",{"from":goal,"to":to,"arrival":close,"pos":p,"previous_arrived":arrived,"prior_reason":why})
	goal=to
	arrive=close
	arrived=false
	due=true
	wait=0.
	anchor=p
	left=0.

func halt():
	if diagnostic_motion.is_valid() and (not arrived or goal.is_finite() or not path.is_empty()): diagnostic_motion.call("halted",{"previous_goal":goal,"pos":p,"prior_reason":why})
	goal=Vector2.INF
	arrived=true
	due=false
	path=PackedVector2Array()
	wait=0.
	wish=Vector2.ZERO
	aim=Vector2.ZERO
	detour=0.

var asked:=Vector2.INF  # where the water was asked about last: standing, it need not ask again
var wet:=false           # stands in water (rts/water.gd; only where a match has water)
var wade:=1.             # speed share of the ground under it, eased at the water's edge
var road:=false          # it drives on a road (rts/water.gd)
var rover:=0.            # its speed off the road, nothing holds it back; 0 for the others (rts/perks.gd)
var ram:=false           # it hurts whom it drives into (rts/perks.gd)
var prey=null            # the mover it drives at to hit it
var builder:=false       # slower away from the floor of its side (rts/traits.gd)
var floor_key:=Vector3i(1<<30,0,0)
var floor_far:=0.
var heavy:=false         # fells the trees in its way (rts/woods.gd)
var plough:=false        # and there is one on the way ahead
var caution:=0. # extra clearance requested by the combat AI
