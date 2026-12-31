class_name TankGunner
extends Node
## The computer gunner: judges the distance, aims, waits for a clear shot and corrects after each round. Same controls as the player.

const RANGE_ERROR: float = 0.12 ## typical error of the first guess at the distance
const LAY_ERROR: float = 0.0025 ## radians: how finely he lays the gun (estimate)
const SMALL_TARGET: float = 7.0 ## a low gun among sandbags is this much harder to lay on (estimate; was 4 while only the middle of the gun could be hit)
const LEAD_ERROR: float = 0.25 ## how well he judges the speed of a moving target (estimate)
const STEADY_S: float = 0.5 ## the gun must rest on the target this long

var target: Node3D ## a TankBody, or a Squad or gun
var state: String = "no target"
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var _tank: TankBody
var _error: float = 0.0
var _steady: float = 0.0
var _lay: Vector2 = Vector2.ZERO
var _lead: float = 1.0
var _burst: float = 0.0

func _ready() -> void:
	_tank = get_parent()

func attack(enemy: Node3D) -> void:
	if enemy == target or enemy == _tank:
		return
	target = enemy
	_error = random.randfn(0.0, RANGE_ERROR)
	_new_lay()
	_steady = -2.5 if target is FieldGun else 0.0 # it takes a while to make out where the shot came from

func _new_lay() -> void:
	_lay = Vector2(random.randfn(), random.randfn()) * LAY_ERROR * (SMALL_TARGET if target is FieldGun else 1.0)
	_lead = 1.0 + random.randfn(0.0, LEAD_ERROR)

func cease() -> void:
	target = null
	state = "no target"

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var w: TankWeapon = _tank.weapon
	if not is_instance_valid(target) or target.is_out():
		cease()
		state = "target knocked out"
		return
	if not w.manned or not w.gun_ok or w.rounds == 0:
		state = "cannot fire"
		return
	var from: Vector3 = w.muzzle_position()
	w.set_shell(target.soft)
	var spot: Vector3 = Vector3.INF
	for try_spot: Vector3 in target.aim_spots():
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, try_spot)
		ray.exclude = [_tank.get_rid()]
		var hit: Dictionary = _tank.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit or hit["collider"] == target or target.soft and (hit["position"] as Vector3).distance_to(try_spot) < (0.25 if w.gun.automatic else 1.5):
			spot = try_spot
			break
	var clear: bool = spot != Vector3.INF
	if not clear:
		spot = target.aim_spots()[0]
	var far: float = from.distance_to(spot) * (1.0 + _error)
	spot += target.move_velocity() * w.gun.flight_time(far) * _lead
	spot += ((spot - from).cross(Vector3.UP).normalized() * _lay.x + Vector3.UP * _lay.y) * far
	var off: float = w.swing_to(spot + Vector3.UP * w.gun.drop(far) - from)
	if not clear or w.too_steep and absf(w.turn) < 0.05:
		state = "no clear shot"
		_steady = 0.0
		return
	if w.gun.automatic or w.mg and target.soft and far < 350.0: # machine gun, in bursts
		_burst -= delta
		if _burst < -1.0:
			_burst = 1.3
			_error = _error * 0.5
			if w.gun.automatic:
				_new_lay()
		if off < 0.012 and _burst > 0.0:
			if w.gun.automatic:
				w.trigger = true
			else:
				w.mg_trigger = true
	if w.gun.automatic:
		state = "aiming"
		return
	_steady = _steady + delta if off < 0.0025 or _steady < 0.0 else 0.0
	state = "loading" if w.reload_left > 0.0 else "aiming"
	if _steady > STEADY_S and w.ready_to_fire():
		w.trigger = true
		_error = _error * 0.35 + random.randfn(0.0, 0.015) # he sees where it lands
		_new_lay()
		_steady = 0.0
