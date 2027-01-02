extends RefCounted
# The match is reckoned sixty times a second, the picture is drawn as often as the screen can. Between two reckonings the
# machines in sight are drawn on the way from the last place to the present one, so a fast screen stays smooth.
# The nodes hold the truth of the match: it is put back before anything is reckoned again.
const JUMP=9.              # metres squared: farther than that nobody drives in a step, he was put there
class Pose:
	var body:Node3D
	var tank:Tank
	var was:Transform3D
	var now:Transform3D
	var gun_was:Vector3
	var gun_now:Vector3
	var lean_was:Vector3
	var lean_now:Vector3
	var high_was:float
	var high_now:float
	# a step earlier still: a picture that is late shows the way to the last place but one
	var far:Transform3D
	var gun_far:Vector3
	var lean_far:Vector3
	var high_far:float
	var linked:=false          # the last place was one step after the one before it
	var serial:=0
	# the truth to go back to: the last place, or what the first half of a step has made of it since
	var truth:Transform3D
	var truth_gun:Vector3
	var truth_lean:Vector3
	var truth_high:float
	func keep():
		truth=body.transform
		if tank:
			truth_gun=tank.turret.rotation
			truth_lean=tank.visual.rotation
			truth_high=tank.visual.position.y
var sim
var poses={}               # body -> Pose
var moving=[]              # those on their way now
var serial=0               # the step of the match these places belong to
var moved=false            # the nodes stand between two places

func _init(match_): sim=match_

func forget(body): poses.erase(body)

# Before a step: everybody where he really is. After steps made by somebody else the old places mean nothing.
func restore():
	if moved and serial==sim.ticks-int(sim.half_done):
		for p:Pose in moving:
			if not is_instance_valid(p.body) or p.body.has_meta("wreck"): continue
			p.body.transform=p.truth
			if p.tank:
				p.tank.turret.rotation=p.truth_gun
				p.tank.visual.rotation=p.truth_lean
				p.tank.visual.position.y=p.truth_high
	moved=false
	# the nod under way is only for the eye, yet the gun sits on it: the match aims without, as it does with no picture
	for m in sim.fleet.units:
		var t:Tank=m.tank
		if t==null or not is_instance_valid(t) or t.has_meta("wreck"): continue
		if t.lean.rotation.x!=0.:
			t.lean_kept=t.lean.rotation.x
			t.lean.rotation.x=0.

# The guns have turned in the first half of a step: that is what the second half goes on from.
func keep():
	for p:Pose in moving: if is_instance_valid(p.body) and not p.body.has_meta("wreck"): p.keep()

# The step is reckoned: the hulls nod again.
func nod():
	for m in sim.fleet.units:
		var t:Tank=m.tank
		if t and is_instance_valid(t) and t.lean_kept!=0. and not t.has_meta("wreck"):
			t.lean.rotation.x=t.lean_kept
			t.lean_kept=0.

func take():
	var fresh:bool=serial+1!=sim.ticks       # a gap: no way between the places is known
	moved=false
	serial=sim.ticks
	moving.clear()
	for m in sim.fleet.units:
		var body:Node3D=m.body
		if body==null or not is_instance_valid(body): continue
		if not body.visible or not sim.on_screen(m.p) or body.has_meta("wreck"): continue
		var p:Pose=poses.get(body)
		if p==null:
			p=Pose.new()
			p.body=body
			p.tank=m.tank
			poses[body]=p
			body.tree_exiting.connect(forget.bind(body),CONNECT_ONE_SHOT)
		var known:bool=not fresh and p.serial==serial-1
		p.far=p.was
		p.was=p.now
		p.now=body.transform
		if p.tank:
			p.gun_far=p.gun_was
			p.gun_was=p.gun_now
			p.gun_now=p.tank.turret.rotation
			p.lean_far=p.lean_was
			p.lean_was=p.lean_now
			p.lean_now=p.tank.visual.rotation
			p.high_far=p.high_was
			p.high_was=p.high_now
			p.high_now=p.tank.visual.position.y
		p.serial=serial
		p.keep()
		if not p.linked or p.far.origin.distance_squared_to(p.was.origin)>JUMP:
			p.far=p.was
			p.gun_far=p.gun_was
			p.lean_far=p.lean_was
			p.high_far=p.high_was
		p.linked=known
		if not known or p.was.origin.distance_squared_to(p.now.origin)>JUMP: continue
		if p.was!=p.now or p.far!=p.was or (p.tank and (p.gun_was!=p.gun_now or p.lean_was!=p.lean_now or p.gun_far!=p.gun_was or p.lean_far!=p.lean_was)): moving.append(p)

# k: the share of the way to the present place; below zero, of the way before that one.
# shell: the same for the shells. They fly in the first piece of a step, so their way is known at once and they need not
# be late with the machines: a late shell would go out metres before its target.
func pose(k:float,shell:float):
	if serial!=sim.ticks-int(sim.half_done): return
	moved=true
	for p:Pose in moving:
		if not is_instance_valid(p.body) or p.body.has_meta("wreck"): continue
		var t:=p.tank
		if k<0.:
			p.body.transform=p.far.interpolate_with(p.was,1.+k) if p.far!=p.was else p.was
			if t:
				t.turret.rotation=Vector3(lerpf(p.gun_far.x,p.gun_was.x,1.+k),lerp_angle(p.gun_far.y,p.gun_was.y,1.+k),p.gun_was.z)
				t.visual.rotation=Vector3(lerpf(p.lean_far.x,p.lean_was.x,1.+k),p.lean_was.y,lerp_angle(p.lean_far.z,p.lean_was.z,1.+k))
				t.visual.position.y=lerpf(p.high_far,p.high_was,1.+k)
			continue
		p.body.transform=p.was.interpolate_with(p.now,k) if p.was!=p.now else p.now
		if t==null: continue
		if p.gun_was!=p.gun_now or p.gun_far!=p.gun_was: t.turret.rotation=Vector3(lerpf(p.gun_was.x,p.gun_now.x,k),lerp_angle(p.gun_was.y,p.gun_now.y,k),p.gun_now.z)
		if p.lean_was!=p.lean_now or p.lean_far!=p.lean_was:
			t.visual.rotation=Vector3(lerpf(p.lean_was.x,p.lean_now.x,k),p.lean_now.y,lerp_angle(p.lean_was.z,p.lean_now.z,k))
			t.visual.position.y=lerpf(p.high_was,p.high_now,k)
	for s in sim.fight.shots:
		if s.has("node") and s.has("was"): s.node.global_position=s.was.lerp(s.p,shell)+sim.fight.seen_off(s,s.gone)
