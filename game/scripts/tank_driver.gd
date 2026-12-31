class_name TankDriver
extends Node
## The computer driver: takes the tank to the ordered places, around obstacles. Uses the same controls as the player.

signal finished(result: String) ## "arrived", "as near as possible", "stuck" or "cannot drive"

const NEAR_ENOUGH: float = 1.0
const LOOK_AHEAD: float = 2.5
const PATIENCE: float = 6.0 ## seconds without progress before it tries something else

var orders: Array[Vector3] = []
var path: PackedVector3Array = []
var state: String = "no order"
var _tank: TankBody
var _step: int = 0
var _turning: bool = false
var _best: float = INF
var _waited: float = 0.0
var _back_off: float = 0.0
var _tries: int = 0
var halt: bool = false ## stand still for a moment, then go on
var _was_halted: bool = false
var _face: Vector3 = Vector3.ZERO
var _back_left: float = 0.0
var _back_from: Vector3
var _gave_way: float = 0.0

func _ready() -> void:
	_tank = get_parent()

## Is there an order he is still carrying out?
func busy() -> bool:
	return not path.is_empty() or _face != Vector3.ZERO or _back_left > 0.0

## Turns on the spot towards this direction.
func face(way: Vector3) -> void:
	_face = _flat(way).normalized()

## Drives straight back.
func back(metres: float) -> void:
	_back_left = metres
	_back_from = _tank.global_position

func go_to(place: Vector3, after_others: bool = false) -> void:
	_face = Vector3.ZERO
	_back_left = 0.0
	if not after_others:
		orders.clear()
		path = []
	orders.append(place)
	if path.is_empty():
		_tries = 0
		_plan()

func stop() -> void:
	orders.clear()
	path = []
	_face = Vector3.ZERO
	_back_left = 0.0
	state = "no order"
	_tank.throttle = 0.0
	_tank.steer = 0.0

func _plan() -> void:
	path = NavigationServer3D.map_get_path(_tank.get_world_3d().navigation_map, _tank.global_position, orders[0], true)
	_step = 0
	_best = INF
	_waited = 0.0
	_turning = false
	state = "driving"
	if path.is_empty():
		_end("stuck")

func _finish_near() -> void:
	_end("arrived" if _flat(path[-1] - orders[0]).length() < 1.4 else "as near as possible")

func _end(result: String) -> void:
	orders.pop_front()
	path = []
	_tank.throttle = 0.0
	_tank.steer = 0.0
	state = result
	finished.emit(result)
	if not orders.is_empty():
		_tries = 0
		_plan()

func _physics_process(delta: float) -> void:
	if halt != _was_halted:
		_was_halted = halt
		_tank.brake = halt
	if halt:
		return
	if path.is_empty():
		_without_path()
		return
	if not _tank.can_drive or not (_tank.track_ok[0] and _tank.track_ok[1]):
		orders.resize(1)
		_end("cannot drive")
		return
	var here: Vector3 = _tank.global_position
	if _back_off > 0.0:
		_back_off -= delta
		_tank.throttle = -1.0
		_tank.steer = 0.0
		if _back_off <= 0.0:
			_plan()
		return
	# the point to steer for: a little ahead on the path
	while _step < path.size() - 1 and _flat(path[_step] - here).length() < LOOK_AHEAD:
		_step += 1
	var last: bool = _step == path.size() - 1
	var left: float = _flat(path[_step] - here).length()
	for i: int in range(_step, path.size() - 1):
		left += _flat(path[i + 1] - path[i]).length()
	if last and left < NEAR_ENOUGH:
		_finish_near()
		return
	var to: Vector3 = _flat(path[_step] - here)
	var ahead: Vector3 = _flat(-_tank.global_basis.z).normalized()
	var angle: float = ahead.signed_angle_to(to, Vector3.UP) # left is positive
	var backwards: bool = last and left < 6.0 and absf(angle) > 2.2 # close behind: reverse instead of turning round
	if backwards:
		angle = wrapf(angle + PI, -PI, PI)
	_turning = absf(angle) > (0.12 if _turning else 0.5)
	if _turning and not backwards:
		_tank.throttle = 0.0
		_tank.steer = signf(angle)
	else:
		_tank.throttle = clampf(left / 2.5, 0.25, 1.0) * (-1.0 if backwards else 1.0)
		_tank.steer = clampf(angle * 2.0, -0.7, 0.7) * (-1.0 if backwards else 1.0)
	_give_way(ahead, delta)
	# no progress: back off and plan again, then give up
	var score: float = left + absf(angle) * 1.5
	if score < _best - 0.15:
		_best = score
		_waited = 0.0
	else:
		_waited += delta
		if _waited > PATIENCE * 0.5 and left < 2.0:
			_finish_near()
		elif _waited > PATIENCE:
			_tries += 1
			if _tries > 2:
				_end("stuck")
			else:
				_back_off = 2.5

func _without_path() -> void:
	if _face != Vector3.ZERO:
		var angle: float = _flat(-_tank.global_basis.z).normalized().signed_angle_to(_face, Vector3.UP)
		_tank.throttle = 0.0
		_tank.steer = signf(angle)
		if absf(angle) < 0.12 or not _tank.can_drive:
			_face = Vector3.ZERO
			_tank.steer = 0.0
	elif _back_left > 0.0:
		_tank.throttle = -1.0
		_tank.steer = 0.0
		_waited += get_physics_process_delta_time()
		if _tank.global_position.distance_to(_back_from) > _back_left or _waited > _back_left * 3.0 or not _tank.can_drive:
			_back_left = 0.0
			_waited = 0.0
			_tank.throttle = 0.0

## Another tank close ahead: wait for it if it is moving, else steer round it.
func _give_way(ahead: Vector3, delta: float) -> void:
	for t: TankBody in get_tree().get_nodes_in_group("tanks"):
		if t == _tank:
			continue
		var to: Vector3 = _flat(t.global_position - _tank.global_position)
		var off: float = ahead.signed_angle_to(to, Vector3.UP)
		if to.length() > 9.0 or absf(off) > 0.7 or _tank.throttle < 0.0:
			continue
		if t.linear_velocity.length() > 0.4 and t.get_index() + t.get_parent().get_index() < _tank.get_index() + _tank.get_parent().get_index() and _gave_way < 6.0:
			_tank.throttle = 0.0
			_tank.steer = 0.0
			_gave_way += delta
			_waited = 0.0
		else:
			_tank.throttle = maxf(_tank.throttle, 0.5)
			_tank.steer = -0.8 if off >= 0.0 else 0.8
		return
	_gave_way = maxf(_gave_way - delta, 0.0)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
