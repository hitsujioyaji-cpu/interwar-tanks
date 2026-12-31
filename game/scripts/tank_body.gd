class_name TankBody
extends RigidBody3D
## The driving tank. Rays around each track carry the weight, grip the ground and push the tank along.
## Whoever drives, player or computer, only sets `throttle`, `steer` and `brake`.

const RAY_INSIDE: float = 0.3 ## each ray starts this far inside the track
const RAY_STEP: float = 0.2 ## distance between rays along the track
const SPEED_GAIN: float = 60000.0 ## N per m/s that a track is off its wanted speed
const SPEED_GAIN_SUM: float = 240000.0
const SIDE_STIFFNESS: float = 15.0 ## how firmly the tracks resist sliding sideways, 1/s

@export var tank_name: String = "ft17"
@export var design: int = 0

var throttle: float = 0.0 ## -1 back, 1 forward
var steer: float = 0.0 ## 1 left, -1 right
var brake: bool = false
var side: int = -1 ## in a battle: 0 = you, 1 = the computer
var soft: bool = false
var specs: TankSpecs
var weapon: TankWeapon
var damage: TankDamage
var driver: TankDriver
var gunner: TankGunner
const BARE_DRAG: float = 0.45 ## estimate: wheels without a track dig in
const BARE_GRIP: float = 0.5 ## estimate: and hold less sideways
var can_drive: bool = true ## false when driver, engine or gearbox is gone
var power_left: float = 1.0
var track_ok: Array[bool] = [true, true]
var visual: TankVisual
var track_speed: PackedFloat64Array = [0.0, 0.0] ## m/s of the track itself, left and right
var load_n: PackedFloat64Array = [0.0, 0.0] ## weight on each track, N

var _rays: Array[Dictionary] = [] # {side, from, to, out, push, bottom, slide}
var _edge: Array[Dictionary] = [{"slide": 0.0}, {"slide": 0.0}]
var _want: PackedFloat64Array = [0.0, 0.0]
var _ground_speed: PackedFloat64Array = [0.0, 0.0]
var _most: PackedFloat64Array = [0.0, 0.0] # grip limit of each track, N
var _sum: PackedFloat64Array = [0.0, 0.0]
var _travel: PackedFloat64Array = [0.0, 0.0]
var _spring: float
var _damper: float
var _bend_z: PackedFloat32Array = []
var _bend: Array[PackedFloat32Array] = [[], []]
var _query: PhysicsRayQueryParameters3D

func _ready() -> void:
	specs = load("res://assets/%s/%s_specs.tres" % [tank_name, tank_name])
	visual = TankVisual.new() if FileAccess.file_exists("res://assets/%s/%s_tank.json" % [tank_name, tank_name]) else BoxTank.new()
	visual.tank_name = tank_name
	visual.design = design
	add_child(visual)
	mass = specs.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = specs.centre_of_mass
	var s: Vector3 = specs.body_size
	inertia = Vector3(s.y * s.y + s.z * s.z, s.x * s.x + s.z * s.z, s.x * s.x + s.y * s.y) * mass / 12.0
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 16
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0 # friction is worked out below: tracks pull, the hull only drags
	_query = PhysicsRayQueryParameters3D.new()
	_query.exclude = [get_rid()]
	_make_rays()
	_make_shapes()
	add_to_group("tanks")
	weapon = TankWeapon.new()
	damage = TankDamage.new()
	driver = TankDriver.new()
	gunner = TankGunner.new()
	var parts: Dictionary = {"Driver": driver, "Gunner": gunner, "Weapon": weapon, "Damage": damage} # crew first: they set the controls
	for part: String in parts:
		(parts[part] as Node).name = part
		add_child(parts[part])

## The track's outer outline as (height, z): the line through the pins, moved out to the ground side of the links.
func _outline(pins: Array, out_by: float) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for i: int in pins.size():
		var a: Array = pins[i - 1]
		var b: Array = pins[(i + 1) % pins.size()]
		var along: Vector2 = Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		line.append(Vector2(pins[i][0], pins[i][1]) + Vector2(-along.y, along.x) * out_by)
	return line

func _make_rays() -> void:
	var t: Dictionary = visual.info["track"]
	var x: float = float(t["x"])
	var bottom_count: int = 0
	for side: int in 2:
		var pins: Array = t["pins"]["L" if side == 0 else "R"]
		var low: float = INF
		for p: Array in pins:
			low = minf(low, float(p[0]))
		var line: PackedVector2Array = _outline(pins, low)
		var left_over: float = 0.0
		for i: int in line.size():
			var a: Vector2 = line[i]
			var b: Vector2 = line[(i + 1) % line.size()]
			var d: Vector2 = (b - a).normalized()
			var out: Vector2 = Vector2(-d.y, d.x)
			var at: float = left_over
			while at < a.distance_to(b):
				if out.x < 0.5: # not the upper run
					var p: Vector2 = a + d * at
					var px: float = -x if side == 0 else x
					var o: Vector3 = Vector3(0, out.x, out.y)
					var bottom: bool = out.x < -0.97
					bottom_count += int(bottom)
					if bottom and side == 0:
						_bend_z.append(p.y)
					if bottom:
						_bend[side].append(0.0)
					_rays.append({"side": side, "from": Vector3(px, p.x, p.y) - o * RAY_INSIDE, "to": Vector3(px, p.x, p.y) + o * specs.spring_travel,
						"out": o, "push": -Vector3(0, d.x, d.y), "bottom": bottom, "slide": 0.0})
				at += RAY_STEP
			left_over = at - a.distance_to(b)
	_spring = mass * 9.81 / (bottom_count * specs.spring_travel)
	_damper = sqrt(_spring * mass / bottom_count) # half of critical

## Solid shapes a little inside the tracks, so that the rays normally do the work. They stop the tank at walls.
func _make_shapes() -> void:
	var t: Dictionary = visual.info["track"]
	var half: float = float(t.get("width", 0.34)) * 0.5
	for side: int in 2:
		var points: PackedVector3Array = []
		for p: Vector2 in _outline(t["pins"]["L" if side == 0 else "R"], 0.0):
			for w: float in [-half, half]:
				points.append(Vector3((-1.0 if side == 0 else 1.0) * float(t["x"]) + w, p.x, p.y))
		_add_shape(points)
	var body: PackedVector3Array = []
	var tail: PackedVector3Array = []
	for p: Vector3 in _mesh_points("Hull"):
		if p.z > specs.tail_from_z:
			tail.append(p)
		elif absf(p.x) < float(t["x"]) - half - 0.01:
			body.append(p)
	_add_shape(body)
	if tail.size() > 3:
		_add_shape(tail)
	_add_shape(_mesh_points("Turret"))

func _mesh_points(part: String) -> PackedVector3Array:
	var node: MeshInstance3D = visual.find_child(part, true, false)
	var place: Transform3D = global_transform.affine_inverse() * node.global_transform
	var seen: Dictionary = {}
	for p: Vector3 in node.mesh.get_faces():
		seen[(place * p).snappedf(0.04)] = true
	return PackedVector3Array(seen.keys())

func _add_shape(points: PackedVector3Array) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	var mesh: ArrayMesh = ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = Geometry3D.compute_convex_mesh_points(_hull_planes(points)) if points.size() > 200 else points
	node.shape = shape
	add_child(node)

## A 26-sided wrapping for parts with many points.
func _hull_planes(points: PackedVector3Array) -> Array[Plane]:
	var planes: Array[Plane] = []
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				if x == 0 and y == 0 and z == 0:
					continue
				var n: Vector3 = Vector3(x, y, z).normalized()
				var far: float = -INF
				for p: Vector3 in points:
					far = maxf(far, n.dot(p))
				planes.append(Plane(n, far))
	return planes

## Direction in which the track pushes the tank at this place: that of the nearest ray.
func _push_at(spot: Vector3, side: int, place: Transform3D) -> Vector3:
	var best: float = INF
	var push: Vector3 = Vector3.FORWARD
	for r: Dictionary in _rays:
		var d: float = spot.distance_squared_to(r["to"])
		if r["side"] == side and d < best:
			best = d
			push = r["push"]
	return place.basis * push

# what gunners need to know about a target
func is_out() -> bool: return damage.knocked_out
func aim_spots() -> Array[Vector3]: # hull first: turrets are often thicker
	return [global_transform * Vector3(0.0, 0.85, 0.0), visual.turret.global_position + Vector3.UP * 0.25]
func move_velocity() -> Vector3: return linear_velocity

func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)

func _wanted_speeds(delta: float) -> void:
	var goal: PackedFloat64Array = [0.0, 0.0]
	if can_drive and not brake:
		var drive: float = clampf(throttle, -1.0, 1.0)
		var turn: float = clampf(steer, -1.0, 1.0)
		var inner: int = 0 if turn > 0.0 else 1
		if absf(drive) < 0.05:
			if absf(turn) > 0.05: # one track held, the other drives: the tank swings round the held track
				goal[1 - inner] = specs.turn_speed_kmh / 3.6 * absf(turn)
				if specs.can_counter_rotate:
					goal[inner] = -goal[1 - inner]
		else:
			var v: float = drive * (specs.max_speed_kmh if drive > 0.0 else specs.reverse_speed_kmh) / 3.6 * (0.3 + 0.7 * power_left)
			goal[1 - inner] = v
			# the held-back track keeps its share of what the other one really manages
			goal[inner] = signf(v) * minf(absf(v), maxf(_ground_speed[1 - inner] * signf(v), absf(v) * 0.35)) * (1.0 - absf(turn)) if turn != 0.0 else v
	for i: int in 2:
		var slowing: bool = absf(goal[i]) < absf(_want[i]) or goal[i] * _want[i] < 0.0
		_want[i] = move_toward(_want[i], goal[i], delta * (2.0 if slowing else 0.8))

func _physics_process(delta: float) -> void:
	_wanted_speeds(delta)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var place: Transform3D = global_transform
	var centre: Vector3 = place * center_of_mass
	var touching: Array[Dictionary] = []
	var speed: PackedFloat64Array = [0.0, 0.0]
	load_n[0] = 0.0
	load_n[1] = 0.0
	_most[0] = 0.0
	_most[1] = 0.0
	var bend_index: PackedInt32Array = [0, 0]
	# 1. weight: every ray is a spring
	for r: Dictionary in _rays:
		_query.from = place * (r["from"] as Vector3)
		_query.to = place * (r["to"] as Vector3)
		var hit: Dictionary = space.intersect_ray(_query)
		var side: int = r["side"]
		var pressed: float = 0.0
		if hit and (hit["normal"] as Vector3) != Vector3.ZERO:
			var normal: Vector3 = hit["normal"]
			var facing: float = -normal.dot(place.basis * (r["out"] as Vector3))
			var at: Vector3 = hit["position"]
			var arm: Vector3 = at - centre
			var v: Vector3 = linear_velocity + angular_velocity.cross(arm)
			pressed = _query.to.distance_to(at)
			var force: float = clampf(_spring * (pressed + 5.0 * maxf(pressed - 0.05, 0.0)) * maxf(facing, 0.0) - _damper * v.dot(normal), 0.0, mass * 9.81)
			if force > 0.0:
				var push: Vector3 = place.basis * (r["push"] as Vector3)
				push = (push - normal * push.dot(normal)).normalized()
				touching.append({"ray": r, "side": side, "force": force, "normal": normal, "push": push, "arm": arm, "v": v})
				load_n[side] += force
				_most[side] += specs.grip * force
				speed[side] += force * v.dot(push)
		else:
			r["slide"] = 0.0
		if r["bottom"]:
			var k: int = bend_index[side]
			_bend[side][k] = move_toward(_bend[side][k], clampf(pressed - specs.spring_travel, -0.04, 0.07), delta * 0.6)
			bend_index[side] = k + 1
	# where a sharp edge reaches the solid shape between two rays: a track grips there too, hull and tail only drag
	var body_state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(get_rid())
	for i: int in body_state.get_contact_count():
		var force: float = minf(body_state.get_contact_impulse(i).length() / delta, mass * 9.81)
		if force < 1.0:
			continue
		var normal: Vector3 = body_state.get_contact_local_normal(i)
		var arm: Vector3 = body_state.get_contact_local_position(i) - centre
		var v: Vector3 = linear_velocity + angular_velocity.cross(arm)
		var side: int = body_state.get_contact_local_shape(i)
		if side > 1:
			var rub: Vector3 = v - normal * v.dot(normal)
			apply_force(-rub.limit_length(0.1) * 10.0 * specs.hull_drag * force, arm + centre - global_position)
			continue
		var spot: Vector3 = place.affine_inverse() * (arm + centre)
		var push: Vector3 = _push_at(spot, side, place)
		push = (push - normal * push.dot(normal)).normalized()
		touching.append({"ray": _edge[side], "side": side, "force": force, "normal": normal, "push": push, "arm": arm, "v": v, "solid": true})
		load_n[side] += force
		_most[side] += specs.edge_grip * force
		speed[side] += force * v.dot(push)
	# 2. pull of each track: engine, brakes and grip set the limits
	var pull: PackedFloat64Array = [0.0, 0.0]
	var power: float = 0.0
	for i: int in 2:
		if load_n[i] <= 0.0:
			_sum[i] = 0.0
			track_speed[i] = move_toward(track_speed[i], _want[i], delta * 3.0)
			continue
		speed[i] /= load_n[i]
		_ground_speed[i] = speed[i]
		var off: float = _want[i] - speed[i]
		_sum[i] += off * SPEED_GAIN_SUM * delta
		pull[i] = off * SPEED_GAIN + _sum[i]
		if pull[i] * _want[i] > 0.0:
			power += maxf(pull[i] * speed[i], 0.0)
	var share: float = minf(1.0, specs.engine_kw * power_left * 1000.0 * specs.efficiency / maxf(power, 1.0))
	for i: int in 2:
		if load_n[i] <= 0.0:
			continue
		if not track_ok[i]: # wheels without a track: they roll, nothing more
			pull[i] = 0.0
			_sum[i] = 0.0
			track_speed[i] = speed[i]
			continue
		var most: float = _most[i]
		var limit: float = most
		if pull[i] * _want[i] > 0.0:
			limit = minf(most, specs.max_pull_kn * 1000.0)
			if share < 1.0:
				limit = minf(limit, absf(pull[i]) * share)
		if absf(pull[i]) > limit:
			pull[i] = signf(pull[i]) * limit
			_sum[i] = clampf(_sum[i], -limit, limit)
		var spinning: bool = limit == most and is_equal_approx(absf(pull[i]), most)
		track_speed[i] = move_toward(track_speed[i], _want[i], delta * 3.0) if spinning else speed[i]
	if absf(pull[0]) + absf(pull[1]) > specs.max_pull_kn * 1000.0 and throttle * forward_speed() >= 0.0: # both tracks share one engine
		var cut: float = specs.max_pull_kn * 1000.0 / (absf(pull[0]) + absf(pull[1]))
		for i: int in 2:
			if pull[i] * _want[i] > 0.0:
				pull[i] *= cut
	# 3. put the forces on the tank
	var all: float = maxf(load_n[0] + load_n[1], 1.0)
	var stiff: float = mass * SIDE_STIFFNESS * SIDE_STIFFNESS
	var damp: float = mass * SIDE_STIFFNESS * 1.4
	for c: Dictionary in touching:
		var i: int = c["side"]
		var r: Dictionary = c["ray"]
		var force: float = c["force"]
		var push: Vector3 = c["push"]
		var v: Vector3 = c["v"]
		var grip: float = (specs.edge_grip if c.has("solid") else specs.grip) * (1.0 if track_ok[i] else BARE_GRIP)
		var along: float = pull[i] * grip * force / _most[i] - (specs.rolling_resistance if track_ok[i] else BARE_DRAG) * force * clampf(v.dot(push) * 10.0, -1.0, 1.0)
		var across: Vector3 = (c["normal"] as Vector3).cross(push)
		var vs: float = v.dot(across)
		var part: float = force / all
		var most: float = sqrt(maxf(pow(grip * force, 2.0) - along * along, 0.0))
		var slide: float = float(r["slide"]) + vs * delta
		var side_force: float = -(stiff * slide + damp * vs) * part
		if absf(side_force) > most:
			side_force = signf(side_force) * most
			slide = (-side_force / part - damp * vs) / stiff
		r["slide"] = slide
		apply_force((Vector3.ZERO if c.has("solid") else (c["normal"] as Vector3) * force) + push * along + across * side_force, (c["arm"] as Vector3) + centre - global_position)
	# 4. what you see
	for i: int in 2:
		_travel[i] += track_speed[i] * delta
	visual.set_ground(_bend_z, _bend[0], _bend[1])
	visual.set_travel(_travel[0], _travel[1])
