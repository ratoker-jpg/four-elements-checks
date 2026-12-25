extends RefCounted

var drive
var cfg
var map
var fx
var effects
var shots=[]
var hits=0
var high=0
var low=0


func _init(sim):
	drive=sim.drive
	cfg=drive.cfg
	map=drive.map
	if not sim.audit:
		fx=preload("res://vfx/vfx.gd").new()
		sim.add_child(fx)
		effects=sim.stage.effects

func remove(t):
	if fx:
		fx.stream_forget(t)
		fx.status_clear(t)
	for u in drive.cars:
		if u.target==t: u.target=null

func spotted(t,u):
	if u.position.y<3.8 or t.position.y>=3.65: return true
	for a in drive.cars:
		if a.alive and a.faction_color==t.faction_color and a.position.y>=3.65 and a.position.distance_to(u.position)<cfg.spot: return true
	return false

# First surface along a segment. Foliage (2) deliberately has no ballistic volume.
func trace(a:Vector3,b:Vector3)->Vector3:
	var n=ceili(a.distance_to(b)/.42)
	for i in range(1,n+1):
		var v=a.lerp(b,float(i)/n)
		var p=Vector2(v.x,v.z)
		if not map.inside(p): return v
		var h=maxf(map.height_at(p),LandMap.WATER)
		var kind=map.solid[map.nearest(p)]
		if kind==3: h+=5.
		elif kind in [1,4]: h+=1.8
		if h>=v.y: return v
	for p in map.wrecks.values():
		var v=Geometry3D.get_closest_point_to_segment(Vector3(p.x,map.height_at(p)+.8,p.y),a,b)
		if Vector2(v.x,v.z).distance_squared_to(p)<1.9 and v.y<map.height_at(p)+1.55: return v
	return Vector3.INF

func choose(t,s):
	var best=null
	var dist=maxf(t.weapon_range*1.35,16.)
	for u in drive.cars:
		if not u.alive or t.faction_color==u.faction_color: continue
		if s.manual and (not is_instance_valid(s.focus) or u!=s.focus): continue
		var d=t.position.distance_to(u.position)
		if (d>dist and not s.manual) or not spotted(t,u): continue
		if not s.manual and trace(t.turret.global_position,u.turret.global_position).is_finite(): continue
		best=u
		dist=d
	return best

func damage(t,value):
	t.hp-=value
	if t.hp<=0: t.alive=false

func update(t:Tank,dt):
	if t.heat!=0.:
		var old=t.heat
		if old>0.: damage(t,t.burn_rate*old*dt)
		t.heat=move_toward(old,0.,Tank.rules.decay*dt)
		if fx and t.heat==0.: fx.status_update(t,"burn" if old>0. else "freeze",false)
	if not t.alive: return
	t.retarget_left-=dt
	if t.retarget_left<=0:
		t.target=choose(t,drive.cars[t])
		t.retarget_left=cfg.reaction
	var u=t.target
	var ready=false
	var end=Vector3.ZERO
	if is_instance_valid(u) and u.alive and spotted(t,u) and not t.down:
		end=u.position+u.basis.y*(u.height*.8)
		var local=t.visual.global_basis.orthonormalized().inverse()*(end-t.turret.global_position)
		var yaw=atan2(-local.x,-local.z)
		var angle=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
		var limit=deg_to_rad(cfg.elevation)
		t.turret.rotation.x=move_toward(t.turret.rotation.x,clampf(angle,-limit,limit),dt*2.)
		ready=t.steer(wrapf(yaw-t.turret.rotation.y,-PI,PI),dt,true)<Tank.cfg.turn_tol
		ready=ready and absf(angle)<=limit and absf(t.turret.rotation.x-angle)<.05 and t.position.distance_to(u.position)<=t.weapon_range
		if ready: ready=not trace(t.turret.global_position,end).is_finite()
	else: t.target=null
	if t.turret_type in ["flamethrower","freeze","isida"]:
		if fx: fx.stream_update(t,ready,t.weapon_range,end,"damage")
		if ready:
			if t.turret_type=="freeze":
				if fx and u.heat>=0: fx.status_update(u,"freeze",true,t)
				u.heat=-1.
			elif t.turret_type=="flamethrower":
				if fx and u.heat<=0: fx.status_update(u,"burn",true,t)
				u.heat=1.
				u.burn_rate=Tank.rules.self_dps
			damage(u,t.damage*dt)
		return
	var before=t.charge
	t.tracer_wait-=dt
	var result=t.trigger(u if ready else null,ready,dt)
	if fx and before<0 and t.charge>=0: fx.charge(t)
	if (result==1 or (result==2 and not ready)) and t.tracer_wait<=0:
		var to=t.muzzle_position()+t.barrel_forward()*t.weapon_range
		var cut=trace(t.muzzle_position(),to)
		if cut.is_finite(): to=cut
		else:
			var p=Vector2(to.x,to.z)
			to.y=maxf(map.height_at(p),LandMap.WATER)
		show(t,to,null)
		debris(to)

func show(t,point,u):
	if not fx: return
	t.muzzle_side*=-1
	fx.shot(t,point,u,Callable(),u==null)
	t.muzzle_side*=-1
	if t.turret_type=="vulcan": t.tracer_wait=.095

func hit(t,u,point,j,weight):
	var cut=trace(t.turret.global_position,point)
	if cut.is_finite():
		show(t,cut,null)
		debris(cut)
		return
	if t.tracer_wait<=0: show(t,point,u)
	var amount=t.damage*(weight*10. if t.turret_type=="vulcan" else 1.)
	var delay=0.
	var profile=preload("res://vfx/vfx.gd").profile(t.turret_type,t.turret_mod)
	if profile.has("projectile"): delay=point.distance_to(t.muzzle_position())/profile.projectile.speed
	shots.append([delay,u,u.visual.to_local(point),j,amount,t.position.y])

func advance(dt):
	for i in range(shots.size()-1,-1,-1):
		var shot=shots[i]
		shot[0]-=dt
		if shot[0]>0: continue
		shots.remove_at(i)
		var u=shot[1]
		if not is_instance_valid(u) or not u.alive: continue
		var normal=u.basis.y
		u.impulse(u.visual.to_global(shot[2]),shot[3])
		u.drift=u.drift.slide(normal)
		damage(u,shot[4])
		hits+=1
		if shot[5]-u.position.y>2.: high+=1
		if u.position.y-shot[5]>2.: low+=1

func debris(v):
	if not fx: return
	var p=Vector2(v.x,v.z)
	var surface=map.surface_at(p)
	var k=1 if surface in ["water","ford"] else (0 if surface=="road" else 2)
	for i in 12:
		var d=Vector2.RIGHT.rotated(i*2.4)
		effects.emit(k,p,v.y+.1,Vector3(d.x*2.,1.5+i%4,d.y*2.),.65,[.75,.22,.11][k],[Color(.84,.64,.39),Color(.38,.72,.81),Color(.21,.12,.04)][k])

