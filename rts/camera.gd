extends Node
# The game camera: orthographic, fixed tilt and turn. It moves a goal; the picture follows smoothly.
# Only the viewing platform of the developer (rts/dev) turns, tilts and lifts it; in a match the three stay zero.
var stage
var map
var book
var focus=Vector3.ZERO
var size=34.
var goal=Vector3.ZERO
var goal_size=34.
var marks={}                  # F5..F8
var mouse=Vector2(-1,-1)
var turn:=0.                  # degrees added to the turn
var tilt:=0.                  # degrees added to the tilt
var lift:=0.                  # metres above the ground that the middle of the screen looks at
var edge_scroll=true
var close_look=false          # the viewing platform: the finest meshes, and the camera backs away when laid low
var dragging=false
var edge_lock=false           # a drag was let go at the edge: no scroll until the pointer has left the edge (272)
var anchor=Vector3.INF        # ground point kept under the cursor while zooming
var anchor_at=Vector2.ZERO    # where on the screen it is kept: the place of the wheel's turn, not the live pointer (416)
var held=false                # moved by hand last (drag, wheel, arrows), not sent to a point: the picture stops with the hand
var keys={}                   # pan_left.. -> keycode

# How fine the meshes are drawn: metres of shape a coarser level may give up, for low, medium and high quality (graphics.gd).
# The engine asks for pixels, and an orthographic camera has the same pixel everywhere: with a fixed number of them every tree on
# the screen changed its mesh in one frame of the zoom, at 32 m on high, and the wood blinked (brief 181). In metres the level
# is one for the whole way of the wheel. Trees are too dear to be fine from afar: how they change unseen is told in flora/fold.gd.
const LOSS=[.052,.052,.013]
static var kind:=2          # 0 low, 1 medium, 2 high
static var loss:float=LOSS[2]
static func fine(quality:int):
	kind=quality
	loss=LOSS[quality]

func start(main,settings,hotkeys:Dictionary):
	stage=main
	map=main.map
	book=settings
	keys=hotkeys
	stage.cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	stage.cam.environment.background_color=stage.Biomes.sky(stage.biome)
	size=book.size
	goal_size=size
	place()

func yaw()->float: return stage.YAW+turn
func pitch()->float: return stage.PITCH+tilt
func screen()->Vector2: return stage.get_viewport().get_visible_rect().size
func right()->Vector2:
	var b=Basis(Vector3.UP,deg_to_rad(yaw()))
	return Vector2(b.x.x,b.x.z)
func down()->Vector2:        # ground direction that goes down the screen
	var b=Basis(Vector3.UP,deg_to_rad(yaw()))
	return Vector2(b.z.x,b.z.z)
# Metres of ground per screen pixel, across and down.
func scale(zoom:float)->Vector2:
	var k=zoom/screen().y
	return Vector2(k,k/sin(deg_to_rad(-pitch())))

# ---------- public ----------
func look_at_point(p:Vector2,snap:=false):
	goal=Vector3(p.x,map.height_at(p),p.y)
	held=false
	anchor=Vector3.INF
	keep()
	if snap:
		focus=goal
		place()
# A click on the minimap: uv 0..1 over the whole map.
func minimap_click(uv:Vector2): look_at_point(map.org+uv*Vector2(map.gx-1,map.gz-1)*LandMap.STEP)
func save_mark(i:int): marks[i]=[goal,goal_size]
func recall_mark(i:int)->bool:
	if not marks.has(i): return false
	goal=marks[i][0]
	held=false
	goal_size=marks[i][1]
	anchor=Vector3.INF
	return true

# Wheel: towards the cursor when coming closer, away from it when backing off.
func zoom(steps:float,at:Vector2):
	var off=at-screen()*.5
	var s=scale(size)
	var ground=Vector2(focus.x,focus.z)+right()*off.x*s.x+down()*off.y*s.y
	anchor=Vector3(ground.x,focus.y,ground.y)
	mouse=at
	anchor_at=at
	held=true
	goal_size=clampf(goal_size*pow(book.zoom_step,steps),book.min_size,book.max_size)

# Middle button: the ground is dragged with the mouse.
func drag(relative:Vector2):
	var s=scale(size)
	var d=right()*relative.x*s.x+down()*relative.y*s.y
	goal-=Vector3(d.x,0,d.y)
	held=true
	anchor=Vector3.INF
	keep()
	focus.x=goal.x
	focus.z=goal.z

# Which edges of the window a point lies at.
func edge_of(p:Vector2)->Vector2:
	var v=Vector2.ZERO
	var w=screen()
	if p.x<book.edge: v.x-=1.
	if p.x>w.x-1.-book.edge: v.x+=1.
	if p.y<book.edge: v.y-=1.
	if p.y>w.y-1.-book.edge: v.y+=1.
	return v
# Where the edges and the arrows push, -1..1 each way on the screen.
func push()->Vector2:
	var v=Vector2.ZERO
	if edge_scroll and mouse.x>=0. and not dragging:
		v=edge_of(mouse)
		if edge_lock:
			if v==Vector2.ZERO: edge_lock=false
			v=Vector2.ZERO
	v.x+=float(down_key("pan_right"))-float(down_key("pan_left"))
	v.y+=float(down_key("pan_down"))-float(down_key("pan_up"))
	return v.clamp(-Vector2.ONE,Vector2.ONE)
func down_key(name:String)->bool: return keys.has(name) and Input.is_physical_key_pressed(keys[name])

# ---------- every frame ----------
func update(dt:float):
	var v=push()
	if v!=Vector2.ZERO:
		var d=(right()*v.x+down()*v.y/sin(deg_to_rad(-pitch()))).limit_length(1.5)*goal_size*book.speed*dt
		goal+=Vector3(d.x,0,d.y)
		held=true
		anchor=Vector3.INF
		keep()
	var k=1.-exp(-book.smooth*dt)
	size=lerpf(size,goal_size,k)
	if anchor.is_finite():
		var off=anchor_at-screen()*.5
		var s=scale(size)
		var p=Vector2(anchor.x,anchor.z)-right()*off.x*s.x-down()*off.y*s.y
		goal.x=p.x
		goal.z=p.y
		keep()
		focus.x=goal.x
		focus.z=goal.z
		if absf(size-goal_size)<.01: anchor=Vector3.INF
	else:
		focus.x=lerpf(focus.x,goal.x,k)
		focus.z=lerpf(focus.z,goal.z,k)
	settle(lerpf(focus.y,map.height_at(Vector2(focus.x,focus.z))+lift,1.-exp(-5.*dt)))
	place()

# The height of the ground under the middle of the screen is caught up with late. Moved straight up, the camera slid on for
# half a second after the hand had let the map go (416). Moved along its own line of sight, it shows the very same picture.
func settle(y:float):
	var d:Vector3=Basis.from_euler(Vector3(deg_to_rad(pitch()),deg_to_rad(yaw()),0.))*Vector3.FORWARD
	var step:=Vector3.ZERO
	if held and absf(d.y)>.05: step=d*((y-focus.y)/d.y)
	focus=Vector3(focus.x+step.x,y,focus.z+step.z)
	goal.x+=step.x
	goal.z+=step.z
	if anchor.is_finite(): anchor+=step

# The wide view stops before its corners leave the country around the map.
func keep():
	var low=map.org+Vector2(1,1)
	var high=map.org+Vector2(map.gx-1,map.gz-1)*LandMap.STEP-Vector2(1,1)
	var a=deg_to_rad(yaw())
	var w=goal_size*.89
	var h=goal_size*.5/sin(deg_to_rad(-pitch()))
	var m=Vector2(absf(cos(a))*w+absf(sin(a))*h,absf(sin(a))*w+absf(cos(a))*h)-Vector2.ONE*(52. if stage.apron else 0.)
	m=m.max(Vector2.ZERO)
	goal.x=clampf(goal.x,low.x+m.x,high.x-m.x)
	goal.z=clampf(goal.z,low.y+m.y,high.y-m.y)

func place():
	stage.view(focus,size,pitch(),yaw())
	if close_look: back_away()
	var v=stage.get_viewport()
	v.mesh_lod_threshold=1. if close_look else loss*v.size.y/size        # real pixels: the visible rect counts those of the interface
	stage.Fold.turn(stage,size,loss,kind)

# The picture of a camera without perspective does not change with its distance. Laid low, the lower edge of the frame
# would start under the ground, and the far ground would be cut: the camera stands farther, and sees farther.
func back_away():
	var c:Camera3D=stage.cam
	var deep=size*.5/tan(deg_to_rad(-pitch()))
	var d=c.position.distance_to(focus)
	var need=maxf(d,deep+8.)
	c.position+=c.basis.z*(need-d)
	c.far=maxf(c.far+need-d,need+deep+20.)
	stage.sun.directional_shadow_max_distance=c.far

# ---------- screen and ground ----------
func project(p:Vector3)->Vector2: return stage.cam.unproject_position(p)
# First ground point under a screen point, or null.
func ground(at:Vector2):
	var from=stage.cam.project_ray_origin(at)
	var dir=stage.cam.project_ray_normal(at)
	var high=Vector2(map.gx-1,map.gz-1)*LandMap.STEP+map.org
	var t=0.
	while t<420.:
		var p=from+dir*t
		var q=Vector2(p.x,p.z)
		if q.x>=map.org.x and q.y>=map.org.y and q.x<=high.x and q.y<=high.y and p.y<=map.height_at(q):
			var a=t-.5
			for i in 8:
				var mid=(a+t)*.5
				var v=from+dir*mid
				if v.y<=map.height_at(Vector2(v.x,v.z)): t=mid
				else: a=mid
			return from+dir*t
		t+=.5
	return null
