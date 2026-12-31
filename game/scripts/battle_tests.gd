class_name BattleTests
extends RefCounted
## Tests of the battle: --headless --fixed-fps 60 res://scenes/battle.tscn -- test <name> [seed <n>]

var b: Battle

func run(battle: Battle, args: PackedStringArray) -> void:
	b = battle
	await _wait(0.5)
	if "test" in args:
		await call("_" + args[args.find("test") + 1])
	elif "distance" in args:
		await _distance_shot()
	elif "camera" in args:
		await _camera_shots()
	elif "shots" in args:
		await _shots()
	elif "bench" in args:
		await _bench()
	b.get_tree().quit()

func _wait(seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		await b.get_tree().physics_frame

func _say(ok: bool, text: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", text])

func _u(i: int) -> Unit:
	return b.units[i]

func _map() -> void:
	var map: RID = b.get_world_3d().navigation_map
	for job: Array in [["start to the ridge", Vector3(-46, 0, 160), BattleGround.RIDGE, 500.0], ["start to the ford's far side", Vector3(-46, 0, 160), Vector3(120, 0, -20), 420.0], ["behind the ridge to its top", Vector3(4, 0, -192), BattleGround.RIDGE, 120.0]]:
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, b.ground.on_ground(job[1]), b.ground.on_ground(job[2]), true)
		var long: float = 0.0
		for i: int in range(1, path.size()):
			long += path[i].distance_to(path[i - 1])
		_say(path.size() > 1 and path[-1].distance_to(b.ground.on_ground(job[2])) < 3.0 and long < float(job[3]), "%s: %.0f m, ends %.1f m from it" % [job[0], long, path[-1].distance_to(b.ground.on_ground(job[2])) if path else -1.0])
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	var worst: float = 0.0
	for i: int in 300:
		var p: Vector3 = Vector3(randf_range(-240, 240), 60, randf_range(-240, 240))
		ray.from = p
		ray.to = p + Vector3.DOWN * 100.0
		var hit: Dictionary = b.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit and (hit["collider"] as Node).name == "Terrain":
			worst = maxf(worst, absf((hit["position"] as Vector3).y - b.ground.height(p.x, p.z)))
	_say(worst < 0.25, "ground heights agree with the physics within %.2f m" % worst)

func _stand() -> void: # nobody moves: are the units sound, does nothing fall over or sink?
	await _wait(6.0)
	for u: Unit in b.units:
		var up: float = 1.0
		if u is TankUnit:
			up = (u as TankUnit).tank.global_basis.y.y
		var off: float = absf(u.global_position.y - b.ground.height(u.global_position.x, u.global_position.z))
		_say(up > 0.93 and off < 0.35 and not u.out(), "%s stands, %.2f m off the ground height, %s" % [u.title, off, u.status()])
	_say(_u(6).seen == false and _u(8).seen == false, "enemy infantry and gun are not seen from the start")

func _drive() -> void: # over the bridge and through the ford
	for i: int in range(6, b.units.size()):
		b.units[i].queue_free()
	b.units.resize(6)
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	b.over = true
	_u(0).go(b.ground.on_ground(Vector3(120, 0, -15)))
	_u(1).go(b.ground.on_ground(Vector3(-64, 0, -25)))
	_u(2).go(b.ground.on_ground(Vector3(-52, 0, -20)))
	_u(4).go(b.ground.on_ground(Vector3(-75, 0, -20)))
	_u(5).go(b.ground.on_ground(Vector3(110, 0, -15)))
	var went: Dictionary = {}
	while b.time < 330.0:
		await _wait(1.0)
		for i: int in [0, 1, 2, 4, 5]:
			if not went.has(i) and _u(i).order == "hold":
				went[i] = b.time
	for i: int in [0, 1, 2, 4, 5]:
		_say(went.has(i) and _u(i).global_position.z < 0.0, "%s: across after %.0f s, at %s, %s" % [_u(i).title, float(went.get(i, -1.0)), _u(i).global_position.round(), _u(i).status()])
	# a tank driven into the deep river is lost to you
	var t: TankUnit = _u(3)
	t.tank.global_position = Vector3(0, 0.5, BattleGround.river_z(0.0))
	await _wait(5.0)
	_say(not t.tank.can_drive, "in deep water: %s" % t.status())

func _weapons() -> void: # each kind of weapon against each kind of target, on open ground
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	b.over = true
	var jobs: Array = [["T-26 against infantry", 0, 6, 120.0, 60.0, true], ["FT-17 against infantry", 1, 6, 120.0, 90.0, true], ["FT-17 against Panzer I", 1, 9, 120.0, 90.0, true], ["Panzer I against infantry", 9, 4, 120.0, 60.0, true],
		["Panzer I against FT-17", 9, 1, 60.0, 30.0, false], ["anti-tank gun against T-26", 8, 0, 200.0, 60.0, false], ["infantry against infantry", 4, 6, 100.0, 150.0, false]]
	var args: PackedStringArray = OS.get_cmdline_user_args() # the seed picks one of them
	for job: Array in [jobs[(int(args[args.find("seed") + 1]) - 1) % jobs.size()]]:
		await _duel(job[0], job[1], job[2], job[3], job[4], job[5])

func _duel(text: String, a: int, e: int, far: float, limit: float, must: bool) -> void:
	var made: Array[Unit] = []
	for l: Array in [[a, 0, 92.0], [e, 1, 92.0 - far]]:
		var from: Array = (Battle.YOURS + Battle.THEIRS)[l[0]].duplicate()
		from[3] = 0.0
		from[4] = l[2]
		from[5] = 0.0 if l[1] == 0 else 180.0
		b._place([from], l[1])
		made.append(b.units.pop_back())
		made[-1].news.connect(func(u: Unit, x: String, _urgent: bool) -> void: print("      %s: %s" % [u.title, x]))
	for u: Unit in made:
		if u is Squad:
			(u as Squad).dug_in = false
	var all: Array[Unit] = b.units
	b.units = made
	var begin: float = b.time
	while b.time - begin < limit and not made[0].out() and not made[1].out():
		for u: Unit in made:
			u.last_seen = b.time # here only the weapons are tested
			u.seen = true
			b._pairs[Vector2i(0, 1)] = true
			b._pairs[Vector2i(1, 0)] = true
		await b.get_tree().physics_frame
	print("%s  %s at %.0f m: after %.0f s  %s | %s" % ["note" if not must else "PASS" if made[1].strength() < 0.6 else "FAIL", text, far, b.time - begin, made[0].status() if not made[0].out() else "lost", made[1].status() if not made[1].out() else "lost"])
	b.units = all
	for u: Unit in made:
		u.remove_from_group("squads")
		if u is TankUnit:
			(u as TankUnit).tank.remove_from_group("tanks")
		u.queue_free()
	await _wait(0.2)

## Can every unit be picked, also by pointing at any man of a squad, and also later in the fight?
func _select() -> void:
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	for far: float in [30.0, 60.0, 95.0, 200.0]:
		v.distance = far
		for i: int in [4, 5]:
			var q: Squad = _u(i)
			var found: int = 0
			for m: Squad.Man in q.men:
				v.choose([])
				v.focus = m.at
				await _frames(1) # the view has not jumped there yet
				v.focus = m.at
				await _frames(2)
				await _tap(JOY_BUTTON_A)
				var ok: bool = v.chosen.size() == 1 and v.chosen[0] == q
				found += int(ok)
				if not ok:
					print("      man %d at %s: %s, pointer %s, hover %s" % [q.men.find(m), m.at, v.chosen[0].title if v.chosen else "nothing", v.focus, v.hover.title if v.hover else "nothing"])
			_say(found == q.men.size(), "%s, view from %.0f m: pointing at a man picks the squad for %d of %d men" % [q.title, far, found, q.men.size()])
	v.distance = 95.0
	_stage(1)
	for round_: int in 4:
		await _wait(15.0)
		var by_pointer: int = 0
		var by_turn: int = 0
		var all: Array[Unit] = v.mine()
		for u: Unit in all:
			v.choose([])
			v.focus = u.global_position
			await _frames(4)
			await _tap(JOY_BUTTON_A)
			by_pointer += int(v.chosen.size() == 1 and v.chosen[0] == u)
		v.choose([])
		for u: Unit in all:
			await _tap(JOY_BUTTON_RIGHT_SHOULDER)
			by_turn += int(v.chosen.size() == 1 and v.chosen[0] == u)
		_say(by_pointer == all.size() and by_turn == all.size(), "on the march, %.0f s: %d of %d by pointer, %d by RB" % [b.time, by_pointer, all.size(), by_turn])
	v.choose([_u(0)])
	v.enter()
	await _wait(1.0)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _wait(0.5)
	v.leave()
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(3)
	v.choose([_u(4)])
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	_say(v.chosen.size() == 1 and v.chosen[0] == _u(5), "after leaving a tank with RB held: RB picks squad 6")
	v.choose([])
	var place: Vector2 = v.hud._card(5, 6).get_center()
	_say(v.hud.card_at(place) == _u(5) and v.hud.card_at(Vector2(place.x, 10.0)) == null, "the card of squad 6 is found under the mouse")

## How long does a player need to finish dug-in infantry? He lays within 1.5 mrad and picks out one man after another.
func _infantry() -> void:
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	b.over = true
	var q: Squad = _u(6)
	var t: TankBody = (_u(0) as TankUnit).tank
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = b.random.seed
	for job: Array in [["T-26 shells", "k20_45mm", ""], ["T-26 shells and machine gun", "k20_45mm", "dt_mg"], ["FT-17 shells", "puteaux_sa18", ""]]:
		var only: PackedStringArray = OS.get_cmdline_user_args() # one of them, to run several at the same time
		if "45" in only and job[1] != "k20_45mm" or "37" in only and job[1] != "puteaux_sa18":
			continue
		for far: float in [60.0, 150.0]:
			var gun: GunSpecs = load("res://assets/guns/%s.tres" % job[1])
			var mg: GunSpecs = load("res://assets/guns/%s.tres" % job[2]) if job[2] else null
			for m: Squad.Man in q.men:
				m.alive = true
			q.fled = false
			q._pinned = 0.0
			q._shelled = 0.0
			q.fright = 0.0
			q.dug_in = true
			var from: Vector3 = Vector3.INF
			for i: int in 60:
				var p: Vector3 = b.ground.on_ground(q.global_position + Vector3(0, 0, -far).rotated(Vector3.UP, q.facing + (i / 2) * 0.05 * (1.0 if i % 2 else -1.0))) + Vector3.UP * 1.9
				if b.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, q.aim_spots()[0])).is_empty():
					from = p
					break
			if from == Vector3.INF:
				print("INFANTRY no firing place at %.0f m" % far)
				continue
			var begin: float = b.time
			var next_shell: float = 0.0
			var next_bullet: float = 0.0
			var half: float = -1.0
			var shells: int = 0
			while not q.out() and b.time - begin < 300.0:
				var now: float = b.time - begin
				var living: Array = q.men.filter(func(m: Squad.Man) -> bool: return m.alive)
				var aim: Vector3 = (living[int(now / 3.0) % living.size()] as Squad.Man).at + Vector3.UP * 0.3
				for g: GunSpecs in [gun, mg]:
					if g == null or now < (next_bullet if g.automatic else next_shell) or g.automatic and fmod(now, 2.3) > 1.3:
						continue
					var dir: Vector3 = (aim + Vector3.UP * g.drop(far) - from).normalized()
					var off: float = 0.0015 + g.spread_mrad * 0.001
					dir = (dir + dir.cross(Vector3.UP) * dice.randfn() * off + Vector3.UP * dice.randfn() * off).normalized()
					b.shells.fire(t, from, dir * g.velocity, g, not g.automatic)
					if g.automatic:
						next_bullet = now + g.reload_s
					else:
						next_shell = now + g.reload_s + 1.5
						shells += 1
				await b.get_tree().physics_frame
				if half < 0.0 and q.alive() <= 4:
					half = b.time - begin
			_say(q.out() and b.time - begin < (100.0 if mg else 160.0 if far < 100.0 else 260.0), "%s at %.0f m: half down after %.0f s, finished after %.0f s, %d shells, %s" % [job[0], far, half, b.time - begin, shells, q.status()])

## A plain commander who never enters a tank: tanks to the rise, infantry forward to look, then everybody on.
func _battle() -> void:
	var done: Array = [""]
	b.ended.connect(func(won: bool, why: String) -> void: done[0] = "%s: %s" % ["WON" if won else "LOST", why])
	var trace: bool = "trace" in OS.get_cmdline_user_args()
	var told: float = 0.0
	if trace:
		for u: Unit in b.units:
			u.news.connect(func(who: Unit, x: String, _urgent: bool) -> void: print("  %4d s  %s%s: %s" % [b.time, "" if who.side == 0 else "enemy ", who.title, x]))
	var rush: bool = "rush" in OS.get_cmdline_user_args()
	var stage: int = 4 if rush else 0 # rush: everybody straight for the ridge
	var since: float = 0.0
	var begin: int = Time.get_ticks_msec()
	while done[0] == "":
		await _wait(2.0)
		var late: float = b.time - since
		if trace and b.time > told:
			told = b.time + 30.0
			var row: PackedStringArray = []
			for u: Unit in b.units:
				if not u.out():
					row.append("%s(%d,%d %s%s)" % [u.sign_text if u.side == 0 else "E" + u.title.left(3), u.global_position.x, u.global_position.z, u.order, " seen" if u.seen else ""])
			print("%4d s stage %d %s | %s" % [b.time, stage, b.computer.plan, " ".join(row)])
		var go: bool = false
		match stage:
			0: go = true
			4 when rush: go = true
			1: go = late > 75.0 and _calm() or late > 150.0
			2: go = late > 60.0 and _calm() or late > 170.0
			3: go = late > 70.0 and _calm() or late > 180.0
			4: go = late > 90.0 and _calm() or late > 200.0
		if go and stage < 5:
			stage += 1
			since = b.time
			_stage(stage)
		elif stage == 5 and late > 25.0: # keep going for the ridge
			since = b.time
			_stage(5)
	var left: PackedStringArray = []
	for u: Unit in b.units:
		if not u.out():
			left.append("%s%s (%s)" % ["" if u.side == 0 else "enemy ", u.title, u.status()])
	print("RESULT %s  time %d:%02d  held %.0f s  counterattack: %s\n  lost: %s\n  left: %s\n  %.0f s of computer time" % [done[0], int(b.time) / 60, int(b.time) % 60, b.held, b.computer.plan, ", ".join(b.losses), ", ".join(left), (Time.get_ticks_msec() - begin) / 1000.0])

func _rush() -> void:
	await _battle()

func _calm() -> bool:
	for u: Unit in b.units:
		if u.side == 1 and u.seen and not u.out():
			return false
	return true

func _stage(n: int) -> void:
	var places: Array = [
		[Vector3(-46, 0, 112), Vector3(-80, 0, 108), Vector3(-30, 0, 106), Vector3(-12, 0, 110), Vector3(-70, 0, 96), Vector3(-25, 0, 94)],
		[null, null, null, null, Vector3(-70, 0, 50), Vector3(-48, 0, 52)],
		[Vector3(-46, 0, 60), Vector3(-74, 0, 66), null, null, Vector3(-68, 0, -16), Vector3(-50, 0, -12)],
		[Vector3(-56, 0, -30), Vector3(-72, 0, -28), Vector3(-44, 0, 58), Vector3(-30, 0, 62), Vector3(-40, 0, -62), Vector3(-15, 0, -58)],
		[Vector3(10, 0, -122), Vector3(-12, 0, -118), Vector3(28, 0, -116), Vector3(0, 0, -112), Vector3(15, 0, -128), Vector3(35, 0, -128)]][n - 1]
	for i: int in 6:
		var u: Unit = _u(i)
		if places[i] == null or u.out():
			continue
		var place: Vector3 = b.ground.on_ground(places[i])
		if u.global_position.distance_to(place) > 12.0 and u.order == "hold":
			u.go(place)

func _axis(which: JoyAxis, value: float) -> void:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.device = Pad.device()
	e.axis = which
	e.axis_value = value
	Input.parse_input_event(e)

func _press(which: JoyButton, down: bool) -> void:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.device = Pad.device()
	e.button_index = which
	e.pressed = down
	Input.parse_input_event(e)

func _tap(which: JoyButton) -> void:
	_press(which, true)
	await _frames(4)
	_press(which, false)
	await _frames(4)

func _frames(n: int) -> void:
	for i: int in n:
		await b.get_tree().process_frame

func _pad() -> void: # commanding with a simulated controller
	var v: BattleView = b.view
	v.show_briefing()
	await _frames(5)
	var stood: float = b.time
	await _tap(JOY_BUTTON_A)
	await _frames(20)
	_say(not v.briefing and b.time > stood, "A closes the briefing and the battle begins")
	v.focus = _u(1).global_position + Vector3(2, 0, 2)
	await _frames(30)
	_say(v.hover == _u(1), "the pointer finds the FT-17 near it")
	await _tap(JOY_BUTTON_A)
	_say(v.chosen.size() == 1 and v.chosen[0] == _u(1), "A selects it")
	var was: Vector3 = v.focus
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(30)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(3)
	_say(v.focus.z < was.z - 15.0, "left stick moves the view %.0f m north in half a second" % (was.z - v.focus.z))
	await _tap(JOY_BUTTON_A)
	_say(_u(1).order == "move" and not (_u(1) as TankUnit).tank.driver.path.is_empty(), "A on the ground: it drives there")
	v.focus.x += 20.0
	await _frames(4)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(3)
	await _tap(JOY_BUTTON_A)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(3)
	_say((_u(1) as TankUnit).tank.driver.orders.size() == 2 and v.chosen[0] == _u(1), "RB and A: a second place, for afterwards")
	await _tap(JOY_BUTTON_X)
	_say(_u(1).order == "hold" and (_u(1) as TankUnit).tank.driver.path.is_empty(), "X: holds")
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	_say(v.chosen[0] == _u(2), "RB: next unit")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	var all: int = v.chosen.size()
	await _tap(JOY_BUTTON_DPAD_LEFT)
	var tanks: int = v.chosen.size()
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_say(all == 6 and tanks == 4 and v.chosen.size() == 2, "D-pad: all %d, tanks %d, infantry %d" % [all, tanks, v.chosen.size()])
	await _tap(JOY_BUTTON_START)
	stood = b.time
	await _frames(20)
	v.focus = Vector3(-40, 0, 120)
	await _frames(5)
	await _tap(JOY_BUTTON_A)
	_say(b.time == stood and _u(4).order == "move", "Menu: paused, and orders are still taken")
	await _tap(JOY_BUTTON_START)
	await _tap(JOY_BUTTON_DPAD_UP)
	_say(v.fast and Engine.physics_ticks_per_second == 120, "D-pad up: twice as fast")
	_u(6).last_seen = b.time + 100.0
	_u(6).seen = true
	v.focus = _u(6).global_position
	await _frames(30)
	await _tap(JOY_BUTTON_A)
	_say(_u(4).order == "attack" and _u(4).order_target == _u(6), "A on an enemy: attack")
	await _tap(JOY_BUTTON_B)
	_say(v.chosen.is_empty(), "B: nothing selected")
	v.set_fast(false)

func _inside() -> void: # fighting from within
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _tap(JOY_BUTTON_Y)
	var t: TankBody = (_u(0) as TankUnit).tank
	_say(v.inside == _u(0), "Y: inside the T-26")
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _wait(4.0)
	_say(t.forward_speed() * 3.6 > 6.0, "left stick drives: %.0f km/h" % (t.forward_speed() * 3.6))
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _wait(0.5)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _wait(5.0)
	var g: Vector3 = t.weapon.direction()
	_say(absf(wrapf(atan2(-g.x, -g.z) - v.aim_yaw, -PI, PI)) < 0.03, "right stick looks, the turret follows")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_say(t.weapon.he and t.weapon.reload_left > 3.0, "D-pad: explosive shell, loading")
	await _wait(5.5)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _wait(1.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	_say(t.weapon.shots == 1 and t.weapon.mg_rounds < 2900, "RT: %d shell, RB: %d bursts" % [t.weapon.shots, 2900 - t.weapon.mg_rounds])
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(1.0)
	var opened: bool = v.sight.visible
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _wait(0.2)
	_say(opened and not v.sight.visible, "LT: gun sight while held")
	await _tap(JOY_BUTTON_X)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _wait(8.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_say(_u(2).order == "move" and _u(4).order == "move", "X: the others follow")
	await _tap(JOY_BUTTON_Y)
	await _wait(0.5)
	_say(v.inside == null and _u(2).order == "hold" and not _u(0).inside, "Y: back to the map, everybody holds")
	await _tap(JOY_BUTTON_Y)
	t.damage._knock_out("test")
	await _wait(0.5)
	_say(v.inside == null and _u(0).out(), "tank lost: back to the map")

func _sight() -> void: # does the gun sight behave: opening, stops of the gun, feel of the stick
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _tap(JOY_BUTTON_Y)
	var t: TankBody = (_u(0) as TankUnit).tank
	await _wait(2.0)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _wait(1.0)
	var flying: int = 0
	for i: int in 40:
		await b.get_tree().physics_frame
		for s: Dictionary in b.shells._air:
			flying = maxi(flying, int((s["gun"] as GunSpecs).automatic))
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	_say(t.specs.mg_rounds - t.weapon.mg_rounds > 3 and flying > 0, "RB from the slit: %d bursts, tracers in the air: %d" % [t.specs.mg_rounds - t.weapon.mg_rounds, flying])
	v.aim_yaw += deg_to_rad(40.0)
	await _wait(0.1)
	var spot: Vector3 = v._looked_at()
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(0.3)
	_say(not v.sight.visible and v.marks.swinging, "LT with the gun 40 degrees off: it swings first")
	var took: float = 0.3
	while not v.sight.visible and took < 10.0:
		await _wait(0.1)
		took += 0.1
	var off: float = rad_to_deg(t.weapon.direction().angle_to(spot - t.weapon.muzzle_position()))
	_say(v.sight.visible and off < 2.0, "the sight opens after %.1f s, %.1f degrees from what you looked at" % [took, off])
	var wide: float = v._sight_fov
	await _wait(1.2)
	_say(wide > 20.0 and v._sight_fov == BattleView.SIGHT_NARROW, "it narrows from %.0f to %.0f degrees" % [wide, v._sight_fov])
	var moved: PackedFloat32Array = []
	for push: float in [0.5, 1.0]:
		var from: float = v.aim_yaw
		_axis(JOY_AXIS_RIGHT_X, push)
		await _wait(0.5)
		_axis(JOY_AXIS_RIGHT_X, 0.0)
		moved.append(rad_to_deg(absf(wrapf(v.aim_yaw - from, -PI, PI))) * 2.0)
		await _wait(0.5)
	_say(moved[0] > 0.3 and moved[0] < 5.0 and moved[1] > moved[0] * 4.0, "stick half over: %.1f degrees a second, fully over: %.1f" % [moved[0], moved[1]])
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _wait(4.0)
	_say(v.sight.pushing == -1 and rad_to_deg(t.weapon.gun_angle) < t.specs.gun_lowest + 0.3, "pushed down: the gun is at %.1f degrees and the sight says so" % rad_to_deg(t.weapon.gun_angle))
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _wait(0.35)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_say(rad_to_deg(t.weapon.gun_angle) > t.specs.gun_lowest + 0.5, "and it comes up at once: %.1f degrees after 0.35 s" % rad_to_deg(t.weapon.gun_angle))
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _wait(0.2)
	_say(not v.sight.visible, "LT let go: the sight closes")
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(0.5)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _wait(0.5)
	var bursts: int = t.specs.mg_rounds - t.weapon.mg_rounds
	await _tap(JOY_BUTTON_Y)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _wait(0.2)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_say(bursts > 0 and v.inside == null and v.chosen[0] == _u(0), "RB fires the machine gun through the sight; letting go outside keeps the T-26 selected")

func _orders() -> void: # an order given on the map goes on after getting in
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	var u: TankUnit = _u(0)
	var t: TankBody = u.tank
	var goal: Vector3 = b.ground.on_ground(Vector3(-46, 0, 120))
	u.go(goal)
	await _wait(4.0)
	(_u(2) as TankUnit).tank.global_position.x += 25.0 # out of the way
	var before: float = t.global_position.distance_to(goal)
	await _tap(JOY_BUTTON_Y)
	await _wait(5.0)
	var after: float = t.global_position.distance_to(goal)
	_say(v.inside == u and not v.you_drive and u.order == "move" and after < before - 8.0, "inside, it drives on: %.0f m nearer after 5 s" % (before - after))
	_press(JOY_BUTTON_B, true)
	await _wait(2.5)
	var stood: float = absf(t.forward_speed())
	_press(JOY_BUTTON_B, false)
	await _wait(4.0)
	_say(stood < 0.3 and t.forward_speed() > 1.0 and not v.you_drive, "B held: it stands (%.1f m/s); let go: it drives on (%.1f m/s)" % [stood, t.forward_speed()])
	await _tap(JOY_BUTTON_Y)
	await _wait(2.0)
	_say(v.inside == null and u.order == "move" and t.forward_speed() > 1.0, "Y again: still on its way")
	await _tap(JOY_BUTTON_Y)
	await _wait(0.5)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _wait(0.5)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _wait(3.0)
	_say(v.you_drive and u.order == "hold" and absf(t.forward_speed()) < 0.5, "left stick: you have the controls, the order is over")
	await _tap(JOY_BUTTON_Y)
	u.go(b.ground.on_ground(t.global_position + Vector3(0, 0, -14)))
	await _tap(JOY_BUTTON_Y)
	var left: float = 25.0
	while not v.you_drive and left > 0.0:
		await _wait(0.5)
		left -= 0.5
	await _wait(1.5)
	_say(v.you_drive and u.order == "hold" and absf(t.forward_speed()) < 0.3, "arrived: it stands and waits for you")

func _results() -> void: # is every kind of shot reported, and reported rightly
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _tap(JOY_BUTTON_Y)
	var t: TankBody = (_u(0) as TankUnit).tank
	for u: Unit in b.units:
		if u is FieldGun:
			u.process_mode = Node.PROCESS_MODE_DISABLED # they do not shoot back
	var g: FieldGun = _u(8)
	var at: Vector3 = g.global_position + Vector3.UP * 0.6
	var place: Vector3 = at + g._way() * 40.0 + Vector3.UP * 1.0
	var gun: GunSpecs = t.weapon.gun
	var shoot: Callable = func(from: Vector3, to: Vector3, he: bool) -> void:
		v.hud._shot = ""
		v.hud._shot_kind = 0
		b.shells.fire(t, from, (to - from).normalized() * gun.velocity, gun, he)
		await _wait(1.5)
	await shoot.call(place, b.ground.on_ground(g.global_position + g._way().cross(Vector3.UP) * 16.0), false)
	_say(v.hud._shot.begins_with("Hit the ground") or v.hud._shot.contains("infantry"), "beside a gun nobody has seen: \"%s\"" % v.hud._shot)
	g.last_seen = b.time + 100.0
	await _wait(0.5)
	await shoot.call(place, b.ground.on_ground(g.global_position + g._way() * 12.0), false)
	_say(v.hud._shot.contains("short") and v.hud._shot.contains(g.title) and v.hud._shot_kind == 0, "short of a gun you know: \"%s\"" % v.hud._shot)
	await shoot.call(place, at + g._way().cross(Vector3.UP) * -3.0 + Vector3.UP * 0.8, false)
	_say(v.hud._shot.contains("too far"), "over it: \"%s\"" % v.hud._shot)
	var crew: int = g.alive()
	for i: int in 12:
		if g.alive() < crew:
			break
		await shoot.call(place, g.men[2].at, true)
	_say(g.gun_ok == false or v.hud._shot.contains("hit,") or v.hud._shot.contains("DOWN"), "explosive among the crew: \"%s\"" % v.hud._shot)
	var other: FieldGun = _u(12)
	other.last_seen = b.time + 100.0
	place = other.global_position + Vector3.UP * 1.2 + other._way() * 40.0
	await _wait(0.5)
	await shoot.call(place, other.global_position + Vector3.UP * 0.6, false)
	_say(other.out() and v.hud._shot.contains("DESTROYED") and v.hud._shot_kind == 2, "on the gun: \"%s\"" % v.hud._shot)
	var p: TankBody = (_u(9) as TankUnit).tank
	place = p.global_position + p.global_basis.x * 12.0 + Vector3.UP * 1.6
	await shoot.call(place, p.global_position + Vector3.UP * 0.95, false)
	_say(v.hud._shot.begins_with("Panzer I: ") and v.hud._shot_kind >= 1, "on a Panzer: \"%s\"" % v.hud._shot)

func _camera() -> void: # the hit window and the zoom
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _tap(JOY_BUTTON_Y)
	var t: TankBody = (_u(0) as TankUnit).tank
	for i: int in [8, 12]:
		_u(i).process_mode = Node.PROCESS_MODE_DISABLED
	var gun: GunSpecs = t.weapon.gun
	var shoot: Callable = func(from: Vector3, to: Vector3) -> void:
		b.shells.fire(t, from, (to - from).normalized() * gun.velocity, gun, false)
		for i: int in 60:
			await b.get_tree().process_frame
			if v.hits.zooming or v.hits.window_open:
				return
	var p: TankBody = (_u(9) as TankUnit).tank
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(1.5)
	await shoot.call(p.global_position + p.global_basis.x * 12.0 + Vector3.UP * 1.6, p.global_position + Vector3.UP * 0.95)
	_say(v.hits.window_open and not v.hits.zooming and Engine.time_scale == 1.0 and v.sight.visible, "a hit that does not finish the Panzer: the window, time runs on")
	await _frames(int(HitCamera.WINDOW_S * 60.0) + 5)
	_say(not v.hits.window_open, "the window closes")
	var g: FieldGun = _u(8)
	await shoot.call(g.global_position + Vector3.UP * 1.2 + g._way() * 40.0, g.global_position + Vector3.UP * 0.6)
	var apart: float = v.camera.global_position.distance_to(g.global_position)
	_say(v.hits.zooming and Engine.time_scale == HitCamera.SLOW and apart < 9.0, "a gun destroyed: zoom from %.1f m, a quarter speed" % apart)
	var aim: Vector3 = t.weapon.direction()
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(60)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_say(v.hits.zooming and rad_to_deg(aim.angle_to(t.weapon.direction())) < 0.5, "the gun stays where it was")
	await _frames(int(HitCamera.ZOOM_S * 60.0) - 55)
	_say(not v.hits.zooming and Engine.time_scale == 1.0 and v.sight.visible and v.camera.global_position.distance_to(t.global_position) < 3.0, "after %.1f s: back in the sight, normal speed" % HitCamera.ZOOM_S)
	g = _u(12)
	await shoot.call(g.global_position + Vector3.UP * 1.2 + g._way() * 40.0, g.global_position + Vector3.UP * 0.6)
	var began: bool = v.hits.zooming
	await _tap(JOY_BUTTON_Y)
	_say(began and not v.hits.zooming and v.inside == _u(0), "Y during the zoom only ends it")
	v.hits.open(g, g.global_position + Vector3.UP * 0.6, t.global_position, true)
	t.damage.report.emit("test")
	_say(not v.hits.zooming and Engine.time_scale == 1.0, "a hit on your own tank ends it")
	v.hits.mode = HitCamera.Mode.WINDOW
	v.hits.open(g, g.global_position + Vector3.UP * 0.6, t.global_position, true)
	var small: bool = v.hits.window_open and not v.hits.zooming
	v.hits.close_window()
	v.hits.mode = HitCamera.Mode.OFF
	v.hits.open(g, g.global_position + Vector3.UP * 0.6, t.global_position, true)
	_say(small and not v.hits.window_open and not v.hits.zooming, "the setting: window only, and off")
	v.hits.mode = HitCamera.Mode.ALL
	await _frames(3)
	_say(bool(_u(10).get_meta("camera_hidden", false)) == not _u(10).seen, "an enemy nobody has spotted is left out of the picture")
	# is there a good place for the camera wherever a tank may be hit?
	var found: int = 0
	var low: float = INF
	var u: TankUnit = _u(10)
	for i: int in 60:
		var at: Vector3 = b.ground.on_ground(Vector3(randf_range(-200, 200), 0, randf_range(-200, 200)))
		u.global_position = at
		var place: Vector3 = v.hits.free_place(u, at + Vector3.UP, at + Vector3(randf_range(-1, 1), 0.05, randf_range(-1, 1)) * 100.0, 7.5)
		if place != Vector3.INF:
			found += 1
			low = minf(low, place.y - b.ground.height(place.x, place.z))
	_say(found >= 57 and low > 0.4, "a free place for the camera at %d of 60 random spots, never lower than %.1f m above the ground" % [found, low])

func _camera_shots() -> void: # pictures of the window and the zoom, and what the window costs
	b.get_window().size = Vector2i(1600, 900)
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	v.choose([_u(0)])
	v.enter()
	var t: TankBody = (_u(0) as TankUnit).tank
	for i: int in [8, 12]:
		_u(i).process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(2.0)
	var gun: GunSpecs = t.weapon.gun
	var shoot: Callable = func(from: Vector3, to: Vector3) -> void:
		b.shells.fire(t, from, (to - from).normalized() * gun.velocity, gun, false)
		for i: int in 600:
			await b.get_tree().process_frame
			if v.hits.zooming or v.hits.window_open:
				return
	var watch: Callable = func(file: String, times: Array) -> void:
		for s: float in times:
			while v.hits._age < s and (v.hits.zooming or v.hits.window_open):
				await b.get_tree().process_frame
			await _save("camera_%s_%d" % [file, roundi(s * 100)])
	var p: TankBody = (_u(9) as TankUnit).tank
	await shoot.call(p.global_position + p.global_basis.x * 12.0 + Vector3.UP * 1.6, p.global_position + Vector3.UP * 0.95)
	await watch.call("window", [0.1, 1.2])
	await _wait(3.0)
	await shoot.call(_u(8).global_position + Vector3.UP * 1.2 + (_u(8) as FieldGun)._way() * 40.0, _u(8).global_position + Vector3.UP * 0.6)
	await watch.call("gun", [0.05, 0.5, 1.7])
	await _wait(3.0)
	p = (_u(10) as TankUnit).tank
	p.damage.holes = 5
	for i: int in 12:
		if p.damage.knocked_out:
			break
		v.hits.close_window()
		await shoot.call(p.global_position + p.global_basis.x * 12.0 + p.global_basis.z * -4.0 + Vector3.UP * 1.6, p.global_position + Vector3.UP * 1.0)
	await watch.call("panzer", [0.05, 0.5, 1.7])
	await _wait(3.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	b.get_window().size = Vector2i(1920, 1080)
	p = (_u(9) as TankUnit).tank
	for on: bool in [false, true, false, true]:
		await _wait(0.5)
		if on:
			v.hits.open(_u(9), p.global_position + Vector3.UP, t.global_position, false)
		var begin: int = Time.get_ticks_usec()
		var frames: int = 0
		while Time.get_ticks_usec() - begin < 2000000:
			await b.get_tree().process_frame
			frames += 1
		print("BENCH window %s: %.0f fps" % ["open" if on else "closed", frames / 2.0])
		v.hits.close_window()

func _distance_shot() -> void: # a picture of the sight on an anti-tank gun, then one shot with the red points on it
	b.get_window().size = Vector2i(1600, 900)
	var v: BattleView = b.view
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	var g: FieldGun = _u(8)
	for u: Unit in b.units:
		if u != _u(0):
			u.process_mode = Node.PROCESS_MODE_DISABLED
	var t: TankBody = (_u(0) as TankUnit).tank
	var middle: Vector3 = g.global_position + Vector3.UP * 0.6
	var far: float = 250.0
	for i: int in 60:
		var p: Vector3 = b.ground.on_ground(middle + g._way().rotated(Vector3.UP, (i / 2) * 0.04 * (1.0 if i % 2 else -1.0)) * far)
		if b.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, middle)).is_empty():
			var to: Vector3 = middle - p
			t.global_transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), p + Vector3.UP * 0.5)
			t.reset_physics_interpolation()
			break
	v.choose([_u(0)])
	v.enter()
	v.pad_on = true
	await _wait(3.0)
	g.last_seen = b.time + 100.0
	g.seen = true
	var way: Vector3 = middle - t.weapon.muzzle_position()
	v.aim_yaw = atan2(-way.x, -way.z)
	v.aim_pitch = asin(way.normalized().y)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(4.0)
	for he: bool in [false, true]:
		t.weapon.set_shell(he)
		for i: int in 240: # lay the red points on the gun, as a player would
			var from: Vector3 = t.weapon.muzzle_position()
			way = middle + Vector3.UP * t.weapon.gun.drop(v.sight.far) - from
			v.aim_yaw = atan2(-way.x, -way.z)
			v.aim_pitch = asin(way.normalized().y)
			await b.get_tree().physics_frame
		await _save("distance_%s" % ("he" if he else "ap"))
	print("sight says: %s %.0f m, really %.0f m" % [v.sight.target, v.sight.far, t.weapon.muzzle_position().distance_to(middle)])
	await _wait(3.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _wait(0.2)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _wait(1.5)
	print("the shot: %s" % v.hud._shot)

func _guns() -> void: # how many shots does it take to silence an anti-tank gun, for a player who aims a little off
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	var g: FieldGun = _u(8)
	for u: Unit in b.units:
		if u is FieldGun:
			u.process_mode = Node.PROCESS_MODE_DISABLED
	var t: TankBody = (_u(0) as TankUnit).tank
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 5
	var middle: Vector3 = g.global_position + Vector3.UP * 0.6
	var only: PackedStringArray = OS.get_cmdline_user_args()
	for name: String in ["k20_45mm", "puteaux_sa18"]:
		if "45" in only and name != "k20_45mm" or "37" in only and name == "k20_45mm":
			continue
		var gun: GunSpecs = load("res://assets/guns/%s.tres" % name)
		for far: float in [100.0, 200.0, 300.0]:
			if "near" in only and far > 250.0 or "far" in only and far < 250.0:
				continue
			var from: Vector3 = Vector3.INF
			for i: int in 40: # a firing place that can see it
				var p: Vector3 = b.ground.on_ground(middle + g._way().rotated(Vector3.UP, (i / 2) * 0.05 * (1.0 if i % 2 else -1.0)) * far) + Vector3.UP * 1.9
				if b.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, middle)).is_empty():
					from = p
					break
			if from == Vector3.INF:
				print("GUNS %s %d m: no firing place" % [name, far])
				continue
			var words: String = ""
			var average: Dictionary = {}
			for way: Array in [["armour-piercing, distance guessed", false, 0.2], ["explosive, distance guessed", true, 0.2], ["explosive, distance told", true, 0.03]]:
				var he: bool = way[1]
				var shots: int = 0
				var done: int = 0
				for i: int in 60:
					var to: Vector3 = (middle + Vector3.UP * gun.drop(far * (1.0 + clampf(dice.randfn(), -1.5, 1.5) * float(way[2]))) - from).normalized()
					var off: float = 0.0015 # the player's own error, about 1.5 mrad each way
					to = (to + to.cross(Vector3.UP) * dice.randfn() * off + Vector3.UP * dice.randfn() * off).normalized()
					to = (to + to.cross(Vector3.UP) * dice.randfn() * gun.spread_mrad * 0.001 + Vector3.UP * dice.randfn() * gun.spread_mrad * 0.001).normalized()
					b.shells.fire(t, from, to * gun.velocity, gun, he)
					await _wait(gun.flight_time(far) + 0.3)
					shots += 1
					if g.out():
						done += 1
						g.gun_ok = true
						for m: Squad.Man in g.men:
							m.alive = true
				average[way[0]] = shots / maxf(done, 0.5)
				words += "%s: %.1f shots | " % [way[0], average[way[0]]]
			print("GUNS %s at %d m: %s" % [name, far, words])
			_say(average["explosive, distance told"] < 4.0, "%s at %d m: with the distance told, a few explosive shells are enough" % [name, far])

## The quick start: X in the briefing. Is it fair at first, and does the fight begin soon?
func _quick() -> void:
	b.view.show_briefing()
	await _frames(5)
	var save: bool = "save" in OS.get_cmdline_user_args() # with a window: pictures
	if save:
		b.get_window().size = Vector2i(1600, 900)
		await _frames(10)
		await _save("quick_briefing")
	await _tap(JOY_BUTTON_X)
	_say(not b.view.briefing and b.near_start and _u(6).out() and b.losses.is_empty(), "X in the briefing begins near the ridge")
	var far: float = _u(0).global_position.distance_to(BattleGround.RIDGE)
	if save:
		await _wait(1.0)
		await _save("quick_start")
		var q: Squad = _u(7)
		q.last_seen = b.time + 60.0
		q.fled = true
		b.view.focus = q.global_position
		b.view.distance = 26.0
		await _wait(2.0)
		b.view.focus = q.global_position
		await _frames(3)
		await _save("quick_running")
		return
	await _wait(15.0)
	var sound: int = 0
	for u: Unit in b.view.mine():
		sound += int(absf(u.global_position.y - b.ground.height(u.global_position.x, u.global_position.z)) < 0.5 and u.strength() == 1.0)
	_say(sound == 6, "standing still for 15 s: %d of 6 units sound, the T-26 is %.0f m from the ridge" % [sound, far])
	var begin: float = b.time
	var gun: float = -1.0
	var tank: float = -1.0
	for i: int in 6:
		_u(i).go(b.ground.on_ground(Vector3(0 + (i % 3) * 14, 0, -118 - (i / 3) * 14)))
	while b.time - begin < 150.0 and (gun < 0.0 or tank < 0.0):
		await b.get_tree().physics_frame
		for i: int in [7, 8, 9, 10, 11, 12]:
			if _u(i).has_meta("met"):
				if _u(i) is FieldGun and gun < 0.0:
					gun = b.time - begin
				elif _u(i) is TankUnit and tank < 0.0:
					tank = b.time - begin
	_say(gun >= 0.0 and gun < 75.0 and tank >= 0.0 and tank < 120.0, "driving on: first anti-tank gun after %.0f s, first Panzer after %.0f s" % [gun, tank])

## A tank drives up to pinned men: they run, and the squad counts as lost. The crew of a gun stays.
func _breaks() -> void:
	b.computer.process_mode = Node.PROCESS_MODE_DISABLED
	var q: Squad = _u(6)
	var g: FieldGun = _u(8)
	var t: TankBody = (_u(1) as TankUnit).tank
	q.fright = 1.0
	await _wait(12.0)
	_say(not q.fled, "frightened without losses, no tank near: they stay")
	t.global_position = b.ground.on_ground(q.global_position + Vector3(14, 0, 8)) + Vector3.UP * 0.3
	t.reset_physics_interpolation()
	var begin: float = b.time
	while not q.fled and b.time - begin < 30.0:
		g.fright = 1.0
		await b.get_tree().physics_frame
	_say(q.fled and q.out() and q.alive() == 8, "a tank drives up, without a shot: they run after %.1f s, %s" % [b.time - begin, q.status()])
	var own: Squad = _u(4) # your men, with an enemy tank among them: first with a tank of their own near, then alone
	var foe: TankBody = (_u(9) as TankUnit).tank
	var friend: TankBody = (_u(2) as TankUnit).tank
	foe.gunner.process_mode = Node.PROCESS_MODE_DISABLED
	own.dug_in = true
	foe.global_position = b.ground.on_ground(own.global_position + Vector3(16, 0, 14)) + Vector3.UP * 0.3
	begin = b.time
	while b.time - begin < 15.0 and not own.fled:
		own.fright = 0.95
		friend.global_position = b.ground.on_ground(own.global_position + Vector3(-30, 0, 20)) + Vector3.UP * 0.3
		await b.get_tree().physics_frame
	_say(not own.fled, "in a trench with a tank of their own near, men stand")
	own.dug_in = false
	friend.global_position = b.ground.on_ground(own.global_position + Vector3(-120, 0, 20)) + Vector3.UP * 0.3
	begin = b.time
	while b.time - begin < 15.0:
		own.fright = 0.95
		await b.get_tree().physics_frame
	_say(not own.fled, "men in the open never run without your order")
	t.global_position = b.ground.on_ground(g.global_position + Vector3(10, 0, -12)) + Vector3.UP * 0.3
	begin = b.time
	while b.time - begin < 10.0 and not g.out():
		g.fright = 1.0
		await b.get_tree().physics_frame
	_say(not g.fled, "the crew of a gun stays with it")
	_say(b.losses.size() >= 1 and b.losses[0].contains("infantry"), "counted once: %s" % ", ".join(b.losses))

func _tracer_out() -> void: # wait for one that is well on its way
	for i: int in 600:
		await b.get_tree().process_frame
		for s: Dictionary in b.shells._air:
			if (s["gun"] as GunSpecs).automatic and float(s["age"]) > 0.03:
				return

func _save(file: String) -> void:
	await b.get_tree().process_frame
	await RenderingServer.frame_post_draw
	b.get_viewport().get_texture().get_image().save_png("res://compare/pictures/%s.png" % file)

func _shots() -> void:
	b.get_window().size = Vector2i(1600, 900)
	var v: BattleView = b.view
	v.show_briefing()
	await _frames(20)
	await _save("battle_briefing")
	v.briefing = false
	v.pause(false)
	v.choose([_u(0)]) # the gun sight, before anybody shoots
	v.enter()
	await _wait(1.0)
	v.aim_yaw += 0.35
	await _wait(0.1)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(0.2)
	await _save("battle_swinging")
	await _wait(3.0)
	await _save("battle_sight")
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _wait(2.0)
	await _save("battle_sight_low")
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _wait(1.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_press(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _tracer_out()
	await _save("battle_mg_sight")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	v.aim_pitch = 0.02
	await _wait(1.0)
	await _tracer_out()
	await _save("battle_mg_slit")
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	var foe: Unit = _u(6) # what the reports look like
	b.shells.result.emit({"from": _u(0).body(), "start": _u(0).global_position, "way": Vector3.FORWARD, "at": foe.global_position, "gun": (_u(0) as TankUnit).tank.weapon.gun, "he": true, "tank": null, "text": "", "out": false, "wrecked": _u(8), "lost": {}})
	await _wait(0.2)
	await _save("battle_hit")
	v.leave()
	_u(0).go(b.ground.on_ground(Vector3(-80, 0, 150)))
	v.enter()
	await _wait(2.0)
	await _save("battle_driver")
	_u(0).hold()
	v.leave()
	v.choose(v.mine())
	_stage(1)
	await _wait(3.0)
	await _save("battle_start")
	v.choose([_u(4)])
	v.focus = _u(4).global_position + Vector3(0, 0, -3)
	v.distance = 20.0
	await _wait(1.0)
	await _save("battle_squad")
	v.focus = Vector3(0, 0, -20)
	v.distance = 250.0
	await _wait(0.5)
	await _save("battle_map")
	# the fight at the bridge, set up
	for l: Array in [[0, -58.0, 44.0], [1, -76.0, 52.0], [2, -40.0, 50.0]]:
		var t: TankBody = (_u(l[0]) as TankUnit).tank
		_u(l[0]).hold()
		t.global_position = b.ground.on_ground(Vector3(l[1], 0, l[2])) + Vector3.UP * 0.2
		t.reset_physics_interpolation()
	for i: int in [4, 5]:
		var q: Squad = _u(i)
		q.hold()
		q.global_position = b.ground.on_ground(Vector3(-68 + (i - 4) * 26, 0, 36))
		for m: Squad.Man in q.men:
			m.at = b.ground.on_ground(q.global_position + m.offset)
	v.choose([_u(0)])
	v.focus = Vector3(-56, 0, 12)
	v.distance = 75.0
	await _wait(9.0)
	await _save("battle_bridge")
	v.enter()
	v.aim_yaw = -0.1
	await _wait(1.5)
	await _save("battle_inside")
	v.leave()
	var gun: Vector3 = _u(8).global_position
	_u(8).last_seen = b.time + 60.0
	v.yaw = 2.6
	v.focus = gun
	v.distance = 16.0
	await _wait(1.0)
	await _save("battle_gun")
	v.focus = _u(10).global_position
	_u(10).last_seen = b.time + 60.0
	v.distance = 18.0
	await _wait(1.0)
	await _save("battle_panzer")

func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "twelve" in args: # five more tanks in the middle of the fight
		var more: Array = []
		for i: int in 5:
			more.append(["ft17", str(i + 5), "FT-17 no. %d" % (i + 5), -92.0 + i * 20.0, 76.0, 0.0, i])
		b._place(more, 0)
		b.view.focus = Vector3(-50, 0, 50)
		b.view.distance = 90.0
	b.view.choose(b.view.mine())
	_stage(1)
	await _wait(8.0)
	var times: PackedFloat32Array = []
	var last: int = Time.get_ticks_usec()
	for i: int in 1200:
		await b.get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var sum: float = 0.0
	for x: float in times:
		sum += x
	print("BENCH %s: %.0f fps on average, slowest 1%% %.0f fps, physics %.1f ms a step" % [b.get_window().size, 1200000.0 / sum, 1000.0 / times[1188], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
