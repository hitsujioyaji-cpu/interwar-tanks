class_name BattleView
extends Node
## What the player sees and holds: the command view, the place inside a tank, and everything drawn over it.

const LOOK_SPEED: float = 1.7
const SIGHT_SPEED: float = 0.55 ## radians a second with the stick at the edge; a small push is far slower
const SIGHT_WIDE: float = 26.0 ## the sight opens this wide, then narrows
const SIGHT_NARROW: float = 10.0
const SIGHT_FEEL: float = 14.0 ## at this opening SIGHT_SPEED is exact; narrower is slower
const CALLS: float = 0.035 ## radians: the commander gives the distance of a known enemy this close to the cross
const SLIT_FOV: float = 40.0

var battle: Battle
var camera: Camera3D
var hud: BattleHud
var sight: GunSight
var marks: AimMarks
var chosen: Array[Unit] = []
var hover: Unit ## under the pointer
var _hover_at: Vector3 ## the part of it that is nearest to the pointer
var inside: TankUnit
var pad_on: bool = true
var briefing: bool = false
var others_follow: bool = false
var you_drive: bool = true ## false: the driver still follows the order given on the map
var fast: bool = false
var last_alert: Vector3 = BattleGround.RIDGE
var result: String = ""
var focus: Vector3 = Vector3(-46, 0, 178)
var yaw: float = 0.0
var distance: float = 95.0
var aim_yaw: float = 0.0
var aim_pitch: float = 0.0
var _rb_used: bool = false
var _shots_felt: int = 0
var _mg_felt: int = 0
var _follow_in: float = 0.0
var _mouse_sight: bool = false
var _sight_spot: Vector3 = Vector3.INF ## LT is held and the gun is still on its way to this place
var _sight_wait: float = 0.0
var _sight_fov: float = SIGHT_WIDE
var _buzz_in: float = 0.0
var _shift: bool = false
var hits: HitCamera
var _held_aim: Vector3 ## where the gun stays during the zoom

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	camera = Camera3D.new()
	camera.near = 0.04
	camera.far = 900.0
	camera.fov = 45.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	sight = GunSight.new()
	sight.camera = camera
	sight.visible = false
	layer.add_child(sight)
	hits = HitCamera.new()
	hits.battle = battle
	hits.main = camera
	hits.zoom_ended.connect(func() -> void:
		sight.modulate.a = 1.0
		if inside:
			_inside_view())
	add_child(hits)
	if not battle.testing:
		hits.load_mode()
	hud = BattleHud.new()
	hud.view = self
	layer.add_child(hud)
	marks = AimMarks.new()
	marks.camera = camera
	marks.visible = false
	layer.add_child(marks)
	battle.alert.connect(func(text: String, at: Vector3, urgent: bool) -> void:
		hud.add_line(text, urgent)
		if urgent:
			last_alert = at)
	battle.shells.result.connect(_shot_seen)
	battle.ended.connect(func(won: bool, why: String) -> void:
		leave()
		result = ("VICTORY\n" if won else "DEFEAT\n") + why)
	for u: Unit in battle.units:
		if u is TankUnit and u.side == 0:
			(u as TankUnit).tank.damage.report.connect(func(_text: String) -> void:
				if u == inside:
					hits.end_zoom() # you are being shot at: back to your own tank
					if pad_on:
						Pad.shake(0.8, 1.0, 0.45))

func show_briefing() -> void:
	briefing = true
	get_tree().paused = true

func pointer() -> Vector2:
	var middle: Vector2 = hud.size * 0.5
	return middle if pad_on else hud.get_local_mouse_position()

# --- orders

func _alive(list: Array[Unit]) -> Array[Unit]:
	return list.filter(func(u: Unit) -> bool: return not u.out())

func mine() -> Array[Unit]:
	return _alive(battle.units.filter(func(u: Unit) -> bool: return u.side == 0))

func choose(list: Array[Unit]) -> void:
	chosen = list

func _next(step: int) -> void:
	var all: Array[Unit] = mine()
	if all.is_empty():
		return
	var at: int = all.find(chosen[0]) if chosen.size() == 1 else (-1 if step > 0 else 0)
	chosen = [all[posmod(at + step, all.size())]]
	focus = chosen[0].global_position

func ground_at(p: Vector2) -> Vector3:
	var from: Vector3 = camera.project_ray_origin(p)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(p) * 900.0)
	var hit: Dictionary = battle.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] if hit else Vector3.INF

func order_here(after: bool) -> void:
	if hover and hover.side == 1:
		for u: Unit in _alive(chosen):
			u.attack(hover)
		return
	var place: Vector3 = ground_at(pointer())
	if place == Vector3.INF:
		return
	var list: Array[Unit] = _alive(chosen)
	var middle: Vector3 = Vector3.ZERO
	for u: Unit in list:
		middle += u.global_position / list.size()
	var way: Vector3 = place - middle
	way.y = 0.0
	var across: Vector3 = way.cross(Vector3.UP).normalized() if way.length() > 1.0 else Vector3.RIGHT
	list.sort_custom(func(a: Unit, b: Unit) -> bool: return across.dot(a.global_position) < across.dot(b.global_position)) # nobody has to cross over
	for i: int in list.size():
		list[i].go(battle.ground.on_ground(place + across * (i - (list.size() - 1) * 0.5) * 14.0), after)
	hud.ping = place
	hud.ping_age = 0.0

func _each(what: String) -> void:
	for u: Unit in _alive(chosen):
		match what:
			"hold": u.hold()
			"back": u.back_away()
			"face":
				var to: Vector3 = ground_at(pointer())
				if to != Vector3.INF:
					u.face(to - u.global_position)

func set_fast(on: bool) -> void: # more physics steps, not longer ones
	fast = on
	Engine.time_scale = 2.0 if on else 1.0
	Engine.physics_ticks_per_second = 120 if on else 60
	Engine.max_physics_steps_per_frame = 16 if on else 8

func pause(on: bool) -> void:
	get_tree().paused = on

# --- going in and out of a tank

func enter() -> void:
	if chosen.size() != 1 or not chosen[0] is TankUnit or chosen[0].out() or briefing or result != "":
		return
	inside = chosen[0]
	you_drive = not inside.tank.driver.busy()
	inside.inside = true
	inside.tank.gunner.cease()
	inside.tank.driver.halt = false
	inside.tank.brake = false
	pause(false)
	set_fast(false)
	others_follow = false
	_shots_felt = inside.tank.weapon.shots
	_mg_felt = inside.tank.weapon.mg_rounds
	var d: Vector3 = inside.tank.weapon.direction()
	aim_yaw = atan2(-d.x, -d.z)
	aim_pitch = 0.0
	sight.weapon = inside.tank.weapon
	if not pad_on:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func leave() -> void:
	if inside == null:
		return
	hits.end_zoom()
	hits.close_window()
	var tank: TankBody = inside.tank
	tank.driver.halt = false
	if you_drive:
		tank.throttle = 0.0
		tank.steer = 0.0
	tank.brake = false
	inside.inside = false
	var left: TankUnit = inside
	focus = inside.global_position
	yaw = aim_yaw
	distance = 60.0
	inside = null
	sight.visible = false
	marks.visible = false
	_mouse_sight = false
	_sight_spot = Vector3.INF
	_rb_used = true # RB may still be held from the machine gun: letting go must not pick another unit
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for u: Unit in mine():
		if others_follow and u != left:
			u.hold()
	others_follow = false

func _again() -> void:
	set_fast(false)
	pause(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()

# --- buttons

func _unhandled_input(event: InputEvent) -> void:
	if hits.zooming and (event is InputEventJoypadButton or event is InputEventKey or event is InputEventMouseButton):
		if event.pressed and not event.is_echo(): # any button: back at once, and it does nothing else
			hits.end_zoom()
		elif event is InputEventMouseButton:
			_mouse_button(event) # letting go of the sight button still counts
		return
	if event is InputEventJoypadButton:
		pad_on = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if not inside else Input.mouse_mode
		_pad_button(event.button_index, event.pressed)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.35:
			pad_on = true
	elif event is InputEventKey and not event.echo:
		if event.keycode == KEY_SHIFT:
			_shift = event.pressed
		elif event.pressed:
			pad_on = false
			_key(event.keycode)
	elif event is InputEventMouseButton:
		pad_on = false
		_mouse_button(event)
	elif event is InputEventMouseMotion and not pad_on:
		if hits.zooming:
			pass
		elif inside:
			var fine: float = 0.0004 * _sight_fov / SIGHT_FEEL if sight.visible else 0.0 if _sight_spot != Vector3.INF else 0.002
			aim_yaw -= event.relative.x * fine
			aim_pitch = clampf(aim_pitch - event.relative.y * fine, -0.4, 0.6)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			yaw -= event.relative.x * 0.005

func _start_or_again() -> bool:
	if briefing:
		briefing = false
		pause(false)
		return true
	if result != "":
		_again()
		return true
	return false

func _begin_near() -> void:
	battle.start_near()
	_start_or_again()

func _pad_button(b: JoyButton, down: bool) -> void:
	if b == JOY_BUTTON_RIGHT_SHOULDER and not inside:
		if down:
			_rb_used = false
		elif not _rb_used:
			_next(1)
		return
	if not down:
		return
	if briefing or result != "":
		if b == JOY_BUTTON_A or b == JOY_BUTTON_START:
			_start_or_again()
		elif b == JOY_BUTTON_X and briefing:
			_begin_near()
		return
	if b == JOY_BUTTON_START:
		pause(not get_tree().paused)
		return
	if inside:
		match b:
			JOY_BUTTON_Y: leave()
			JOY_BUTTON_X: _toggle_follow()
			JOY_BUTTON_BACK: _next_hit_camera()
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT: _change_shell()
		return
	var rb: bool = Pad.held(JOY_BUTTON_RIGHT_SHOULDER)
	_rb_used = _rb_used or rb
	match b:
		JOY_BUTTON_A:
			if hover and hover.side == 0 and not rb:
				choose([hover])
			elif not chosen.is_empty():
				order_here(rb)
		JOY_BUTTON_B:
			if rb: _each("back")
			else: choose([])
		JOY_BUTTON_X: _each("face" if rb else "hold")
		JOY_BUTTON_Y: enter()
		JOY_BUTTON_LEFT_SHOULDER: _next(-1)
		JOY_BUTTON_DPAD_UP: set_fast(not fast)
		JOY_BUTTON_DPAD_DOWN: choose(mine())
		JOY_BUTTON_DPAD_LEFT: choose(mine().filter(func(u: Unit) -> bool: return u is TankUnit))
		JOY_BUTTON_DPAD_RIGHT: choose(mine().filter(func(u: Unit) -> bool: return u is Squad))
		JOY_BUTTON_BACK: focus = last_alert

func _key(k: Key) -> void:
	if (k == KEY_ENTER or k == KEY_SPACE) and _start_or_again():
		return
	if k == KEY_N and briefing:
		_begin_near()
		return
	if inside:
		match k:
			KEY_ENTER: leave()
			KEY_X: _toggle_follow()
			KEY_V: _next_hit_camera()
			KEY_TAB: _change_shell()
			KEY_P: pause(not get_tree().paused)
		return
	match k:
		KEY_ENTER: enter()
		KEY_SPACE, KEY_P: pause(not get_tree().paused)
		KEY_X: _each("hold")
		KEY_G: _each("face")
		KEY_B: _each("back")
		KEY_TAB: _next(1)
		KEY_F: set_fast(not fast)
		KEY_BACKSPACE: focus = last_alert
		KEY_ESCAPE: choose([])
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			var u: Unit = battle.units[k - KEY_1]
			if not u.out():
				choose([u])
		KEY_7: choose(mine())

func _mouse_button(e: InputEventMouseButton) -> void:
	if inside:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_sight = e.pressed
		return
	if not e.pressed or briefing or result != "":
		return
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			var card: Unit = hud.card_at(hud.get_local_mouse_position())
			if card:
				if not card.out():
					choose([card])
					focus = card.global_position
			elif hover and hover.side == 0:
				choose([hover])
			else:
				choose([])
		MOUSE_BUTTON_RIGHT:
			if not chosen.is_empty():
				order_here(_shift)
		MOUSE_BUTTON_WHEEL_UP: distance = maxf(distance * 0.88, 16.0)
		MOUSE_BUTTON_WHEEL_DOWN: distance = minf(distance * 1.14, 260.0)

## Your own shell came down: say what it did. Hidden enemies are never given away.
func _shot_seen(s: Dictionary) -> void:
	if inside == null or s["from"] != inside.tank:
		return
	var parts: PackedStringArray = []
	var kind: int = 0 # 0 = nothing, 1 = hit without much effect, 2 = it counts
	if s["tank"]:
		kind = 1
		for u: Unit in battle.units:
			if u.body() == s["tank"]:
				parts.append("%s%s: %s" % ["YOUR OWN " if u.side == 0 else "", u.title, "KNOCKED OUT" if s["out"] else s["text"]])
				if s["out"] or String(s["text"]).contains("goes through") or String(s["text"]).contains("broken") or String(s["text"]).contains("wrecked"):
					kind = 2
	if s["wrecked"]:
		kind = 2
		parts.append("%s: DESTROYED" % (s["wrecked"] as Unit).title)
	for q: Squad in s["lost"]:
		if q == s["wrecked"]:
			continue
		kind = 2
		var men: String = "crew" if q is FieldGun else "men"
		parts.append("%s%s: %s" % ["YOUR OWN " if q.side == 0 else "", q.title, "ALL %s DOWN" % men.to_upper() if q.alive() == 0 else "%d hit, THE REST RUN AWAY" % s["lost"][q] if q.fled else "%d hit, %d %s left" % [s["lost"][q], q.alive(), men]])
	if parts.is_empty():
		if (s["gun"] as GunSpecs).automatic:
			return # bullets that hit nothing are not worth a word
		parts.append(_miss(s))
	hud.shot(", ".join(parts), kind)
	if (s["gun"] as GunSpecs).automatic:
		return
	var target: Unit = s["wrecked"]
	for u: Unit in battle.units: # what the camera should look at: the gun, else the tank, else the crew of a gun
		if target == null and (u.body() == s["tank"] or u is FieldGun and (s["lost"] as Dictionary).has(u)):
			target = u
	if target:
		_held_aim = inside.tank.weapon.direction()
		hits.open(target, s["at"], s["start"], target.side == 1 and (s["out"] or s["wrecked"] != null or target is FieldGun and target.out()))
		if hits.zooming:
			sight.modulate.a = 0.0
			marks.visible = false

func _miss(s: Dictionary) -> String:
	var way: Vector3 = Vector3(s["way"].x, 0, s["way"].z).normalized()
	var right: Vector3 = way.cross(Vector3.UP)
	var fell: Vector3 = s["at"] - s["start"]
	var best: Unit = null
	var least: float = INF
	for u: Unit in battle.units:
		if u.side == 0 or u.out() or not u.seen:
			continue
		var to: Vector3 = u.global_position - s["start"]
		var off: float = absf(to.dot(right)) # metres beside the line of fire
		if to.dot(way) > 0.0 and off < maxf(6.0, to.length() * 0.07) and off < least:
			least = off
			best = u
	if best == null:
		return "Hit the ground, %d m away" % (roundi(fell.length() / 10.0) * 10)
	var by: Vector3 = s["at"] - best.global_position
	var words: PackedStringArray = []
	if absf(by.dot(way)) >= 1.5:
		words.append("%d m %s" % [_about(by.dot(way)), "too far" if by.dot(way) > 0.0 else "short"])
	if absf(by.dot(right)) >= 1.0:
		words.append("%d m %s" % [_about(by.dot(right)), "right" if by.dot(right) > 0.0 else "left"])
	var text: String = "Missed the %s: %s" % [best.title, ", ".join(words) if words else "very close"]
	if best is Squad and (best as Squad).fright > 0.8:
		text += ". They are pinned down: a few more, or drive close, and they run"
	return text

func _about(metres: float) -> int:
	var m: float = absf(metres)
	return roundi(m) if m < 10.0 else roundi(m / 5.0) * 5

func _toggle_follow() -> void:
	others_follow = not others_follow
	_follow_in = 0.0
	hud.add_line("Others: follow me" if others_follow else "Others: hold", false)
	if not others_follow:
		for u: Unit in mine():
			if u != inside:
				u.hold()

func _next_hit_camera() -> void:
	hits.next_mode()
	hud.add_line("Hit camera: %s" % HitCamera.NAMES[hits.mode], false)
	if hits.mode == HitCamera.Mode.OFF:
		hits.close_window()

func _change_shell() -> void:
	inside.tank.weapon.set_shell(not inside.tank.weapon.he)

# --- every frame

func _key_axis(a: Key, b: Key) -> float:
	return 0.0 if pad_on else float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))

func _physics_process(delta: float) -> void:
	if inside == null or get_tree().paused:
		return
	if inside.out():
		hud.add_line("Your tank is lost: %s" % inside.title, true)
		leave()
		return
	var t: TankBody = inside.tank
	var w: TankWeapon = t.weapon
	var push: float = -Pad.stick(JOY_AXIS_LEFT_Y, 1.3) if pad_on else -_key_axis(KEY_W, KEY_S)
	var round_: float = -Pad.stick(JOY_AXIS_LEFT_X, 1.3) if pad_on else -_key_axis(KEY_A, KEY_D)
	var stop: bool = Pad.held(JOY_BUTTON_B) if pad_on else Input.is_key_pressed(KEY_SPACE)
	if not you_drive:
		if absf(push) > 0.08 or absf(round_) > 0.08:
			t.driver.halt = false
			inside.hold()
			you_drive = true
			hud.add_line("You have the controls", false)
		elif not t.driver.busy(): # arrived, or cannot go on
			t.driver.halt = false
			you_drive = true
		else:
			t.driver.halt = stop # hold to stop for a shot, let go and he drives on
	if you_drive:
		t.throttle = push
		t.steer = round_
		t.brake = stop
	if hits.zooming: # the gun stays where it was; you still have the brakes and the tracks
		w.swing_to(_held_aim)
		return
	var wants_sight: bool = Pad.pulled(JOY_AXIS_TRIGGER_LEFT) if pad_on else _mouse_sight
	if not wants_sight:
		sight.visible = false
		_sight_spot = Vector3.INF
	elif not sight.visible and _sight_spot == Vector3.INF: # first the gun swings to what you were looking at
		_sight_spot = _looked_at()
		_sight_wait = 0.0
	if _sight_spot != Vector3.INF:
		_sight_wait += delta
		var off: float = w.swing_to(_sight_spot - w.muzzle_position())
		var stuck: bool = w.at_stop != 0 and absf(w.turn) < 0.1 and absf(w.lift) < 0.1 or not w.turret_ok or not w.gun_ok or not w.manned
		if off < 0.03 or stuck or _sight_wait > 12.0:
			var to: Vector3 = _sight_spot - w.muzzle_position()
			aim_yaw = atan2(-to.x, -to.z)
			aim_pitch = asin(clampf(to.normalized().y, -1.0, 1.0))
			_sight_spot = Vector3.INF
			_sight_fov = SIGHT_WIDE
			sight.visible = true
	elif pad_on:
		var speed: float = SIGHT_SPEED * _sight_fov / SIGHT_FEEL if sight.visible else LOOK_SPEED
		var gentle: float = 2.6 if sight.visible else 1.7
		aim_yaw = wrapf(aim_yaw - Pad.stick(JOY_AXIS_RIGHT_X, gentle) * speed * delta, -PI, PI)
		aim_pitch = clampf(aim_pitch - Pad.stick(JOY_AXIS_RIGHT_Y, gentle) * speed * 0.6 * delta, -0.4, 0.6)
	var pushing: int = 0 # towards a stop of the gun: -1 down, 1 up
	if sight.visible:
		_sight_fov = move_toward(_sight_fov, SIGHT_NARROW, delta * 14.0)
		var g: Vector3 = w.direction()
		var g_yaw: float = atan2(-g.x, -g.z)
		aim_yaw = g_yaw + clampf(wrapf(aim_yaw - g_yaw, -PI, PI), -0.06, 0.06)
		aim_pitch = clampf(aim_pitch, asin(g.y) - 0.05, asin(g.y) + 0.05)
		w.swing_to(aim_way())
		pushing = w.at_stop
		if pushing != 0: # keep the aim where the gun can follow, so that the stick answers at once on the way back
			var within: Vector3 = w.nearest_possible(aim_way())
			aim_yaw = atan2(-within.x, -within.z)
			aim_pitch = asin(clampf(within.y, -1.0, 1.0))
	elif _sight_spot == Vector3.INF:
		w.swing_to(_looked_at() - w.muzzle_position())
		pushing = w.at_stop
	_feel_stop(pushing if sight.visible else 0, delta)
	sight.pushing = pushing
	if sight.visible:
		_call_distance(w)
	marks.stop = w.at_stop if absf(w.lift) < 0.1 else 0
	marks.swinging = _sight_spot != Vector3.INF
	w.trigger = Pad.pulled(JOY_AXIS_TRIGGER_RIGHT) if pad_on else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	w.mg_trigger = Pad.held(JOY_BUTTON_RIGHT_SHOULDER) if pad_on else Input.is_key_pressed(KEY_F)
	var points: Dictionary = _ray(w.muzzle_position(), w.direction(), 500.0)
	marks.gun_at = points["position"] if points else w.muzzle_position() + w.direction() * 500.0
	marks.ready_to_fire = w.ready_to_fire()
	if w.shots > _shots_felt and pad_on:
		Pad.shake(0.3, 0.9, 0.22)
	_shots_felt = w.shots
	if w.mg and w.mg_rounds < _mg_felt and pad_on:
		Pad.shake(0.45, 0.15, 0.09)
	_mg_felt = w.mg_rounds
	_follow_in -= delta
	if others_follow and _follow_in <= 0.0:
		_follow_in = 4.0
		var i: int = 0
		for u: Unit in mine():
			if u == inside:
				continue
			var place: Vector3 = t.global_transform * Vector3((i % 3 - 1) * 14.0, 0, 16.0 + 12.0 * (i / 3))
			if u.global_position.distance_to(place) > 16.0:
				u.go(battle.ground.on_ground(place))
			i += 1

## The commander calls the distance: of a known enemy near the cross, else of the ground under it.
func _call_distance(w: TankWeapon) -> void:
	var from: Vector3 = w.muzzle_position()
	var way: Vector3 = w.direction()
	var best: Unit = null
	var least: float = CALLS
	for u: Unit in battle.units:
		if u.side == 0 or u.out() or not u.seen:
			continue
		var off: float = way.angle_to(u.global_position + Vector3.UP * 0.6 - from)
		if off < least:
			least = off
			best = u
	sight.target = "" if best == null else "%s, %s" % [best.title, best.status()] if best is Squad and not best is FieldGun else best.title
	sight.wrong_shell = best is Squad and not w.he and w.gun.he_radius > 0.0
	if best:
		sight.far = from.distance_to(best.global_position)
	else:
		var ground: Dictionary = _ray(from, way, 800.0)
		sight.far = from.distance_to(ground["position"]) if ground else 0.0

## The place in the middle of the view from the hatch.
func _looked_at() -> Vector3:
	var seen: Dictionary = _ray(camera.global_position + aim_way() * 1.5, aim_way(), 500.0)
	return seen["position"] if seen else camera.global_position + aim_way() * 500.0

## A light buzz while you push the gun against its lowest or highest place.
func _feel_stop(pushing: int, delta: float) -> void:
	_buzz_in -= delta
	if pushing != 0 and pad_on and _buzz_in <= 0.0 and absf(Pad.stick(JOY_AXIS_RIGHT_Y, 1.0)) > 0.1:
		_buzz_in = 0.3
		Pad.shake(0.35, 0.0, 0.12)

func aim_way() -> Vector3:
	return Vector3(-sin(aim_yaw) * cos(aim_pitch), sin(aim_pitch), -cos(aim_yaw) * cos(aim_pitch))

func _ray(from: Vector3, way: Vector3, far: float) -> Dictionary:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + way * far)
	ray.exclude = [inside.tank.get_rid()]
	return battle.get_world_3d().direct_space_state.intersect_ray(ray)

func _process(delta: float) -> void:
	var real: float = delta / Engine.time_scale
	for u: Unit in battle.units: # from the map you see what your units report; from inside, whatever is really there
		if u.side == 1:
			u.visible = u.seen or inside != null or u.out() and u.has_meta("met")
			HitCamera.hide_from_cameras(u, inside != null and not u.seen and not u.out() and u != hits.target)
	chosen = _alive(chosen)
	hits.step(real)
	if hits.zooming:
		return
	if inside:
		_inside_view()
		return
	marks.visible = false
	camera.fov = 45.0
	var slow: float = 0.3 if pad_on and Pad.pulled(JOY_AXIS_TRIGGER_LEFT) else 1.0
	var move: Vector2 = Vector2(Pad.stick(JOY_AXIS_LEFT_X, 1.6), Pad.stick(JOY_AXIS_LEFT_Y, 1.6)) if pad_on else Vector2(_key_axis(KEY_A, KEY_D), _key_axis(KEY_W, KEY_S))
	if not briefing:
		focus += Vector3(move.x, 0, move.y).rotated(Vector3.UP, yaw) * distance * 0.95 * slow * real
		if pad_on:
			yaw -= Pad.stick(JOY_AXIS_RIGHT_X, 1.6) * 1.6 * slow * real
			distance *= 1.0 + Pad.stick(JOY_AXIS_RIGHT_Y, 1.6) * 1.3 * slow * real
		yaw += _key_axis(KEY_Q, KEY_E) * 1.4 * real
	distance = clampf(distance, 16.0, 260.0)
	_find_hover()
	if pad_on and move == Vector2.ZERO and hover and not hover in chosen and not briefing: # the pointer is drawn gently to units
		var pull: Vector3 = _hover_at - focus
		focus += Vector3(pull.x, 0, pull.z) * minf(real * 3.5, 1.0)
	focus.x = clampf(focus.x, -240.0, 240.0)
	focus.z = clampf(focus.z, -240.0, 240.0)
	focus.y = lerpf(focus.y, battle.ground.height(focus.x, focus.z), minf(real * 6.0, 1.0))
	var tilt: float = lerpf(0.5, 1.0, clampf(inverse_lerp(16.0, 200.0, distance), 0.0, 1.0))
	var at: Vector3 = focus + Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt)) * distance
	at.y = maxf(at.y, battle.ground.height(at.x, at.z) + 2.0)
	camera.position = at
	camera.look_at(focus)

func _inside_view() -> void: # through the sight or the slit
	var turret: Transform3D = inside.tank.visual.turret.get_global_transform_interpolated()
	if sight.visible:
		camera.fov = _sight_fov
		var gun_at: Transform3D = inside.tank.visual.gun.get_global_transform_interpolated()
		camera.global_transform = Transform3D(gun_at.basis.orthonormalized(), gun_at * Vector3(-0.06, 0.09, -0.5 if inside.tank.visual is BoxTank else -0.16))
	else:
		camera.fov = SLIT_FOV
		var top: float = 0.68 if inside.tank.visual is BoxTank else 0.6
		camera.global_position = turret.origin + turret.basis.y * top + aim_way() * 0.33
		camera.look_at(camera.global_position + aim_way())
	marks.visible = not sight.visible

func _find_hover() -> void:
	hover = null
	var least: float = 46.0 * hud.size.y / 1080.0 * (1.4 if pad_on else 1.0)
	for u: Unit in battle.units:
		if u.out() or u.side == 1 and not u.seen:
			continue
		var p: Vector3 = u.global_position + Vector3.UP
		if camera.is_position_behind(p):
			continue
		var off: float = minf(camera.unproject_position(p).distance_to(pointer()), hud.marker_place(u).distance_to(pointer()))
		var part: Vector3 = u.global_position
		if u is Squad and not u is FieldGun: # any man will do, but only close to him: orders are given between them
			for m: Squad.Man in (u as Squad).men:
				var chest: Vector3 = m.at + Vector3.UP * 0.6
				if m.alive and not camera.is_position_behind(chest):
					var by: float = camera.unproject_position(chest).distance_to(pointer()) * 1.7
					if by < off:
						off = by
						part = m.at
		if off < least:
			least = off
			hover = u
			_hover_at = part
