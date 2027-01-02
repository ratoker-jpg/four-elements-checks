extends RefCounted
# What the builder prints with. The print itself (rts/raise/print.gd, mend.gd) knows nothing about arms: every frame it
# says where the edge of the layer is, and the tool gets there in its own way. A new tool is one file in this folder,
# its name goes to rules.json, economy.build_tool. Everything here may be left as it is.
#
# head: {at        world point on the edge of the layer in work, height of its upper side
#        across    world direction of the bar, level
#        half      half of the width that must be covered now, metres
#        thick     thickness of the layer, metres
#        on        material flows
#        ready     0..1 the tool unfolds from its road pose to the first layer
#        away      0..1 the work is done, it folds back
#        q}        progress of the whole work
# yards.top(world point) is the height of what stands there now, 0 for bare ground.
var rig

func equip(of): rig=of            # once, when the machine appears
func tint(_c:Color): pass
func rest(_dt:float): pass        # every frame on the road; fold here whatever is still open
func take(_yards): pass           # a work begins
func follow(_head:Dictionary,_dt:float,_yards): pass
func demo(_t:float,_dt:float): pass # the old modes: just show how it opens
func drop(): pass                 # the work ended or was broken off, rest() goes on from here
func snap(): pass                 # the machine is lost: road pose at once
func ready()->bool: return true   # open and in place: the light may go on
func eye()->float: return NAN     # world height the light comes from, NAN: right at the layer
func fault()->String: return ""   # for the checks: what is wrong with the pose now
