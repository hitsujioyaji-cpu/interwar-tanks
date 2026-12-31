class_name TankWeapon
extends Node
## Turret and gun. Whoever aims, player or computer, only sets `turn`, `lift` and `trigger`.

var turn: float = 0.0 ## 1 = turret left, -1 = right
var lift: float = 0.0 ## 1 = gun up, -1 = down
var trigger: bool = false
var turret_angle: float = 0.0 ## radians, left is positive
var gun_angle: float = 0.0 ## radians, up is positive
var rounds: int = 0
var reload_left: float = 0.0
var turret_ok: bool = true
var gun_ok: bool = true
var manned: bool = true ## somebody alive to work it
var gun: GunSpecs
var shots: int = 0
var he: bool = false ## an explosive shell is in the gun
var mg: GunSpecs
var mg_rounds: int = 0
var mg_trigger: bool = false
var too_steep: bool = false ## the gun cannot be raised or lowered far enough for this aim
var at_stop: int = 0 ## where swing_to was asked to go: below the lowest (-1) or above the highest place of the gun (1)
var fired_now: bool = false ## in this physics step
var _mg_left: float = 0.0
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var _tank: TankBody
var _speed: Vector2 = Vector2.ZERO # turret, gun, rad/s
var _muzzle: Node3D
var _barrels: Array[Vector3] = [] # from the muzzle point, when there are several barrels: they fire in turn

func _ready() -> void:
	_tank = get_parent()
	gun = _tank.specs.gun
	rounds = _tank.specs.rounds
	mg = _tank.specs.mg
	mg_rounds = _tank.specs.mg_rounds
	_muzzle = _tank.visual.find_child("Muzzle", true, false)
	for m: Array in _tank.visual.info.get("muzzles", []):
		_barrels.append(Vector3(m[0], m[1], m[2]) - _muzzle.position)

func lowest() -> float: return _tank.specs.gun_lowest
func highest() -> float: return _tank.specs.gun_highest

func ready_to_fire() -> bool:
	return manned and gun_ok and rounds > 0 and reload_left <= 0.0

## Changes to explosive or armour-piercing shells. The gun must be loaded again.
func set_shell(explosive: bool) -> void:
	explosive = explosive and gun.he_radius > 0.0
	if explosive != he:
		he = explosive
		reload_left = gun.reload_s

func muzzle_position() -> Vector3:
	return _muzzle.global_position

func direction() -> Vector3:
	return -_muzzle.global_basis.z.normalized()

## Sets `turn` and `lift` so that the gun swings towards this direction. Gives back how far off it still is, in radians.
func swing_to(way: Vector3) -> float:
	var local: Vector3 = _tank.global_basis.inverse() * way.normalized()
	var s: TankSpecs = _tank.specs
	var off_turn: float = wrapf(atan2(-local.x, -local.z) - turret_angle, -PI, PI)
	var off_lift: float = clampf(asin(clampf(local.y, -1.0, 1.0)), deg_to_rad(s.gun_lowest), deg_to_rad(s.gun_highest)) - gun_angle
	too_steep = absf(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))) - (s.gun_lowest + s.gun_highest) * 0.5) > (s.gun_highest - s.gun_lowest) * 0.5 + 0.1
	var wanted: float = rad_to_deg(asin(clampf(local.y, -1.0, 1.0)))
	at_stop = -1 if wanted < s.gun_lowest - 0.02 else 1 if wanted > s.gun_highest + 0.02 else 0
	turn = _ease(off_turn, _speed.x, deg_to_rad(s.turret_speed))
	lift = _ease(off_lift, _speed.y, deg_to_rad(s.gun_speed))
	return direction().angle_to(way)

## The same direction, but no lower or higher than the gun can go on this slope.
func nearest_possible(way: Vector3) -> Vector3:
	var local: Vector3 = _tank.global_basis.inverse() * way.normalized()
	var up: float = clampf(asin(clampf(local.y, -1.0, 1.0)), deg_to_rad(_tank.specs.gun_lowest), deg_to_rad(_tank.specs.gun_highest))
	var flat: Vector2 = Vector2(local.x, local.z).normalized() * cos(up)
	return (_tank.global_basis * Vector3(flat.x, sin(up), flat.y)).normalized()

func _ease(off: float, _now: float, top: float) -> float: # slow down in time, so it does not overshoot
	return clampf(off * 6.0 / top, -1.0, 1.0)

func _physics_process(delta: float) -> void:
	var s: TankSpecs = _tank.specs
	var top: Vector2 = Vector2(deg_to_rad(s.turret_speed), deg_to_rad(s.gun_speed))
	if not manned:
		turn = 0.0
		lift = 0.0
	_speed.x = move_toward(_speed.x, clampf(turn, -1.0, 1.0) * top.x if turret_ok else 0.0, top.x * delta * 5.0)
	_speed.y = move_toward(_speed.y, clampf(lift, -1.0, 1.0) * top.y if gun_ok else 0.0, top.y * delta * 8.0)
	turret_angle = wrapf(turret_angle + _speed.x * delta, -PI, PI)
	gun_angle = clampf(gun_angle + _speed.y * delta, deg_to_rad(s.gun_lowest), deg_to_rad(s.gun_highest))
	_tank.visual.set_aim(turret_angle, gun_angle)
	if manned:
		reload_left = maxf(reload_left - delta, 0.0)
	fired_now = false
	if trigger and ready_to_fire():
		_fire()
	_mg_left -= delta
	if mg_trigger and mg and manned and gun_ok and mg_rounds > 0 and _mg_left <= 0.0:
		_fire_mg()
	trigger = false
	mg_trigger = false
	turn = 0.0
	lift = 0.0

func _fire() -> void:
	var shells: Shells = get_tree().get_first_node_in_group("shells")
	if shells == null:
		return
	rounds -= 1
	shots += 1
	reload_left = gun.reload_s
	fired_now = true
	var way: Vector3 = direction()
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	way = (way + (side * random.randfn() + side.cross(way) * random.randfn()) * gun.spread_mrad * 0.001).normalized()
	var at: Vector3 = muzzle_position()
	if _barrels:
		at = _muzzle.global_transform * _barrels[shots % _barrels.size()]
	_tank.apply_impulse(-way * gun.shell_kg * gun.velocity * 1.4, at - _tank.global_position) # shell and powder gas
	shells.fire(_tank, at, way * gun.velocity + _tank.linear_velocity, gun, he)

func _fire_mg() -> void:
	var shells: Shells = get_tree().get_first_node_in_group("shells")
	if shells == null:
		return
	mg_rounds -= 1
	_mg_left = mg.reload_s
	fired_now = true
	var way: Vector3 = direction()
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	way = (way + (side * random.randfn() + side.cross(way) * random.randfn()) * mg.spread_mrad * 0.001).normalized()
	shells.fire(_tank, _muzzle.global_position - direction() * 0.6 + side * 0.16, way * mg.velocity, mg)
