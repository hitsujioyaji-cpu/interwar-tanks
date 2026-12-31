class_name TankUnit
extends Unit
## A tank as the commander sees it. Turns orders into work for its driver and gunner.

var tank: TankBody
var _think: float = 0.0
var _halted: float = 0.0
var _rolling: float = 10.0
var _blocked: Dictionary = {} # target -> battle time until which it is left alone
var _no_shot: float = 0.0
var _was_out: bool = false
var _drive_goal: Vector3

func setup(kind: String, at: Vector3, degrees: float, design: int) -> void:
	tank = TankBody.new()
	tank.tank_name = kind
	tank.design = design
	tank.position = at
	tank.rotation_degrees.y = degrees
	tank.side = side
	add_child(tank)
	tank.top_level = true
	tank.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), at)
	tank.damage.report.connect(func(text: String) -> void: tell(text, tank.damage.knocked_out))
	tank.driver.finished.connect(func(result: String) -> void:
		if tank.driver.orders.is_empty():
			if order == "move":
				order = "hold"
				if result != "arrived":
					tell(result))
	global_position = at

func out() -> bool: return tank.damage.knocked_out
func eye() -> Vector3: return tank.visual.turret.global_position + Vector3.UP * 0.4
func look_spots() -> Array[Vector3]: return [tank.global_position + Vector3.UP * 0.9, eye()]
func body() -> Node3D: return tank
func speed_now() -> float: return tank.linear_velocity.length()

func strength() -> float:
	return 0.0 if out() else 1.0 if tank.damage.condition() == "in order" else 0.5

func status() -> String:
	if tank.damage.condition() != "in order":
		return tank.damage.condition()
	if order == "hold":
		return "firing" if tank.gunner.target and tank.gunner.state in ["aiming", "loading"] else "holding"
	return "moving" if order == "move" else "attacking"

## Can its gun do anything to this enemy at this distance?
func can_hurt(e: Unit) -> bool:
	var gun: GunSpecs = tank.weapon.gun
	if e.soft:
		return gun.automatic or gun.he_radius > 0.0
	var far: float = global_position.distance_to(e.global_position)
	return gun.pierce(gun.velocity * exp(-gun.drag * far)) >= (e as TankUnit).tank.specs.armour_side * 0.95

func can_fight() -> bool:
	return not out() and tank.weapon.manned and tank.weapon.gun_ok and tank.weapon.rounds > 0

func go(place: Vector3, after: bool = false) -> void:
	if out():
		return
	if order == "attack":
		after = false
	order = "move"
	order_target = null
	goal = place
	tank.driver.go_to(place, after)

func attack(enemy: Unit) -> void:
	if out():
		return
	order = "attack"
	order_target = enemy
	_blocked.erase(enemy)
	_drive_goal = Vector3.INF
	tank.driver.stop()
	_think = 0.0

func hold() -> void:
	order = "hold"
	order_target = null
	tank.driver.stop()

func face(way: Vector3) -> void:
	hold()
	tank.driver.face(way)

func back_away() -> void:
	hold()
	tank.driver.back(25.0)

func _physics_process(delta: float) -> void:
	global_position = tank.global_position
	if tank.weapon.fired_now:
		fired_at = battle.time
	if out():
		if not _was_out:
			_was_out = true
			order = "hold"
		return
	if inside: # the driver goes on with his order until the player takes the controls; the player has the gun
		if order == "attack" and (order_target == null or order_target.out() or global_position.distance_to(order_target.global_position) < (10.0 if order_target.soft else 25.0)):
			hold()
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		_decide()
	_short_halt(delta)

func _decide() -> void:
	var g: TankGunner = tank.gunner
	if order == "attack":
		if order_target.out():
			hold()
		else:
			var far: float = global_position.distance_to(order_target.global_position)
			if order_target.seen and can_hurt(order_target):
				g.attack(order_target.body())
				if far < 260.0 and g.state != "no clear shot":
					tank.driver.stop()
					_drive_goal = Vector3.INF
					return
			var to: Vector3 = order_target.global_position if order_target.seen else order_target.last_seen_at
			if far < (10.0 if order_target.soft else 25.0):
				tank.driver.stop()
				if not order_target.seen:
					hold()
			elif _drive_goal.distance_to(to) > 12.0 or tank.driver.path.is_empty():
				_drive_goal = to
				tank.driver.go_to(to)
			if order_target.seen and can_hurt(order_target):
				return
	if g.state == "no clear shot" and g.target:
		_no_shot += 0.3
		if _no_shot > 3.0:
			_blocked[g.target] = battle.time + 6.0
			g.cease()
	else:
		_no_shot = 0.0
	var best: Unit = null
	var least: float = INF
	for e: Unit in battle.units:
		if e.side == side or not e.seen or e.out() or float(_blocked.get(e.body(), 0.0)) > battle.time or not can_hurt(e):
			continue
		var score: float = global_position.distance_to(e.global_position)
		if score > 420.0:
			continue
		if e is FieldGun:
			score -= 160.0
		elif e is TankUnit:
			score -= 90.0 if (e as TankUnit).can_fight() else -80.0
		if g.target == e.body():
			score -= 50.0
		if score < least:
			least = score
			best = e
	if best:
		g.attack(best.body())
		if order == "hold" and best is TankUnit and tank.driver.path.is_empty():
			var way: Vector3 = best.global_position - global_position
			way.y = 0.0
			if way.angle_to(-tank.global_basis.z) > 0.6:
				tank.driver.face(way)
	elif g.target:
		g.cease()

## These tanks cannot hit much on the move: with a target in sight the driver stops for the shot.
func _short_halt(delta: float) -> void:
	var g: TankGunner = tank.gunner
	var wants: bool = not tank.driver.path.is_empty() and g.target != null and g.state in ["aiming", "loading"] and tank.weapon.reload_left < 1.5 and not tank.weapon.gun.automatic
	if tank.driver.halt:
		_halted += delta
		if not wants or _halted > 7.0:
			tank.driver.halt = false
			_rolling = 0.0
	else:
		_rolling += delta
		if wants and _rolling > 2.5:
			tank.driver.halt = true
			_halted = 0.0
