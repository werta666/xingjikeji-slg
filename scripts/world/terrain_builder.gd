class_name ManorTerrainBuilder
extends RefCounted
## 《庄园领主》风格连续有机 3D 地形生成器（起伏丘陵、蜿蜒河流、土路、松林 MultiMesh、矿脉岩石与领地边界环）

const WORLD_SIZE := 68.0
const GRID_RES := 84
const WATER_LEVEL := -0.32

var _noise: FastNoiseLite
var _detail_noise: FastNoiseLite


func _init(seed_val: int) -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = seed_val
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.036
	_noise.fractal_octaves = 4

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = seed_val + 913
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.14


func get_height(x: float, z: float) -> float:
	var n := _noise.get_noise_2d(x, z)
	var d := _detail_noise.get_noise_2d(x, z) * 0.22
	var h := n * 2.4 + d

	# 中央玩家庄园平缓谷地（半径 11m 内平整适合自由建城）
	var center_dist := Vector2(x, z).length()
	var center_flat := clampf(1.0 - (center_dist - 6.5) / 6.5, 0.0, 1.0)
	h = lerpf(h, 0.25, center_flat * 0.88)

	# 蜿蜒河流（穿过东南侧，提供庄园领主式水源景观）
	var river_x := 11.5 + sin(z * 0.12) * 3.8
	var river_dist := absf(x - river_x)
	if river_dist < 4.5:
		var dip := (1.0 - river_dist / 4.5)
		h -= dip * dip * 1.45

	# 西侧高产煤炭丘陵平台 (-13, 4)
	var coal_dist := Vector2(x + 13.0, z - 4.0).length()
	if coal_dist < 6.0:
		h = lerpf(h, 0.85, clampf(1.0 - coal_dist / 6.0, 0.0, 1.0) * 0.7)

	# 东侧异星沼泽洼地 (14, -5)
	var swamp_dist := Vector2(x - 14.0, z + 5.0).length()
	if swamp_dist < 6.5:
		h = lerpf(h, -0.05, clampf(1.0 - swamp_dist / 6.5, 0.0, 1.0) * 0.8)

	# 北侧敌方 AI 高地堡垒 (0, -19)
	var ai_dist := Vector2(x, z + 19.0).length()
	if ai_dist < 7.0:
		h = lerpf(h, 1.45, clampf(1.0 - ai_dist / 7.0, 0.0, 1.0) * 0.85)

	# 地图四周自然远山环绕（彻底消除“悬空岛”违和感）
	var edge_dist := maxf(absf(x), absf(z))
	if edge_dist > 24.0:
		var rim := (edge_dist - 24.0) / 10.0
		h += rim * rim * 6.5

	return h


func get_vertex_color(x: float, z: float, h: float) -> Color:
	var c_meadow := Color(0.28, 0.42, 0.23)
	var c_lush := Color(0.21, 0.34, 0.19)
	var c_dirt := Color(0.42, 0.34, 0.24)
	var c_rock := Color(0.36, 0.38, 0.41)
	var c_snow := Color(0.76, 0.81, 0.86)
	var c_swamp := Color(0.18, 0.29, 0.24)
	var c_coal := Color(0.19, 0.21, 0.24)

	var v := (_detail_noise.get_noise_2d(x * 1.4, z * 1.4) + 1.0) * 0.5
	var col := c_meadow.lerp(c_lush, v)

	# 河岸泥沙
	if h < WATER_LEVEL + 0.35:
		col = col.lerp(c_dirt, clampf((WATER_LEVEL + 0.35 - h) / 0.55, 0.0, 0.85))

	# 从中央庄园通往西矿区和北堡垒的自然乡间土路
	var road_north := absf(x - sin(z * 0.18) * 1.6)
	if z < 2.0 and z > -18.0 and road_north < 1.35:
		col = col.lerp(c_dirt, (1.0 - road_north / 1.35) * 0.82)
	var road_west := absf(z - (-x * 0.30))
	if x < 1.0 and x > -13.5 and road_west < 1.25:
		col = col.lerp(c_dirt, (1.0 - road_west / 1.25) * 0.78)

	# 煤炭山丘色
	var coal_d := Vector2(x + 13.0, z - 4.0).length()
	if coal_d < 6.5:
		col = col.lerp(c_coal, clampf(1.0 - coal_d / 6.5, 0.0, 0.85))

	# 异星沼泽色
	var swamp_d := Vector2(x - 14.0, z + 5.0).length()
	if swamp_d < 7.0:
		col = col.lerp(c_swamp, clampf(1.0 - swamp_d / 7.0, 0.0, 0.88))

	# 高山岩石与雪顶
	if h > 1.8:
		col = col.lerp(c_rock, clampf((h - 1.8) / 1.8, 0.0, 1.0))
	if h > 4.2:
		col = col.lerp(c_snow, clampf((h - 4.2) / 2.2, 0.0, 1.0))

	return col


func build_terrain_mesh_instance() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := WORLD_SIZE / float(GRID_RES)
	var half := WORLD_SIZE * 0.5

	var heights: Array[float] = []
	var colors: Array[Color] = []
	var stride := GRID_RES + 1
	heights.resize(stride * stride)
	colors.resize(stride * stride)

	for gz in range(stride):
		for gx in range(stride):
			var wx := -half + float(gx) * step
			var wz := -half + float(gz) * step
			var h := get_height(wx, wz)
			var idx := gz * stride + gx
			heights[idx] = h
			colors[idx] = get_vertex_color(wx, wz, h)

	for gz in range(GRID_RES):
		for gx in range(GRID_RES):
			var i00 := gz * stride + gx
			var i10 := i00 + 1
			var i01 := (gz + 1) * stride + gx
			var i11 := i01 + 1

			var x0 := -half + float(gx) * step
			var x1 := x0 + step
			var z0 := -half + float(gz) * step
			var z1 := z0 + step

			var p00 := Vector3(x0, heights[i00], z0)
			var p10 := Vector3(x1, heights[i10], z0)
			var p01 := Vector3(x0, heights[i01], z1)
			var p11 := Vector3(x1, heights[i11], z1)

			st.set_color(colors[i00]); st.add_vertex(p00)
			st.set_color(colors[i10]); st.add_vertex(p10)
			st.set_color(colors[i01]); st.add_vertex(p01)

			st.set_color(colors[i10]); st.add_vertex(p10)
			st.set_color(colors[i11]); st.add_vertex(p11)
			st.set_color(colors[i01]); st.add_vertex(p01)

	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.metallic = 0.02

	var mi := MeshInstance3D.new()
	mi.name = "ManorLandscape"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func build_water_plane() -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.30, 0.42, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.14
	mat.metallic = 0.25

	var mi := MeshInstance3D.new()
	mi.name = "RiverWater"
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(0.0, WATER_LEVEL, 0.0)
	return mi


func build_forest_multimesh(seed_val: int) -> Node3D:
	var root := Node3D.new()
	root.name = "OrganicForests"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 555

	# 构建一棵风格化低模松树（树干 + 双层松冠）
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.08
	trunk_mesh.bottom_radius = 0.14
	trunk_mesh.height = 0.65
	trunk_mesh.radial_segments = 6
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.24, 0.15)
	trunk_mat.roughness = 0.9
	trunk_mesh.material = trunk_mat

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.02
	crown_mesh.bottom_radius = 0.62
	crown_mesh.height = 1.65
	crown_mesh.radial_segments = 7
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.14, 0.28, 0.17)
	crown_mat.roughness = 0.85
	crown_mesh.material = crown_mat

	var transforms_trunk: Array[Transform3D] = []
	var transforms_crown: Array[Transform3D] = []

	for i in range(260):
		var tx := rng.randf_range(-26.0, 26.0)
		var tz := rng.randf_range(-26.0, 26.0)
		# 避开玩家中心庄园、矿区、沼泽、AI 主城与主道路
		if Vector2(tx, tz).length() < 8.5:
			continue
		if Vector2(tx + 13.0, tz - 4.0).length() < 5.0:
			continue
		if Vector2(tx - 14.0, tz + 5.0).length() < 5.2:
			continue
		if Vector2(tx, tz + 19.0).length() < 6.0:
			continue
		if absf(tx) < 2.2 and tz < 2.0 and tz > -18.0:
			continue

		var th := get_height(tx, tz)
		if th < WATER_LEVEL + 0.25 or th > 3.6:
			continue

		var sc := rng.randf_range(0.75, 1.35)
		var basis := Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		transforms_trunk.append(Transform3D(basis, Vector3(tx, th + 0.30 * sc, tz)))
		transforms_crown.append(Transform3D(basis, Vector3(tx, th + 1.15 * sc, tz)))

	var mm_trunk := MultiMesh.new()
	mm_trunk.transform_format = MultiMesh.TRANSFORM_3D
	mm_trunk.mesh = trunk_mesh
	mm_trunk.instance_count = transforms_trunk.size()
	for idx in range(transforms_trunk.size()):
		mm_trunk.set_instance_transform(idx, transforms_trunk[idx])

	var mmi_t := MultiMeshInstance3D.new()
	mmi_t.multimesh = mm_trunk
	root.add_child(mmi_t)

	var mm_crown := MultiMesh.new()
	mm_crown.transform_format = MultiMesh.TRANSFORM_3D
	mm_crown.mesh = crown_mesh
	mm_crown.instance_count = transforms_crown.size()
	for idx in range(transforms_crown.size()):
		mm_crown.set_instance_transform(idx, transforms_crown[idx])

	var mmi_c := MultiMeshInstance3D.new()
	mmi_c.multimesh = mm_crown
	root.add_child(mmi_c)

	return root


func build_territory_ring(center: Vector2, radius: float, color: Color) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	var segs := 48
	for i in range(segs + 1):
		var ang := TAU * float(i) / float(segs)
		var r_in := radius - 0.14
		var r_out := radius + 0.14
		var x0 := center.x + cos(ang) * r_in
		var z0 := center.y + sin(ang) * r_in
		var x1 := center.x + cos(ang) * r_out
		var z1 := center.y + sin(ang) * r_out
		im.surface_add_vertex(Vector3(x0, get_height(x0, z0) + 0.12, z0))
		im.surface_add_vertex(Vector3(x1, get_height(x1, z1) + 0.12, z1))
	im.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = im
	return mi
