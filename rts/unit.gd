extends RefCounted
# Anything a side can select or order: a tank, a worker, a building.
var id=0
var team=0
var kind="tank"            # tank | builder | harvester | hq | separator | powerplant | factory
var body:Node3D
var m=null                 # mover, buildings have none
var c=null                 # crew, only tanks
var at=Vector2.ZERO        # place of a building
var half=6.                # half of its footprint
var tall=8.
var progress=1.            # below 1 while being built
var job={}                 # what a worker or a building is busy with
var xp=0.                  # damage done, weighted
var ups=0                  # levels taken
var held=0                 # levels collected under help, still to be taken (works.gd)
var held_top=0             # and the level a part may reach by them
var told=0                 # levels announced
var seen_dealt=0.
var seen_earned:=0.
var weighed_xp:=-1.       # the experience and the levels at the last look (works.gd veterans)
var weighed_mods:=-1
var order={"type":"idle"}
var queue=[]
var anchor=Vector2.ZERO    # where it stands when it has nothing to do
var hp_left=1.             # tanks keep their own health in the Tank node
var full=1.
var alive=true
var seen_hp=0.             # for the "under attack" alarm
var hit_at=-1e9            # the clock of the last harm, drones mend only in peace

func pos()->Vector2: return m.p if m else at
func hp()->float: return body.hp if c else hp_left
func max_hp()->float: return body.max_hp if c else full
func combat()->bool: return c!=null
func worker()->bool: return kind=="builder" or kind=="harvester"
func building()->bool: return m==null
# Selection by double click and Tab: tanks of one hull and gun are one type.
func type()->String: return body.hull_type+"/"+body.turret_type if c else kind
# Lower goes first: combat, then workers, then buildings.
func rank()->int: return 0 if c else (1 if worker() else 2)
func idle()->bool: return order.type=="idle" and queue.is_empty()
