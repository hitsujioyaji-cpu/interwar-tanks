class_name TankVisual
extends Node3D
## The visible tank: loads the converted model, paints it, and moves its turret, gun, wheels and tracks. No physics here.

enum Mark { HOLE, GOUGE, DENT, SCORCH, BULLET }
static var second_eye: Vector3 = Vector3.INF ## another camera is close to some tank: its near tracks must move too
const MARKS: int = 32 ## as many as the shader draws (HITS in tank_marks.gdshaderinc)
const BULLETS: int = 10 ## so that machine guns do not push out the marks of shells
const FAR_FROM: PackedFloat32Array = [0.0, 45.0, 140.0] ## metres at which each version takes over

@export var tank_name: String = "ft17"
@export var design: int = 0: ## which design from the paint shop
	set(value):
		design = value
		if is_node_ready():
			_paint()
## -1 = by distance; 0, 1 or 2 = always this version (for checking)
@export var forced_version: int = -1:
	set(value):
		forced_version = value
		if is_node_ready():
			_ranges()

var info: Dictionary
var turret: Node3D
var gun: Node3D
var tracks: Array[TankTrack] = [] # left near, right near, left far, right far
var hits: Array[Dictionary] = [] ## lasting marks, oldest first: {at, out, way, kind, size, piece, seed}, in the space of the tank at rest
var burnt: float = 0.0: ## 1 = burnt out
	set(value):
		burnt = value
		for m: ShaderMaterial in _materials:
			m.set_shader_parameter("u_burnt", burnt)
var _wheels: Array[Dictionary] = []
var _materials: Array[ShaderMaterial] = []
var _versions: Array[Dictionary] = [] # {node, version, last}

func _ready() -> void:
	var folder: String = "res://assets/%s" % tank_name
	info = JSON.parse_string(FileAccess.get_file_as_string("%s/%s_tank.json" % [folder, tank_name]))
	var model: Node = (load("%s/%s.glb" % [folder, tank_name]) as PackedScene).instantiate()
	add_child(model)
	for i: int in 4: # near, far, near track, far track
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = TankPaint.shader(tank_name)
		var end: String = "_far" if i % 2 == 1 else ""
		m.set_shader_parameter("t_normal", load("%s/%s_normal%s.png" % [folder, tank_name, end]))
		m.set_shader_parameter("t_wear", load("%s/%s_wear%s.png" % [folder, tank_name, end]))
		m.set_shader_parameter("is_track", i >= 2)
		_materials.append(m)
	_paint()
	turret = model.find_child("Turret", true, false)
	gun = model.find_child("Gun", true, false)
	var links: Array[Mesh] = []
	for link_name: String in ["Link", "Link_LOD1"]:
		var node: MeshInstance3D = model.find_child(link_name, true, false)
		links.append(node.mesh)
		node.get_parent().remove_child(node)
		node.queue_free()
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var version: int = 2 if node.name.ends_with("_LOD2") else 1 if node.name.ends_with("_LOD1") else 0
		node.material_override = _materials[mini(version, 1)]
		node.set_instance_shader_parameter("rest", (global_transform.affine_inverse() * node.global_transform).origin)
		node.set_instance_shader_parameter("piece", _piece(node))
		_versions.append({"node": node, "version": version, "last": version})
	for w: Dictionary in info["wheels"]:
		_wheels.append({"node": model.find_child(w["id"], true, false), "radius": float(w["radius"]), "left": str(w["id"]).contains("_L_"), "rest": Vector3(w["centre"][0], w["centre"][1], w["centre"][2]), "low": float(w["centre"][1]) - float(w["radius"]) < 0.14})
	var t: Dictionary = info["track"]
	for far: int in 2:
		for side: String in ["L", "R"]:
			var track: TankTrack = TankTrack.new()
			track.name = "Track_%s%s" % [side, "_far" if far == 1 else ""]
			add_child(track)
			track.setup(links[far], t["pins"][side], -float(t["x"]) if side == "L" else float(t["x"]), _materials[2 + far])
			tracks.append(track)
			_versions.append({"node": track, "version": far, "last": 2 if far == 1 else 0})
	_ranges()

## 0 hull, 1 turret, 2 gun, 3 anything that turns or hangs loose.
func _piece(node: Node) -> int:
	if gun == node or gun.is_ancestor_of(node):
		return 2
	if turret == node or turret.is_ancestor_of(node):
		return 1
	return 0 if String(node.name).begins_with("Hull") else 3

## Leaves a mark for good. `node` is the part that was hit; place, plate direction and shell direction are in the world, `size` is the calibre in metres.
func add_mark(node: Node3D, at: Vector3, out: Vector3, way: Vector3, kind: Mark, size: float) -> void:
	var back: Transform3D = node.global_transform.affine_inverse()
	var rest: Vector3 = node.position
	var above: Node = node.get_parent()
	while above != self and above is Node3D:
		rest += (above as Node3D).position
		above = above.get_parent()
	hits.append({"at": back * at + rest, "out": (back.basis * out).normalized(), "way": (back.basis * way).normalized(), "kind": kind, "size": size, "piece": _piece(node), "seed": randf() * 900.0})
	var bullets: Array[Dictionary] = hits.filter(func(h: Dictionary) -> bool: return h["kind"] == Mark.BULLET)
	if bullets.size() > BULLETS or hits.size() > MARKS and not bullets.is_empty():
		hits.erase(bullets[0])
	elif hits.size() > MARKS:
		hits.pop_front()
	_show_marks()

func _show_marks() -> void:
	var at: PackedVector4Array = []
	var out: PackedVector4Array = []
	var way: PackedVector4Array = []
	for h: Dictionary in hits:
		var a: Vector3 = h["at"]
		var o: Vector3 = h["out"]
		var w: Vector3 = h["way"]
		at.append(Vector4(a.x, a.y, a.z, h["size"]))
		out.append(Vector4(o.x, o.y, o.z, int(h["kind"]) + 10 * int(h["piece"])))
		way.append(Vector4(w.x, w.y, w.z, h["seed"]))
	for i: int in mini(2, _materials.size()): # not the tracks
		_materials[i].set_shader_parameter("u_hit_at", at)
		_materials[i].set_shader_parameter("u_hit_out", out)
		_materials[i].set_shader_parameter("u_hit_way", way)
		_materials[i].set_shader_parameter("u_hits", hits.size())

func _paint() -> void:
	for m: ShaderMaterial in _materials:
		TankPaint.apply(m, "res://assets/%s/paint" % tank_name, design, info)

func _ranges() -> void:
	for v: Dictionary in _versions:
		var node: GeometryInstance3D = v["node"]
		var first: int = v["version"]
		var last: int = v["last"]
		if forced_version >= 0: # layers hide the mesh but not the parts that hang below it
			node.layers = 1 if forced_version >= first and forced_version <= last else 0
			node.visibility_range_begin = 0.0
			node.visibility_range_end = 0.0
			continue
		node.layers = 1
		node.visibility_range_begin = FAR_FROM[first]
		node.visibility_range_end = FAR_FROM[last + 1] if last < 2 else 0.0

## Moves both tracks and all wheels. Metres driven by each side, forward is positive.
func set_travel(left: float, right: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if forced_version < 0 else null
	var away: float = camera.global_position.distance_to(global_position) if camera else 0.0
	for i: int in tracks.size():
		if camera and (away > FAR_FROM[1] + 8.0 and second_eye.distance_to(global_position) > 30.0 if i < 2 else away < FAR_FROM[1] - 8.0):
			continue # this version is out of sight
		tracks[i].travel = left if i % 2 == 0 else right
	for w: Dictionary in _wheels:
		(w["node"] as Node3D).rotation.x = -(left if w["left"] else right) / float(w["radius"])

## Track and road wheels follow the ground: `left` and `right` are metres up at each `z`. Call before set_travel.
func set_ground(z: PackedFloat32Array, left: PackedFloat32Array, right: PackedFloat32Array) -> void:
	for i: int in tracks.size():
		tracks[i].set_bend(z, left if i % 2 == 0 else right)
	for w: Dictionary in _wheels:
		if w["low"]:
			var rest: Vector3 = w["rest"]
			(w["node"] as Node3D).position = rest + Vector3.UP * TankTrack.bend_at(z, left if w["left"] else right, rest.z)

## Takes one track off and leaves it lying on the ground, stretched out behind.
func throw_track(side: int, tank: CollisionObject3D) -> void:
	for i: int in tracks.size():
		if i % 2 != side:
			continue
		var worn: TankTrack = tracks[i]
		worn.visible = false
		var laid: MultiMeshInstance3D = MultiMeshInstance3D.new()
		var links: MultiMesh = MultiMesh.new() # the count must come last, so no duplicate()
		links.transform_format = MultiMesh.TRANSFORM_3D
		links.use_colors = worn.multimesh.use_colors
		links.use_custom_data = worn.multimesh.use_custom_data
		links.mesh = worn.multimesh.mesh
		links.instance_count = worn.multimesh.instance_count
		for k: int in links.instance_count:
			if links.use_colors:
				links.set_instance_color(k, worn.multimesh.get_instance_color(k))
			if links.use_custom_data:
				links.set_instance_custom_data(k, worn.multimesh.get_instance_custom_data(k))
		laid.multimesh = links
		laid.material_override = worn.material_override
		laid.visibility_range_begin = worn.visibility_range_begin
		laid.visibility_range_end = worn.visibility_range_end
		laid.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		tank.get_parent().add_child(laid)
		laid.global_transform = Transform3D.IDENTITY
		var x: float = float(info["track"]["x"]) * (-1.0 if side == 0 else 1.0)
		var points: PackedVector3Array = []
		for k: int in laid.multimesh.instance_count + 1:
			var bend: float = 0.012 * pow(maxf(k * worn.pitch / 0.25 - 11.0, 0.0), 1.6) * signf(x) # curls away once behind the tank
			var p: Vector3 = global_transform * Vector3(x + bend, 0.0, -1.2 + worn.pitch * k)
			var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 4.0)
			var others: Array[RID] = []
			for t: CollisionObject3D in get_tree().get_nodes_in_group("tanks"):
				others.append(t.get_rid())
			ray.exclude = others
			var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
			points.append((hit["position"] if hit else p) + Vector3.UP * 0.07)
		for k: int in laid.multimesh.instance_count:
			var along: Vector3 = (points[k + 1] - points[k]).normalized()
			var across: Vector3 = Vector3.UP.cross(along).normalized()
			laid.multimesh.set_instance_transform(k, Transform3D(Basis(across, along.cross(across), along), (points[k] + points[k + 1]) * 0.5))

## Radians. Turret: left is positive. Gun: up is positive.
func set_aim(turret_angle: float, gun_angle: float) -> void:
	turret.rotation.y = turret_angle
	gun.rotation.x = gun_angle
