class_name GraphicsLook
extends RefCounted

# The 'Beeld' slider in the menu, from 0 to 3, so a tablet that struggles can be
# tuned back:
#   0 Snelst    no shadows, no glow, no anti-aliasing, plain water;
#   1 Eenvoudig the plain look of before (shadows, glow, 2x anti-aliasing);
#   2 Mooi      the techniques below that the Compatibility renderer carries well;
#   3 Mooist    also baked ambient occlusion, sun shafts, a sharper sky
#               reflection and 4x anti-aliasing.
#
# The techniques, per level:
# - (2) procedural noise: a shared seamless noise texture breaks up the flat land colours;
# - (2) normal map and roughness: the same noise as a normal map, with a slight sheen, so
#   the sun picks out a grain on the land;
# - (3) ambient occlusion (baked): buildings and trees get darker towards the ground in
#   their vertex colours, so they stand on the map instead of floating;
# - (2) sky: a richer studio sky with a sun for the reflections on the aircraft;
# - (2) soft shadows: blurred shadow edges;
# - (2) planar reflection (cheap variant): the water shader reflects the sky with a
#   fresnel term and a sun glint on rippled noise, without a second camera;
# - (3) volumetric light (cheap variant): faint, slowly moving sun shafts over the
#   view, drawn in the screen vignette; off in 'Rustige beelden';
# - (2) colour grade: a warm, slightly lifted grade on top of the existing contrast.
# Not used: subsurface scattering and motion blur cost a lot on a tablet and add
# little to a top-down map; SSAO, screen-space reflections and volumetric fog do
# not exist in the Compatibility renderer.

const LEVELS = ["Snelst","Eenvoudig","Mooi","Mooist"]
const DEFAULT_LEVEL = 2
static var level: int = DEFAULT_LEVEL
static var fine: bool = true
static var extra: bool = false

static func set_level(value: int) -> void:
	level = clampi(value, 0, LEVELS.size() - 1)
	fine = level >= 2
	extra = level >= 3

static func level_text() -> String:
	return "Beeld: %s" % LEVELS[level]

# What a level adds, for the hint under the slider.
static func level_hint() -> String:
	return ["Zo licht mogelijk: geen schaduwen en geen gloed. Voor een tablet die hapert.",
		"Het eenvoudige beeld: schaduwen en gloed, gewoon water.",
		"Korrel op het land, glinsterend water dat de lucht spiegelt, zachte schaduwen en warmere kleuren.",
		"Alles van Mooi, plus schaduw onderaan huizen en bomen, zonnestralen en scherpere randen."][level]
static var _detail: NoiseTexture2D
static var _bumps: NoiseTexture2D
static var _sky_fine: Sky
static var _grade: GradientTexture1D

static func noise(frequency: float, octaves: int, seed_value: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = octaves
	n.seed = seed_value
	return n

# Soft light and dark patches, around grey: multiplied over the land it keeps the colour.
static func detail_texture() -> NoiseTexture2D:
	if _detail == null:
		_detail = NoiseTexture2D.new()
		_detail.width = 256
		_detail.height = 256
		_detail.seamless = true
		_detail.generate_mipmaps = true
		_detail.noise = noise(.012, 4, 1206)
		var ramp = Gradient.new()
		ramp.set_color(0, Color(.84, .86, .8))
		ramp.set_color(1, Color(1.0, 1.0, .98))
		_detail.color_ramp = ramp
	return _detail

static func bump_texture() -> NoiseTexture2D:
	if _bumps == null:
		_bumps = NoiseTexture2D.new()
		_bumps.width = 256
		_bumps.height = 256
		_bumps.seamless = true
		_bumps.as_normal_map = true
		_bumps.bump_strength = 3.0
		_bumps.generate_mipmaps = true
		_bumps.noise = noise(.03, 3, 2412)
	return _bumps

# Land and fields: world-space noise so neighbouring pieces line up, a fine grain in the
# normal map and a little sheen. Unshaded materials keep their flat colour.
static func dress_land(m: StandardMaterial3D) -> void:
	if not fine or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * .045
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = detail_texture()
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	m.normal_enabled = true
	m.normal_texture = bump_texture()
	m.normal_scale = .45
	m.roughness = .86
	m.metallic_specular = .32

# Darker towards the ground: the walls of a building or tree get ao_floor at their foot and
# full colour from rise upwards. Works on the committed mesh of a scenery surface.
static func bake_ao(mesh: ArrayMesh, ground: float = 0.0, rise: float = 1.6, ao_floor: float = .62) -> ArrayMesh:
	if not extra or mesh == null or mesh.get_surface_count() == 0:
		return mesh
	var arrays = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	if normals.size() != verts.size():
		return mesh
	var colors = PackedColorArray()
	colors.resize(verts.size())
	for i in verts.size():
		var t = clampf((verts[i].y - ground) / rise, 0.0, 1.0)
		# Only walls and slopes darken: roofs, roads and fields (facing up) keep their colour.
		var side = clampf(1.0 - normals[i].y, 0.0, 1.0)
		var v = lerpf(1.0, lerpf(ao_floor, 1.0, t * t * (3.0 - 2.0 * t)), side)
		colors[i] = Color(v, v, v)
	arrays[Mesh.ARRAY_COLOR] = colors
	var out = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

static func ao_material(m: Material) -> Material:
	if not extra or not m is StandardMaterial3D:
		return m
	var copy: StandardMaterial3D = m.duplicate()
	copy.vertex_color_use_as_albedo = true
	copy.vertex_color_is_srgb = false
	return copy

# A sky with a sun: brighter top, warm horizon. Only seen in reflections.
static func sky() -> Sky:
	if not fine:
		return ToyLook.studio_sky()
	if _sky_fine == null:
		var m = ProceduralSkyMaterial.new()
		m.sky_top_color = Color("7fb3dc")
		m.sky_horizon_color = Color("f6e3c4")
		m.sky_curve = .1
		m.ground_bottom_color = Color("0e1a1f")
		m.ground_horizon_color = Color("6c7a72")
		m.ground_curve = .06
		m.sun_angle_max = 18.0
		m.sun_curve = .08
		m.energy_multiplier = 1.15
		_sky_fine = Sky.new()
		_sky_fine.sky_material = m
	_sky_fine.radiance_size = Sky.RADIANCE_SIZE_128 if extra else Sky.RADIANCE_SIZE_64
	return _sky_fine

# Warm lift in the shadows and a soft roll-off in the highlights.
static func grade() -> GradientTexture1D:
	if _grade == null:
		var g = Gradient.new()
		g.set_color(0, Color(.035, .045, .06))
		g.set_color(1, Color(1.0, .985, .94))
		g.add_point(.5, Color(.53, .51, .47))
		_grade = GradientTexture1D.new()
		_grade.gradient = g
		_grade.width = 256
	return _grade

static func apply_environment(e: Environment, sun: DirectionalLight3D, viewport: Viewport = null) -> void:
	e.sky = sky()
	e.glow_enabled = level >= 1
	e.adjustment_color_correction = grade() if fine else null
	e.adjustment_saturation = 1.1 if fine else 1.07
	e.glow_intensity = .78 if fine else .7
	if viewport != null:
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][level]
	if is_instance_valid(sun):
		sun.shadow_enabled = level >= 1
		sun.shadow_blur = 2.2 if fine else 1.0
		sun.light_specular = .4 if fine else .25

static func apply_water(m: ShaderMaterial) -> void:
	if m != null:
		m.set_shader_parameter("fine", fine)

static func apply_vignette(m: ShaderMaterial, calm: bool) -> void:
	if m != null:
		m.set_shader_parameter("rays", .055 if extra and not calm else 0.0)
