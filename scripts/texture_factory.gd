extends RefCounted

# Generates lightweight, tileable procedural PBR textures (Albedo, Normal, Roughness)
# with mipmaps for crisp triplanar texture mapping in GL Compatibility.

static func create_pbr_material(kind: String, tint := Color.WHITE, uv_scale := 1.0, triplanar := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if triplanar:
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	else:
		mat.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)

	var size := 128
	var albedo_img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var height_data := PackedFloat32Array()
	height_data.resize(size * size)

	for y in range(size):
		for x in range(size):
			var h := 0.5
			var r_val := 0.8
			var col := Color(0.5, 0.5, 0.5, 1.0)
			var n := _hash2(x, y)

			match kind:
				"asphalt":
					var grain := (n - 0.5) * 0.14
					var coarse := (_hash2(x >> 2, y >> 2) - 0.5) * 0.06
					var v := clampf(0.16 + grain + coarse, 0.06, 0.32)
					col = Color(v, v * 1.02, v * 1.06, 1.0)
					h = 0.5 + grain * 2.5 + coarse
					r_val = clampf(0.82 - grain * 0.8, 0.65, 0.96)
				"concrete":
					var tile_x := (x % 64) == 0 or (x % 64) == 1
					var tile_y := (y % 64) == 0 or (y % 64) == 1
					var seam := -0.14 if (tile_x or tile_y) else 0.0
					var speck := (n - 0.5) * 0.06
					var v := clampf(0.52 + speck + seam, 0.25, 0.72)
					col = Color(v, v * 1.01, v * 1.03, 1.0)
					h = 0.5 + speck * 1.5 + seam * 2.0
					r_val = 0.86 if not (tile_x or tile_y) else 0.95
				"grass":
					var patch := (_hash2(x >> 3, y >> 3) - 0.5) * 0.14
					var blade := (n - 0.5) * 0.10
					col = Color(
						clampf(0.20 + patch * 0.6 + blade * 0.5, 0.08, 0.38),
						clampf(0.42 + patch + blade, 0.20, 0.65),
						clampf(0.22 + patch * 0.5 + blade * 0.4, 0.10, 0.38),
						1.0
					)
					h = 0.5 + blade * 2.2 + patch
					r_val = 0.92
				"facade":
					var panel_y := (y % 32) == 0
					var panel_x := (x % 64) == 0
					var groove := -0.10 if (panel_y or panel_x) else 0.0
					var grit := (n - 0.5) * 0.05
					var v := clampf(0.84 + grit + groove, 0.55, 0.95)
					col = Color(v, v, v, 1.0)
					h = 0.5 + grit + groove * 2.0
					r_val = 0.72 if not (panel_y or panel_x) else 0.90
				"carbon":
					var weave := ((x / 4 + y / 4) % 2) == 0
					var v := 0.16 if weave else 0.10
					col = Color(v, v * 1.02, v * 1.08, 1.0)
					h = 0.65 if weave else 0.35
					r_val = 0.32 if weave else 0.48

			albedo_img.set_pixel(x, y, col)
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))
			height_data[y * size + x] = h

	var normal_img := _height_to_normal(height_data, size, 2.2)

	albedo_img.generate_mipmaps()
	normal_img.generate_mipmaps()
	rough_img.generate_mipmaps()

	mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(normal_img)
	mat.normal_scale = 0.75
	mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = 1.0
	return mat

static func _height_to_normal(heights: PackedFloat32Array, size: int, strength: float) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var xm := (x - 1 + size) % size
			var xp := (x + 1) % size
			var ym := (y - 1 + size) % size
			var yp := (y + 1) % size
			var dx := (heights[y * size + xp] - heights[y * size + xm]) * strength
			var dy := (heights[yp * size + x] - heights[ym * size + x]) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return img

static func _hash2(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) ^ 0x5bf03635
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0
