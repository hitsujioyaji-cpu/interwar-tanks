class_name Squad
extends Unit
## Infantry as one unit. Every man has his own place, but orders and nerves belong to the squad.
## All chances below are estimates, to be tuned after playing.

const WALK: float = 1.7 ## m/s, advancing in the open
const RIFLE_RANGE: float = 260.0
const GRENADE_RANGE: float = 16.0
const CALM: float = 0.09 ## how fast the fright wears off, share a second
const CALM_SHELLED: float = 0.035 ## the same, in the seconds after an explosive shell close by
const SHELLED_S: float = 8.0
const HOLD_OUT: float = 6.0 ## seconds a squad stays pinned down before it breaks, with half its men gone or a tank on top of it
const TANK_CLOSE: float = 25.0
const TANK_FEAR: float = 0.1 ## a second, while an enemy tank is that close
const FRIEND_CLOSE: float = 60.0 ## with a tank of their own this close that can still fight, they stand
const RUN: float = 3.4

class Man:
	extends RefCounted
	var node: Node3D
	var legs: Array[Node3D] = []
	var offset: Vector3
	var at: Vector3
	var alive: bool = true
	var down: float = 0.0 ## 0 = upright, 1 = lying
	var next_shot: float = 0.0
	var gait: float = 0.0

var men: Array[Man] = []
var dug_in: bool = false
var fled: bool = false ## the rest have run away: the squad is lost
var fright: float = 0.0 ## 0 calm, above 0.8 nobody moves
var facing: float = 0.0
var target: Unit
var path: PackedVector3Array = []
var later: Array[Vector3] = []
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var _step: int = 0
var _shelled: float = 0.0
var _pinned: float = 0.0 ## seconds without a way out
var _ran: float = 0.0
var _think: float = 0.0
var _grenade: float = 3.0
var _speed: float = 0.0
var _start_count: int = 8
static var _looks: Dictionary = {}

func setup(count: int, at: Vector3, degrees: float, in_cover: bool) -> void:
	soft = true
	dug_in = in_cover
	facing = deg_to_rad(degrees)
	global_position = battle.ground.on_ground(at)
	_start_count = count
	add_to_group("squads")
	for i: int in count:
		var m: Man = Man.new()
		m.offset = _place_in_line(i, count)
		m.at = battle.ground.on_ground(global_position + m.offset.rotated(Vector3.UP, facing))
		m.next_shot = random.randf_range(0.5, 4.0)
		if DisplayServer.get_name() != "headless":
			_dress(m)
		men.append(m)
	if in_cover and DisplayServer.get_name() != "headless":
		_parapet()

## Sets the whole squad down somewhere else, before the battle begins.
func put_at(at: Vector3) -> void:
	global_position = at
	for m: Man in men:
		m.at = battle.ground.on_ground(at + m.offset.rotated(Vector3.UP, facing))
		if m.node:
			m.node.position = m.at

## Gone before the battle begins, without a word.
func leave_battle() -> void:
	fled = true
	_ran = 100.0
	set_meta("counted", true)

func _place_in_line(i: int, count: int) -> Vector3:
	return Vector3((i - (count - 1) * 0.5) * 2.6, 0, (i % 2) * 2.2 - 1.1)

func alive() -> int:
	var n: int = 0
	for m: Man in men:
		n += int(m.alive)
	return n

func out() -> bool: return fled or alive() == 0
func eye() -> Vector3: return global_position + Vector3.UP * 1.2
func look_spots() -> Array[Vector3]: return [global_position + Vector3.UP * 0.9]
func speed_now() -> float: return _speed
func strength() -> float: return alive() / float(_start_count)

func status() -> String:
	if out():
		return "ran away" if fled else "lost"
	var what: String = "pinned down" if fright > 0.8 else "moving" if order == "move" else "attacking" if order == "attack" else "dug in" if dug_in else "firing" if target else "holding"
	return "%d men, %s" % [alive(), what]

# what gunners need to know
func is_out() -> bool: return out()
func aim_spots() -> Array[Vector3]:
	var best: Man = null
	for m: Man in men:
		if m.alive and (best == null or m.at.distance_squared_to(global_position) < best.at.distance_squared_to(global_position)):
			best = m
	return [(best.at if best else global_position) + Vector3.UP * 0.35]
func move_velocity() -> Vector3: return Vector3.ZERO

func go(place: Vector3, after: bool = false) -> void:
	if out():
		return
	if after and not path.is_empty():
		later.append(place)
		return
	later.clear()
	order = "move"
	order_target = null
	goal = place
	_plan(place)

func attack(enemy: Unit) -> void:
	if out():
		return
	order = "attack"
	order_target = enemy
	later.clear()
	_plan(enemy.global_position)

func hold() -> void:
	order = "hold"
	order_target = null
	path = []
	later.clear()

func face(way: Vector3) -> void:
	hold()
	facing = atan2(-way.x, -way.z)

func back_away() -> void:
	go(battle.ground.on_ground(global_position + Vector3(0, 0, 30).rotated(Vector3.UP, facing)))

func _plan(place: Vector3) -> void:
	path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, place, true)
	_step = 0

func _physics_process(delta: float) -> void:
	if out():
		target = null
		for m: Man in men:
			if m.alive:
				_run_away(m, delta)
			else:
				_move_man(m, delta)
		return
	_shelled -= delta
	var stands: bool = not dug_in or not _breaks() or _friend_close() # only a trench is given up; men in the open wait for your order
	var tank_close: bool = not stands and _tank_close()
	fright = clampf(fright + delta * (TANK_FEAR if tank_close else -CALM_SHELLED if _shelled > 0.0 else -CALM), 0.0, 1.0)
	_nerves(delta, tank_close, stands)
	_think -= delta
	if _think <= 0.0:
		_think = 0.4
		_decide()
	_walk(delta)
	_shoot()
	_grenade -= delta
	if _grenade <= 0.0:
		_grenade = 1.0
		_at_tanks()
	for m: Man in men:
		_move_man(m, delta)

## Pinned down with half the men gone, or with an enemy tank on top of them, they do not hold out for long.
func _nerves(delta: float, tank_close: bool, stands: bool) -> void:
	if stands or fright <= 0.8 or not (alive() * 2 <= _start_count or tank_close):
		_pinned = maxf(_pinned - delta, 0.0)
		return
	_pinned += delta
	if _pinned > HOLD_OUT:
		fled = true
		path = []
		order = "hold"
		tell("the rest run away", true)

func _breaks() -> bool: return true

func _friend_close() -> bool:
	for e: Unit in battle.units:
		if e.side == side and e is TankUnit and (e as TankUnit).can_fight() and global_position.distance_to(e.global_position) < FRIEND_CLOSE:
			return true
	return false

func _tank_close() -> bool:
	for e: Unit in battle.units:
		if e.side != side and e is TankUnit and not e.out() and global_position.distance_to(e.global_position) < TANK_CLOSE:
			return true
	return false

## Back to their own side, and out of the battle.
func _run_away(m: Man, delta: float) -> void:
	_ran += delta / men.size()
	if m.node == null:
		return
	if _ran > 14.0:
		m.node.visible = false
		return
	var way: Vector3 = Vector3(sin(m.offset.x * 1.7) * 0.35, 0, -1.0 if side == 1 else 1.0).normalized()
	m.at = battle.ground.on_ground(m.at + way * RUN * delta)
	m.gait += delta * RUN * 3.2
	m.down = move_toward(m.down, 0.0, delta * 1.8)
	m.node.transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)) * Basis(Vector3.RIGHT, -m.down * PI * 0.47 - 0.15), m.at)
	m.legs[0].rotation.x = sin(m.gait) * 0.8
	m.legs[1].rotation.x = -sin(m.gait) * 0.8

func _decide() -> void:
	if order == "attack":
		if order_target == null or order_target.out():
			hold()
		else:
			var far: float = global_position.distance_to(order_target.global_position)
			var near_enough: float = 9.0 if order_target is TankUnit else 28.0 if order_target.dug_in else 60.0
			if far < near_enough and battle.sees(self, order_target):
				path = []
			elif path.is_empty() or path[-1].distance_to(order_target.global_position) > 15.0:
				_plan(order_target.global_position)
	target = null
	var least: float = RIFLE_RANGE
	for e: Unit in battle.units:
		if e.side == side or not e.seen or not e.soft or e.out():
			continue
		var far: float = global_position.distance_to(e.global_position)
		if far < least and battle.sees(self, e):
			least = far
			target = e

func _walk(delta: float) -> void:
	_speed = 0.0
	if path.is_empty() or fright > 0.8:
		return
	dug_in = false
	while _step < path.size() - 1 and _flat(path[_step] - global_position).length() < 1.0:
		_step += 1
	var to: Vector3 = _flat(path[_step] - global_position)
	if _step == path.size() - 1 and to.length() < 0.8:
		path = []
		if not later.is_empty():
			_plan(later.pop_front())
		elif order == "move":
			order = "hold"
		return
	_speed = WALK * (1.0 - fright * 0.7) * (1.35 if fright < 0.05 and target == null else 1.0)
	facing = lerp_angle(facing, atan2(-to.x, -to.z), minf(delta * 2.0, 1.0))
	global_position = battle.ground.on_ground(global_position + to.normalized() * minf(_speed * delta, to.length()))

func _move_man(m: Man, delta: float) -> void:
	if not m.alive:
		if m.node and m.down < 1.0:
			m.down = minf(m.down + delta * 2.5, 1.0)
			m.node.transform = Transform3D(Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, m.down * PI * 0.5), m.at + Vector3.UP * 0.12 * m.down)
		return
	var offset: Vector3 = m.offset
	if absf(global_position.x - BattleGround.BRIDGE_X) < 12.0 and absf(global_position.z - BattleGround.river_z(BattleGround.BRIDGE_X)) < 22.0:
		offset = Vector3(offset.x * 0.12, 0, offset.x * 1.1) # in file over the bridge
	var to: Vector3 = _flat(global_position + offset.rotated(Vector3.UP, facing) - m.at)
	var moving: bool = to.length() > 0.25 and fright < 0.8
	if moving:
		m.at = battle.ground.on_ground(m.at + to.normalized() * minf(to.length(), (_speed + 0.9) * delta))
		m.gait += delta * (_speed + 0.9) * 3.2
	var wanted: float = 0.0 if moving and fright < 0.5 else 1.0 if fright > 0.35 or target or dug_in else 0.4
	m.down = move_toward(m.down, wanted, delta * 1.8)
	if m.node == null:
		return
	var way: float = facing
	if target and not moving:
		way = atan2(-(target.global_position.x - m.at.x), -(target.global_position.z - m.at.z))
	elif moving:
		way = atan2(-to.x, -to.z)
	m.node.transform = Transform3D(Basis(Vector3.UP, lerp_angle(m.node.rotation.y if m.down < 0.9 else way, way, minf(delta * 6.0, 1.0))) * Basis(Vector3.RIGHT, -m.down * PI * 0.47), m.at + Vector3.UP * 0.1 * m.down)
	var swing: float = sin(m.gait) * 0.6 if moving else 0.0
	m.legs[0].rotation.x = swing
	m.legs[1].rotation.x = -swing

func _shoot() -> void:
	if target == null or fright > 0.9:
		return
	var far: float = global_position.distance_to(target.global_position)
	for i: int in men.size():
		var m: Man = men[i]
		if not m.alive or battle.time < m.next_shot:
			continue
		var light_gun: bool = i == 0
		m.next_shot = battle.time + (random.randf_range(1.6, 2.6) if light_gun else random.randf_range(3.5, 6.0)) * (1.0 + fright * 2.0) * (1.8 if _speed > 0.1 else 1.0)
		fired_at = battle.time
		battle.shells.effects.rifle(m.at + Vector3.UP * (1.3 - m.down), target.global_position + Vector3.UP * 0.5)
		var chance: float = (0.16 if light_gun else 0.075) * clampf(1.25 - far / RIFLE_RANGE, 0.1, 1.0) * (0.35 if _speed > 0.1 else 1.0)
		(target as Squad).shot_at(chance, 0.05 if light_gun else 0.02)

## Rifle fire from another squad: `chance` is for a man standing in the open.
func shot_at(chance: float, scare: float) -> void:
	fright = minf(fright + scare * (0.5 if dug_in else 1.0), 1.0)
	var m: Man = men[random.randi() % men.size()]
	if m.alive and random.randf() < chance * (0.22 if dug_in else lerpf(1.0, 0.4, m.down)):
		_lose(m)

func _at_tanks() -> void:
	if fright > 0.7:
		return
	for e: Unit in battle.units:
		if e.side == side or e.soft or e.out() or global_position.distance_to(e.global_position) > GRENADE_RANGE:
			continue
		_grenade = 5.0
		fired_at = battle.time
		var tank: TankBody = (e as TankUnit).tank
		var at: Vector3 = tank.global_position + Vector3(random.randf_range(-1.2, 1.2), 0.5, random.randf_range(-1.8, 1.8))
		battle.shells.effects.dirt(at, Vector3.UP)
		battle.shells.effects.sparks(at, Vector3.UP)
		if random.randf() < 0.25:
			tank.damage.close_attack()
		else:
			e.tell("infantry attack with grenades", true)
		return

# --- shells and bullets

## Nearest man this piece of flight touches. Bullets passing close frighten the squad. Gives {} or {far, man}.
func crossed_by(from: Vector3, to: Vector3, scare: float) -> Dictionary:
	if out() or Geometry3D.get_closest_point_to_segment(global_position, from, to).distance_to(global_position) > 16.0:
		return {}
	var best: Dictionary = {}
	var close: bool = false
	for m: Man in men:
		if not m.alive:
			continue
		var chest: Vector3 = m.at + Vector3.UP * lerpf(0.95, 0.25, m.down)
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(chest, from, to)
		var off: Vector3 = near - chest
		close = close or off.length() < 2.5
		var tall: float = lerpf(0.75, 0.22, m.down) * (0.45 if dug_in else 1.0)
		if Vector2(off.x, off.z).length() < 0.32 and absf(off.y) < tall:
			var far: float = from.distance_to(near)
			if best.is_empty() or far < float(best["far"]):
				best = {"far": far, "man": m, "at": near}
	if close:
		fright = minf(fright + scare * (0.5 if dug_in else 1.0), 1.0)
	return best

func hit(m: Man) -> void:
	_lose(m)

func blast(at: Vector3, reach: float) -> void:
	if global_position.distance_to(at) > reach * 4.0 + 12.0:
		return
	for m: Man in men:
		var d: float = m.at.distance_to(at)
		if m.alive and d < reach and random.randf() < (1.0 - d / reach) * (0.5 if dug_in else lerpf(1.0, 0.6, m.down)):
			_lose(m)
	var off: float = global_position.distance_to(at)
	if off < reach * 3.0 + 6.0:
		var close: bool = off < reach + 8.0 # among them: the squad is about 18 m wide
		fright = minf(fright + (0.36 if close else 0.22), 1.0)
		if close:
			_shelled = SHELLED_S

func _lose(m: Man) -> void:
	m.alive = false
	fright = minf(fright + 0.12, 1.0)
	var left: int = alive()
	if left == 0:
		order = "hold"
		tell("lost", true)
	elif left == _start_count - 1:
		tell("under fire", true)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

# --- looks

func _dress(m: Man) -> void:
	if not _looks.has(side):
		_looks[side] = _make_man(Color("#6b5f45") if side == 0 else Color("#6f7461"), Color("#4e4a37") if side == 0 else Color("#4c5149"))
	m.node = Node3D.new()
	add_child(m.node)
	m.node.top_level = true
	m.node.rotation_order = EULER_ORDER_YXZ
	var trunk: MeshInstance3D = MeshInstance3D.new()
	trunk.mesh = _looks[side][0]
	m.node.add_child(trunk)
	for s: float in [-1.0, 1.0]:
		var leg: MeshInstance3D = MeshInstance3D.new()
		leg.mesh = _looks[side][1]
		leg.position = Vector3(s * 0.11, 0.86, 0)
		m.node.add_child(leg)
		m.legs.append(leg)
	m.node.position = m.at

func _make_man(coat: Color, trousers: Color) -> Array[ArrayMesh]:
	var body_mesh: ArrayMesh = ArrayMesh.new()
	var chest: CapsuleMesh = CapsuleMesh.new()
	chest.radius = 0.19
	chest.height = 0.72
	var arm: CapsuleMesh = CapsuleMesh.new()
	arm.radius = 0.06
	arm.height = 0.55
	var head: SphereMesh = SphereMesh.new()
	head.radius = 0.11
	head.height = 0.25
	var helmet: SphereMesh = SphereMesh.new()
	helmet.radius = 0.155
	helmet.height = 0.2
	helmet.is_hemisphere = true
	var rifle: BoxMesh = BoxMesh.new()
	rifle.size = Vector3(0.05, 0.07, 1.15)
	var pack: BoxMesh = BoxMesh.new()
	pack.size = Vector3(0.28, 0.3, 0.14)
	_surface(body_mesh, coat, [[chest, Transform3D(Basis.from_scale(Vector3(1, 1, 0.8)), Vector3(0, 1.15, 0))], [arm, Transform3D(Basis(Vector3.RIGHT, 0.9), Vector3(-0.2, 1.2, -0.18))], [arm, Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.21, 1.17, -0.12))]])
	_surface(body_mesh, Color("#b98d6c"), [[head, Transform3D(Basis.IDENTITY, Vector3(0, 1.62, 0))]])
	_surface(body_mesh, coat.darkened(0.3), [[helmet, Transform3D(Basis.IDENTITY, Vector3(0, 1.65, 0))], [pack, Transform3D(Basis.IDENTITY, Vector3(0, 1.22, 0.2))]])
	_surface(body_mesh, Color("#4a3524"), [[rifle, Transform3D(Basis(Vector3.UP, 0.12), Vector3(0.06, 1.1, -0.38))]])
	var leg_mesh: ArrayMesh = ArrayMesh.new()
	var leg: CapsuleMesh = CapsuleMesh.new()
	leg.radius = 0.085
	leg.height = 0.86
	_surface(leg_mesh, trousers, [[leg, Transform3D(Basis.IDENTITY, Vector3(0, -0.43, 0))]])
	return [body_mesh, leg_mesh]

func _surface(mesh: ArrayMesh, colour: Color, parts: Array) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		st.append_from(p[0], 0, p[1])
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, BattleGround.plain(colour))

func _parapet() -> void:
	var bag: BoxMesh = BoxMesh.new()
	bag.size = Vector3(1.3, 0.42, 0.55)
	var look: StandardMaterial3D = BattleGround.plain(Color("#9c8a63"))
	for m: Man in men:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = bag
		node.material_override = look
		add_child(node)
		node.top_level = true
		var at: Vector3 = battle.ground.on_ground(global_position + (m.offset + Vector3(0, 0, -1.25)).rotated(Vector3.UP, facing))
		node.global_transform = Transform3D(Basis(Vector3.UP, facing + randf_range(-0.12, 0.12)), at + Vector3.UP * 0.12)
