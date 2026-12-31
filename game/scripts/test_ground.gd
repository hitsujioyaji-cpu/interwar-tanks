class_name TestGround
extends NavigationRegion3D
## Driving course: rolling ground from a height map, plus slopes, steps, trenches and walls of known size.

const SIZE: int = 257 ## points a side, half a metre apart
const START_Z: float = -14.0 ## the course begins here and runs north, towards -z
const SLOPES: Dictionary = {-40: 20.0, -33: 30.0, -26: 35.0, -19: 42.0} ## x: degrees
const STEPS: Dictionary = {-12: 0.3, -6: 0.6, 0: 0.8, 6: 0.9} ## x: metres high
const TRENCHES: Dictionary = {12: 1.5, 20: 2.1, 28: 2.8} ## x: metres wide

var STEP: float = 0.5 ## metres between points
var course: bool = true ## false = open, gently rolling firing range
var _hills: FastNoiseLite = FastNoiseLite.new()
var _bumps: FastNoiseLite = FastNoiseLite.new()
var _stone: StandardMaterial3D

func _ready() -> void:
	_hills.frequency = 0.022
	_hills.seed = 5
	_bumps.frequency = 0.16
	_bumps.seed = 9
	_stone = _material(Color("#8d8574"), Color("#a59c88"), 0.35)
	_terrain()
	if course:
		_course()
	_edges_and_paths()

func _course() -> void:
	for x: int in SLOPES:
		var a: float = deg_to_rad(SLOPES[x])
		var foot: float = 1.5 * tan(a / 3.0) # the foot is rounded in two steps, like real ground
		var foot2: float = foot + 1.5 * tan(a * 2.0 / 3.0)
		var run: float = 3.0 + (3.0 - foot2) / tan(a)
		_block(x, [Vector2(0, 0), Vector2(1.5, foot), Vector2(1.5, 0)], "%d° (%d%%)" % [SLOPES[x], roundi(tan(a) * 100.0)])
		_block(x, [Vector2(1.5, 0), Vector2(1.5, foot), Vector2(3, foot2), Vector2(3, 0)], "")
		_block(x, [Vector2(3, 0), Vector2(3, foot2), Vector2(run, 3), Vector2(run + 5, 3), Vector2(run + 14, 0)], "")
	for x: int in STEPS:
		_block(x, [Vector2(0, 0), Vector2(0, STEPS[x]), Vector2(8, STEPS[x]), Vector2(14, 0)], "step %.1f m" % STEPS[x])
	for x: int in TRENCHES:
		var gap: float = TRENCHES[x]
		_block(x, [Vector2(0, 0), Vector2(6, 1.6), Vector2(11, 1.6), Vector2(11, 0)], "trench %.1f m" % gap)
		_block(x, [Vector2(11 + gap, 0), Vector2(11 + gap, 1.6), Vector2(17 + gap, 1.6), Vector2(23 + gap, 0)], "")
	_block(43, [Vector2(4, 0), Vector2(4, 2), Vector2(4.5, 2), Vector2(4.5, 0)], "wall", 14.0)
	_block(36, [Vector2(4.5, 0), Vector2(4.5, 2), Vector2(14, 2), Vector2(14, 0)], "", 0.5)

func _edges_and_paths() -> void:
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]: # unseen walls at the edge of the map
		var edge: StaticBody3D = StaticBody3D.new()
		var solid: CollisionShape3D = CollisionShape3D.new()
		var plane: WorldBoundaryShape3D = WorldBoundaryShape3D.new()
		plane.plane = Plane(way, -(SIZE - 1) * STEP * 0.5 + 0.5)
		solid.shape = plane
		edge.add_child(solid)
		get_parent().add_child.call_deferred(edge)
	navigation_mesh = NavigationMesh.new()
	navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navigation_mesh.cell_size = 0.25
	navigation_mesh.cell_height = 0.1
	navigation_mesh.agent_radius = 1.5
	navigation_mesh.agent_height = 2.2
	navigation_mesh.agent_max_climb = 0.3
	navigation_mesh.agent_max_slope = 31.0
	bake_navigation_mesh(false)

## Metres north of START_Z at which the slope in this lane reaches height h (h above the rounded foot).
func slope_at(x: int, h: float) -> float:
	var a: float = deg_to_rad(SLOPES[x])
	return 3.0 + (h - 1.5 * tan(a / 3.0) - 1.5 * tan(a * 2.0 / 3.0)) / tan(a)

func height(x: float, z: float) -> float:
	if not course:
		return _hills.get_noise_2d(x * 0.6, z * 0.6) * 0.8 + _bumps.get_noise_2d(x, z) * 0.12
	var away: float = smoothstep(14.0, 30.0, z) # flat where the course stands
	return away * ((_hills.get_noise_2d(x, z) + 0.15) * 5.5 + _bumps.get_noise_2d(x, z) * 0.25)

func _material(a: Color, b: Color, scale_m: float) -> StandardMaterial3D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 6
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, a)
	ramp.set_color(1, b)
	var picture: NoiseTexture2D = NoiseTexture2D.new()
	picture.width = 1024
	picture.height = 1024
	picture.seamless = true
	picture.generate_mipmaps = true
	picture.noise = noise
	picture.color_ramp = ramp
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = picture
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale_m
	return m

func _terrain() -> void:
	var map: PackedFloat32Array = []
	map.resize(SIZE * SIZE)
	var points: PackedVector3Array = []
	points.resize(SIZE * SIZE)
	var normals: PackedVector3Array = []
	normals.resize(SIZE * SIZE)
	var half: float = (SIZE - 1) * STEP * 0.5
	for j: int in SIZE:
		for i: int in SIZE:
			var x: float = i * STEP - half
			var z: float = j * STEP - half
			var h: float = height(x, z)
			map[j * SIZE + i] = h / STEP
			points[j * SIZE + i] = Vector3(x, h, z)
			normals[j * SIZE + i] = Vector3(height(x - 0.25, z) - height(x + 0.25, z), 0.5, height(x, z - 0.25) - height(x, z + 0.25)).normalized()
	var index: PackedInt32Array = []
	for j: int in SIZE - 1:
		for i: int in SIZE - 1:
			var k: int = j * SIZE + i
			index.append_array([k, k + 1, k + SIZE, k + 1, k + SIZE + 1, k + SIZE])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = SIZE
	shape.map_depth = SIZE
	shape.map_data = map
	var body: StaticBody3D = _body(mesh, shape, _material(Color("#6f6345"), Color("#94845e"), 0.12))
	body.get_child(1).scale = Vector3.ONE * STEP # a height map has one point per metre; scaled the same in every direction

func _body(mesh: Mesh, shape: Shape3D, mat: Material) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var show: MeshInstance3D = MeshInstance3D.new()
	show.mesh = mesh
	show.material_override = mat
	body.add_child(show)
	var solid: CollisionShape3D = CollisionShape3D.new()
	solid.shape = shape
	body.add_child(solid)
	add_child(body)
	return body

## A solid with this side view: (metres north of START_Z, height), clockwise from the ground at the near end.
func _block(x: float, side: Array[Vector2], text: String, width: float = 5.0) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # flat faces
	var points: PackedVector3Array = []
	var at: Callable = func(p: Vector2, s: float) -> Vector3: return Vector3(x + s * width * 0.5, p.y - (0.3 if p.y == 0.0 else 0.0), START_Z - p.x)
	for p: Vector2 in side:
		points.append(at.call(p, -1.0))
		points.append(at.call(p, 1.0))
	for i: int in side.size():
		var a: Vector2 = side[i]
		var b: Vector2 = side[(i + 1) % side.size()]
		for v: Vector3 in [at.call(a, -1.0), at.call(b, -1.0), at.call(b, 1.0), at.call(a, -1.0), at.call(b, 1.0), at.call(a, 1.0)]:
			st.add_vertex(v)
	for i: int in range(1, side.size() - 1):
		for v: Vector3 in [at.call(side[0], 1.0), at.call(side[i], 1.0), at.call(side[i + 1], 1.0), at.call(side[0], -1.0), at.call(side[i + 1], -1.0), at.call(side[i], -1.0)]:
			st.add_vertex(v)
	st.generate_normals()
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	_body(st.commit(), shape, _stone)
	if text != "":
		var sign_text: Label3D = Label3D.new()
		sign_text.text = text
		sign_text.pixel_size = 0.012
		sign_text.font_size = 48
		sign_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign_text.position = Vector3(x - 2.0, 3.6, START_Z + 1.0)
		add_child(sign_text)
