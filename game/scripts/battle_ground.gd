class_name BattleGround
extends NavigationRegion3D
## The prototype's map, 500 x 500 m: made-up Jarama-style country. South: you. A river with a bridge and a ford. North: the ridge.

const POINTS: int = 251 ## a side
const STEP: float = 2.0
const HALF: float = 250.0
const WATER: float = -1.0
const BRIDGE_X: float = -60.0
const FORD_X: float = 120.0
const RIDGE: Vector3 = Vector3(15, 0, -132) ## the ground to take
const RIDGE_RADIUS: float = 45.0
const GROVES: Array[Rect2] = [Rect2(45, 48, 105, 64), Rect2(-150, -82, 80, 50)] ## x, z
const HOUSES: Array = [[Vector3(-98, 0, 66), 20.0, Vector3(12, 4.2, 6)], [Vector3(-84, 0, 80), 110.0, Vector3(9, 3.4, 5)], [Vector3(12, 0, -52), -12.0, Vector3(10, 4.0, 6)]] ## place, turned by, size
const ROAD: Array[Vector2] = [Vector2(-40, 250), Vector2(-52, 160), Vector2(-60, 60), Vector2(-60, -10), Vector2(-42, -60), Vector2(-2, -98), Vector2(20, -140), Vector2(60, -250)]
const TRACK: Array[Vector2] = [Vector2(-56, 110), Vector2(20, 128), Vector2(110, 122), Vector2(120, 60), Vector2(120, -20), Vector2(70, -90)]

var _hills: FastNoiseLite = FastNoiseLite.new()
var _bumps: FastNoiseLite = FastNoiseLite.new()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _heights: PackedFloat32Array = []
var _show: bool = DisplayServer.get_name() != "headless"

func _ready() -> void:
	_hills.frequency = 0.011
	_hills.seed = 12
	_bumps.frequency = 0.05
	_bumps.seed = 4
	_random.seed = 7
	_terrain()
	_bridge()
	_trees()
	for h: Array in HOUSES:
		_house(h[0], h[1], h[2])
	if _show:
		_water()
		_scrub()
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]: # unseen walls at the edge
		var plane: WorldBoundaryShape3D = WorldBoundaryShape3D.new()
		plane.plane = Plane(way, -HALF + 3.0)
		_solid(plane, Transform3D.IDENTITY).set_meta("edge", true)
	var map: RID = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, 0.5)
	NavigationServer3D.map_set_cell_height(map, 0.2)
	navigation_mesh = NavigationMesh.new()
	navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navigation_mesh.cell_size = 0.5
	navigation_mesh.cell_height = 0.2
	navigation_mesh.agent_radius = 1.5
	navigation_mesh.agent_height = 2.4
	navigation_mesh.agent_max_climb = 0.4
	navigation_mesh.agent_max_slope = 29.0
	navigation_mesh.filter_baking_aabb = AABB(Vector3(-246, -10, -246), Vector3(492, 60, 492))
	bake_navigation_mesh(false)

static func river_z(x: float) -> float:
	return 20.0 + 14.0 * sin(x / 55.0)

func _made_height(x: float, z: float) -> float:
	var d: float = absf(z - river_z(x))
	var crest: float = -135.0 + 14.0 * sin(x / 70.0)
	var h: float = _hills.get_noise_2d(x, z) * 5.0 + 1.0 + _bumps.get_noise_2d(x, z) * 0.35
	h += 17.0 * exp(-pow((z - crest) / 40.0, 2.0)) * (0.82 + 0.3 * _hills.get_noise_2d(x * 0.8, 400.0))
	h += 8.5 * exp(-pow((z - 122.0) / 30.0, 2.0)) # a low rise on your side to shoot from
	h *= smoothstep(9.0, 55.0, d)
	var ford: float = smoothstep(17.0, 9.0, absf(x - FORD_X))
	var deep: float = -2.5 * (1.0 - smoothstep(5.0, 8.0, d))
	var shallow: float = -1.3 * (1.0 - smoothstep(4.0, 17.0, d))
	return h + lerpf(deep, shallow, ford)

## Ground height, from the same points the physics uses.
func height(x: float, z: float) -> float:
	var fx: float = clampf((x + HALF) / STEP, 0.0, POINTS - 1.001)
	var fz: float = clampf((z + HALF) / STEP, 0.0, POINTS - 1.001)
	var i: int = int(fx)
	var j: int = int(fz)
	var k: int = j * POINTS + i
	return lerpf(lerpf(_heights[k], _heights[k + 1], fx - i), lerpf(_heights[k + POINTS], _heights[k + POINTS + 1], fx - i), fz - j)

func on_ground(p: Vector3) -> Vector3:
	var y: float = height(p.x, p.z)
	if absf(p.x - BRIDGE_X) < 3.0 and absf(p.z - river_z(BRIDGE_X)) < 11.0:
		y = maxf(y, 0.15)
	return Vector3(p.x, y, p.z)

static func in_grove(p: Vector3) -> bool:
	for g: Rect2 in GROVES:
		if g.has_point(Vector2(p.x, p.z)):
			return true
	return false

## Metres of a line of sight that run through the trees.
static func trees_between(a: Vector3, b: Vector3) -> float:
	var metres: float = 0.0
	var steps: int = maxi(1, int(a.distance_to(b) / 6.0))
	for i: int in steps:
		if in_grove(a.lerp(b, (i + 0.5) / steps)):
			metres += a.distance_to(b) / steps
	return metres

func _terrain() -> void:
	_heights.resize(POINTS * POINTS)
	var points: PackedVector3Array = []
	points.resize(POINTS * POINTS)
	for j: int in POINTS:
		for i: int in POINTS:
			var x: float = i * STEP - HALF
			var z: float = j * STEP - HALF
			var h: float = _made_height(x, z)
			_heights[j * POINTS + i] = h
			points[j * POINTS + i] = Vector3(x, h, z)
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = POINTS
	shape.map_depth = POINTS
	var scaled_map: PackedFloat32Array = []
	scaled_map.resize(_heights.size())
	for i: int in _heights.size():
		scaled_map[i] = _heights[i] / STEP
	shape.map_data = scaled_map
	_solid(shape, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * STEP), Vector3.ZERO)).name = "Terrain"
	if not _show:
		return
	var normals: PackedVector3Array = []
	normals.resize(points.size())
	for j: int in POINTS:
		for i: int in POINTS:
			var k: int = j * POINTS + i
			normals[k] = Vector3(_heights[k - (1 if i > 0 else 0)] - _heights[k + (1 if i < POINTS - 1 else 0)], 2.0 * STEP, _heights[k - (POINTS if j > 0 else 0)] - _heights[k + (POINTS if j < POINTS - 1 else 0)]).normalized()
	var index: PackedInt32Array = []
	index.resize((POINTS - 1) * (POINTS - 1) * 6)
	var n: int = 0
	for j: int in POINTS - 1:
		for i: int in POINTS - 1:
			var k: int = j * POINTS + i
			for v: int in [k, k + 1, k + POINTS, k + 1, k + POINTS + 1, k + POINTS]:
				index[n] = v
				n += 1
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("colours", _colours())
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 6
	var grain: NoiseTexture2D = NoiseTexture2D.new()
	grain.width = 512
	grain.height = 512
	grain.seamless = true
	grain.generate_mipmaps = true
	grain.noise = noise
	mat.set_shader_parameter("grain", grain)
	_mesh(mesh, mat, Transform3D.IDENTITY)

func _colours() -> ImageTexture: # painted from above, one point a metre
	var im: Image = Image.create_empty(500, 500, true, Image.FORMAT_RGB8)
	var patch: FastNoiseLite = FastNoiseLite.new()
	patch.frequency = 0.03
	patch.seed = 3
	var fields: FastNoiseLite = FastNoiseLite.new()
	fields.noise_type = FastNoiseLite.TYPE_CELLULAR
	fields.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	fields.frequency = 0.013
	for j: int in 500:
		for i: int in 500:
			var x: float = i - 249.5
			var z: float = j - 249.5
			var p: Vector2 = Vector2(x, z)
			var d: float = absf(z - river_z(x))
			var k: float = patch.get_noise_2d(x, z)
			var c: Color = Color("#8c7d55").lerp(Color("#74704a"), clampf(k + 0.45, 0.0, 1.0)) # dry grass
			var f: float = fields.get_noise_2d(x, z)
			var ridge: float = smoothstep(-70.0, -95.0, z)
			if f > 0.25 and ridge < 0.5:
				c = c.lerp(Color("#7a5b3d"), 0.75) # ploughed
				c = c.darkened(0.08 * float(int(x * 0.7 + z * 0.7) % 2))
			elif f < -0.45 and ridge < 0.5:
				c = c.lerp(Color("#6d7a42"), 0.6) # young corn
			c = c.lerp(Color("#a89a78"), ridge * clampf(k + 0.6, 0.2, 0.9)) # chalky ridge
			if in_grove(Vector3(x, 0, z)):
				c = Color("#86663f").lerp(c, 0.25)
			c = c.lerp(Color("#5c6b3a"), smoothstep(24.0, 10.0, d + k * 8.0) * 0.8) # reeds along the water
			c = c.lerp(Color("#6b5a40"), smoothstep(9.0, 6.0, d))
			var road: float = minf(_off(p, ROAD), _off(p, TRACK) + 0.7)
			c = c.lerp(Color("#b7a37c"), smoothstep(3.6, 2.0, road + k * 0.6))
			im.set_pixel(i, j, c)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _off(p: Vector2, line: Array[Vector2]) -> float:
	var best: float = INF
	for i: int in line.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p))
	return best

func _solid(shape: Shape3D, place: Transform3D) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var solid: CollisionShape3D = CollisionShape3D.new()
	solid.shape = shape
	body.add_child(solid)
	add_child(body)
	body.position = place.origin
	solid.transform = Transform3D(place.basis, Vector3.ZERO)
	return body

func _mesh(mesh: Mesh, mat: Material, place: Transform3D) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.transform = place
	add_child(node)
	return node

static func plain(colour: Color, rough: float = 1.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	return m

func _box(size: Vector3, place: Transform3D, colour: Color, hard: bool = true) -> void:
	if hard:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		_solid(shape, place)
	if _show:
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = size
		_mesh(mesh, plain(colour), place)

func _bridge() -> void:
	var z: float = river_z(BRIDGE_X)
	_box(Vector3(6.4, 0.6, 21), Transform3D(Basis.IDENTITY, Vector3(BRIDGE_X, -0.15, z)), Color("#9b907a"))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.35, 0.7, 21), Transform3D(Basis.IDENTITY, Vector3(BRIDGE_X + s * 3.0, 0.45, z)), Color("#a69b84"))
		_box(Vector3(5.6, 2.6, 1.2), Transform3D(Basis.IDENTITY, Vector3(BRIDGE_X, -1.6, z + s * 3.5)), Color("#857b68"))

func _house(at: Vector3, degrees: float, size: Vector3) -> void:
	at.y = height(at.x, at.z)
	var turn: Basis = Basis(Vector3.UP, deg_to_rad(degrees))
	_box(size + Vector3(0, 1.5, 0), Transform3D(turn, at + Vector3.UP * (size.y * 0.5 - 0.75)), Color("#d8cfba"))
	if not _show:
		return
	var roof: PrismMesh = PrismMesh.new()
	roof.size = Vector3(size.z + 0.8, 1.5, size.x + 0.8)
	_mesh(roof, plain(Color("#9c5a3c")), Transform3D(turn * Basis(Vector3.UP, PI * 0.5), at + Vector3.UP * (size.y + 0.75)))
	for x: float in [-0.3, 0.05, 0.33]:
		var hole: Vector3 = Vector3(0.9, 1.9 if x == 0.05 else 1.0, 0.1)
		_box(hole, Transform3D(turn, at + turn * Vector3(size.x * x, 0.95 if x == 0.05 else 1.9, size.z * 0.5)), Color("#3a2f26"), false)
		_box(hole, Transform3D(turn, at + turn * Vector3(size.x * x, 0.95 if x == 0.05 else 1.9, -size.z * 0.5)), Color("#3a2f26"), false)

func _trees() -> void:
	var places: Array[Transform3D] = []
	for g: Rect2 in GROVES:
		var x: float = g.position.x + 4.0
		while x < g.end.x - 2.0:
			var z: float = g.position.y + 4.0
			while z < g.end.y - 2.0:
				var at: Vector2 = Vector2(x + _random.randf_range(-0.7, 0.7), z + _random.randf_range(-0.7, 0.7))
				var size: float = _random.randf_range(0.8, 1.2)
				if _off(at, TRACK) > 4.5 and _off(at, ROAD) > 4.5 and absf(at.y - river_z(at.x)) > 18.0:
					places.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, height(at.x, at.y), at.y)))
				z += 8.5
			x += 8.5
	var trunk: CylinderShape3D = CylinderShape3D.new()
	trunk.radius = 0.28
	trunk.height = 2.4
	for p: Transform3D in places:
		_solid(trunk, Transform3D(Basis.IDENTITY, p.origin + Vector3.UP * 0.9)).add_to_group("trees")
	if _show:
		var wood: CylinderMesh = CylinderMesh.new()
		wood.bottom_radius = 0.32
		wood.top_radius = 0.18
		wood.height = 1.8
		_many(wood, plain(Color("#5b5043")), places, Transform3D(Basis.IDENTITY, Vector3.UP * 0.7))
		_many(_leaves(1, 1.75, 1.2), _leaf_look(), places, Transform3D(Basis.IDENTITY, Vector3.UP * 2.5))

func _leaf_look() -> StandardMaterial3D:
	var m: StandardMaterial3D = plain(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## A crown of small leaf-coloured triangles over a few round masses.
func _leaves(seed_nr: int, wide: float, high: float) -> ArrayMesh:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_nr
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ball: int in 6:
		var mid: Vector3 = Vector3(r.randf_range(-0.6, 0.6) * wide, r.randf_range(-0.4, 0.45) * high, r.randf_range(-0.6, 0.6) * wide)
		for i: int in 75:
			var out: Vector3 = Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
			var at: Vector3 = mid + out * r.randf_range(0.75, 1.0) * wide * 0.52
			var a: Vector3 = out.cross(Vector3(r.randfn(), r.randfn(), r.randfn())).normalized()
			var b: Vector3 = (out * 0.6 + out.cross(a)).normalized()
			var c: Color = Color("#434d2f").lerp(Color("#727c58"), clampf(0.45 + out.y * 0.4 + r.randf_range(-0.2, 0.2), 0.0, 1.0))
			for v: Vector3 in [at - a * 0.24, at + a * 0.24, at + b * 0.5]:
				st.set_normal((out + Vector3.UP * 0.4).normalized())
				st.set_color(c)
				st.add_vertex(v)
	return st.commit()

func _many(mesh: Mesh, mat: Material, places: Array[Transform3D], inner: Transform3D, far: float = 0.0) -> void:
	var m: MultiMesh = MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	m.instance_count = places.size()
	for i: int in places.size():
		m.set_instance_transform(i, places[i] * inner)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = mat
	node.visibility_range_end = far
	add_child(node)

func _scrub() -> void:
	var bushes: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	for i: int in 2600:
		var x: float = _random.randf_range(-245, 245)
		var z: float = _random.randf_range(-245, 245)
		var d: float = absf(z - river_z(x))
		if d < 9.0 or _off(Vector2(x, z), ROAD) < 4.0 or _off(Vector2(x, z), TRACK) < 4.0 or in_grove(Vector3(x, 0, z)):
			continue
		var wanted: float = 0.9 if d < 18.0 else 0.5 if z < -80.0 else 0.14
		if _random.randf() > wanted:
			continue
		var at: Vector3 = Vector3(x, height(x, z), z)
		var list: Array[Transform3D] = stones if z < -80.0 and _random.randf() < 0.35 else bushes
		list.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * _random.randf_range(0.5, 1.2)), at))
	_many(_leaves(5, 0.6, 0.5), _leaf_look(), bushes, Transform3D(Basis.IDENTITY, Vector3.UP * 0.25))
	var stone: SphereMesh = SphereMesh.new()
	stone.radius = 0.4
	stone.height = 0.45
	stone.radial_segments = 7
	stone.rings = 3
	_many(stone, plain(Color("#b3a78e")), stones, Transform3D.IDENTITY)

func _water() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i: int in 100:
		var a: float = i * 5.0 - 250.0
		var b: float = a + 5.0
		var za: float = river_z(a)
		var zb: float = river_z(b)
		for v: Vector3 in [Vector3(a, WATER, za - 15), Vector3(b, WATER, zb - 15), Vector3(b, WATER, zb + 15), Vector3(a, WATER, za - 15), Vector3(b, WATER, zb + 15), Vector3(a, WATER, za + 15)]:
			st.add_vertex(v)
	var m: StandardMaterial3D = plain(Color(0.23, 0.27, 0.2, 0.82), 0.08)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic_specular = 0.6
	_mesh(st.commit(), m, Transform3D.IDENTITY)
