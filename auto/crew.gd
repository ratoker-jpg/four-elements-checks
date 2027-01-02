extends RefCounted
const Mover=preload("res://auto/mover.gd")
# Who sits in a tank: orders, target and score.
var tank:Tank
var m:Mover                # its mover
var team=0
var foe:Tank=null
var friend:Tank=null       # an Isida repairs it
var clear:=false            # nothing between the barrel and the target
var look:=0.
var post:=0.
var route=[]
var stand_by:=false         # waits for the wave
var wave=-1
var focus:Tank=null        # ordered target
var manual:=false
var hold:=false
var saved_at:=-1.         # the Shotgun: since when the last shell has been held back (454), -1 not held
var tag:=""                 # hull+levels for the table
var born:=0.
var kills=0
var dealt:=0.
var earned:=0.          # experience from tanks (rts/duel_fight.gd)
var last_hit=null          # crew that hurt it last
var fighting:=0.            # seconds since the last shot given or taken
var strafe:=0.
var place:=Vector2.INF     # its place in the next column

var bank_at:=0.
var bank_point:=Vector3.INF
var bank_target=0

var state:="march"
var since:=0.
var role=1
var until:=0.
var pending:=false
var side:=0.
var pause:=false
var shift:=false
var stuck:=false
var guard:=false
var changes=[]
var home:=Vector2.INF
var request:=false
var hurt:=false

var trip={}
var reason:="other"
var returned:=-1.

var committed:=false
var firing:=false
var shots=0
var last_move=-1
var observed={}
var cooling_until:=0.
var pulse:=0.
var seen_at:=0.
var reached_at:=-1e9      # when the mark was last within range (rules.json, "aim", "keep" and "hold")
var left:Tank=null        # the mark given up because it stepped out of range while another stood within it
var left_at:=0            # the shots fired by then: until the next one it is not taken back
var marked:Tank=null       # what the turret follows, where it was a step ago (its bearing) and how fast that moves (rules.json, "aim")
var mark_yaw:=0.
var mark_rate:=0.
var mark_heading:=0.       # where the hull was headed a step ago and how fast it turns: a charging turret does not
var hull_rate:=0.          # turn with it, so its lead counts the turn too (tank.gd, keep_laid)
var mark_at:=0.          # the clock of the step the mark was last followed

# studied halves of its gun and hull (rts/perks.gd)
var gun_half:=""
var hull_half:=""
var brittle:=0.         # so much more harm it takes when frozen through
var rammed_at:=-1e9
var ram_till:=0.
var revive_at:=0.
var soot:=false          # licked by a sooty flame: mending gets through worse while it burns
var soot_till:=0.
var scorch_next:=0.      # a scorching flame looks at the ground under it this often
