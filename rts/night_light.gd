extends CompositorEffect
# Two steps, both cheap. 1) All lamps are drawn as quads into a picture of the map: colour of the light on every
# half metre. 2) Every pixel of the finished 3D frame finds its place on the map from the depth and takes that light.
# The pass goes before the fog: what is not in sight stays dark whatever shines there.

const LAMP="""
struct Lamp{vec4 at;vec4 shape;vec4 colour;vec4 spare;};     // xy place, zw direction; length, half width, height, kind
layout(set=0,binding=0,std430) readonly buffer L{Lamp lamps[];};
layout(push_constant,std430) uniform P{vec2 size;vec2 rest;}p;
"""
const VERT="""#version 450
"""+LAMP+"""
layout(location=0) out vec2 uv;
layout(location=1) out vec2 here;
layout(location=2) flat out int id;
void main(){
	Lamp q=lamps[gl_InstanceIndex];
	vec2 c=vec2[6](vec2(-1,-1),vec2(1,-1),vec2(1,1),vec2(-1,-1),vec2(1,1),vec2(-1,1))[gl_VertexIndex];
	vec2 d=q.at.zw;
	vec2 r=vec2(-d.y,d.x);
	bool beam=q.shape.w>.5;
	here=q.at.xy+(beam?d*(c.x*.5+.5)*q.shape.x:d*c.x*q.shape.x)+r*c.y*q.shape.y;
	uv=beam?vec2(c.x*.5+.5,c.y):c;
	id=gl_InstanceIndex;
	gl_Position=vec4(here/p.size*2.-1.,0.,1.);
}
"""
const FRAG="""#version 450
"""+LAMP+"""
layout(set=0,binding=1) uniform sampler2D ground;
layout(location=0) in vec2 uv;
layout(location=1) in vec2 here;
layout(location=2) flat in int id;
layout(location=0) out vec4 light;
void main(){
	Lamp q=lamps[id];
	float k;
	if(q.shape.w>.5){
		// two beams that melt into one, soft at the end and at the sides
		float u=uv.x;
		float v=uv.y*q.shape.y;
		float open=.42+u*q.shape.y*.46;
		float a=exp(-pow((v-.55)/open,2.));
		float b=exp(-pow((v+.55)/open,2.));
		k=max(a,b)*.75+a*b*.35;
		k*=smoothstep(0.,.07,u)*pow(1.-u,1.35)*(1.-smoothstep(.72,1.,abs(uv.y)));
		// a step of the land between the lamp and the place takes the light away
		for(int i=1;i<6;i++){
			vec2 w=mix(q.at.xy,here,float(i)/6.);
			k*=1.-smoothstep(1.4,2.2,textureLod(ground,w/p.size,0.).r-q.shape.z);
		}
	}else{
		float r=length(uv);
		k=1.-smoothstep(0.,1.,r);
		k*=k;
	}
	float step_=textureLod(ground,here/p.size,0.).r-q.shape.z;
	k*=(1.-smoothstep(1.2,2.4,step_))*(1.-smoothstep(1.8,3.6,-step_));
	light=vec4(q.colour.rgb*k,0.);
}
"""
const SCREEN="""#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(rgba16f,set=0,binding=0) uniform image2D colour;
layout(set=0,binding=1) uniform sampler2D depth;
layout(set=0,binding=2) uniform sampler2D light;
layout(set=0,binding=3) uniform sampler2D ground;
layout(push_constant,std430) uniform P{mat4 to_world;vec4 box;vec4 forward;vec4 now;ivec2 size;vec2 rest;}p;
void main(){
	ivec2 at=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(at,p.size))) return;
	vec2 uv=(vec2(at)+.5)/vec2(p.size);
	vec4 h=p.to_world*vec4(uv*2.-1.,texelFetch(depth,at,0).r,1.);
	vec3 w=h.xyz/h.w;
	vec3 f=p.forward.xyz;
	if(w.y<p.forward.w) w+=f*((p.forward.w-w.y)/f.y);
	// a wall is lit by what falls on the ground in front of it
	vec2 q=(w.xz-p.box.xy-normalize(f.xz)*.35)/p.box.zw;
	if(any(lessThan(q,vec2(0.)))||any(greaterThan(q,vec2(1.)))) return;
	vec3 l=textureLod(light,q,0.).rgb;
	if(l.r+l.g+l.b<.004) return;
	float up=w.y-textureLod(ground,q,0.).r;
	l*=1.-smoothstep(1.6,5.5,up);
	vec4 c=imageLoad(colour,at);
	// the paint under the moon: what is left when the light of the night is taken out
	vec3 paint=c.rgb/p.now.rgb;
	// brighter than any paint could be: it glows by itself and needs no lamp
	paint=min(paint,vec3(1.))*(1.-smoothstep(1.3,2.6,max(paint.r,max(paint.g,paint.b))));
	imageStore(colour,at,vec4(c.rgb+paint*l,c.a));
}
"""
var count=0                    # lamps to draw, 0 switches everything off
var now=Color(1,1,1)
var squares:Vector2            # metres
var corner:Vector2
var _new:PackedByteArray
var _ground:PackedByteArray
var _size:Vector2i
var rd:RenderingDevice
var draw_shader:RID
var draw_pipe:RID
var screen:RID
var screen_pipe:RID
var picture:RID
var frame:RID
var ground:RID
var lamps:RID
var linear:RID
var nearest:RID
var draw_set:RID
const MOST=512

func setup(map):
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color=true
	access_resolved_depth=true
	corner=map.org
	squares=Vector2(map.gx-1,map.gz-1)*LandMap.STEP
	_size=Vector2i((squares*2.).round())
	# a metre a dot is enough to know which step of the land a place belongs to
	var w=_size.x/2
	var h=_size.y/2
	var high=PackedFloat32Array()
	high.resize(w*h)
	for y in h: for x in w: high[y*w+x]=maxf(0.,map.ground(corner+Vector2(x+.5,y+.5)))
	_ground=high.to_byte_array()
	RenderingServer.call_on_render_thread(_build)

func push(list:PackedFloat32Array,n:int,light:Color):
	n=mini(n,MOST)
	now=light
	_new=list.slice(0,n*16).to_byte_array()
	count=n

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
	return rd.sampler_create(s)
func _spirv(src:RDShaderSource)->RID:
	var spirv=rd.shader_compile_spirv_from_source(src)
	for e in [spirv.compile_error_compute,spirv.compile_error_vertex,spirv.compile_error_fragment]: if e!="": push_error(e)
	return rd.shader_create_from_spirv(spirv)
func _uniform(binding:int,type:int,ids:Array)->RDUniform:
	var u=RDUniform.new()
	u.binding=binding
	u.uniform_type=type
	for id in ids: u.add_id(id)
	return u

func _build():
	rd=RenderingServer.get_rendering_device()
	if rd==null: return
	var src=RDShaderSource.new()
	src.source_vertex=VERT
	src.source_fragment=FRAG
	draw_shader=_spirv(src)
	src=RDShaderSource.new()
	src.source_compute=SCREEN
	screen=_spirv(src)
	screen_pipe=rd.compute_pipeline_create(screen)
	linear=_sampler(RenderingDevice.SAMPLER_FILTER_LINEAR)
	nearest=_sampler(RenderingDevice.SAMPLER_FILTER_NEAREST)
	ground=_texture(RenderingDevice.DATA_FORMAT_R32_SFLOAT,_size/2,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT,_ground)
	picture=_texture(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,_size,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT)
	frame=rd.framebuffer_create([picture])
	lamps=rd.storage_buffer_create(MOST*64)
	var blend=RDPipelineColorBlendState.new()
	var add=RDPipelineColorBlendStateAttachment.new()
	add.enable_blend=true
	add.src_color_blend_factor=RenderingDevice.BLEND_FACTOR_ONE
	add.dst_color_blend_factor=RenderingDevice.BLEND_FACTOR_ONE
	add.src_alpha_blend_factor=RenderingDevice.BLEND_FACTOR_ONE
	add.dst_alpha_blend_factor=RenderingDevice.BLEND_FACTOR_ONE
	blend.attachments=[add]
	draw_pipe=rd.render_pipeline_create(draw_shader,rd.framebuffer_get_format(frame),-1,RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
		RDPipelineRasterizationState.new(),RDPipelineMultisampleState.new(),RDPipelineDepthStencilState.new(),blend)
	draw_set=rd.uniform_set_create([
		_uniform(0,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,[lamps]),
		_uniform(1,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,[linear,ground])],draw_shader,0)

func _render_callback(_type:int,data:RenderData):
	if count<=0 or rd==null or not draw_set.is_valid(): return
	var buffers=data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene=data.get_render_scene_data()
	if buffers==null: return
	var size:Vector2i=buffers.get_internal_size()
	if size.x<1 or size.y<1: return
	if _new.size():
		rd.buffer_update(lamps,0,_new.size(),_new)
		_new=PackedByteArray()
		var list=rd.draw_list_begin(frame,RenderingDevice.DRAW_CLEAR_COLOR_0,[Color(0,0,0,0)])
		rd.draw_list_bind_render_pipeline(list,draw_pipe)
		rd.draw_list_bind_uniform_set(list,draw_set,0)
		var q=PackedFloat32Array([squares.x,squares.y,0.,0.]).to_byte_array()
		rd.draw_list_set_push_constant(list,q,q.size())
		rd.draw_list_draw(list,false,count,6)
		rd.draw_list_end()
	var cam:Transform3D=scene.get_cam_transform()
	var forward=-cam.basis.z.normalized()
	for view in buffers.get_view_count():
		var m=Projection(cam)*scene.get_cam_projection().inverse()
		var floats=PackedFloat32Array()
		for col in [m.x,m.y,m.z,m.w]: floats.append_array([col.x,col.y,col.z,col.w])
		floats.append_array([corner.x,corner.y,squares.x,squares.y,forward.x,forward.y,forward.z,LandMap.WATER,now.r,now.g,now.b,0.])
		var bytes=floats.to_byte_array()
		bytes.resize(128)
		bytes.encode_s32(112,size.x)
		bytes.encode_s32(116,size.y)
		var SAMPLED=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		var set_id=UniformSetCacheRD.get_cache(screen,0,[
			_uniform(0,RenderingDevice.UNIFORM_TYPE_IMAGE,[buffers.get_color_layer(view)]),
			_uniform(1,SAMPLED,[nearest,buffers.get_depth_layer(view)]),
			_uniform(2,SAMPLED,[linear,picture]),
			_uniform(3,SAMPLED,[linear,ground])])
		var run=rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(run,screen_pipe)
		rd.compute_list_bind_uniform_set(run,set_id,0)
		rd.compute_list_set_push_constant(run,bytes,bytes.size())
		rd.compute_list_dispatch(run,(size.x+7)/8,(size.y+7)/8,1)
		rd.compute_list_end()

func _notification(what):
	if what==NOTIFICATION_PREDELETE and rd:
		for r in [frame,picture,ground,lamps,linear,nearest,draw_shader,screen]: if r.is_valid(): rd.free_rid(r)
