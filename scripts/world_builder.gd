extends Node3D

const SettingsManager := preload("res://scripts/settings_manager.gd")
const TextureFactory := preload("res://scripts/texture_factory.gd")

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sunlight: DirectionalLight3D

var window_mat: StandardMaterial3D
var lamp_bulb_mat: StandardMaterial3D
var light_pool_mat: StandardMaterial3D
var street_lamps: Array[OmniLight3D] = []
var light_pools: Array[MeshInstance3D] = []

var checkpoint_root: Node3D
var checkpoint_ring: MeshInstance3D
var checkpoint_beam: MeshInstance3D
var checkpoint_light: OmniLight3D

var _checkpoints: Array[Vector3] = [
	Vector3(0, 0.1, -42),
	Vector3(42, 0.1, -42),
	Vector3(84, 0.1, 0),
	Vector3(42, 0.1, 42),
	Vector3(0, 0.1, 84),
	Vector3(-42, 0.1, 42),
	Vector3(-84, 0.1, 0),
	Vector3(-42, 0.1, -42),
]

func build_world() -> void:
	_setup_sky_and_light()
	_setup_shared_materials()
	_build_ground_and_roads()
	_build_roundabout_plaza()
	_build_guardrails()
	_build_buildings()
	_build_streetlights()
	_build_trees_instanced()
	_build_distant_hills()
	_build_checkpoint_visual()

func get_checkpoints() -> Array[Vector3]:
	return _checkpoints

func update_checkpoint_visual(pos: Vector3, delta_time: float) -> void:
	if checkpoint_root == null:
		return
	checkpoint_root.global_position = pos
	if checkpoint_ring:
		checkpoint_ring.rotate_y(delta_time * 1.8)
		checkpoint_ring.position.y = 1.6 + sin(Time.get_ticks_msec() * 0.004) * 0.25

func apply_atmosphere(time_of_day: int, quality: int) -> void:
	if env == null or sky_mat == null or sunlight == null:
		return

	var is_night := (time_of_day == SettingsManager.TimeOfDay.NIGHT)
	var is_sunset := (time_of_day == SettingsManager.TimeOfDay.SUNSET)

	match time_of_day:
		SettingsManager.TimeOfDay.DAY:
			sky_mat.sky_top_color = Color("#2c6cb0")
			sky_mat.sky_horizon_color = Color("#a8d4f0")
			sky_mat.ground_bottom_color = Color("#2c382c")
			sky_mat.ground_horizon_color = Color("#7ea68a")
			sky_mat.sun_angle_max = 30.0
			sunlight.rotation_degrees = Vector3(-52, -35, 0)
			sunlight.light_color = Color("#fff7e8")
			sunlight.light_energy = 1.45
			env.ambient_light_color = Color("#9fc5e8")
			env.ambient_light_energy = 0.72
			env.fog_light_color = Color("#a8d2ee")
			env.fog_density = 0.0022
		SettingsManager.TimeOfDay.SUNSET:
			sky_mat.sky_top_color = Color("#2b2d5c")
			sky_mat.sky_horizon_color = Color("#f07c52")
			sky_mat.ground_bottom_color = Color("#261d24")
			sky_mat.ground_horizon_color = Color("#b86b52")
			sky_mat.sun_angle_max = 42.0
			sunlight.rotation_degrees = Vector3(-18, -58, 0)
			sunlight.light_color = Color("#ff9e5e")
			sunlight.light_energy = 1.35
			env.ambient_light_color = Color("#8f6f8a")
			env.ambient_light_energy = 0.68
			env.fog_light_color = Color("#d97e5c")
			env.fog_density = 0.0028
		SettingsManager.TimeOfDay.NIGHT:
			sky_mat.sky_top_color = Color("#070b18")
			sky_mat.sky_horizon_color = Color("#16233b")
			sky_mat.ground_bottom_color = Color("#06080f")
			sky_mat.ground_horizon_color = Color("#121a2b")
			sky_mat.sun_angle_max = 18.0
			sunlight.rotation_degrees = Vector3(-42, 40, 0)
			sunlight.light_color = Color("#7da4e0")
			sunlight.light_energy = 0.35
			env.ambient_light_color = Color("#243352")
			env.ambient_light_energy = 0.42
			env.fog_light_color = Color("#101b30")
			env.fog_density = 0.0036

	if window_mat:
		window_mat.emission_enabled = is_night or is_sunset
		window_mat.emission_energy_multiplier = 2.0 if is_night else (0.75 if is_sunset else 0.0)
	if lamp_bulb_mat:
		lamp_bulb_mat.emission_enabled = is_night or is_sunset
		lamp_bulb_mat.emission_energy_multiplier = 3.4 if is_night else (1.5 if is_sunset else 0.0)
	for pool in light_pools:
		pool.visible = is_night or is_sunset

	match quality:
		SettingsManager.QualityLevel.LOW:
			sunlight.shadow_enabled = false
			env.fog_enabled = false
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			for l in street_lamps:
				l.visible = false
		SettingsManager.QualityLevel.MEDIUM:
			sunlight.shadow_enabled = true
			env.fog_enabled = true
			get_viewport().msaa_3d = Viewport.MSAA_2X
			for i in range(street_lamps.size()):
				street_lamps[i].visible = is_night and (i % 2 == 0)
		SettingsManager.QualityLevel.HIGH:
			sunlight.shadow_enabled = true
			env.fog_enabled = true
			get_viewport().msaa_3d = Viewport.MSAA_4X
			for l in street_lamps:
				l.visible = is_night or is_sunset

func _setup_sky_and_light() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	world_env.environment = env
	add_child(world_env)

	sunlight = DirectionalLight3D.new()
	sunlight.name = "Sunlight"
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_max_distance = 175.0
	add_child(sunlight)

func _setup_shared_materials() -> void:
	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color("#1b2a3b")
	window_mat.metallic = 0.78
	window_mat.roughness = 0.10
	window_mat.clearcoat_enabled = true
	window_mat.clearcoat = 0.9
	window_mat.emission = Color("#ffd584")

	lamp_bulb_mat = StandardMaterial3D.new()
	lamp_bulb_mat.albedo_color = Color("#fff3d1")
	lamp_bulb_mat.emission = Color("#ffcf70")

	light_pool_mat = StandardMaterial3D.new()
	light_pool_mat.albedo_color = Color(1.0, 0.84, 0.48, 0.12)
	light_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _build_ground_and_roads() -> void:
	var grass_mat := TextureFactory.create_pbr_material("grass", Color.WHITE, 0.12, true)
	_box("Ground", Vector3(0, -0.5, 0), Vector3(380, 1.0, 380), grass_mat, true)

	var asphalt_mat := TextureFactory.create_pbr_material("asphalt", Color.WHITE, 0.25, true)
	var sidewalk_mat := TextureFactory.create_pbr_material("concrete", Color("#b8c0cc"), 0.28, true)
	var line_white := _mat(Color("#e8ecf2"), 0.55)
	var line_yellow := _mat(Color("#eab308"), 0.55)

	# Sidewalk pads for the 4 inner city blocks
	for bx in [-21.0, 21.0]:
		for bz in [-21.0, 21.0]:
			_box("SidewalkBlock", Vector3(bx, 0.04, bz), Vector3(28, 0.12, 28), sidewalk_mat, true)

	# Main North-South & East-West Boulevards
	_box("RoadNS", Vector3(0, -0.02, 0), Vector3(14, 0.10, 182), asphalt_mat, false)
	_box("RoadEW", Vector3(0, -0.015, 0), Vector3(182, 0.10, 14), asphalt_mat, false)

	# Inner Town Loop
	_box("InnerN", Vector3(0, -0.018, -42), Vector3(95, 0.10, 11), asphalt_mat, false)
	_box("InnerS", Vector3(0, -0.018, 42), Vector3(95, 0.10, 11), asphalt_mat, false)
	_box("InnerW", Vector3(-42, -0.018, 0), Vector3(11, 0.10, 95), asphalt_mat, false)
	_box("InnerE", Vector3(42, -0.018, 0), Vector3(11, 0.10, 95), asphalt_mat, false)

	# Outer Highway Loop
	_box("HighwayN", Vector3(0, -0.016, -84), Vector3(182, 0.10, 14), asphalt_mat, false)
	_box("HighwayS", Vector3(0, -0.016, 84), Vector3(182, 0.10, 14), asphalt_mat, false)
	_box("HighwayW", Vector3(-84, -0.016, 0), Vector3(14, 0.10, 182), asphalt_mat, false)
	_box("HighwayE", Vector3(84, -0.016, 0), Vector3(14, 0.10, 182), asphalt_mat, false)

	# GPU-Instanced Road Markings (MultiMeshInstance3D)
	var yellow_transforms: Array[Transform3D] = []
	for d in range(-80, 82, 9):
		if absf(float(d)) < 12.0:
			continue
		yellow_transforms.append(Transform3D(Basis(), Vector3(0, 0.04, d)))
		yellow_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(d, 0.04, 0)))
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.24, 0.02, 3.8)
	_create_multimesh("YellowDashes", dash_mesh, line_yellow, yellow_transforms, false)

	var white_transforms: Array[Transform3D] = []
	for d in range(-76, 78, 10):
		if absf(float(d)) < 9.0:
			continue
		white_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(d, 0.04, -84)))
		white_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(d, 0.04, 84)))
		white_transforms.append(Transform3D(Basis(), Vector3(-84, 0.04, d)))
		white_transforms.append(Transform3D(Basis(), Vector3(84, 0.04, d)))
	var hwy_mesh := BoxMesh.new()
	hwy_mesh.size = Vector3(0.24, 0.02, 4.2)
	_create_multimesh("HighwayDashes", hwy_mesh, line_white, white_transforms, false)

	# Crosswalks at inner intersections (GPU-instanced)
	var cw_transforms: Array[Transform3D] = []
	for s in [-1, 1]:
		for k in range(-4, 5, 2):
			cw_transforms.append(Transform3D(Basis(), Vector3(float(k) * 1.1, 0.042, float(s) * 34.5)))
			cw_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(float(s) * 34.5, 0.042, float(k) * 1.1)))
	var cw_mesh := BoxMesh.new()
	cw_mesh.size = Vector3(0.55, 0.02, 2.6)
	_create_multimesh("Crosswalks", cw_mesh, line_white, cw_transforms, false)

func _build_roundabout_plaza() -> void:
	var asphalt_mat := TextureFactory.create_pbr_material("asphalt", Color.WHITE, 0.25, true)
	var plaza_mat := TextureFactory.create_pbr_material("concrete", Color("#b8c2ce"), 0.35, true)
	var accent_mat := _mat(Color("#38bdf8"), 0.25, 0.3)
	accent_mat.emission_enabled = true
	accent_mat.emission = Color("#0ea5e9")
	accent_mat.emission_energy_multiplier = 1.4

	var apron := MeshInstance3D.new()
	var apron_mesh := CylinderMesh.new()
	apron_mesh.top_radius = 13.5
	apron_mesh.bottom_radius = 13.5
	apron_mesh.height = 0.12
	apron.mesh = apron_mesh
	apron.position = Vector3(0, -0.01, 0)
	apron.material_override = asphalt_mat
	add_child(apron)

	var island := MeshInstance3D.new()
	var island_mesh := CylinderMesh.new()
	island_mesh.top_radius = 5.4
	island_mesh.bottom_radius = 5.8
	island_mesh.height = 0.45
	island.mesh = island_mesh
	island.position = Vector3(0, 0.22, 0)
	island.material_override = plaza_mat
	add_child(island)

	var body := StaticBody3D.new()
	add_child(body)
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 5.6
	cyl_shape.height = 0.6
	col.shape = cyl_shape
	col.position = Vector3(0, 0.3, 0)
	body.add_child(col)

	# Tiered monument + glowing ring + tapered obelisk
	_box("MonumentStep1", Vector3(0, 0.65, 0), Vector3(3.2, 0.4, 3.2), plaza_mat, false)
	_box("MonumentStep2", Vector3(0, 1.05, 0), Vector3(2.2, 0.4, 2.2), plaza_mat, false)
	var obelisk := MeshInstance3D.new()
	var ob_mesh := CylinderMesh.new()
	ob_mesh.top_radius = 0.22
	ob_mesh.bottom_radius = 0.72
	ob_mesh.height = 4.8
	ob_mesh.radial_segments = 4
	obelisk.mesh = ob_mesh
	obelisk.position = Vector3(0, 3.6, 0)
	obelisk.rotation.y = PI * 0.25
	obelisk.material_override = accent_mat
	add_child(obelisk)

func _build_guardrails() -> void:
	var rail_mat := _mat(Color("#9aa5b1"), 0.42, 0.6)
	var post_mat := _mat(Color("#475569"), 0.65, 0.35)
	_box("BarrierN", Vector3(0, 0.55, -93), Vector3(186, 0.9, 0.6), rail_mat, true)
	_box("BarrierS", Vector3(0, 0.55, 93), Vector3(186, 0.9, 0.6), rail_mat, true)
	_box("BarrierW", Vector3(-93, 0.55, 0), Vector3(0.6, 0.9, 186), rail_mat, true)
	_box("BarrierE", Vector3(93, 0.55, 0), Vector3(0.6, 0.9, 186), rail_mat, true)

	# GPU-Instanced Guardrail Posts
	var post_transforms: Array[Transform3D] = []
	for i in range(-90, 91, 10):
		post_transforms.append(Transform3D(Basis(), Vector3(i, 0.5, -93)))
		post_transforms.append(Transform3D(Basis(), Vector3(i, 0.5, 93)))
		post_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-93, 0.5, i)))
		post_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(93, 0.5, i)))
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.28, 1.05, 0.78)
	_create_multimesh("GuardrailPosts", post_mesh, post_mat, post_transforms, false)

func _build_buildings() -> void:
	var specs := [
		{"pos": Vector3(-21, 0, -21), "w": 14.0, "d": 14.0, "h": 18.0, "col": Color("#cbd5e1")},
		{"pos": Vector3(21, 0, -21), "w": 15.0, "d": 13.0, "h": 22.0, "col": Color("#94a3b8")},
		{"pos": Vector3(-21, 0, 21), "w": 13.0, "d": 15.0, "h": 15.0, "col": Color("#d6ccc2")},
		{"pos": Vector3(21, 0, 21), "w": 14.0, "d": 14.0, "h": 20.0, "col": Color("#b8c4d4")},
		{"pos": Vector3(-62, 0, -22), "w": 14.0, "d": 12.0, "h": 11.0, "col": Color("#d4a373")},
		{"pos": Vector3(-62, 0, 22), "w": 14.0, "d": 14.0, "h": 13.0, "col": Color("#a9bcd0")},
		{"pos": Vector3(62, 0, -22), "w": 13.0, "d": 14.0, "h": 12.0, "col": Color("#e0afa0")},
		{"pos": Vector3(62, 0, 22), "w": 15.0, "d": 13.0, "h": 14.0, "col": Color("#b5c99a")},
		{"pos": Vector3(-22, 0, -62), "w": 14.0, "d": 12.0, "h": 12.0, "col": Color("#c9ada7")},
		{"pos": Vector3(22, 0, -62), "w": 14.0, "d": 14.0, "h": 15.0, "col": Color("#9bb1ff")},
		{"pos": Vector3(-22, 0, 62), "w": 13.0, "d": 13.0, "h": 10.0, "col": Color("#e5d4b3")},
		{"pos": Vector3(22, 0, 62), "w": 14.0, "d": 12.0, "h": 13.0, "col": Color("#a8dadc")},
		{"pos": Vector3(-62, 0, -62), "w": 15.0, "d": 15.0, "h": 16.0, "col": Color("#8d99ae")},
		{"pos": Vector3(62, 0, -62), "w": 15.0, "d": 15.0, "h": 17.0, "col": Color("#b8b8ff")},
		{"pos": Vector3(-62, 0, 62), "w": 14.0, "d": 14.0, "h": 14.0, "col": Color("#d8e2dc")},
		{"pos": Vector3(62, 0, 62), "w": 14.0, "d": 14.0, "h": 16.0, "col": Color("#cdb4db")},
	]

	var roof_mat := _mat(Color("#262b34"), 0.72, 0.2)
	var trim_mat := _mat(Color("#475569"), 0.6, 0.25)

	for s in specs:
		var pos: Vector3 = s["pos"]
		var w: float = s["w"]
		var d: float = s["d"]
		var h: float = s["h"]
		var b_mat := TextureFactory.create_pbr_material("facade", s["col"], 0.16, true)

		_box("Building", pos + Vector3(0, h * 0.5, 0), Vector3(w, h, d), b_mat, true)
		# Ground-floor lobby canopy overhang
		_box("LobbyCanopy", pos + Vector3(0, 2.8, 0), Vector3(w + 0.9, 0.28, d + 0.9), trim_mat, false)
		# Corner architectural pilasters
		for cx in [-w * 0.48, w * 0.48]:
			for cz in [-d * 0.48, d * 0.48]:
				_box("Pilaster", pos + Vector3(cx, h * 0.5, cz), Vector3(0.65, h + 0.1, 0.65), trim_mat, false)
		# Roof parapet & HVAC
		_box("Roof", pos + Vector3(0, h + 0.25, 0), Vector3(w + 0.5, 0.5, d + 0.5), roof_mat, false)
		_box("RoofAC", pos + Vector3(w * 0.18, h + 0.9, -d * 0.15), Vector3(w * 0.28, 0.9, d * 0.28), roof_mat, false)

		var floors := int(h / 3.2)
		for f in range(1, floors):
			var wy := float(f) * 3.0 + 0.5
			_box("WinBand", pos + Vector3(0, wy, 0), Vector3(w + 0.12, 1.35, d - 1.6), window_mat, false)
			_box("WinBand2", pos + Vector3(0, wy, 0), Vector3(w - 1.6, 1.35, d + 0.12), window_mat, false)

func _build_streetlights() -> void:
	var pole_mat := _mat(Color("#334155"), 0.45, 0.55)
	var spots := [
		Vector3(-9.5, 0, -24), Vector3(9.5, 0, -24),
		Vector3(-9.5, 0, 24), Vector3(9.5, 0, 24),
		Vector3(-24, 0, -9.5), Vector3(24, 0, -9.5),
		Vector3(-24, 0, 9.5), Vector3(24, 0, 9.5),
		Vector3(-76, 0, -76), Vector3(76, 0, -76),
		Vector3(-76, 0, 76), Vector3(76, 0, 76),
	]

	var pole_transforms: Array[Transform3D] = []
	var head_transforms: Array[Transform3D] = []

	for p in spots:
		pole_transforms.append(Transform3D(Basis(), p + Vector3(0, 3.2, 0)))
		head_transforms.append(Transform3D(Basis(), p + Vector3(0, 6.4, 0)))

		# Tuned OmniLight3D with smooth LightFalloff
		var light := OmniLight3D.new()
		light.position = p + Vector3(0, 6.1, 0)
		light.light_color = Color("#ffd27d")
		light.light_energy = 2.8
		light.omni_range = 28.0
		light.omni_attenuation = 1.85
		light.visible = false
		add_child(light)
		street_lamps.append(light)

		# Soft ground light pool for night/sunset atmosphere
		var pool := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 6.5
		pm.bottom_radius = 6.5
		pm.height = 0.02
		pool.mesh = pm
		pool.position = p + Vector3(0, 0.06, 0)
		pool.material_override = light_pool_mat
		pool.visible = false
		add_child(pool)
		light_pools.append(pool)

	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.24, 6.4, 0.24)
	_create_multimesh("LampPoles", pole_mesh, pole_mat, pole_transforms, true)

	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.95, 0.22, 0.5)
	_create_multimesh("LampHeads", head_mesh, lamp_bulb_mat, head_transforms, false)

func _build_trees_instanced() -> void:
	var trunk_mat := _mat(Color("#5c4033"), 0.92)
	var leaf_mat := _mat(Color("#2d6a4f"), 0.85)

	var tree_spots := [
		Vector3(-42, 0, -62), Vector3(42, 0, -62),
		Vector3(-42, 0, 62), Vector3(42, 0, 62),
		Vector3(-62, 0, -42), Vector3(62, 0, -42),
		Vector3(-62, 0, 42), Vector3(62, 0, 42),
		Vector3(-102, 0, -75), Vector3(-102, 0, -40), Vector3(-102, 0, 0), Vector3(-102, 0, 40), Vector3(-102, 0, 75),
		Vector3(102, 0, -75), Vector3(102, 0, -40), Vector3(102, 0, 0), Vector3(102, 0, 40), Vector3(102, 0, 75),
		Vector3(-75, 0, -102), Vector3(-40, 0, -102), Vector3(0, 0, -102), Vector3(40, 0, -102), Vector3(75, 0, -102),
		Vector3(-75, 0, 102), Vector3(-40, 0, 102), Vector3(0, 0, 102), Vector3(40, 0, 102), Vector3(75, 0, 102),
	]

	var trunk_transforms: Array[Transform3D] = []
	var canopy_transforms: Array[Transform3D] = []

	for i in range(tree_spots.size()):
		var p: Vector3 = tree_spots[i]
		var s := 0.88 + float((i * 7) % 5) * 0.08
		trunk_transforms.append(Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 1.3 * s, 0)))
		canopy_transforms.append(Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 3.3 * s, 0)))
		canopy_transforms.append(Transform3D(Basis().scaled(Vector3(s * 0.72, s * 0.72, s * 0.72)), p + Vector3(0, 4.6 * s, 0)))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.25
	trunk_mesh.bottom_radius = 0.38
	trunk_mesh.height = 2.6
	trunk_mesh.radial_segments = 8
	_create_multimesh("TreeTrunks", trunk_mesh, trunk_mat, trunk_transforms, true)

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 2.1
	canopy_mesh.height = 3.5
	canopy_mesh.radial_segments = 12
	canopy_mesh.rings = 8
	_create_multimesh("TreeCanopies", canopy_mesh, leaf_mat, canopy_transforms, true)

func _build_distant_hills() -> void:
	var hill_mat := _mat(Color("#2a4738"), 0.95)
	var peak_mat := _mat(Color("#395748"), 0.95)
	var angles := 18
	for i in range(angles):
		var a := (float(i) / float(angles)) * TAU
		var dist := 154.0 + float((i * 19) % 18)
		var pos := Vector3(cos(a) * dist, 0, sin(a) * dist)
		var h := 24.0 + float((i * 11) % 24)
		var r := 30.0 + float((i * 7) % 14)
		var hill := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = r * 0.22
		hm.bottom_radius = r
		hm.height = h
		hm.radial_segments = 8
		hill.mesh = hm
		hill.position = pos + Vector3(0, h * 0.45, 0)
		hill.material_override = hill_mat if (i % 2 == 0) else peak_mat
		add_child(hill)

func _build_checkpoint_visual() -> void:
	checkpoint_root = Node3D.new()
	checkpoint_root.name = "CheckpointBeacon"
	add_child(checkpoint_root)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("#38bdf8")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("#0ea5e9")
	ring_mat.emission_energy_multiplier = 2.6

	checkpoint_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.9
	torus.outer_radius = 3.35
	checkpoint_ring.mesh = torus
	checkpoint_ring.rotation.x = PI * 0.5
	checkpoint_ring.position = Vector3(0, 1.8, 0)
	checkpoint_ring.material_override = ring_mat
	checkpoint_root.add_child(checkpoint_ring)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.22, 0.74, 0.97, 0.22)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.emission_enabled = true
	beam_mat.emission = Color("#38bdf8")
	beam_mat.emission_energy_multiplier = 1.6

	checkpoint_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 2.6
	cyl.height = 18.0
	checkpoint_beam.mesh = cyl
	checkpoint_beam.position = Vector3(0, 9.0, 0)
	checkpoint_beam.material_override = beam_mat
	checkpoint_root.add_child(checkpoint_beam)

	checkpoint_light = OmniLight3D.new()
	checkpoint_light.position = Vector3(0, 2.8, 0)
	checkpoint_light.light_color = Color("#38bdf8")
	checkpoint_light.light_energy = 2.4
	checkpoint_light.omni_range = 18.0
	checkpoint_light.omni_attenuation = 1.7
	checkpoint_root.add_child(checkpoint_light)

func _create_multimesh(label: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D], cast_shadow: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func _mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _box(label: String, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if solid:
		var body := StaticBody3D.new()
		add_child(body)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		body.add_child(col)
	return node
