extends CompositorEffect
# The picture of the fog: a pass over the finished 3D frame, so ground, water, trees, buildings and effects
# all take it without touching their materials. Runs before glow: nothing glows out of the dark.
# 1) "soften": squares of Vision (1 m) -> smooth 0.5 m mask, not blurred across a cliff, cross-faded in time.
# 2) "screen": world point of every pixel from depth -> unseen / remembered / clear.

const SOFTEN="""#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D seen_was;
layout(set=0,binding=1) uniform sampler2D seen_now;
layout(set=0,binding=2) uniform sampler2D known_was;
layout(set=0,binding=3) uniform sampler2D known_now;
layout(set=0,binding=4) uniform sampler2D ground;
layout(rgba8,set=0,binding=5) uniform image2D result;
layout(push_constant,std430) uniform P{ivec2 squares;float blend;float cliff;float ease;float a;float b;float c;}p;
void main(){
	ivec2 o=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(o,imageSize(result)))) return;
	vec2 at=(vec2(o)+.5)*.5;
	ivec2 cell=ivec2(at);
	float here=texelFetch(ground,clamp(o,ivec2(0),textureSize(ground,0)-1),0).r;
	vec2 sum=vec2(0.);
	float total=0.;
	for(int y=-3;y<=3;y++)for(int x=-3;x<=3;x++){
		ivec2 n=cell+ivec2(x,y);
		if(any(lessThan(n,ivec2(0)))||any(greaterThanEqual(n,p.squares))) continue;
		vec2 d=at-(vec2(n)+.5);
		float w=1.-dot(d,d)/10.;      // round kernel of 3.2 m: no ripple along a circle
		if(w<=0.||abs(texelFetch(ground,n*2+1,0).r-here)>p.cliff) continue;
		w*=w*w;
		sum+=w*vec2(mix(texelFetch(seen_was,n,0).r,texelFetch(seen_now,n,0).r,p.blend),
			mix(texelFetch(known_was,n,0).r,texelFetch(known_now,n,0).r,p.blend));
		total+=w;
	}
	sum/=max(total,.0001);
	// the shadows of trees swing as the eyes drive: the edge follows them a little late instead of jumping
	vec2 want=vec2(smoothstep(.14,.86,sum.x),smoothstep(.18,.82,sum.y));
	vec2 was=imageLoad(result,o).rg;
	vec2 go=want-was;
	vec2 step_=sign(go)*min(abs(go),max(abs(go)*p.ease,vec2(1.5/255.)));
	imageStore(result,o,vec4(was+step_,0.,1.));
}
"""

const SCREEN="""#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(rgba16f,set=0,binding=0) uniform image2D colour;
layout(set=0,binding=1) uniform sampler2D depth;
layout(set=0,binding=2) uniform sampler2D soft;
layout(set=0,binding=3) uniform sampler2D ground;
layout(push_constant,std430) uniform P{mat4 to_world;vec4 box;vec4 forward;ivec2 size;vec2 squares;vec4 night;}p;
vec3 world(ivec2 at){
	at=clamp(at,ivec2(0),p.size-1);
	vec2 uv=(vec2(at)+.5)/vec2(p.size);
	vec4 w=p.to_world*vec4(uv*2.-1.,texelFetch(depth,at,0).r,1.);
	return w.xyz/w.w;
}
void main(){
	ivec2 at=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(at,p.size))) return;
	vec3 w=world(at);
	vec3 f=p.forward.xyz;
	// water is drawn without depth: take the point on its surface, not on the river bed
	if(w.y<p.forward.w) w+=f*((p.forward.w-w.y)/f.y);
	vec2 q=w.xz-p.box.xy;
	// a rock face belongs to the low ground in front of it, not to the top it holds up:
	// faces we see look at the camera, so walk that way until the ground is below the pixel
	float top=texture(ground,q/p.squares).r;
	if(top>2.&&w.y<top-.45){
		vec2 to_eye=-normalize(f.xz);
		for(int i=1;i<=8;i++){
			vec2 r=q+to_eye*(.75*float(i));
			if(texture(ground,r/p.squares).r<w.y+.45){q=r+to_eye*.75;break;}
		}
	}
	vec2 m=texture(soft,q/p.box.zw).rg;
	vec4 c=imageLoad(colour,at);
	if(m.x>.998) return;
	float grey=dot(c.rgb,vec3(.2126,.7152,.0722));
	vec3 old=min(mix(vec3(grey),c.rgb,.24),vec3(.75))*vec3(.33,.38,.49);
	// by night the whole frame is dark already: remembered land keeps more of itself but loses its colour
	old=mix(old,mix(vec3(grey),c.rgb,.10)*vec3(.36,.41,.51),p.night.x);
	vec3 none=vec3(.0090,.0135,.0245)*mix(1.,.42,p.night.x);
	imageStore(colour,at,vec4(mix(mix(none,old,max(m.y,m.x)),c.rgb,m.x),c.a));
}
"""

var ease_=.22            # share of the way to the new edge at a step, sixty steps a second
var night=0.             # 1 in the dead of night, from rts/sky.gd
var blend=1.             # from the previous update to the current one
var cliff=1.5
var squares:Vector2i     # map size in 1 m squares
var stride:int           # width of the mask textures, squares
var corner:Vector2
var rd:RenderingDevice
var soften:RID
var screen:RID
var soften_pipe:RID
var screen_pipe:RID
var nearest:RID
var linear:RID
var ground:RID
var soft:RID
var masks=[]             # seen was, seen now, known was, known now
var _new=[]              # bytes waiting for the render thread
var _ground_bytes:PackedByteArray
var _softened=-1          # cross-fade step already in the soft mask

# fine: ground height at the centre of every half-metre square.
func setup(vision:Vision,fine:PackedFloat32Array):
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color=true
	access_resolved_depth=true
	squares=Vector2i(vision.w,vision.h)
	stride=vision.words*64
	corner=vision.org
	cliff=vision.cfg.cliff_tolerance
	# river beds count as flat ground: a bank must not cut the soft edge of the fog
	for i in fine.size(): fine[i]=maxf(fine[i],0.)
	_ground_bytes=fine.to_byte_array()
	RenderingServer.call_on_render_thread(_build)

# New masks of the watching side: bytes from Vision.bytes().
func push(seen:PackedByteArray,known:PackedByteArray):
	_new=[seen,known]

func _compile(code:String)->RID:
	var src=RDShaderSource.new()
	src.source_compute=code
	var spirv=rd.shader_compile_spirv_from_source(src)
	if spirv.compile_error_compute!="": push_error(spirv.compile_error_compute)
	return rd.shader_create_from_spirv(spirv)

func _texture(format:int,size:Vector2i,usage:int,data:PackedByteArray=[])->RID:
	var f=RDTextureFormat.new()
	f.format=format
	f.width=size.x
	f.height=size.y
	f.usage_bits=usage
	return rd.texture_create(f,RDTextureView.new(),[data] if data.size() else [])

func _sampler(filter:int)->RID:
	var s=RDSamplerState.new()
	s.mag_filter=filter
	s.min_filter=filter
	s.repeat_u=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	s.repeat_v=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	return rd.sampler_create(s)

func _build():
	rd=RenderingServer.get_rendering_device()
	if rd==null: return
	soften=_compile(SOFTEN)
	screen=_compile(SCREEN)
	soften_pipe=rd.compute_pipeline_create(soften)
	screen_pipe=rd.compute_pipeline_create(screen)
	nearest=_sampler(RenderingDevice.SAMPLER_FILTER_NEAREST)
	linear=_sampler(RenderingDevice.SAMPLER_FILTER_LINEAR)
	var sampled=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var empty=PackedByteArray()
	empty.resize(stride*squares.y)
	for i in 4: masks.append(_texture(RenderingDevice.DATA_FORMAT_R8_UNORM,Vector2i(stride,squares.y),sampled|RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT,empty))
	ground=_texture(RenderingDevice.DATA_FORMAT_R32_SFLOAT,squares*2,sampled,_ground_bytes)
	soft=_texture(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,Vector2i(stride,squares.y)*2,sampled|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT)

func _uniform(binding:int,type:int,ids:Array)->RDUniform:
	var u=RDUniform.new()
	u.binding=binding
	u.uniform_type=type
	for id in ids: u.add_id(id)
	return u

func _run(shader:RID,pipe:RID,uniforms:Array,push_bytes:PackedByteArray,size:Vector2i):
	var set_id=UniformSetCacheRD.get_cache(shader,0,uniforms)
	var list=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipe)
	rd.compute_list_bind_uniform_set(list,set_id,0)
	rd.compute_list_set_push_constant(list,push_bytes,push_bytes.size())
	rd.compute_list_dispatch(list,(size.x+7)/8,(size.y+7)/8,1)
	rd.compute_list_end()

func _render_callback(_type:int,data:RenderData):
	if rd==null or not soft.is_valid(): return
	var buffers=data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene=data.get_render_scene_data()
	if buffers==null: return
	var size:Vector2i=buffers.get_internal_size()
	if size.x<1 or size.y<1: return
	if _new.size():
		masks=[masks[1],masks[0],masks[3],masks[2]]
		rd.texture_update(masks[1],0,_new[0])
		rd.texture_update(masks[3],0,_new[1])
		_new=[]
		_softened=-1
	var SAMPLED=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	var IMAGE=RenderingDevice.UNIFORM_TYPE_IMAGE
	# the soft mask only changes during the cross-fade: 6 steps of an update are 60 a second
	var fade=int(clampf(blend,0.,1.)*6.)
	if fade!=_softened:
		_softened=fade
		var uniforms=[]
		for i in 4: uniforms.append(_uniform(i,SAMPLED,[nearest,masks[i]]))
		uniforms.append(_uniform(4,SAMPLED,[nearest,ground]))
		uniforms.append(_uniform(5,IMAGE,[soft]))
		var p=PackedByteArray()
		p.resize(32)
		p.encode_s32(0,squares.x)
		p.encode_s32(4,squares.y)
		p.encode_float(8,fade/6.)
		p.encode_float(12,cliff)
		p.encode_float(16,ease_)
		_run(soften,soften_pipe,uniforms,p,Vector2i(stride,squares.y)*2)
	var cam:Transform3D=scene.get_cam_transform()
	var forward=-cam.basis.z.normalized()
	for view in buffers.get_view_count():
		# already flipped and depth-reversed for the renderer: depth goes in as it is
		var m=Projection(cam)*scene.get_cam_projection().inverse()
		var floats=PackedFloat32Array()
		for col in [m.x,m.y,m.z,m.w]: floats.append_array([col.x,col.y,col.z,col.w])
		floats.append_array([corner.x,corner.y,stride,squares.y,forward.x,forward.y,forward.z,LandMap.WATER])
		var push_bytes=floats.to_byte_array()
		push_bytes.resize(128)
		push_bytes.encode_s32(96,size.x)
		push_bytes.encode_s32(100,size.y)
		push_bytes.encode_float(104,squares.x)
		push_bytes.encode_float(108,squares.y)
		push_bytes.encode_float(112,night)
		_run(screen,screen_pipe,[
			_uniform(0,IMAGE,[buffers.get_color_layer(view)]),
			_uniform(1,SAMPLED,[nearest,buffers.get_depth_layer(view)]),
			_uniform(2,SAMPLED,[linear,soft]),
			_uniform(3,SAMPLED,[linear,ground])],push_bytes,size)

func _notification(what):
	if what==NOTIFICATION_PREDELETE and rd:
		for r in masks+[ground,soft,nearest,linear,soften,screen]:
			if r.is_valid(): rd.free_rid(r)
