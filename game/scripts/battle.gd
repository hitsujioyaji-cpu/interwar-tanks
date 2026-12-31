class_name Battle
extends Node3D
## Step 4: the prototype battle. Take the ridge beyond the river and hold it.
## Command line, after "--": test <name>, shots, bench. `seed <n>` repeats a battle.

signal ended(won: bool, why: String)
signal alert(text: String, at: Vector3, urgent: bool)

const TIME_LIMIT: float = 1500.0
const HOLD_TIME: float = 60.0
const YOURS: Array = [ # kind, sign, name, x, z, facing, design
	["t26", "1", "T-26", -46.0, 214.0, 0.0, 0], ["ft17", "2", "FT-17 no. 2", -64.0, 206.0, 0.0, 2], ["ft17", "3", "FT-17 no. 3", -47.0, 200.0, 0.0, 5], ["ft17", "4", "FT-17 no. 4", -30.0, 206.0, 0.0, 7],
	["squad", "5", "Squad 5", -80.0, 194.0, 0.0, 0], ["squad", "6", "Squad 6", -14.0, 194.0, 0.0, 0]]
const THEIRS: Array = [
	["squad", "", "infantry", -46.0, -36.0, 180.0, 0], ["squad", "", "infantry", 46.0, -108.0, 180.0, 0], ["gun", "", "anti-tank gun", 6.0, -106.0, 180.0, 0],
	["panzer1", "", "Panzer I", -22.0, -186.0, 180.0, 9], ["panzer1", "", "Panzer I", 4.0, -192.0, 180.0, 9], ["panzer1", "", "Panzer I", 30.0, -186.0, 180.0, 9],
	["gun", "", "anti-tank gun", 62.0, -66.0, 118.0, 0]] # looks at the bridge from the side
const NEAR: Array[Vector2] = [Vector2(-154, -14), Vector2(-168, -6), Vector2(-144, -4), Vector2(-180, -14), Vector2(-164, -24), Vector2(-142, -20)] ## the quick start: over the river, just out of reach of the anti-tank guns
var ground: BattleGround
var near_start: bool = false
var shells: Shells
var units: Array[Unit] = []
var computer: Computer
var view: BattleView
var world: Node3D ## everything that stops when the game is paused
var time: float = 0.0
var held: float = 0.0 ## seconds you have held the ridge
var over: bool = false
var testing: bool = false
var losses: PackedStringArray = []
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var _pairs: Dictionary = {}
var _spot_in: float = 0.0
var _judge_in: float = 1.0
var _river: Dictionary = {}
var _tests: BattleTests

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	random.randomize()
	if "seed" in args:
		random.seed = int(args[args.find("seed") + 1])
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	_light()
	var begin: int = Time.get_ticks_msec()
	ground = BattleGround.new()
	world.add_child(ground)
	print("map ready after %.1f s" % ((Time.get_ticks_msec() - begin) / 1000.0))
	shells = Shells.new()
	world.add_child(shells)
	_place(YOURS, 0)
	_place(THEIRS, 1)
	computer = Computer.new()
	computer.battle = self
	world.add_child(computer)
	testing = "test" in args or "shots" in args or "bench" in args or "camera" in args or "distance" in args
	if not "test" in args or args[args.find("test") + 1] in ["pad", "inside", "sight", "orders", "results", "camera", "guns", "select", "breaks", "quick"]:
		view = BattleView.new()
		view.battle = self
		add_child(view)
	if testing:
		_tests = BattleTests.new()
		_tests.run(self, args)
	elif view:
		view.show_briefing()
	if "near" in args and not "guns" in args:
		start_near()

func _place(list: Array, side: int) -> void:
	for l: Array in list:
		var u: Unit = TankUnit.new()
		if l[0] == "squad":
			u = Squad.new()
		elif l[0] == "gun":
			u = FieldGun.new()
		u.battle = self
		u.side = side
		u.sign_text = l[1]
		u.title = l[2]
		world.add_child(u)
		var at: Vector3 = ground.on_ground(Vector3(l[3], 0, l[4]))
		if u is TankUnit:
			var t: TankUnit = u
			t.setup(l[0], at + Vector3.UP * 0.25, l[5], l[6])
			for r: RandomNumberGenerator in [t.tank.gunner.random, t.tank.weapon.random, t.tank.damage.random]:
				r.seed = random.randi()
		else:
			(u as Squad).random.seed = random.randi()
			(u as Squad).setup(4 if u is FieldGun else 8, at, l[5], side == 1)
			u.visible = side == 0
		u.news.connect(_on_news)
		units.append(u)

## For trying things out: your units begin over the river, and the enemy squad at the bridge is already gone.
func start_near() -> void:
	near_start = true
	for i: int in NEAR.size():
		var at: Vector3 = ground.on_ground(Vector3(NEAR[i].x, 0, NEAR[i].y))
		var u: Unit = units[i]
		if u is TankUnit:
			var tank: TankBody = (u as TankUnit).tank
			var way: Vector3 = BattleGround.RIDGE - at
			tank.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), at + Vector3.UP * 0.25)
			tank.linear_velocity = Vector3.ZERO
			tank.angular_velocity = Vector3.ZERO
			tank.reset_physics_interpolation()
			u.global_position = at
		else:
			(u as Squad).put_at(at)
	(units[6] as Squad).leave_battle()
	if view:
		view.focus = Vector3(-152, 0, -22)

func _on_news(u: Unit, text: String, urgent: bool) -> void:
	if u.side == 0:
		alert.emit("%s: %s" % [u.title, text], u.global_position, urgent)
	elif u.seen or u.out():
		alert.emit("Enemy %s: %s" % [u.title, text], u.global_position, false)
	if u.out() and not u.has_meta("counted"):
		u.set_meta("counted", true)
		losses.append("%s %s (%d:%02d)" % ["you:" if u.side == 0 else "enemy:", u.title, int(time) / 60, int(time) % 60])

func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	time += delta
	_spot_in -= delta
	if _spot_in <= 0.0:
		_spot_in = 0.3
		_spot()
	_judge_in -= delta
	if _judge_in <= 0.0:
		_judge_in = 0.5
		_judge()

# --- seeing

## From how far this enemy is noticed by this viewer, in metres. Estimates.
func notice_range(viewer: Unit, e: Unit) -> float:
	var fired: bool = time - e.fired_at < 4.0
	var far: float = 330.0
	if e is FieldGun:
		far = 260.0 if fired else 70.0
	elif e is Squad:
		far = 280.0 if fired else 110.0 if (e as Squad).dug_in else 190.0
	elif fired:
		far = 480.0
	if e.speed_now() > 0.5:
		far *= 1.3
	if viewer is TankUnit: # little can be seen through slits
		far *= 0.75
	if BattleGround.in_grove(e.global_position):
		far *= 0.5
	return far

func sees(a: Unit, b: Unit) -> bool:
	return _pairs.has(Vector2i(units.find(a), units.find(b)))

func _spot() -> void:
	_pairs.clear()
	var tanks: Array[RID] = []
	for u: Unit in units:
		if u is TankUnit:
			tanks.append((u as TankUnit).tank.get_rid())
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for a: int in units.size():
		var viewer: Unit = units[a]
		if viewer.out():
			continue
		for b: int in units.size():
			var e: Unit = units[b]
			if e.side == viewer.side or e.out():
				continue
			var far: float = viewer.global_position.distance_to(e.global_position)
			if far > notice_range(viewer, e):
				continue
			if far > 45.0 and BattleGround.trees_between(viewer.global_position, e.global_position) > 28.0:
				continue
			for spot: Vector3 in e.look_spots():
				var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(viewer.eye(), spot)
				ray.exclude = tanks
				if space.intersect_ray(ray).is_empty():
					_pairs[Vector2i(a, b)] = true
					e.last_seen = time
					e.last_seen_at = e.global_position
					break
	for u: Unit in units:
		var before: bool = u.seen
		u.seen = time - u.last_seen < 6.0
		if u.side == 1 and u.seen and not before and not u.has_meta("met"):
			u.set_meta("met", true)
			alert.emit("Contact: %s" % u.title, u.global_position, true)

# --- winning and losing

func on_ridge(u: Unit) -> bool:
	return Vector2(u.global_position.x - BattleGround.RIDGE.x, u.global_position.z - BattleGround.RIDGE.z).length() < BattleGround.RIDGE_RADIUS

func can_fight(u: Unit) -> bool:
	return (u as TankUnit).can_fight() if u is TankUnit else not u.out()

func _judge() -> void:
	for u: Unit in units: # tanks in deep water
		if u is TankUnit and not u.out():
			var deep: bool = BattleGround.WATER - u.global_position.y > 0.95
			_river[u] = float(_river.get(u, 0.0)) + 0.5 if deep else 0.0
			if float(_river[u]) > 2.0:
				(u as TankUnit).tank.damage.drown()
	if over:
		return
	var mine: int = 0
	var here: int = 0
	var foes: int = 0
	var foes_here: int = 0
	for u: Unit in units:
		if not can_fight(u):
			continue
		if u.side == 0:
			mine += 1
			here += int(on_ridge(u))
		else:
			foes += 1
			foes_here += int(on_ridge(u))
	if here > 0 and foes_here == 0:
		held += 0.5
	elif held > 0.0:
		held = maxf(held - 1.0, 0.0)
	if foes == 0:
		_end(true, "No enemy is left to hold the ridge.")
	elif held >= HOLD_TIME and computer.countered:
		_end(true, "The ridge is yours.")
	elif mine == 0:
		_end(false, "You have nothing left to attack with.")
	elif time > TIME_LIMIT:
		_end(false, "Too slow: the enemy has brought up reserves.")

func _end(won: bool, why: String) -> void:
	over = true
	ended.emit(won, why)

func _light() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f97bf")
	sky_mat.sky_horizon_color = Color("#dcdfdc")
	sky_mat.ground_horizon_color = Color("#cfc9b5")
	sky_mat.ground_bottom_color = Color("#8b8470")
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color("#cfd2cc")
	env.fog_density = 0.00035
	env.fog_sky_affect = 0.0
	var sky: WorldEnvironment = WorldEnvironment.new()
	sky.environment = env
	add_child(sky)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color("#ffeccf")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)
	sun.look_at_from_position(Vector3(-6, 6.5, 5), Vector3.ZERO)
