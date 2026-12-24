class_name Vfx
extends Node3D
# Weapon effects of the reference game, driven by vfx/vfx_profiles.json (+ vfx_textures.json for the atlas layouts).
#
# A profile describes, per weapon and per modification M0..M3, lists of "layers" for each phase:
#   charge / muzzle / beam / projectile / impact / stream / status.
# A layer is one animated quad (sprite, streak, beam, ground decal), a light, or a particle stream.
# Values written as "@name" are taken from the "vars" of the weapon, overridden by "mods" -> "mN":
# that is how one colour number per modification re-tints every layer that uses it.
#
# Animation and fading run in the shader from the spawn time, the CPU only spawns, moves and recycles.

const PROFILES := "res://vfx/vfx_profiles.json"
const TEXTURES := "res://vfx/vfx_textures.json"
const MAX_LIGHTS := 32
const MODE := {"sprite": 0, "streak": 1, "beam": 1, "ground": 2}
const STREAM_HOLD := 0.3
const SIT := 0.09             # of its height: how far over the ground the middle of a burst stands
const STATUS_ORDER := ["freeze", "burn", "heal"]  # which overlay wins when several are active

static var data := {}
static var tex_info := {}
static var _tex_cache := {}
static var _resolved := {}
static var _shaders := {}
static var _overlay_shader: Shader
static var _quad: QuadMesh
static var _strip: ArrayMesh

var time := 0.0
var live: Array = []          # {n: node, end: time} quads and lights with a fixed life
var _next_expiry := INF
var _active_lights: Array[Dictionary] = []
var shots: Array = []         # projectiles in flight
var emitters: Array = []      # GPUParticles3D in use
var _pool: Array = []         # free MeshInstance3D
var _light_pool: Array = []
var _lights_active := 0
var _carrier_pool: Array = []
var _streams := {}            # tank -> stream state
var _status := {}             # tank -> {kind: {k, target, prof, nodes, particles}}
var _particle_cache := {}
var rng := RandomNumberGenerator.new()
var lights_enabled := true
var stats_spawned := 0
var fixed_dt := 0.0           # > 0: deterministic clock (gallery snapshots)
var night := 0.0              # 0 by day .. 1, set by the match: a lamp with "night" burns so much brighter then
var touch                     # vfx/touch.gd: how the world answers, set by the match

func _init() -> void:
	rng.seed = 77
	load_data()

# ---------------------------------------------------------------- data

static func load_data(force := false) -> void:
	if not data.is_empty() and not force:
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(PROFILES))
	tex_info = JSON.parse_string(FileAccess.get_file_as_string(TEXTURES))
	_resolved.clear()
	_shaders["add"] = load("res://vfx/vfx_add.gdshader")
	_shaders["mix"] = load("res://vfx/vfx_mix.gdshader")
	_overlay_shader = load("res://vfx/status_overlay.gdshader")
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_strip = _make_strip(24)

static func _make_strip(segments: int) -> ArrayMesh:  # quad split along its length, for wavy beams
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var y0 := -0.5 + float(i) / segments
		var y1 := -0.5 + float(i + 1) / segments
		for v in [Vector2(-0.5, y0), Vector2(0.5, y0), Vector2(0.5, y1), Vector2(-0.5, y0), Vector2(0.5, y1), Vector2(-0.5, y1)]:
			st.set_uv(Vector2(v.x + 0.5, 0.5 - v.y))
			st.add_vertex(Vector3(v.x, v.y, 0))
	return st.commit()

# Loads every texture and builds every material of every gun and modification up front,
# so the first shot of a gun in battle does not stall on disk reads and mipmaps.
static func preload_all() -> void:
	load_data()
	for w in data.weapons:
		for m in 4:
			_warm(profile(w, m))
	_warm(_subst(data.get("common", {}), {}))

static func _warm(v: Variant) -> void:
	if v is Dictionary:
		if v.has("tex") and v.tex is String:
			if v.has("amount"):
				texture(v.tex)
			else:
				material(v)
		for k in v:
			if not str(k).begins_with("_"):
				_warm(v[k])
	elif v is Array:
		for x in v:
			_warm(x)

static func weapon_key(turret_type: String) -> String:
	var skin: String = Tank.cfg.visuals.get(turret_type,turret_type)
	return "vulcan" if skin == "vulcan_b" else skin

static func has_profile(weapon: String) -> bool:
	load_data()
	return data.weapons.has(weapon_key(weapon))

# Profile of one weapon and modification with all "@vars" substituted (cached).
static func profile(weapon: String, mod: int) -> Dictionary:
	load_data()
	weapon = weapon_key(weapon)
	var key := "%s_%d" % [weapon, mod]
	if not _resolved.has(key):
		var w: Dictionary = data.weapons[weapon]
		var vars: Dictionary = w.get("vars", {}).duplicate()
		vars.merge(w.get("mods", {}).get("m%d" % mod, {}), true)
		_resolved[key] = _subst(w, vars)
		_resolved[key]["gun"] = weapon
	return _resolved[key]

static func _subst(v: Variant, vars: Dictionary) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			if k != "mods":
				d[k] = _subst(v[k], vars)
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_subst(x, vars))
		return a
	if v is String and v.begins_with("@"):
		var name: String = v.substr(1)
		assert(vars.has(name), "vfx var missing: " + name)
		return _subst(vars[name], vars)
	return v

static func texture(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://vfx/textures/%s.png" % id))
		assert(img != null, "vfx texture missing: " + id)
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		_tex_cache[id] = ImageTexture.create_from_image(img)
	return _tex_cache[id]

static func _color(v: Variant, fallback := Color.WHITE) -> Color:
	if v is String:
		return Color(v)
	if v is Array:
		return Color(v[0], v[1], v[2], v[3] if v.size() > 3 else 1.0)
	return fallback

# One ShaderMaterial per resolved layer (stored inside the cached profile).
static func material(L: Dictionary) -> ShaderMaterial:
	if L.has("_mat"):
		return L._mat
	var m := ShaderMaterial.new()
	m.shader = _shaders[L.get("blend", "add")]
	var id: String = L.tex
	assert(tex_info.has(id), "vfx texture not in vfx_textures.json: " + id)
	var info: Dictionary = tex_info[id]
	m.set_shader_parameter("tex", texture(id))
	m.set_shader_parameter("cols", int(info.cols))
	m.set_shader_parameter("rows", int(info.rows))
	m.set_shader_parameter("frames", int(L.get("frames", info.frames)))
	m.set_shader_parameter("cell", Vector2(info.cell[0], info.cell[1]))
	m.set_shader_parameter("fps", float(L.get("fps", 0.0)))
	m.set_shader_parameter("loop_anim", bool(L.get("loop", false)))
	var tint := _color(L.get("tint", "#ffffff"))
	tint = tint.lerp(Color(1, 1, 1, tint.a), float(L.get("whiten", 0.0)))  # paler core of the same colour
	tint.a *= float(L.get("alpha", 1.0))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("desat", float(L.get("desat", 0.0)))
	m.set_shader_parameter("intensity", float(L.get("intensity", 1.0)))
	m.set_shader_parameter("mode", MODE[L.get("mode", "sprite")])
	m.set_shader_parameter("along_u", bool(L.get("along_u", false)))
	m.set_shader_parameter("flip_along", bool(L.get("flip", false)))
	m.set_shader_parameter("fade_in", float(L.get("fade_in", 0.0)))
	m.set_shader_parameter("fade_out", float(L.get("fade_out", 0.3)))
	m.set_shader_parameter("grow", float(L.get("grow", 1.0)))
	m.set_shader_parameter("grow_w", float(L.get("grow_w", 1.0)))
	m.set_shader_parameter("uv_scroll", float(L.get("scroll", 0.0)))
	m.set_shader_parameter("wave_amp", float(L.get("wave_amp", 0.0)))
	m.set_shader_parameter("wave_len", float(L.get("wave_len", 3.0)))
	m.set_shader_parameter("wave_speed", float(L.get("wave_speed", 0.0)))
	m.set_shader_parameter("pulse", float(L.get("pulse", 0.0)))
	m.set_shader_parameter("pulse_speed", float(L.get("pulse_speed", 20.0)))
	m.render_priority = int(L.get("priority", 0))
	L["_mat"] = m
	return m

# ---------------------------------------------------------------- frame loop

var prof_usec := 0

func _process(delta: float) -> void:
	var u0 := Time.get_ticks_usec()
	_process_inner(delta)
	prof_usec += Time.get_ticks_usec() - u0

func _process_inner(delta: float) -> void:
	if fixed_dt > 0.0:
		delta = fixed_dt
	time += delta
	RenderingServer.global_shader_parameter_set("vfx_time", time)
	# The GPU animates the quads. Between expirations only the lights need
	# per-frame CPU updates. Sweep periodically for freed tank anchors.
	if time >= _next_expiry:
		_sweep_live()
	for light in _active_lights:
		if is_instance_valid(light.n):
			_update_light(light)
		else:
			_next_expiry = time
	_update_shots(delta)
	_update_status(delta)
	if touch and touch.under: touch.under.step(time)

func _sweep_live() -> void:
	_next_expiry = time + 1.0/60.0
	_active_lights.clear()
	var i := live.size() - 1
	while i >= 0:
		var e: Dictionary = live[i]
		if not is_instance_valid(e.n):  # its tank (anchor) was freed
			if e.has("light"):
				_lights_active -= 1
			live.remove_at(i)
		elif time >= e.end:
			_release(e)
			live.remove_at(i)
		else:
			_next_expiry = minf(_next_expiry, e.end)
			if e.has("light"): _active_lights.append(e)
		i -= 1

# ---------------------------------------------------------------- quads

func _take(parent: Node) -> MeshInstance3D:
	var n: MeshInstance3D = null
	while not _pool.is_empty() and n == null:
		var c = _pool.pop_back()  # untyped: may be a freed node (its tank was removed)
		if is_instance_valid(c):
			n = c
	if n == null:
		n = MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		n.extra_cull_margin = 6.0
		parent.add_child(n)
	elif n.get_parent() != parent:
		n.get_parent().remove_child(n)
		parent.add_child(n)
	n.visible = true
	return n

func _release(e: Dictionary) -> void:
	var n = e.n
	if not is_instance_valid(n):
		return
	n.visible = false
	if n.get_parent() != self:  # parked under a turret it would still follow every turn of it
		n.get_parent().remove_child(n)
		add_child(n)
	if e.has("light"):
		_lights_active -= 1
		_light_pool.append(n)
		return
	_pool.append(n)

# ctx: pos, dir (unit, forward), a/b (beam ends), anchor (node to follow; local forward is -Z), ground (height)
func spawn(L: Dictionary, ctx: Dictionary, life_override := -1.0) -> Array:
	var kind: String = L.get("mode", "sprite")
	if kind == "light":
		var l = _light(L, ctx, life_override)
		return [] if l == null else [l]
	if kind == "particles":
		return []
	var out := []
	var count := int(L.get("count", 1))
	for c in count:
		out.append(_spawn_quad(L, ctx, life_override))
	return out

func _spawn_quad(L: Dictionary, ctx: Dictionary, life_override: float) -> MeshInstance3D:
	var anchor: Node3D = ctx.get("anchor")
	var parent: Node = anchor if anchor else self
	var n := _take(parent)
	var kind: String = L.get("mode", "sprite")
	n.mesh = _strip if float(L.get("wave_amp", 0.0)) > 0.0 else _quad
	n.material_override = material(L)
	var fwd: Vector3 = Vector3.FORWARD if anchor else ctx.get("dir", Vector3.FORWARD)
	var base: Vector3 = Vector3.ZERO if anchor else ctx.get("pos", Vector3.ZERO)
	var spread := float(L.get("spread", 0.0))
	var jitter := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 1), rng.randf_range(-1, 1)) * spread if spread > 0.0 else Vector3.ZERO
	var pos := base + fwd * float(L.get("offset", 0.0)) + Vector3.UP * float(L.get("lift", 0.0)) + jitter
	var size = L.get("size", 1.0)
	var w := float(size[0]) if size is Array else float(size)
	var h := float(size[1]) if size is Array else float(size)
	var sv := float(L.get("size_var", 0.0))
	if sv > 0.0:
		var k := 1.0 + rng.randf_range(-sv, sv)
		w *= k
		h *= k
	if ctx.get("sunk", false) and kind == "sprite":  # under water: small and brief
		w *= 0.62
		h *= 0.62
	var uv_len := 1.0
	match kind:
		"sprite":
			if ctx.get("sit", false):  # a burst on the ground sits on it: the lower edge of the tilted picture at its level
				pos.y = maxf(pos.y, float(ctx.ground) + h * float(L.get("grow", 1.0)) * SIT)
			n.transform = Transform3D(Basis.from_scale(Vector3(w, h, 1.0)), pos)
		"streak":  # w = width, h = length, from pos forward
			n.transform = _beam_xform(pos, pos + fwd * h, w)
		"beam":
			var a: Vector3 = ctx.a
			var b: Vector3 = ctx.b
			var f0 := float(L.get("from", 0.0))
			var f1 := float(L.get("to", 1.0))
			var aa := a.lerp(b, f0) + Vector3.UP * float(L.get("lift", 0.0))
			var bb := a.lerp(b, f1) + Vector3.UP * float(L.get("lift", 0.0))
			n.transform = _beam_xform(aa, bb, w)
			if L.has("uv_per_m"):
				uv_len = maxf(0.05, aa.distance_to(bb) * float(L.uv_per_m))
		"ground":
			if L.get("along_beam", false) and ctx.has("a"):  # long glow on the ground under a beam
				var a2: Vector3 = ctx.a
				var b2: Vector3 = ctx.b
				var d2 := Vector3(b2.x - a2.x, 0, b2.z - a2.z)
				h = d2.length() * h + w * 0.5
				pos = (a2 + b2) * 0.5
				fwd = d2.normalized() if d2.length() > 0.01 else fwd
			var g: float = ctx.get("ground", 0.0)
			var p := Vector3(pos.x, g + 0.02 + float(L.get("lift", 0.0)), pos.z)
			var yaw := rng.randf() * TAU if L.get("rot", 0) is String else atan2(-fwd.x, -fwd.z)
			n.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(Vector3(w, h, 1)), p)
			if anchor:
				n.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(Vector3(w, h, 1)), Vector3(n.global_position.x, g + 0.03, n.global_position.z))
	var life := life_override if life_override > 0.0 else float(L.get("life", 0.5))
	var delay := float(L.get("delay", 0.0))
	n.set_instance_shader_parameter("t0", time + delay)
	n.set_instance_shader_parameter("life", life)
	var r = L.get("rot", 0.0)
	n.set_instance_shader_parameter("rot", rng.randf() * TAU if r is String else deg_to_rad(float(r)))
	n.set_instance_shader_parameter("uv_len", uv_len)
	n.set_instance_shader_parameter("floor_y", float(ctx.ground) if ctx.has("burst") else -1000.0)
	n.set_instance_shader_parameter("cut", float(ctx.get("cut", 1.0)) if L.get("blend", "add") == "mix" or ctx.get("sunk", false) else 1.0)
	n.set_instance_shader_parameter("pull", h * 0.6 if ctx.get("free", false) and kind == "sprite" else 0.0)
	n.set_instance_shader_parameter("alpha", 1.0)
	n.set_instance_shader_parameter("frame0", float(rng.randi() % maxi(1, int(L.get("frames", tex_info[L.tex].frames)))) if L.get("frame0", "") == "random" else 0.0)
	var entry := {"n": n, "end": time + delay + life}
	n.set_meta("e", entry)
	live.append(entry)
	_next_expiry = minf(_next_expiry, entry.end)
	stats_spawned += 1
	return n

func _beam_xform(a: Vector3, b: Vector3, width: float) -> Transform3D:
	var v := b - a
	var len := maxf(v.length(), 0.001)
	var d := v / len
	var side := d.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	return Transform3D(Basis(side * width, v if v.length() > 0.001 else d * 0.001, side.cross(d).normalized() * 0.1), (a + b) * 0.5)

# Moves an existing beam quad (Isida, live streams).
func set_beam(n: MeshInstance3D, L: Dictionary, a: Vector3, b: Vector3) -> void:
	var size = L.get("size", 1.0)
	var w := float(size[0]) if size is Array else float(size)
	n.global_transform = _beam_xform(a, b, w)
	if L.has("uv_per_m"):
		n.set_instance_shader_parameter("uv_len", maxf(0.05, a.distance_to(b) * float(L.uv_per_m)))

func kill(nodes: Array) -> void:  # hide a set of spawned quads now
	for n in nodes:
		if is_instance_valid(n):
			if n is OmniLight3D:
				n.light_energy = 0.0
			else:
				n.set_instance_shader_parameter("life", 0.0)
			if n.has_meta("e"):
				n.get_meta("e").end = time
				_next_expiry = time

# ---------------------------------------------------------------- lights

func _light(L: Dictionary, ctx: Dictionary, life_override: float) -> OmniLight3D:
	if not lights_enabled or _lights_active >= MAX_LIGHTS:
		return null
	var anchor: Node3D = ctx.get("anchor")
	var parent: Node = anchor if anchor else self
	var l: OmniLight3D = null
	while not _light_pool.is_empty() and l == null:
		var c = _light_pool.pop_back()
		if is_instance_valid(c):
			l = c
	if l == null:
		l = OmniLight3D.new()
		l.shadow_enabled = false
		l.light_specular = 0.2
		parent.add_child(l)
	elif l.get_parent() != parent:
		l.get_parent().remove_child(l)
		parent.add_child(l)
	var fwd: Vector3 = Vector3.FORWARD if anchor else ctx.get("dir", Vector3.FORWARD)
	var base: Vector3 = Vector3.ZERO if anchor else ctx.get("pos", Vector3.ZERO)
	l.position = base + fwd * float(L.get("offset", 0.0)) + Vector3.UP * float(L.get("lift", 0.0))
	if ctx.get("sit", false): l.position = base + Vector3.UP * 0.7  # over the place, not in the grass
	if L.has("at") and ctx.has("a"):  # "mid", or its share of the way along a beam
		l.global_position = ctx.a.lerp(ctx.b, 0.5 if L.at is String else float(L.at)) + Vector3.UP * float(L.get("lift", 0.0))
	l.light_color = _color(L.get("color", "#ffffff"))
	if l.light_color.b > l.light_color.r + 0.15:  # a cold lamp on green grass gives lime, not cold: paler and less green
		l.light_color.r = maxf(l.light_color.r, l.light_color.b * 0.52)
		l.light_color.g *= 0.72
	var dim := float(ctx.get("dim", 1.0))  # what lights the ground lights no more of it than it burns, and warmer
	if dim < 1.0: l.light_color = l.light_color.lerp(Color(1.0, 0.42, 0.16), 0.45 if l.light_color.r > l.light_color.b else 0.0)
	l.omni_range = float(L.get("range", 4.0)) * dim
	l.omni_attenuation = float(L.get("attenuation", 1.0))
	l.light_energy = 0.0
	l.visible = true
	_lights_active += 1
	var life := (life_override if life_override > 0.0 else float(L.get("life", 0.3))) * dim
	var delay := float(L.get("delay", 0.0))
	var e := {"n": l, "light": true, "t0": time + delay, "life": life, "end": time + delay + life,
		"energy": float(L.get("energy", 2.0)) * (0.8 if dim < 1.0 else 1.0) * (1.0 + float(L.get("night", 0.0)) * night), "fade_in": float(L.get("fade_in", 0.0)), "fade_out": float(L.get("fade_out", 0.6)),
		"flicker": float(L.get("flicker", 0.0))}
	l.set_meta("e", e)
	live.append(e)
	_active_lights.append(e)
	_next_expiry = minf(_next_expiry, e.end)
	_update_light(e)
	return l

func _update_light(e: Dictionary) -> void:
	var x := clampf((time - e.t0) / maxf(e.life, 0.001), 0.0, 1.0)
	var a := 1.0 if e.fade_in <= 0.0 else smoothstep(0.0, e.fade_in, x)
	a *= 1.0 - smoothstep(1.0 - maxf(e.fade_out, 0.0001), 1.0, x)
	if time < e.t0:
		a = 0.0
	if e.flicker > 0.0:
		a *= 1.0 - e.flicker * (0.5 + 0.5 * sin(time * 31.0 + e.t0 * 7.0))
	e.n.light_energy = e.energy * a

# ---------------------------------------------------------------- one-shot weapon events

func play(layers: Array, ctx: Dictionary, life_override := -1.0) -> Array:
	var out := []
	for L in layers:
		out.append_array(spawn(L, ctx, life_override))
	return out

func muzzle_ctx(tank: Tank) -> Dictionary:
	return {"anchor": tank.muzzle_anchor(), "pos": tank.muzzle_position(), "dir": tank.barrel_forward(), "ground": tank.global_position.y}

# Railgun charge (and any other "charge" phase): follows the barrel.
func charge(tank: Tank) -> float:
	var p := profile(tank.turret_type, tank.turret_mod)
	play(p.get("charge", []), muzzle_ctx(tank))
	return float(p.get("charge_time", 0.0))

# Shot leaving the barrel towards `to` (the barrel points there). Hitscan weapons get beam + impact at once,
# projectile weapons fly and call on_hit when they arrive.
# struck: what the shot comes to when it is no tank: "wall", "wood", "armour" of a worker, "land"; "" - nothing, it is lost in the air.
func shot(tank: Tank, to: Vector3, target: Tank = null, on_hit := Callable(), missed := false, struck := "") -> void:
	var p := profile(tank.turret_type, tank.turret_mod)
	var from := tank.muzzle_position()
	var dir := tank.barrel_forward()
	var ctx := muzzle_ctx(tank)
	play(_without_smoke(p, "muzzle"), ctx)
	play(p.get("muzzle_world", []), {"pos": from, "dir": dir, "ground": ctx.ground})
	if touch: touch.fired(tank, from, dir)
	if p.has("projectile"):
		_projectile(p, from, dir if struck == "" else (to - from).normalized(), from.distance_to(to), target, on_hit, ctx.ground, struck)
		if touch and touch.under: touch.under.follow(shots[-1], tank.turret_type, tank, float(p.projectile.speed))
		return
	var bctx := {"a": from, "b": to, "pos": to, "dir": dir, "ground": ctx.ground}
	play(p.get("beam", []), bctx)
	if touch and touch.under and tank.turret_type == "railgun": touch.under.ray(tank, from, to)
	if (not missed or struck != "") and p.has("pellets"):
		var pe: Dictionary = p.pellets
		for i in int(pe.count):
			var spread := float(pe.spread)
			var off := Vector3(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread) * 0.4, rng.randf_range(-spread, spread))
			var b2 := to + off
			if touch and struck == "land":  # each pellet digs its own little hole
				b2.y = touch.level(b2) + 0.04
				touch.hit("pellet", b2, dir, struck)
			play(pe.get("beam", []), {"a": from, "b": b2, "pos": b2, "dir": dir, "ground": ctx.ground})
			play(pe.get("impact", []), {"pos": b2, "dir": dir, "ground": ctx.ground})
	if not missed or struck != "": impact(p, to, dir, ctx.ground, struck if struck != "" else "armour")
	if on_hit.is_valid():
		on_hit.call()

# The round ball of smoke before the barrel is the business of touch.gd when there is one: the same size and colour, but torn and drifting.
const FUMES := ["thunder/all/smoke_ring", "hammer/all/smoke"]
func _without_smoke(p: Dictionary, part: String) -> Array:
	var all: Array = p.get(part, [])
	return all.filter(func(L): return not L.get("tex", "") in FUMES) if touch else all

# Destroyed tank (common, not per gun).
func death(pos: Vector3, ground: float) -> void:
	play(data.get("common", {}).get("death", []), {"pos": pos, "dir": Vector3.FORWARD, "ground": ground})

func impact(p: Dictionary, pos: Vector3, dir: Vector3, ground: float, struck := "armour") -> void:
	var layers: Array = p.get("impact", [])
	if touch:
		touch.hit(p.gun, pos, dir, struck, _color(p.get("vars", {}).get("color", p.get("vars", {}).get("flash", "#ffb84d"))))
		# no burnt mark on water nor in the air beside a wall
		var wet: bool = struck == "land" and touch.over_water(pos)
		if wet:  # the water puts the fire out: a short flash below, no brown smoke
			layers = layers.filter(func(L): return L.get("mode", "sprite") != "ground" and L.get("blend", "add") != "mix")
		elif struck != "armour" and struck != "land":
			layers = layers.filter(func(L): return L.get("mode", "sprite") != "ground")
		play(layers, {"pos": pos, "dir": -dir, "a": pos, "b": pos, "ground": ground, "burst": true, "sit": struck == "land" and not wet, "sunk": wet,
			"free": struck in ["land", "wall", "wood"], "cut": 0.26 if wet else 0.52, "dim": 1.0 if struck == "armour" else 0.62})
		return
	play(layers, {"pos": pos, "dir": -dir, "a": pos, "b": pos, "ground": ground})

func _projectile(p: Dictionary, from: Vector3, dir: Vector3, dist: float, target: Tank, on_hit: Callable, ground: float, struck := "") -> void:
	var pr: Dictionary = p.projectile
	var speed := float(pr.speed)
	var flight := dist / speed
	var carrier: Node3D = null
	while not _carrier_pool.is_empty() and carrier == null:
		var c = _carrier_pool.pop_back()
		if is_instance_valid(c):
			carrier = c
	if carrier == null:
		carrier = Node3D.new()
		add_child(carrier)
	carrier.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), from)
	var nodes := play(pr.get("layers", []), {"anchor": carrier, "ground": ground}, flight + 0.02)
	var trails := []
	for L in pr.get("trail", []):
		var n := _spawn_quad(L, {"anchor": carrier}, flight + 0.02)
		nodes.append(n)
		trails.append([n, L])
	shots.append({"node": carrier, "dir": dir, "left": dist, "gone": 0.0, "speed": speed, "target": target, "local": target.visual.to_local(from+dir*dist) if target else Vector3.ZERO, "on_hit": on_hit,
		"p": p, "nodes": nodes, "trails": trails, "ground": ground, "struck": struck, "to": from + dir * dist})

func _update_shots(delta: float) -> void:
	var i := shots.size() - 1
	while i >= 0:
		var s: Dictionary = shots[i]
		var step: float = minf(s.speed * delta, s.left)
		if s.target and s.target.alive and s.left>0:
			# Preserve flight time and finish at the same local point as the impulse.
			s.node.global_position = s.node.global_position.lerp(s.target.visual.to_global(s.local),step/s.left)
		else:
			s.node.global_position += s.dir * step
		s.left -= step
		s.gone += step
		for t in s.trails:  # trail behind the shot, never longer than the way flown
			var L: Dictionary = t[1]
			var size = L.get("size", [0.3, 1.0])
			var len := minf(float(size[1]), s.gone)
			t[0].transform = _beam_xform(Vector3.ZERO, Vector3.BACK * maxf(len, 0.01), float(size[0]))
		if s.left <= 0.0:
			kill(s.nodes)
			if s.target and s.target.alive:
				impact(s.p, s.target.visual.to_global(s.local), s.dir, s.ground)
			elif s.struck != "":
				impact(s.p, s.to, s.dir, s.ground if s.struck != "land" else touch.level(s.to) if touch else s.ground, s.struck)
			if s.on_hit.is_valid() and (s.target == null or s.target.alive):
				s.on_hit.call()
			_carrier_pool.append(s.node)
			shots.remove_at(i)
		i -= 1

# ---------------------------------------------------------------- streams (Firebird, Freeze, Isida)

# on: the gun is firing; reach: distance to cover; to: end point for beam streams; mode: "damage" / "heal"
func stream_update(tank: Tank, on: bool, reach := 8.0, to := Vector3.ZERO, mode := "damage") -> void:
	var st: Dictionary = _streams.get(tank, {})
	# a gun that loses aim for a moment keeps its stream (no restart flicker, far fewer spawns)
	if on:
		if not st.is_empty():
			st.hold = STREAM_HOLD
	# never hold across a mode change: the beam still points at the previous target and would take the new colour
	elif not st.is_empty() and st.on and st.mode == mode and st.get("hold", 0.0) > 0.0 and tank.alive:
		st.hold -= get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
		on = true
		if st.has("last_to"):
			to = st.last_to
	if st.is_empty():
		if not on:
			return
		st = {"on": false, "mode": "", "nodes": [], "beams": [], "end_nodes": [], "particles": []}
		_streams[tank] = st
	var p := profile(tank.turret_type, tank.turret_mod)
	var sp: Dictionary = p.get("stream_" + mode, p.get("stream", {}))
	if on and (not st.on or st.mode != mode):
		_stream_stop(st)
		st.mode = mode
		var ctx := muzzle_ctx(tank)
		st.nodes = play(sp.get("nozzle", []), ctx, 1.0e6)
		for L in sp.get("beam", []):
			var n := _spawn_quad(L, {"a": ctx.pos, "b": to, "pos": to, "dir": ctx.dir}, 1.0e6)
			st.beams.append([n, L])
		st.end_nodes = []
		for L in sp.get("end", []):
			var n := _spawn_quad(L, {"pos": to, "dir": ctx.dir}, 1.0e6)
			st.end_nodes.append([n, L])
		for P in sp.get("particles", []):
			var ps := _particles_for(P, tank.turret_type + str(tank.turret_mod) + mode, reach)
			st.particles.append(ps)
		st.on = true
		st.began = time
	elif not on and st.on:
		_stream_stop(st)
		if touch and touch.under and st.has("far") and is_instance_valid(tank): touch.under.tail(tank.turret_type, st.mouth, st.far)
		st.on = false
	if not on:
		return
	st.last_to = to
	# fire and cold go over the ground on their way: a mark every now and then
	if touch and mode == "damage" and tank.turret_type in ["flamethrower", "freeze"] and time >= float(st.get("lick", 0.0)):
		st.lick = time + 0.13
		var mouth := tank.muzzle_position()
		var way := minf(reach, mouth.distance_to(to) + 1.5) if to != Vector3.ZERO else reach
		touch.lick(mouth + tank.barrel_forward() * way * rng.randf_range(0.42, 1.0), tank.turret_type == "freeze")
	if touch and touch.under and time >= float(st.get("laid", 0.0)):
		st.laid = time + touch.under.AGAIN
		var mouth := tank.muzzle_position()
		var far: float = reach * touch.under.PUFF_REACH
		if to != Vector3.ZERO: far = minf(far, mouth.distance_to(to) + 1.0)
		far *= clampf((time - float(st.get("began", 0.0))) / 0.38, 0.12, 1.0)  # the light runs out with the fire, not before it
		st.mouth = mouth
		st.far = tank.barrel_forward() * far
		touch.under.stream(tank.turret_type, mode, tank, mouth, st.far, to)
	var from := tank.muzzle_position()
	var xf := Transform3D(Basis.looking_at(tank.barrel_forward(), Vector3.UP), from)
	for ps in st.particles:
		ps.global_transform = xf
		if not ps.emitting:
			ps.emitting = true
	for b in st.beams:
		set_beam(b[0], b[1], from, to)
	for e in st.end_nodes:
		e[0].global_position = to + (from - to).normalized() * float(e[1].get("offset", 0.0))

func _stream_stop(st: Dictionary) -> void:
	kill(st.nodes)
	var beam_nodes := []
	for b in st.beams:
		beam_nodes.append(b[0])
	for e in st.end_nodes:
		beam_nodes.append(e[0])
	kill(beam_nodes)
	st.nodes = []
	st.beams = []
	st.end_nodes = []
	for ps in st.particles:
		ps.emitting = false
		_free_particles(ps)
	st.particles = []

func stream_forget(tank: Tank) -> void:
	if _streams.has(tank):
		_stream_stop(_streams[tank])
		_streams.erase(tank)

# Particle emitters are pooled by their definition.
func _particles_for(P: Dictionary, key: String, reach: float) -> GPUParticles3D:
	var ck := "%s_%s_%d" % [key, P.tex, int(reach * 10)]
	var pool: Array = _particle_cache.get(ck, [])
	_particle_cache[ck] = pool
	while not pool.is_empty():
		var old = pool.pop_back()
		if is_instance_valid(old):
			emitters.append(old)
			old.visible = true
			return old
	var ps := GPUParticles3D.new()
	var life := float(P.get("lifetime", 0.5))
	ps.amount = int(P.get("amount", 32))
	ps.lifetime = life
	ps.local_coords = bool(P.get("local", false))
	ps.fixed_fps = 0
	ps.explosiveness = float(P.get("explosiveness", 0.0))
	ps.randomness = float(P.get("randomness", 0.2))
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.visibility_aabb = AABB(Vector3(-20, -6, -20), Vector3(40, 16, 40))
	ps.draw_order = GPUParticles3D.DRAW_ORDER_LIFETIME if P.get("blend", "add") == "mix" else GPUParticles3D.DRAW_ORDER_INDEX
	ps.process_material = _process_material(P, reach)
	ps.draw_pass_1 = _particle_mesh(P)
	ps.emitting = false
	ps.set_meta("ck", ck)
	add_child(ps)
	emitters.append(ps)
	return ps

func _free_particles(ps: GPUParticles3D) -> void:
	emitters.erase(ps)
	var ck: String = ps.get_meta("ck")
	# give the last particles time to die, then park it
	get_tree().create_timer(ps.lifetime + 0.1).timeout.connect(func():
		if is_instance_valid(ps) and not ps.emitting:
			ps.visible = false
			_particle_cache[ck].append(ps))

func _process_material(P: Dictionary, reach: float) -> ParticleProcessMaterial:
	var key := "pm_%d" % int(reach * 10)
	if P.has(key):
		return P[key]
	var pm := ParticleProcessMaterial.new()
	var life := float(P.get("lifetime", 0.5))
	var shape: String = P.get("shape", "point")
	if shape == "sphere":
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = float(P.get("radius", 0.5))
	elif shape == "box":
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		var bx = P.get("box", [1, 0.5, 1])
		pm.emission_box_extents = Vector3(bx[0], bx[1], bx[2])
	var d = P.get("direction", [0, 0, -1])
	pm.direction = Vector3(d[0], d[1], d[2])
	pm.spread = float(P.get("spread", 10.0))
	var speed := float(P.get("speed", 0.0))
	if P.get("reach_speed", false):  # cover the weapon range during the particle life
		speed = reach / life * float(P.get("reach_k", 1.0))
	pm.initial_velocity_min = speed * float(P.get("speed_min_k", 0.85))
	pm.initial_velocity_max = speed
	var g = P.get("gravity", [0, 0, 0])
	pm.gravity = Vector3(g[0], g[1], g[2])
	pm.damping_min = float(P.get("damping", 0.0))
	pm.damping_max = float(P.get("damping", 0.0))
	pm.angle_min = -180.0 if P.get("rot_random", true) else 0.0
	pm.angle_max = 180.0 if P.get("rot_random", true) else 0.0
	pm.angular_velocity_min = -float(P.get("spin", 0.0))
	pm.angular_velocity_max = float(P.get("spin", 0.0))
	var sc = P.get("scale", [0.3, 1.0])
	var curve := Curve.new()
	curve.max_value = maxf(1.0, float(sc.max()))
	for i in sc.size():
		curve.add_point(Vector2(float(i) / maxf(1.0, sc.size() - 1.0), float(sc[i])))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	pm.scale_min = 1.0 - float(P.get("scale_var", 0.15))
	pm.scale_max = 1.0 + float(P.get("scale_var", 0.15))
	var ramp: Array = P.get("colors", [[0.0, "#ffffff"], [1.0, "#ffffff00"]])
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array()
	grad.colors = PackedColorArray()
	for c in ramp:
		grad.add_point(float(c[0]), _color(c[1]))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	var info: Dictionary = tex_info[P.tex]
	var frames := int(P.get("frames", info.frames))
	if frames > 1:
		var total := float(int(info.cols) * int(info.rows))
		if P.get("anim_loop", false):
			pm.anim_speed_min = float(P.get("anim_fps", 30.0)) * life / total
			pm.anim_speed_max = pm.anim_speed_min
		else:
			pm.anim_speed_min = float(frames) / total  # whole used sheet over the particle life
			pm.anim_speed_max = pm.anim_speed_min
		pm.anim_offset_max = float(P.get("anim_offset", 0.0))
	P[key] = pm
	return pm

func _particle_mesh(P: Dictionary) -> QuadMesh:
	# colour comes from the ramp (vertex colour) times tint
	if P.has("_mesh"):
		return P._mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if P.get("blend", "add") == "add":
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = texture(P.tex)
	var tint := _color(P.get("tint", "#ffffff"))
	if float(P.get("desat", 0.0)) > 0.0:
		pass  # particle textures are chosen white / neutral; tint does the colour
	mat.albedo_color = tint * Color(float(P.get("intensity", 1.0)), float(P.get("intensity", 1.0)), float(P.get("intensity", 1.0)), 1.0)
	var info: Dictionary = tex_info[P.tex]
	mat.particles_anim_h_frames = int(info.cols)
	mat.particles_anim_v_frames = int(info.rows)
	mat.particles_anim_loop = bool(P.get("anim_loop", false))
	mat.disable_receive_shadows = true
	var q := QuadMesh.new()
	var s = P.get("size", 1.0)
	q.size = Vector2(float(s), float(s))
	q.material = mat
	P["_mesh"] = q
	return q

# ---------------------------------------------------------------- statuses on the target

# kind: "burn" (Firebird), "freeze" (Freeze), "heal" (Isida). `source` = the tank whose weapon caused it (colours).
func status_update(tank: Tank, kind: String, on: bool, source: Tank = null) -> void:
	var all: Dictionary = _status.get(tank, {})
	var s: Dictionary = all.get(kind, {})
	if s.is_empty():
		if not on:
			return
		s = {"k": 0.0, "target": 0.0, "nodes": [], "particles": [], "prof": {}}
		all[kind] = s
		_status[tank] = all
	if on and s.target < 1.0:
		var src_type: String = source.turret_type if source else {"burn": "firebird", "freeze": "freeze", "heal": "isida"}[kind]
		var src_mod: int = source.turret_mod if source else 0
		var sp: Dictionary = profile(src_type, src_mod).get("status", {})
		s.prof = sp
		s.target = 1.0
		var ctx := {"anchor": tank.status_anchor(), "ground": tank.global_position.y}
		s.nodes = play(sp.get("layers", []), ctx, 1.0e6)
		s.scales=s.nodes.map(func(node): return node.scale)
		for P in sp.get("particles", []):
			var ps := _particles_for(P, "status_" + kind + str(src_mod), 1.0)
			ps.emitting = true
			s.particles.append(ps)
	elif not on and s.target > 0.0:
		s.target = 0.0
		kill(s.nodes)
		s.nodes = []
		for ps in s.particles:
			ps.emitting = false
			_free_particles(ps)
		s.particles = []

func status_clear(tank: Tank) -> void:
	for kind in STATUS_ORDER:
		status_update(tank, kind, false)
	if _status.has(tank):
		for m in tank.meshes:
			m.material_overlay = null
		_status.erase(tank)

func _update_status(delta: float) -> void:
	for tank in _status.keys():
		if not is_instance_valid(tank):
			_status.erase(tank)
			continue
		var all: Dictionary = _status[tank]
		var best := ""
		var best_k := 0.0
		for kind in STATUS_ORDER:
			if not all.has(kind):
				continue
			var s: Dictionary = all[kind]
			var rate := float(s.prof.get("fade_in", 3.0)) if s.target > s.k else float(s.prof.get("fade_out", 1.5))
			var degree:float=absf(tank.heat) if tank.stats and kind!="heal" else 1.
			s.k = move_toward(s.k, s.target*degree, rate * delta)
			for i in s.nodes.size(): s.nodes[i].scale=s.scales[i]*maxf(.001,s.k)
			for ps in s.particles:
				ps.amount_ratio=s.k
				ps.global_position = tank.global_position
			if s.k > 0.001 and best == "":
				best = kind
				best_k = s.k
		var ov: ShaderMaterial = null
		if best != "":
			ov = _overlay(all[best].prof, best)
		for m in tank.meshes:
			if m.material_overlay != ov:
				m.material_overlay = ov
			if ov:
				m.set_instance_shader_parameter("status_k", best_k)
		if best == "":
			var idle := true
			for kind in all:
				if all[kind].target > 0.0:
					idle = false
			if idle:
				_status.erase(tank)

func _overlay(sp: Dictionary, kind: String) -> ShaderMaterial:
	if sp.has("_overlay"):
		return sp._overlay
	var o: Dictionary = sp.get("overlay", {})
	var m := ShaderMaterial.new()
	m.shader = _overlay_shader
	m.set_shader_parameter("kind", {"freeze": 0, "burn": 1, "heal": 2}[kind])
	m.set_shader_parameter("color_a", _color(o.get("color_a", "#bfe6ff")))
	m.set_shader_parameter("color_b", _color(o.get("color_b", "#ffffff")))
	m.set_shader_parameter("strength", float(o.get("strength", 1.0)))
	sp["_overlay"] = m
	return m

# Live sprite effects + particles of all currently emitting emitters (bench statistics).
func particle_count() -> int:
	var total := live.size()
	for p in emitters:
		if p.emitting:
			total += p.amount
	return total
