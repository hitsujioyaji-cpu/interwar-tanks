class_name GunTests
extends RefCounted
## Measured gun and damage tests: --headless --fixed-fps 60 res://scenes/test_range.tscn -- test <name>

const NAMES: PackedStringArray = ["aim", "flight", "armour", "parts", "effects", "marks", "gunner", "duel", "keys", "pad"]
var _s: Node3D
var _gun: GunSpecs = load("res://assets/guns/puteaux_sa18.tres")

func run(scene: Node3D, which: String) -> void:
	_s = scene
	await _wait(0.5)
	await call("_" + which)
	_s.get_tree().quit()

func _wait(seconds: float) -> void:
	await _s.call("_seconds", seconds)

func _say(ok: bool, text: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", text])

func _put(at: Vector3, degrees: float = 0.0) -> TankBody:
	var t: TankBody = _s.call("_put", at, degrees)
	await _wait(1.0)
	return t

func _drop(t: TankBody) -> void:
	t.remove_from_group("tanks")
	t.queue_free()
	await _wait(0.1)

func _aim() -> void:
	var t: TankBody = await _put(Vector3(0, 0, 40))
	var w: TankWeapon = t.weapon
	for i: int in 180:
		w.turn = 1.0
		await _s.get_tree().physics_frame
	_say(absf(rad_to_deg(w.turret_angle) - 59.0) < 2.5, "turret left for 3 s: %.0f degrees" % rad_to_deg(w.turret_angle))
	for i: int in 300:
		w.lift = 1.0
		await _s.get_tree().physics_frame
	var high: float = rad_to_deg(w.gun_angle)
	for i: int in 480:
		w.lift = -1.0
		await _s.get_tree().physics_frame
	_say(absf(high - 35.0) < 0.1 and absf(rad_to_deg(w.gun_angle) + 15.0) < 0.1, "gun stops at %.0f and %.0f degrees" % [high, rad_to_deg(w.gun_angle)])
	for way: Vector3 in [Vector3(1, 0.05, -1), Vector3(-1, 0.1, 0.2), Vector3(0.05, 0.0, 1)]:
		var time: float = 0.0
		var past: float = 0.0
		var inside: float = -1.0
		while time < 14.0:
			var off: float = w.swing_to(way)
			await _s.get_tree().physics_frame
			time += 1.0 / 60.0
			if inside < 0.0 and off < 0.002:
				inside = time
			elif inside >= 0.0:
				past = maxf(past, off)
		_say(inside > 0.0 and past < 0.003, "swings to %s in %.1f s, stays within %.1f mrad" % [way, inside, past * 1000.0])
	for i: int in 720: # bring the turret round first
		w.swing_to(Vector3(0.3, 0.02, -1))
		await _s.get_tree().physics_frame
	t.throttle = 1.0
	var worst: float = 0.0
	for i: int in 600:
		var off: float = w.swing_to(Vector3(0.3, 0.02, -1))
		if i > 60:
			worst = maxf(worst, off)
		await _s.get_tree().physics_frame
	print("note  while driving over the field the gun is off by up to %.0f mrad (%.1f m at 100 m)" % [worst * 1000.0, worst * 100.0])

func _flight() -> void:
	for far: float in [100.0, 200.0, 400.0]: # the flown shell against the formula the gunner and the sight use
		var pos: Vector3 = Vector3.ZERO
		var vel: Vector3 = Vector3.FORWARD * _gun.velocity
		var t: float = 0.0
		while -pos.z < far:
			var next: Vector3 = vel + (Vector3.DOWN * 9.81 - vel * vel.length() * _gun.drag) / 60.0
			pos += (vel + next) / 120.0
			vel = next
			t += 1.0 / 60.0
		var over: float = (-pos.z - far) / vel.length()
		var fall: float = -pos.y + vel.y * over
		_say(absf(fall - _gun.drop(far)) < 0.03 * far / 100.0 and absf(t - over - _gun.flight_time(far)) < 0.01, "%.0f m: %.2f s, falls %.2f m (sight %.2f), %.0f m/s left, pierces %.0f mm" % [far, t - over, fall, _gun.drop(far), vel.length(), _gun.pierce(vel.length())])
	var t: TankBody = await _put(Vector3(0, 0, 60))
	var goal: TankBody = await _put(Vector3(0, 0, -40), 90.0)
	var spot: Vector3 = goal.global_transform * Vector3(0, 1.0, 0.3)
	t.weapon.random.seed = 5
	var got: Array = []
	_s.shells.landed.connect(func(at: Vector3, what: String) -> void: got.append([at, what]))
	for i: int in 240:
		t.weapon.swing_to(spot + Vector3.UP * _gun.drop(100.0) - t.weapon.muzzle_position())
		await _s.get_tree().physics_frame
	t.weapon.trigger = true
	await _wait(1.0)
	_say(got.size() > 0 and got[0][1] == "tank", "a real shot at 100 m: hits the %s, %.2f m from the aim point" % [got[0][1] if got else "nothing", Vector2(got[0][0].x - spot.x, got[0][0].y - spot.y).length() if got else -1.0])

func _speed_at(far: float) -> float:
	return _gun.velocity * exp(-_gun.drag * far)

## Share of 60 shots that go through, at a place on the tank, from a direction (hull space, towards the tank).
func _share(t: TankBody, spot: Vector3, way: Vector3, far: float) -> Array:
	var through: int = 0
	var text: String = ""
	for i: int in 60:
		t.track_ok = [false, false]
		var world: Vector3 = (t.global_basis * way).normalized()
		var r: Dictionary = t.damage.strike(t.global_transform * spot - world * 5.0, world, _speed_at(far), _gun)
		through += int(r["through"])
		text = r["text"]
	return [through / 60.0, text]

func _armour() -> void:
	var t: TankBody = await _put(Vector3(0, 0, 40))
	var side: Vector3 = Vector3(-0.5, 1.2, 0.2)
	for job: Array in [["hull side, 100 m, straight", side, Vector3(1, 0, 0), 100.0, 1.0], ["hull side, 100 m, 30 degrees", side, Vector3(1, 0, 0.577), 100.0, -1.0], ["hull side, 100 m, 50 degrees", side, Vector3(1, 0, 1.19), 100.0, 0.0],
		["hull side, 400 m, straight", side, Vector3(1, 0, 0), 400.0, 0.0], ["turret side, 100 m", Vector3(-0.45, 1.75, -0.15), Vector3(1, 0, 0), 100.0, 0.0], ["turret side, 20 m", Vector3(-0.45, 1.75, -0.15), Vector3(1, 0, 0), 20.0, -1.0],
		["hull front, 100 m", Vector3(0.0, 0.85, -1.7), Vector3(0, 0, 1), 100.0, -1.0], ["hull rear, 100 m", Vector3(0.35, 0.8, 2.2), Vector3(0, 0, -1), 100.0, -1.0], ["engine deck from above", Vector3(0.0, 1.5, 1.2), Vector3(0, -1, 0.1), 100.0, 1.0]]:
		var r: Array = _share(t, job[1], job[2], job[3])
		var want: float = job[4]
		var ok: bool = want < 0.0 or absf(float(r[0]) - want) < 0.05
		print("%s  %s: %.0f%% go through. Last: %s" % ["note" if want < 0.0 else "PASS" if ok else "FAIL", job[0], float(r[0]) * 100.0, r[1]])
	var worst: Dictionary = {}
	var misses: int = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2
	var begin: int = Time.get_ticks_usec()
	for i: int in 1500: # from all round, at the middle of the tank: which plates are met, and does anything slip through a gap?
		t.track_ok = [true, true]
		var a: float = rng.randf() * TAU
		var way: Vector3 = Vector3(cos(a), rng.randf_range(-0.15, 0.02), sin(a)).normalized()
		var world: Vector3 = t.global_basis * way
		var spot: Vector3 = t.global_transform * Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.75, 1.9), rng.randf_range(-0.3, 0.15))
		var r: Dictionary = t.damage.strike(spot - world * 6.0, world, _speed_at(100.0), _gun)
		if r["text"] == "":
			misses += 1
		var key: String = "went through" if r["through"] else "stopped before the inside"
		worst[key] = int(worst.get(key, 0)) + 1
		t.weapon.gun_ok = true
	_say(misses == 0, "1500 shots from all round at 100 m: %d missed the surface, %s, %.2f ms each" % [misses, worst, (Time.get_ticks_usec() - begin) / 1500000.0])

func _parts() -> void: # what a shot that goes through does, by where it goes in
	for job: Array in [["fighting compartment", Vector3(-0.5, 1.2, -0.1), "gunner"], ["driver's place", Vector3(-0.5, 0.85, -0.66), "driver"], ["engine", Vector3(-0.5, 0.95, 1.35), "engine"]]:
		var tally: Dictionary = {}
		var found: int = 0
		var went_in: int = 0
		for i: int in 40:
			var t: TankBody = _s.call("_put", Vector3(0, 0, 40), 0.0)
			t.damage.random.seed = i
			t.track_ok = [false, false]
			await _s.get_tree().physics_frame
			var way: Vector3 = t.global_basis * Vector3(1, 0, 0)
			var r: Dictionary = t.damage.strike(t.global_transform * (job[1] as Vector3) - way * 4.0, way, _speed_at(50.0), _gun)
			for p: String in r["parts"]:
				tally[p] = int(tally.get(p, 0)) + 1
			found += int(job[2] in r["parts"])
			went_in += int(r["through"])
			t.remove_from_group("tanks")
			t.free()
		_say(went_in > 10 and found > went_in * 0.75, "side at the %s: %d of 40 go through, and hit %s" % [job[0], went_in, tally])

func _marks() -> void:
	for kind: String in ["ft17", "panzer1"]:
		var t: TankBody = TankBody.new()
		t.tank_name = kind
		_s.add_child(t)
		t.global_position = Vector3(0, float(_s.ground.height(0, 40)) + 0.15, 40)
		await _wait(1.0)
		t.damage.knocked_out = true # only the marks matter here
		var shoot: Callable = func(from: Vector3, to: Vector3, speed: float, gun: GunSpecs, he: bool) -> void:
			var a: Vector3 = t.global_transform * from
			t.damage.strike(a, (t.global_transform * to - a).normalized(), speed, gun, he)
		var big: GunSpecs = load("res://assets/guns/k20_45mm.tres")
		var side: Vector3 = Vector3(-6, 1.3, 0.1)
		shoot.call(side, Vector3(0, 1.15, 0.1), 760.0, big, false)
		shoot.call(side, Vector3(0, 1.15, 0.3), 60.0, big, false)
		shoot.call(side, Vector3(0, 1.15, 0.0), 300.0, big, true)
		var kinds: Array = t.visual.hits.map(func(h: Dictionary) -> int: return h["kind"])
		_say(kinds.size() == 3 and kinds[0] == TankVisual.Mark.HOLE and kinds[1] in [TankVisual.Mark.DENT, TankVisual.Mark.GOUGE] and kinds[2] == TankVisual.Mark.SCORCH, "%s: hole, dent or gouge, and scorch: %s" % [kind, kinds])
		t.weapon.set_physics_process(false)
		t.visual.set_aim(0.9, 0.0)
		var top: Vector3 = t.visual.turret.global_position + Vector3.UP * 0.25
		t.damage.strike(top + t.global_basis * Vector3(-5, 0.2, 0), t.global_basis * Vector3(1, -0.04, 0), 760.0, big)
		var h: Dictionary = t.visual.hits[-1]
		var node: Node3D = t.visual.turret if h["piece"] == 1 else t.visual.gun
		var was: Vector3 = node.global_transform * ((h["at"] as Vector3) - (t.visual.turret.position + (t.visual.gun.position if h["piece"] == 2 else Vector3.ZERO)))
		_say(h["piece"] > 0 and was.distance_to(top) < 1.2, "%s: a hit on the turned turret is kept on the turret, %.2f m from its axis" % [kind, was.distance_to(top)])
		for i: int in 60:
			shoot.call(side, Vector3(0, 1.15, randf() * 0.4), 500.0, load("res://assets/guns/dt_mg.tres"), false)
		_say(t.visual.hits.size() == 4 + TankVisual.BULLETS and t.visual.hits[0]["kind"] == TankVisual.Mark.HOLE, "%s: after 60 bullets the shell marks are still there (%d marks)" % [kind, t.visual.hits.size()])
		for i: int in 40:
			shoot.call(side, Vector3(0, 1.15, randf() * 0.4), 760.0, big, false)
		_say(t.visual.hits.size() == TankVisual.MARKS, "%s: never more than %d" % [kind, t.visual.hits.size()])
		await _drop(t)
	var b: TankBody = await _put(Vector3(20, 0, 40))
	b.damage._fire(PackedStringArray())
	await _wait(6.0)
	var early: float = b.visual.burnt
	await _wait(16.0)
	_say(early > 0.2 and early < 0.5 and b.visual.burnt == 1.0 and b.damage.knocked_out, "on fire: %.2f burnt after 6 s, %.2f when it has burnt out" % [early, b.visual.burnt])
	await _drop(b)

func _effects() -> void:
	var words: PackedStringArray = []
	var t: TankBody = await _put(Vector3(0, 0, 40))
	t.throttle = 1.0
	await _wait(4.0)
	var full: float = t.forward_speed() * 3.6
	t.damage._wound("engine", words)
	await _wait(3.0)
	_say(t.forward_speed() * 3.6 < full * 0.75 and t.forward_speed() > 0.5, "engine damaged: %.1f km/h, was %.1f" % [t.forward_speed() * 3.6, full])
	t.damage._wound("engine", words)
	await _wait(4.0)
	_say(absf(t.forward_speed()) < 0.05 and t.weapon.manned, "engine dead: stands still, gun still works")
	await _drop(t)
	t = await _put(Vector3(0, 0, 40))
	t.throttle = 1.0
	await _wait(3.0)
	var from: Vector3 = t.position
	var turned: float = t.rotation.y
	t.damage._break_track(0)
	await _wait(5.0)
	_say(rad_to_deg(wrapf(t.rotation.y - turned, -PI, PI)) > 20.0, "left track broken at full throttle: swings %.0f degrees left, moves %.1f m" % [rad_to_deg(wrapf(t.rotation.y - turned, -PI, PI)), t.position.distance_to(from)])
	t.throttle = 0.0
	t.driver.go_to(Vector3(0, 0, 0))
	await _wait(0.2)
	_say(t.driver.state == "cannot drive", "an order with a broken track: %s" % t.driver.state)
	await _drop(t)
	t = await _put(Vector3(0, 0, 40))
	t.damage._fire(words)
	await _wait(9.0)
	var before: bool = t.damage.knocked_out
	await _wait(2.0)
	_say(not before and t.damage.knocked_out, "fire: lost after 10 s")
	await _drop(t)
	t = await _put(Vector3(0, 0, 40))
	t.damage._wound("driver", words)
	var one: bool = t.damage.knocked_out
	t.damage._wound("gunner", words)
	_say(not one and t.damage.knocked_out and not t.weapon.ready_to_fire(), "driver, then gunner hit: %s" % t.damage.condition())

func _gunner() -> void: # how well the computer shoots: rounds until the first hit, 10 tries each
	for job: Array in [["standing, 80 m", 80.0, false], ["standing, 150 m", 150.0, false], ["driving across, 100 m", 100.0, true]]:
		var used: PackedInt32Array = []
		for i: int in 10:
			var t: TankBody = await _put(Vector3(0, 0, 80))
			var e: TankBody = await _put(Vector3(-12 if job[2] else 5, 0, 80 - float(job[1])), -90.0)
			t.gunner.random.seed = i
			t.weapon.random.seed = i + 100
			var got: Array = [0]
			e.damage.report.connect(func(_text: String) -> void: got[0] += 1)
			t.weapon.gun = t.weapon.gun.duplicate()
			t.weapon.gun.reload_s = 1.0 # only to keep the test short
			if job[2]:
				e.throttle = 1.0
			t.gunner.attack(e)
			var time: float = 0.0
			while got[0] == 0 and time < 20.0:
				await _wait(0.1)
				time += 0.1
			used.append(t.weapon.shots if got[0] > 0 else 99)
			await _drop(t)
			await _drop(e)
		var sum: int = 0
		for u: int in used:
			sum += u
		_say(not 99 in used and sum < 40, "%s: first hit after %s rounds" % [job[0], used])
	var a: TankBody = await _put(Vector3(0, 0, 60))
	var friend: TankBody = await _put(Vector3(0, 0, 45), 90.0)
	var b: TankBody = await _put(Vector3(0, 0, 0), 90.0)
	a.gunner.attack(b)
	await _wait(8.0)
	_say(a.weapon.shots == 0 and a.gunner.state == "no clear shot", "a friend in the way: %d rounds fired, %s" % [a.weapon.shots, a.gunner.state])
	await _drop(friend)
	await _wait(4.0)
	_say(a.weapon.shots > 0, "friend gone: fires")

func _duel() -> void: # two equal tanks, front to front at 70 m and side to front
	for job: Array in [["both front on", 180.0], ["one shows its side", 90.0]]:
		var wins: Array[int] = [0, 0, 0]
		var times: PackedInt32Array = []
		for i: int in 16:
			var swap: bool = i % 2 == 1 and job[1] == 180.0 # change places, so the ground favours nobody
			var a: TankBody = await _put(Vector3(0, 0, -10 if swap else 60), 180.0 if swap else 0.0)
			var b: TankBody = await _put(Vector3(0, 0, 60 if swap else -10), 0.0 if swap else job[1])
			for t: TankBody in [a, b]:
				for r: RandomNumberGenerator in [t.gunner.random, t.weapon.random, t.damage.random]:
					r.seed = i * 7 + (1000 if t == b else 0)
			a.gunner.attack(b)
			b.gunner.attack(a)
			var time: int = 0
			while time < 150 and not (a.damage.knocked_out or b.damage.knocked_out or (not a.weapon.manned or not a.weapon.gun_ok) and (not b.weapon.manned or not b.weapon.gun_ok)):
				await _wait(1.0)
				time += 1
			wins[0 if b.damage.knocked_out and not a.damage.knocked_out else 1 if a.damage.knocked_out and not b.damage.knocked_out else 2] += 1
			times.append(time)
			await _drop(a)
			await _drop(b)
		print("note  duel at 70 m, %s: first tank wins %d, second %d, undecided %d; seconds %s" % [job[0], wins[0], wins[1], wins[2], times])

func _keys() -> void:
	var t: TankBody = _s.tank
	var press: Callable = func(code: Key) -> void:
		for down: bool in [true, false]:
			var e: InputEventKey = InputEventKey.new()
			e.keycode = code
			e.pressed = down
			Input.parse_input_event(e)
	var button: Callable = func(which: MouseButton, down: bool, at: Vector2) -> void:
		var e: InputEventMouseButton = InputEventMouseButton.new()
		e.button_index = which
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
	await _wait(1.0)
	button.call(MOUSE_BUTTON_RIGHT, true, _s.camera.unproject_position(_s.enemies[0].global_position + Vector3.UP))
	button.call(MOUSE_BUTTON_RIGHT, false, Vector2.ZERO)
	await _wait(0.2)
	_say(t.gunner.target == _s.enemies[0] and t.driver.path.is_empty(), "right click on a tank: attack order, no driving order")
	var time: float = 0.0
	while not _s.enemies[0].damage.knocked_out and time < 120.0:
		await _wait(1.0)
		time += 1.0
	print("note  target after %.0f s and %d rounds: %s" % [time, t.weapon.shots, _s.enemies[0].damage.condition()])
	press.call(KEY_V)
	await _wait(0.3)
	_say(_s.sight.visible and t.gunner.target == null, "V: sight opens, the gunner hands over")
	var before: float = t.weapon.turret_angle
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.relative = Vector2(300, 0)
	Input.parse_input_event(move)
	await _wait(3.0)
	_say(absf(wrapf(before - t.weapon.turret_angle, -PI, PI) - 0.12) < 0.02, "mouse right: turret turns %.1f degrees right" % rad_to_deg(wrapf(before - t.weapon.turret_angle, -PI, PI)))
	await _wait(5.0)
	var had: int = t.weapon.rounds
	button.call(MOUSE_BUTTON_LEFT, true, Vector2(800, 450))
	await _wait(0.1)
	button.call(MOUSE_BUTTON_LEFT, false, Vector2(800, 450))
	await _wait(0.1)
	_say(t.weapon.rounds == had - 1, "left button: one round fired, %d left" % t.weapon.rounds)
	press.call(KEY_V)
	press.call(KEY_T)
	await _wait(25.0)
	var busy: int = 0
	for e: TankBody in _s.enemies:
		busy += e.weapon.shots
	_say(busy > 0, "T: enemies fire back, %d rounds in 25 s; you: %s" % [busy, t.damage.condition()])
	press.call(KEY_BACKSPACE)
	await _wait(1.0)
	_say(_s.tank.damage.condition() == "in order" and _s.enemies.size() == 5 and _s.get_tree().get_nodes_in_group("tanks").size() == 6, "Backspace: everything set up again")

func _pad() -> void: # simulated controller
	var axis: Callable = func(which: JoyAxis, value: float) -> void:
		var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
		e.device = Pad.device()
		e.axis = which
		e.axis_value = value
		Input.parse_input_event(e)
	var press: Callable = func(which: JoyButton, down: bool) -> void:
		var e: InputEventJoypadButton = InputEventJoypadButton.new()
		e.device = Pad.device()
		e.button_index = which
		e.pressed = down
		Input.parse_input_event(e)
	var tap: Callable = func(which: JoyButton) -> void:
		press.call(which, true)
		await _wait(0.1)
		press.call(which, false)
		await _wait(0.1)
	await _wait(1.0)
	var t: TankBody = _s.tank
	axis.call(JOY_AXIS_LEFT_Y, 0.1)
	axis.call(JOY_AXIS_RIGHT_X, -0.1)
	await _wait(1.0)
	_say(not _s.pad_on and absf(t.forward_speed()) < 0.01, "a stick resting slightly off centre does nothing")
	axis.call(JOY_AXIS_RIGHT_X, 0.0)
	axis.call(JOY_AXIS_LEFT_Y, -1.0)
	await _wait(5.0)
	var full: float = t.forward_speed() * 3.6
	axis.call(JOY_AXIS_LEFT_Y, -0.55)
	await _wait(3.0)
	var half: float = t.forward_speed() * 3.6
	_say(full > 6.0 and half > 1.0 and half < full * 0.7, "left stick: full %.1f km/h, half way %.1f km/h" % [full, half])
	var faced: float = t.rotation.y
	axis.call(JOY_AXIS_LEFT_X, 1.0)
	await _wait(3.0)
	_say(wrapf(t.rotation.y - faced, -PI, PI) < -0.3, "left stick right: turns %.0f degrees right" % -rad_to_deg(wrapf(t.rotation.y - faced, -PI, PI)))
	axis.call(JOY_AXIS_LEFT_X, 0.0)
	axis.call(JOY_AXIS_LEFT_Y, -1.0)
	await _wait(3.0)
	press.call(JOY_BUTTON_B, true)
	await _wait(1.5)
	_say(absf(t.forward_speed()) < 0.05, "B: brakes to a stop at full stick")
	axis.call(JOY_AXIS_LEFT_Y, 0.0)
	press.call(JOY_BUTTON_B, false)
	await _wait(1.0)
	_say(absf(t.forward_speed()) < 0.05 and t.throttle == 0.0 and not t.brake, "stick released: stands still")
	await tap.call(JOY_BUTTON_START)
	await _wait(1.0)
	t = _s.tank
	var look: float = _s._aim_yaw
	axis.call(JOY_AXIS_RIGHT_X, -1.0)
	await _wait(0.5)
	axis.call(JOY_AXIS_RIGHT_X, 0.0)
	var turned: float = wrapf(_s._aim_yaw - look, -PI, PI)
	var behind: float = wrapf(_s._aim_yaw - t.weapon.turret_angle - t.rotation.y, -PI, PI)
	await _wait(6.0)
	var d: Vector3 = t.weapon.direction()
	var off: float = wrapf(_s._aim_yaw - atan2(-d.x, -d.z), -PI, PI)
	_say(turned > 0.5 and behind > 0.2 and absf(off) < 0.02, "right stick left: view turns %.0f degrees at once, turret is %.0f behind, then on it (%.1f)" % [rad_to_deg(turned), rad_to_deg(behind), rad_to_deg(off)])
	axis.call(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _wait(0.2)
	axis.call(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_say(t.weapon.shots == 1, "RT: %d round" % t.weapon.shots)
	axis.call(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _wait(0.3)
	var opened: bool = _s.sight.visible
	d = t.weapon.direction()
	axis.call(JOY_AXIS_RIGHT_X, 0.5)
	await _wait(1.0)
	axis.call(JOY_AXIS_RIGHT_X, 0.0)
	await _wait(0.7)
	var fine: float = rad_to_deg(d.angle_to(t.weapon.direction()))
	axis.call(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _wait(0.2)
	_say(opened and not _s.sight.visible and fine > 0.5 and fine < 5.0, "LT: sight while held; half stick for 1 s moves the gun %.1f degrees" % fine)
	var to: Vector3 = _s.enemies[0].global_position - t.global_position
	_s._aim_yaw = atan2(-to.x, -to.z)
	_s._aim_pitch = 0.0
	await _wait(0.2)
	await tap.call(JOY_BUTTON_A)
	_say(t.gunner.target == _s.enemies[0], "A at an enemy: gunner attacks it")
	await tap.call(JOY_BUTTON_X)
	_say(t.gunner.target == null, "X: cancelled")
	_s._aim_yaw = 1.2
	_s._aim_pitch = -0.2
	await _wait(0.2)
	await tap.call(JOY_BUTTON_A)
	_say(not t.driver.path.is_empty() and t.gunner.target == null, "A at the ground: drives there")
	await tap.call(JOY_BUTTON_Y)
	var up: bool = _s.above
	await tap.call(JOY_BUTTON_Y)
	await tap.call(JOY_BUTTON_BACK)
	_say(up and not _s.above and _s.fire_back, "Y: from above and back. View: enemies fire back")
	_s.fire_back = false # or a hit could stop the tank
	var e: InputEventKey = InputEventKey.new()
	e.keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(3.0)
	_say(not _s.pad_on and t.forward_speed() > 1.0, "keyboard takes over at any time: %.1f km/h, controller in use: %s, tank %s" % [t.forward_speed() * 3.6, _s.pad_on, t.damage.condition()])
