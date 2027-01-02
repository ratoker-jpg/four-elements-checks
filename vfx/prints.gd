extends RefCounted
# 8 m tiles. Each texel stores birth, lifetime, dry contrast and wet contrast.
# Overwrite instead of blending so a convoy cannot blacken a road.
const SIZE=128
const SCALE=16
var tiles:Array[Image]=[]
var dirty={}
var active={}
var origin:Vector2
var grid:Vector2i
var atlas=Texture2DArray.new()
var ground

func _init(map,material):
	ground=material
	origin=map.org
	grid=Vector2i(ceil(map.cells.x/2.),ceil(map.cells.y/2.))
	# half as many bytes on the big maps, or the marks alone would take 400 MB; time is then kept to about a second
	var kind=Image.FORMAT_RGBAF if grid.x*grid.y<=800 else Image.FORMAT_RGBAH
	for i in grid.x*grid.y: tiles.append(Image.create_empty(SIZE,SIZE,false,kind))
	atlas.create_from_images(tiles)
	ground.set_shader_parameter("prints",atlas)
	ground.set_shader_parameter("tile_grid",grid)
	ground.set_shader_parameter("print_origin",origin)

# Stamps of a frame are painted on a worker thread and go to the card with the next one.
var jobs=[]
var task=-1
func join():
	if task>=0: WorkerThreadPool.wait_for_task_completion(task)
	task=-1
# A new match on the same ground: nothing that waits, is painted or is not yet sent passes into it.
func wipe():
	join()
	jobs.clear()
	for i in dirty: active[i]=true
	for i in active:
		tiles[i].fill(Color(0,0,0,0))
		atlas.update_layer(tiles[i],i)
	dirty.clear()
	active.clear()
func stamp(p:Vector2,d:Vector2,width:float,phase:float,time:float,profile,pressure:float,wet:float):
	jobs.append([p,d,width,phase,time,profile,pressure,wet])
func work(list):
	for j in list: paint(j[0],j[1],j[2],j[3],j[4],j[5],j[6],j[7])

func flush(time):
	join()
	for i in dirty:
		active[i]=true
		atlas.update_layer(tiles[i],i)
	dirty.clear()
	ground.set_shader_parameter("print_time",time)
	if jobs:
		task=WorkerThreadPool.add_task(work.bind(jobs))
		jobs=[]

func paint(p:Vector2,d:Vector2,width:float,phase:float,time:float,profile,pressure:float,wet:float):
	var center:=(p-origin)*SCALE
	var half_width:=width*SCALE*.5
	var across:=Vector2(-d.y,d.x)
	var scale:=2./(SCALE*width)
	var ext:=d.abs()*1.35+across.abs()*half_width
	var life:float=profile.life
	var strength:float=profile.strength
	var amount:=.32 if life>24. else .67
	var x0:=ceili(center.x-ext.x-.5)
	var x1:=floori(center.x+ext.x-.5)
	for y:int in range(ceili(center.y-ext.y-.5),floori(center.y+ext.y-.5)+1):
		for x:int in range(x0,x1+1):
			var q:=Vector2(x+.5,y+.5)-center
			var along:=d.dot(q)
			if absf(along)>1.35: continue
			var u:=absf(q.dot(across))*scale
			if u>1.: continue
			if x<0 or y<0 or x>=grid.x*SIZE or y>=grid.y*SIZE: continue
			var index:=(y>>7)*grid.x+(x>>7)
			var lug:=absf(fposmod((phase+along/SCALE)/.235+.13*u,1.)-.5)
			var k:=(1.-smoothstep(.66,1.,u))*pressure
			k*=1.-smoothstep(.23,.41,lug)*amount
			# The feathered edge of a pivot must not erase the preceding shoe.
			if pressure>1.:
				var old:=tiles[index].get_pixel(x%SIZE,y%SIZE)
				if time-old.r<1.5 and old.b>strength*k and old.a>=wet*k: continue
			tiles[index].set_pixel(x%SIZE,y%SIZE,Color(time,life,strength*k,wet*k))
			dirty[index]=true
