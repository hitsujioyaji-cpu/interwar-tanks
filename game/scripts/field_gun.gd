class_name FieldGun
extends Squad
## An anti-tank gun with its crew. It cannot be moved in the prototype. Silent, it is very hard to find.

const AMBUSH: float = 175.0 ## the crew lets tanks come this close before it gives itself away
const BODY: AABB = AABB(Vector3(-0.72, 0.1, -0.4), Vector3(1.44, 1.05, 1.3)) ## what is drawn, without the long barrel and trails
const TRAVERSE: float = 0.52 ## radians to each side before the crew must swing the whole gun

var gun: GunSpecs = load("res://assets/guns/pak36.tres")
var gun_ok: bool = true
var aim_yaw: float = 0.0
var aim_pitch: float = 0.0
var reload_left: float = 0.0
var _enemy: Unit
var _steady: float = 0.0
var _error: float = 0.0
var _lay: Vector2 = Vector2.ZERO
var _carriage: float = 0.0
var _model: Node3D
var _cradle: Node3D

func setup(count: int, at: Vector3, degrees: float, in_cover: bool) -> void:
	super(count, at, degrees, in_cover)
	aim_yaw = facing
	_carriage = facing
	if DisplayServer.get_name() != "headless":
		_build()

func _place_in_line(i: int, _count: int) -> Vector3:
	return [Vector3(-0.75, 0, 0.7), Vector3(0.75, 0, 0.8), Vector3(-0.9, 0, 2.2), Vector3(1.5, 0, 2.6)][i % 4]

func out() -> bool: return not gun_ok or alive() == 0
func go(_place: Vector3, _after: bool = false) -> void: pass
func attack(enemy: Unit) -> void: order_target = enemy
func back_away() -> void: pass
func _breaks() -> bool: return false
func muzzle() -> Vector3: return global_position + Vector3.UP * 0.75 + _way() * 1.5
func _way() -> Vector3: return Vector3(-sin(aim_yaw) * cos(aim_pitch), sin(aim_pitch), -cos(aim_yaw) * cos(aim_pitch))
func aim_spots() -> Array[Vector3]: return [global_position + Vector3.UP * 0.6]

func status() -> String:
	return "lost" if out() else "%d crew, %s" % [alive(), "firing" if _enemy else "waiting"]

func _physics_process(delta: float) -> void:
	super(delta)
	if out():
		return
	reload_left = maxf(reload_left - delta * (1.0 if alive() > 2 else 0.5), 0.0)
	if _enemy and not _enemy.out():
		_aim(delta)
	if _model:
		_model.rotation.y = _carriage
		_cradle.rotation = Vector3(aim_pitch, wrapf(aim_yaw - _carriage, -PI, PI), 0)

func _decide() -> void:
	target = null # the crew has better things to do than fire rifles
	var best: Unit = null
	var least: float = 450.0
	for e: Unit in battle.units:
		if e.side == side or not e.seen or e.out():
			continue
		var far: float = global_position.distance_to(e.global_position)
		var score: float = far + (180.0 if e.soft else 0.0) - (60.0 if e == _enemy else 0.0)
		if e.soft and far > 80.0 or far > (AMBUSH if battle.time - fired_at > 40.0 else 320.0):
			continue
		if score < least and battle.sees(self, e):
			least = score
			best = e
	if best != _enemy:
		_enemy = best
		_error = random.randfn(0.0, 0.1)
		_new_lay()
		_steady = 0.0

func _new_lay() -> void:
	_lay = Vector2(random.randfn(), random.randfn()) * 0.002 * (1.0 + fright * 2.0)

func _aim(delta: float) -> void:
	var from: Vector3 = muzzle()
	var spot: Vector3 = _enemy.body().aim_spots()[0]
	var far: float = from.distance_to(spot) * (1.0 + _error)
	spot += _enemy.body().move_velocity() * gun.flight_time(far)
	var to: Vector3 = spot + Vector3.UP * gun.drop(far) - from
	var off_yaw: float = wrapf(atan2(-to.x, -to.z) + _lay.x - aim_yaw, -PI, PI)
	var off_pitch: float = asin(clampf(to.normalized().y, -0.3, 0.4)) + _lay.y - aim_pitch
	var over: float = absf(wrapf(aim_yaw + off_yaw - _carriage, -PI, PI)) - TRAVERSE
	var speed: float = 0.35 if over < 0.0 else 0.15
	aim_yaw += clampf(off_yaw, -speed * delta, speed * delta)
	aim_pitch += clampf(off_pitch, -0.2 * delta, 0.2 * delta)
	if over > 0.0:
		_carriage = rotate_toward(_carriage, aim_yaw, 0.15 * delta)
		facing = _carriage
	_steady = _steady + delta if absf(off_yaw) < 0.002 and absf(off_pitch) < 0.002 else 0.0
	if _steady > 0.5 and reload_left <= 0.0 and fright < 0.85:
		var side_way: Vector3 = _way().cross(Vector3.UP).normalized()
		var way: Vector3 = (_way() + (side_way * random.randfn() + Vector3.UP * random.randfn()) * gun.spread_mrad * 0.001).normalized()
		battle.shells.fire(self, from, way * gun.velocity, gun, _enemy.soft)
		reload_left = gun.reload_s
		fired_at = battle.time
		_error = _error * 0.35
		_new_lay()
		_steady = 0.0

func crossed_by(from: Vector3, to: Vector3, scare: float) -> Dictionary:
	var best: Dictionary = super(from, to, scare)
	if out():
		return best
	if scare > 0.1: # a cannon shell: whatever touches the shield, the wheels or the carriage hits the gun
		var a: Vector3 = (from - global_position).rotated(Vector3.UP, -_carriage)
		var z: Vector3 = (to - global_position).rotated(Vector3.UP, -_carriage)
		var touched: Variant = BODY.intersects_segment(a, z)
		if touched != null:
			var deep: float = a.distance_to(touched)
			if best.is_empty() or deep < float(best["far"]):
				return {"far": deep, "man": null, "at": from + (to - from).normalized() * deep}
		return best
	var middle: Vector3 = global_position + Vector3.UP * 0.6
	var near: Vector3 = Geometry3D.get_closest_point_to_segment(middle, from, to)
	if near.distance_to(middle) < (0.42 if dug_in else 0.62):
		var far: float = from.distance_to(near)
		var from_front: bool = (from - to).normalized().dot(_way()) > 0.6
		if best.is_empty() or far < float(best["far"]) or from_front: # the shield covers the crew from the front
			return {"far": far, "man": null, "at": near}
	return best

func hit(m: Man) -> void:
	if m:
		super(m)

## An explosive shell close by: it wrecks the gun when very near, and the crew stops firing for a while.
func blast(at: Vector3, reach: float) -> void:
	super(at, reach)
	var d: float = (global_position + Vector3.UP * 0.5).distance_to(at)
	if d < reach * 0.35:
		wreck()
	elif d < reach:
		fright = minf(fright + 0.4 * (1.0 - d / reach) + 0.2, 1.0)

## A shell strikes the gun itself.
func wreck() -> void:
	if gun_ok:
		gun_ok = false
		if _cradle:
			_cradle.rotation = Vector3(-0.25, 0.3, 0.35)
		tell("destroyed", true)
		if _model:
			battle.shells.effects.smoke_at(_model, Vector3(0, 0.6, 0.2))

func _build() -> void:
	_model = Node3D.new()
	add_child(_model)
	_model.top_level = true
	_model.global_position = global_position
	_cradle = Node3D.new()
	_model.add_child(_cradle)
	_cradle.position.y = 0.72
	var grey: StandardMaterial3D = BattleGround.plain(Color("#5e625a"), 0.7)
	var dark: StandardMaterial3D = BattleGround.plain(Color("#33332f"), 0.6)
	for part: Array in [[_cradle, Vector3(1.35, 0.72, 0.04), Vector3(0, 0.05, -0.15), grey, -0.25], [_cradle, Vector3(0.16, 0.16, 0.8), Vector3(0, 0, 0.1), grey, 0.0], [_cradle, Vector3(0.07, 0.07, 1.5), Vector3(0, 0.02, -0.85), dark, 0.0]]:
		_piece(part[0], part[1], part[2], part[3], Vector3(part[4], 0, 0))
	for s: float in [-1.0, 1.0]:
		_piece(_model, Vector3(0.1, 0.1, 2.3), Vector3(s * 0.55, 0.25, 1.2), grey, Vector3(0.12, s * 0.33, 0))
		var wheel: CylinderMesh = CylinderMesh.new()
		wheel.top_radius = 0.42
		wheel.bottom_radius = 0.42
		wheel.height = 0.12
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = wheel
		node.material_override = dark
		node.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * 0.62, 0.42, 0))
		_model.add_child(node)

func _piece(parent: Node3D, size: Vector3, at: Vector3, look: Material, turned: Vector3) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.position = at
	node.rotation = turned
	parent.add_child(node)
