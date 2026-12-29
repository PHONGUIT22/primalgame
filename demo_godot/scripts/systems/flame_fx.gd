extends RefCounted

# ==============================================================================
# PRIMAL PS1 — SHARED VOLUMETRIC ANIMATED FLAME FX (ZERO SOLID ORANGE BLOBS)
# Reuses 3 crossed soft-alpha animated flame cards with a teardrop noise shader.
# Outer card uses blend_mix (depth_draw_never) so flames read clearly against
# BOTH dark caves/night AND bright snow/daylight sky; inner core uses blend_add.
# ==============================================================================

const FLAME_SHADER_CODE := """shader_type spatial;
render_mode %s, unshaded, cull_disabled, depth_draw_never;
uniform float phase = 0.0;
uniform float speed = 3.0;
uniform float intensity = 1.35;
uniform float alpha_scale = 0.90;
float h21(vec2 p) { p = fract(p * vec2(127.1, 311.7)); p += dot(p, p + 34.53); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * speed + phase;
	VERTEX.x += sin(t * 3.1 + h * 4.5) * 0.024 * h * h;
	VERTEX.z += cos(t * 2.5 + h * 3.8) * 0.020 * h * h;
}
void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float cx = abs(UV.x - 0.5) * 2.0;
	float t = TIME * speed + phase;
	float turb = vn(vec2(UV.x * 3.8, UV.y * 3.1 + t * 1.30)) * 0.65
	           + vn(vec2(UV.x * 7.2 - t * 0.32, UV.y * 5.6 + t * 2.10)) * 0.35;
	float w_env = pow(clamp(1.0 - h, 0.0, 1.0), 0.72) * smoothstep(0.0, 0.22, h) * 1.06;
	float lat = 1.0 - smoothstep(w_env * 0.14, max(w_env, 0.03), cx + (turb - 0.5) * 0.46 * (0.20 + h));
	float vfade = smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.38, 0.96, h + (0.48 - turb) * 0.52));
	float fl = clamp(lat * vfade * (0.86 + turb * 0.78), 0.0, 1.0);
	if (fl < 0.05) discard;
	vec3 col = mix(vec3(0.80, 0.14, 0.02), vec3(1.00, 0.44, 0.05), smoothstep(0.14, 0.55, fl));
	col = mix(col, vec3(1.00, 0.92, 0.46), smoothstep(0.52, 0.92, fl * (1.0 - h * 0.48)));
	ALBEDO = col * intensity;
	ALPHA = smoothstep(0.05, 0.42, fl) * alpha_scale;
}
"""

static var _mix_shader: Shader = null
static var _add_shader: Shader = null
static var _mesh_cache: Dictionary = {}


static func build_flame_cards(width: float, height: float) -> ArrayMesh:
	var key := "%.3f_%.3f" % [width, height]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	for k in range(3):
		var ang: float = float(k) * (PI / 3.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var bl := -dir * hw
		var br :=  dir * hw
		var tl := -dir * (hw * 0.88) + Vector3(0.0, height, 0.0)
		var tr :=  dir * (hw * 0.88) + Vector3(0.0, height, 0.0)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func make_flame_shader_mat(is_additive: bool = false, seed_phase: float = 0.0, speed: float = 3.1, intensity: float = 1.25, alpha_scale: float = 0.92) -> ShaderMaterial:
	var sh: Shader = null
	if is_additive:
		if _add_shader == null:
			_add_shader = Shader.new()
			_add_shader.code = FLAME_SHADER_CODE % "blend_add"
		sh = _add_shader
	else:
		if _mix_shader == null:
			_mix_shader = Shader.new()
			_mix_shader.code = FLAME_SHADER_CODE % "blend_mix"
		sh = _mix_shader
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("phase", seed_phase)
	sm.set_shader_parameter("speed", speed)
	sm.set_shader_parameter("intensity", intensity)
	sm.set_shader_parameter("alpha_scale", alpha_scale)
	sm.render_priority = 2 if is_additive else 1
	return sm


static func build_spear_flame(width: float = 0.28, height: float = 0.50, seed_phase: float = 0.0, add_rising_plume: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "SpearFlameFX"

	var outer := MeshInstance3D.new()
	outer.mesh = build_flame_cards(width, height)
	outer.material_override = make_flame_shader_mat(false, seed_phase, 3.0, 1.18, 0.90)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)

	var inner := MeshInstance3D.new()
	inner.mesh = build_flame_cards(width * 0.58, height * 0.68)
	inner.material_override = make_flame_shader_mat(true, seed_phase + 1.9, 3.7, 1.35, 0.90)
	inner.position = Vector3(0.0, height * 0.06, 0.0)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner)

	if add_rising_plume:
		# For first-person horizontal spear: second compact flame rising UP off the lashing (+Z in spear local space)!
		var rise_out := MeshInstance3D.new()
		rise_out.mesh = build_flame_cards(width * 0.85, height * 0.72)
		rise_out.material_override = make_flame_shader_mat(false, seed_phase + 3.1, 3.3, 1.15, 0.86)
		rise_out.position = Vector3(0.0, height * 0.28, 0.0)
		rise_out.rotation_degrees = Vector3(78.0, 0.0, 0.0)
		rise_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rise_out)

		var rise_in := MeshInstance3D.new()
		rise_in.mesh = build_flame_cards(width * 0.48, height * 0.48)
		rise_in.material_override = make_flame_shader_mat(true, seed_phase + 4.4, 4.0, 1.30, 0.88)
		rise_in.position = Vector3(0.0, height * 0.30, 0.02)
		rise_in.rotation_degrees = Vector3(78.0, 0.0, 0.0)
		rise_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rise_in)

	return root
