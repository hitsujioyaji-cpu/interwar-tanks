class_name BoxTank
extends TankVisual
## Plain stand-in for a tank that has no converted model yet: right size, right places, simple shapes.
## As soon as assets/<name>/<name>_tank.json exists, TankBody uses the real model instead.

const KINDS: Dictionary = {
	"t26": {"colour": "#5d6844", "x": 1.09, "wide": 0.26, "long": 2.2, "high": 0.92, "wheels": 8, "wheel": 0.15,
		"turret": Vector3(-0.2, 1.52, -0.15), "gun": Vector3(0, 0.27, -0.6), "muzzle": Vector3(0, 0, -1.35),
		"hull": [[Vector3(0, 0.72, 0), Vector3(1.5, 0.66, 4.2)], [Vector3(0, 1.28, -0.15), Vector3(1.78, 0.46, 2.3)], [Vector3(0, 1.2, 1.5), Vector3(1.5, 0.3, 1.2)], [Vector3(0.35, 1.05, -1.5), Vector3(0.7, 0.4, 0.7)]],
		"drum": [0.7, 0.5], "bustle": Vector3(0.8, 0.36, 0.6), "barrels": [[0.0, 0.045, 1.35], [0.16, 0.02, 0.45]]},
	"panzer1": {"colour": "#5a5d58", "x": 0.89, "wide": 0.28, "long": 1.92, "high": 0.74, "wheels": 5, "wheel": 0.26,
		"turret": Vector3(0.2, 1.24, -0.05), "gun": Vector3(0, 0.2, -0.42), "muzzle": Vector3(0, 0, -0.5),
		"hull": [[Vector3(0, 0.6, 0), Vector3(1.3, 0.56, 3.7)], [Vector3(0, 1.05, -0.05), Vector3(1.4, 0.38, 1.9)], [Vector3(0, 0.98, 1.3), Vector3(1.2, 0.22, 0.9)]],
		"drum": [0.52, 0.4], "bustle": Vector3.ZERO, "barrels": [[-0.12, 0.022, 0.5], [0.12, 0.022, 0.5]]}}
static var _made: Dictionary = {}
var _kind: Dictionary

func _ready() -> void:
	_kind = KINDS[tank_name]
	var pins: Array = _outline_pins()
	info = {"track": {"x": _kind["x"], "pins": {"L": pins, "R": pins}}, "wheels": []}
	var k: String = tank_name
	if not _made.has(k + "Hull"):
		_make(k)
	add_child(_part("Hull"))
	turret = _part("Turret")
	turret.position = _kind["turret"]
	add_child(turret)
	gun = _part("Gun")
	gun.position = _kind["gun"]
	turret.add_child(gun)
	var muzzle: Node3D = Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = _kind["muzzle"]
	gun.add_child(muzzle)
	var steel: StandardMaterial3D = BattleGround.plain(Color("#4a443b"), 0.7)
	var link: BoxMesh = BoxMesh.new()
	link.size = Vector3(_kind["wide"], 0.05, 0.19)
	for side: int in 2:
		var track: TankTrack = TankTrack.new()
		add_child(track)
		track.setup(link, pins, float(_kind["x"]) * (-1.0 if side == 0 else 1.0), steel)
		tracks.append(track)

func _paint() -> void:
	pass

## Plain materials cannot draw marks: small pictures are stuck on instead.
func add_mark(node: Node3D, at: Vector3, out: Vector3, _way: Vector3, kind: Mark, _size: float) -> void:
	var shells: Shells = get_tree().get_first_node_in_group("shells")
	if shells and kind != Mark.SCORCH:
		shells.effects.mark(node, at, out, kind == Mark.HOLE)

func _ranges() -> void:
	pass

func _part(part: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = part
	node.mesh = _made[tank_name + part]
	var solid: MeshInstance3D = MeshInstance3D.new() # what shells hit
	solid.name = part + "_LOD1"
	solid.mesh = _made[tank_name + part + "_LOD1"]
	solid.visible = false
	node.add_child(solid)
	return node

## Evenly spaced points round the track as [height, z], along the ground from front to back first.
func _outline_pins() -> Array:
	var l: float = _kind["long"]
	var h: float = _kind["high"]
	var corners: PackedVector2Array = [Vector2(0.05, -l * 0.7), Vector2(0.05, l * 0.72), Vector2(h * 0.35, l * 0.95), Vector2(h * 0.75, l), Vector2(h, l * 0.85), Vector2(h, -l * 0.85), Vector2(h * 0.75, -l), Vector2(h * 0.4, -l * 0.97)]
	var around: float = 0.0
	for i: int in corners.size():
		around += corners[i].distance_to(corners[(i + 1) % corners.size()])
	var count: int = roundi(around / 0.24)
	var step: float = around / count
	var pins: Array = []
	var at: float = 0.0
	for i: int in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		while at < a.distance_to(b) - 0.001 and pins.size() < count:
			var p: Vector2 = a + (b - a).normalized() * at
			pins.append([p.x, p.y])
			at += step
		at -= a.distance_to(b)
	return pins

func _make(k: String) -> void:
	var paint: Color = Color(str(_kind["colour"]))
	var dark: Color = Color("#2f2e2b")
	var hull: Array = []
	for b: Array in _kind["hull"]:
		hull.append([_box(b[1]), Transform3D(Basis.IDENTITY, b[0]), 0, paint])
	var x: float = _kind["x"]
	var l: float = _kind["long"]
	for s: float in [-1.0, 1.0]:
		hull.append([_box(Vector3(float(_kind["wide"]) + 0.1, 0.03, l * 1.8)), Transform3D(Basis.IDENTITY, Vector3(s * x, float(_kind["high"]) + 0.09, 0)), 3, paint.darkened(0.1)]) # mudguard
		for i: int in int(_kind["wheels"]):
			var r: float = _kind["wheel"]
			var z: float = lerpf(-l * 0.66, l * 0.68, i / float(int(_kind["wheels"]) - 1))
			hull.append([_round(r, 0.16), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * x, 0.08 + r, z)), 2, dark])
		for end: float in [-1.0, 1.0]:
			hull.append([_round(float(_kind["high"]) * 0.33, 0.14), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * x, float(_kind["high"]) * 0.6, end * l * 0.8)), 2, dark])
	_store(k + "Hull", hull)
	var drum: Array = _kind["drum"]
	var turret_parts: Array = [[_round(drum[0], drum[1]), Transform3D(Basis.IDENTITY, Vector3.UP * float(drum[1]) * 0.5), 1, paint.lightened(0.05)],
		[_round(float(drum[0]) * 0.45, 0.05), Transform3D(Basis.IDENTITY, Vector3(0.1, float(drum[1]) + 0.025, 0.1)), 1, paint.darkened(0.15)]]
	if _kind["bustle"] != Vector3.ZERO:
		turret_parts.append([_box(_kind["bustle"]), Transform3D(Basis.IDENTITY, Vector3(0, 0.3, float(drum[0]) + 0.1)), 1, paint])
	_store(k + "Turret", turret_parts)
	var gun_parts: Array = [[_box(Vector3(0.5, 0.3, 0.22)), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0)), 1, paint.darkened(0.1)]]
	for b: Array in _kind["barrels"]:
		gun_parts.append([_round(b[1], b[2]), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(b[0], 0, -float(b[2]) * 0.5)), 6, dark])
	_store(k + "Gun", gun_parts)

func _box(size: Vector3) -> BoxMesh:
	var m: BoxMesh = BoxMesh.new()
	m.size = size
	return m

func _round(r: float, h: float) -> CylinderMesh:
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return m

## One mesh to look at, by colour, and one to shoot at, with the zone of every face.
func _store(key: String, parts: Array) -> void:
	var look: ArrayMesh = ArrayMesh.new()
	var by_colour: Dictionary = {}
	var points: PackedVector3Array = []
	var zones: PackedVector2Array = []
	var index: PackedInt32Array = []
	for p: Array in parts:
		if not by_colour.has(p[3]):
			by_colour[p[3]] = SurfaceTool.new()
			(by_colour[p[3]] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		(by_colour[p[3]] as SurfaceTool).append_from(p[0], 0, p[1])
		for v: Vector3 in (p[0] as Mesh).get_faces():
			index.append(points.size())
			points.append((p[1] as Transform3D) * v)
			zones.append(Vector2((int(p[2]) + 0.5) / 16.0, 0.5))
	for c: Color in by_colour:
		(by_colour[c] as SurfaceTool).commit(look)
		look.surface_set_material(look.get_surface_count() - 1, BattleGround.plain(c, 0.8))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV2] = zones
	arrays[Mesh.ARRAY_INDEX] = index
	var solid: ArrayMesh = ArrayMesh.new()
	solid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_made[key] = look
	_made[key + "_LOD1"] = solid
