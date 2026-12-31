class_name BattleHud
extends Control
## Everything drawn over the battle: markers, unit cards, messages, help and the slit of the tank.

const OWN: Color = Color("#5fb4c9")
const FOE: Color = Color("#e2694a")
const INK: Color = Color("#f3efe4")
const DIM: Color = Color(0.08, 0.08, 0.07, 0.72)

var view: BattleView
var ping: Vector3
var ping_age: float = 10.0
var _shot: String = ""
var _shot_kind: int = 0 ## 0 = missed, 1 = hit without much effect, 2 = it counts
var _shot_age: float = 100.0
var _window: TextureRect
var _lines: Array[Dictionary] = [] # {text, urgent, age}
var _font: Font = ThemeDB.fallback_font
var _k: float = 1.0 ## scale against 1080 lines

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window = TextureRect.new()
	_window.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_window.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.visible = false
	add_child(_window)

func add_line(text: String, urgent: bool) -> void:
	if not _lines.is_empty() and _lines[-1]["text"] == text:
		_lines[-1]["age"] = 0.0
		return
	_lines.append({"text": text, "urgent": urgent, "age": 0.0})
	if _lines.size() > 6:
		_lines.pop_front()

## What the shell you just fired did.
func shot(text: String, kind: int) -> void:
	if kind == 0 and _shot_kind == 2 and _shot_age < 1.5:
		return # a hit is not wiped away at once by the next stray round
	_shot = text
	_shot_kind = kind
	_shot_age = 0.0

func _process(delta: float) -> void:
	var real: float = delta / Engine.time_scale
	ping_age += real
	_shot_age += real
	for l: Dictionary in _lines:
		l["age"] += real
	_k = maxf(size.y, 200.0) / 1080.0
	_window.visible = view.hits.window_open and view.inside != null
	if _window.visible:
		_window.texture = view.hits.picture.get_texture()
		_window.size = Vector2(456, 256) * _k
		_window.position = Vector2(size.x - (456 + 24) * _k, 20 * _k)
		var sharp: Vector2i = Vector2i(_window.size * 1.5) # finer than shown, so that it looks smooth
		if view.hits.picture.size != sharp:
			view.hits.picture.size = sharp
	queue_redraw()

func marker_place(u: Unit) -> Vector2:
	return view.camera.unproject_position(u.global_position + Vector3.UP * (3.4 if u is TankUnit else 2.6)) - Vector2(0, 14.0 * _k)

func _text(at: Vector2, text: String, big: float, colour: Color = INK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var s: int = int(big * _k)
	draw_string_outline(_font, at, text, align, width, s, maxi(2, int(5 * _k)), Color(0, 0, 0, 0.55))
	draw_string(_font, at, text, align, width, s, colour)

func _draw() -> void:
	if view.hits.zooming:
		_draw_zoom()
		return
	if view.inside:
		_draw_inside()
	else:
		_draw_map()
	_draw_lines()
	if view.briefing:
		_page("TAKE THE RIDGE", ["Cross the river, clear the ridge beyond it, and hold it for one minute.", "", "The bridge is the short way, but it is watched. The ford to the east is slower and has olive trees for cover.",
			"The enemy has infantry, two anti-tank guns and three Panzer I. Expect one counterattack.", "",
			"Their anti-tank guns can kill your tanks. Their Panzers cannot, but they are deadly to infantry.", "Your infantry finds hidden enemies. Your tanks deal with machine guns. Neither gets far alone.", "",
			"A made-up action. The T-26 is a plain stand-in."], "A  begin          X  quick start near the ridge" if view.pad_on else "Enter  begin          N  quick start near the ridge")
	elif view.result != "":
		var lines: PackedStringArray = view.result.split("\n")
		var rest: Array = [lines[1], "", "Time %d:%02d" % [int(view.battle.time) / 60, int(view.battle.time) % 60], ""]
		for l: String in view.battle.losses:
			rest.append("Lost, " + l)
		_page(lines[0], rest, "A  play again" if view.pad_on else "Enter  play again")
	elif get_tree().paused:
		_text(Vector2(0, 150 * _k), "PAUSED  -  orders can still be given" if not view.inside else "PAUSED", 34, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)

func _page(title: String, lines: Array, foot: String) -> void:
	var wide: float = 1280 * _k
	var high: float = (190 + lines.size() * 36 + 60) * _k
	var at: Vector2 = Vector2((size.x - wide) * 0.5, (size.y - high) * 0.42)
	draw_rect(Rect2(at, Vector2(wide, high)), Color(0.09, 0.085, 0.07, 0.9))
	draw_rect(Rect2(at, Vector2(6 * _k, high)), OWN)
	_text(at + Vector2(50, 85) * _k, title, 46)
	for i: int in lines.size():
		_text(at + Vector2(50, 145 + i * 36) * _k, lines[i], 24, INK if i == 0 else Color("#d8d2c2"))
	_text(at + Vector2(50 * _k, high - 34 * _k), foot, 28, OWN.lightened(0.3))

func _draw_lines() -> void:
	var y: float = 150 * _k
	for l: Dictionary in _lines:
		var a: float = clampf(9.0 - float(l["age"]), 0.0, 1.0)
		if a > 0.0:
			_text(Vector2(30 * _k, y), l["text"], 23, Color(Color("#ffc36b") if l["urgent"] else INK, a))
			y += 31 * _k

func _draw_map() -> void:
	var b: Battle = view.battle
	var cam: Camera3D = view.camera
	# the ground to take
	var ring: PackedVector2Array = []
	var good: bool = true
	for i: int in 65:
		var a: float = TAU * i / 64.0
		var p: Vector3 = b.ground.on_ground(BattleGround.RIDGE + Vector3(cos(a), 0, sin(a)) * BattleGround.RIDGE_RADIUS) + Vector3.UP * 0.5
		good = good and not cam.is_position_behind(p)
		ring.append(cam.unproject_position(p))
	if good:
		draw_polyline(ring, Color(1, 0.93, 0.6, 0.55), 2.5 * _k, true)
	# orders of the chosen units
	for u: Unit in view.chosen:
		var line: PackedVector3Array = []
		if u is TankUnit:
			var d: TankDriver = (u as TankUnit).tank.driver
			line = d.path.slice(d._step)
			for i: int in range(1, d.orders.size()):
				line.append(d.orders[i])
		else:
			line = (u as Squad).path.slice((u as Squad)._step)
			line.append_array(PackedVector3Array((u as Squad).later))
		var from: Vector3 = u.global_position
		for p: Vector3 in line:
			if not cam.is_position_behind(p) and not cam.is_position_behind(from):
				draw_line(cam.unproject_position(from + Vector3.UP * 0.3), cam.unproject_position(p + Vector3.UP * 0.3), Color(OWN, 0.8), 2.5 * _k, true)
			from = p
		if u.order == "attack" and u.order_target and not cam.is_position_behind(u.order_target.global_position):
			draw_dashed_line(cam.unproject_position(u.global_position), cam.unproject_position(u.order_target.global_position), Color(FOE, 0.8), 2.5 * _k, 9.0 * _k)
	if ping_age < 0.6 and not cam.is_position_behind(ping):
		draw_arc(cam.unproject_position(ping), (10 + ping_age * 40) * _k, 0, TAU, 32, Color(OWN, 1.0 - ping_age / 0.6), 3 * _k, true)
	for u: Unit in b.units:
		if u.side == 1 and u.out() and u.has_meta("met") and not cam.is_position_behind(u.global_position):
			_dead_marker(u)
		if u.out() or u.side == 1 and not u.seen or cam.is_position_behind(u.global_position):
			continue
		_marker(u)
	if view.pad_on and not view.briefing:
		var m: Vector2 = size * 0.5
		var c: Color = FOE if view.hover and view.hover.side == 1 else OWN if view.hover else INK
		draw_arc(m, 15 * _k, 0, TAU, 32, Color(0, 0, 0, 0.5), 5 * _k, true)
		draw_arc(m, 15 * _k, 0, TAU, 32, c, 2.5 * _k, true)
		draw_circle(m, 2.5 * _k, c)
	_cards()
	# top: the task
	var text: String = "Take the ridge"
	if b.held > 0.0:
		text = "Hold the ridge: %d s" % maxi(0, ceili(Battle.HOLD_TIME - b.held))
		if b.held >= Battle.HOLD_TIME:
			text = "Hold on: beat off the counterattack"
	_text(Vector2(0, 52 * _k), text, 32, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, 86 * _k), "%d:%02d%s" % [int(b.time) / 60, int(b.time) % 60, "   2x" if view.fast else ""], 22, Color("#d8d2c2"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(30 * _k, 40 * _k), "%d fps" % Engine.get_frames_per_second(), 16, Color("#bdb8a8"))
	_help()

func _marker(u: Unit) -> void:
	var at: Vector2 = marker_place(u)
	if not Rect2(Vector2.ZERO, size).grow(60.0 * _k).has_point(at):
		return # off the screen
	var picked: bool = u in view.chosen
	var c: Color = OWN if u.side == 0 else FOE
	var half: Vector2 = Vector2(19, 13) * _k * (1.25 if u == view.hover else 1.0)
	if picked:
		draw_rect(Rect2(at - half - Vector2.ONE * 4 * _k, half * 2 + Vector2.ONE * 8 * _k), INK)
	draw_rect(Rect2(at - half, half * 2), c.darkened(0.25))
	draw_colored_polygon([at + Vector2(-5, half.y / _k) * _k, at + Vector2(5, half.y / _k) * _k, at + Vector2(0, half.y / _k + 7) * _k], INK if picked else c.darkened(0.25))
	if u.side == 0:
		_text(at + Vector2(-half.x, 8 * _k), u.sign_text, 21, INK, HORIZONTAL_ALIGNMENT_CENTER, half.x * 2)
	elif u is FieldGun:
		draw_line(at + Vector2(-9, 4) * _k, at + Vector2(10, -3) * _k, INK, 3.5 * _k, true)
		draw_circle(at + Vector2(-4, 5) * _k, 4 * _k, INK)
	elif u is Squad:
		draw_line(at - half * 0.7, at + half * 0.7, INK, 2.5 * _k, true)
		draw_line(at + Vector2(-half.x, half.y) * 0.7, at + Vector2(half.x, -half.y) * 0.7, INK, 2.5 * _k, true)
	else:
		draw_arc(at, 7 * _k, 0, TAU, 24, INK, 2.5 * _k, true)
	if u == view.hover:
		_text(at + Vector2(-200 * _k, -half.y - 12 * _k), "%s, %s" % [u.title, u.status()] if u.side == 0 else "Enemy " + u.title, 20, INK, HORIZONTAL_ALIGNMENT_CENTER, 400 * _k)

## An enemy that is finished stays on the map, grey and crossed out.
func _dead_marker(u: Unit) -> void:
	var at: Vector2 = marker_place(u)
	if not Rect2(Vector2.ZERO, size).grow(60.0 * _k).has_point(at):
		return
	var half: Vector2 = Vector2(15, 10) * _k
	draw_rect(Rect2(at - half, half * 2), Color(0.25, 0.24, 0.22, 0.75))
	draw_line(at - half, at + half, Color("#c9c2b0"), 2.5 * _k, true)
	draw_line(at + Vector2(-half.x, half.y), at + Vector2(half.x, -half.y), Color("#c9c2b0"), 2.5 * _k, true)
	if at.distance_to(view.pointer()) < 40.0 * _k:
		_text(at + Vector2(-200 * _k, -half.y - 12 * _k), "Enemy %s, finished" % u.title, 20, INK, HORIZONTAL_ALIGNMENT_CENTER, 400 * _k)

func _own() -> Array[Unit]:
	return view.battle.units.filter(func(u: Unit) -> bool: return u.side == 0)

func _card(i: int, count: int) -> Rect2:
	var wide: float = minf(292 * _k, (size.x - 40 * _k) / count)
	return Rect2(Vector2(20 * _k + i * wide, size.y - 126 * _k), Vector2(wide - 8 * _k, 66 * _k))

## The unit whose card is here, for the mouse.
func card_at(p: Vector2) -> Unit:
	var list: Array[Unit] = _own()
	for i: int in list.size():
		if _card(i, list.size()).has_point(p):
			return list[i]
	return null

func _cards() -> void:
	var list: Array[Unit] = _own()
	for i: int in list.size():
		var u: Unit = list[i]
		var r: Rect2 = _card(i, list.size())
		draw_rect(r, DIM)
		draw_rect(Rect2(r.position, Vector2(6 * _k, r.size.y)), INK if u in view.chosen else Color(0.35, 0.35, 0.33) if u.out() else OWN)
		if u in view.chosen:
			draw_rect(r, INK, false, 2.0)
		var c: Color = Color("#98938a") if u.out() else INK
		_text(r.position + Vector2(16, 27) * _k, "%s   %s" % [u.sign_text, u.title], 21, c)
		_text(r.position + Vector2(16, 53) * _k, u.status(), 17, c if u.out() else Color("#ffc36b") if u.strength() < 0.6 else Color("#d8d2c2"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20 * _k)

func _help() -> void:
	var text: String
	if view.pad_on:
		if view.chosen.is_empty():
			text = "A select    LB RB next unit    pad down: all, left: tanks, right: infantry    pad up: 2x    View: last alert    Menu: pause"
		else:
			text = "A %s    X hold    Y enter tank    B deselect    hold RB and  A: afterwards, X: face there, B: back away" % ("attack" if view.hover and view.hover.side == 1 else "select" if view.hover else "go there")
	else:
		text = "left click select, right click order (Shift: afterwards)    WASD QE wheel: camera    X hold  G face  B back    Enter: enter tank    Space pause  F 2x  1-7 units"
	_text(Vector2(24 * _k, size.y - 24 * _k), text, 20, Color("#e6e0d0"))

func _draw_zoom() -> void:
	var bar: float = size.y * 0.11
	draw_rect(Rect2(0, 0, size.x, bar), Color(0.02, 0.02, 0.015))
	draw_rect(Rect2(0, size.y - bar, size.x, bar), Color(0.02, 0.02, 0.015))
	_text(Vector2(0, size.y - bar * 0.42), _shot, 36, Color("#8fe67c"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, bar * 0.6), "any button: back to your tank" if view.pad_on else "any key: back to your tank", 20, Color("#a8a292"), HORIZONTAL_ALIGNMENT_CENTER, size.x)

func _draw_inside() -> void:
	var t: TankBody = view.inside.tank
	var w: TankWeapon = t.weapon
	if not view.sight.visible: # the slit in the armour
		var steel: Color = Color("#15140f")
		var top: float = size.y * 0.34
		var bottom: float = size.y * 0.655
		draw_rect(Rect2(0, 0, size.x, top), steel)
		draw_rect(Rect2(0, bottom, size.x, size.y - bottom), steel)
		draw_rect(Rect2(0, 0, size.x * 0.07, size.y), steel)
		draw_rect(Rect2(size.x * 0.93, 0, size.x * 0.07, size.y), steel)
		var hole: Rect2 = Rect2(size.x * 0.07, top, size.x * 0.86, bottom - top)
		for i: int in 5: # the edge of the plate catches a little light
			draw_rect(hole.grow(i * 2.5 * _k), Color("#4a4738").lerp(steel, i / 5.0), false, 2.5 * _k)
	var y: float = size.y * 0.74
	var c: Color = INK if t.damage.condition() == "in order" else Color("#ffc36b")
	_text(Vector2(0, y), "%s    %.0f km/h    %s" % [view.inside.title, absf(t.forward_speed()) * 3.6, t.damage.condition()], 26, c, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var load_text: String = "loaded" if w.ready_to_fire() else "loading %.0f" % ceilf(w.reload_left) if w.gun_ok and w.manned else "cannot fire"
	_text(Vector2(0, y + 40 * _k), "%s: %s%s" % ["explosive shell" if w.he else "armour-piercing shell", load_text, "    machine gun: %d" % (w.mg_rounds * 3) if w.mg else ""], 26, Color("#9fe08f") if w.ready_to_fire() else Color("#ffbf59"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	# where the hull points against where you look
	var m: Vector2 = Vector2(size.x * 0.5, y + 120 * _k)
	var hull: float = wrapf(t.global_rotation.y - view.aim_yaw, -PI, PI)
	draw_set_transform(m, -hull)
	draw_rect(Rect2(Vector2(-15, -24) * _k, Vector2(30, 48) * _k), Color("#8f8a7a"), false, 2.5 * _k)
	draw_line(Vector2(0, -24) * _k, Vector2(0, -34) * _k, Color("#8f8a7a"), 2.5 * _k)
	var g: Vector3 = w.direction()
	draw_set_transform(m, -wrapf(atan2(-g.x, -g.z) - view.aim_yaw, -PI, PI))
	draw_line(Vector2.ZERO, Vector2(0, -40) * _k, INK, 4 * _k)
	draw_set_transform(Vector2.ZERO)
	if _shot_age < 5.0:
		var fade: float = clampf(5.0 - _shot_age, 0.0, 1.0)
		var tint: Color = [Color("#e8e2d2"), Color("#ffbf59"), Color("#8fe67c")][_shot_kind]
		var big: int = int(30 * _k)
		var wide: float = _font.get_string_size(_shot, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		var low: float = size.y * 0.69
		draw_rect(Rect2((size.x - wide) * 0.5 - 18 * _k, low - 33 * _k, wide + 36 * _k, 46 * _k), Color(0.04, 0.04, 0.03, 0.78 * fade))
		_text(Vector2(0, low), _shot, 30, Color(tint, fade), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if _shot_kind > 0 and _shot_age < 0.7: # four short strokes where the gun points
			var mid: Vector2 = size * 0.5 if view.sight.visible else view.camera.unproject_position(view.marks.gun_at)
			for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(mid + d * 16 * _k, mid + d * 32 * _k, Color(0, 0, 0, 0.6), 8 * _k, true)
				draw_line(mid + d * 16 * _k, mid + d * 32 * _k, tint, 4 * _k, true)
	if _window.visible:
		draw_rect(Rect2(_window.position, _window.size).grow(3 * _k), Color("#cfc9b8"), false, 3 * _k)
	if not view.you_drive:
		_text(Vector2(0, 88 * _k), "halted: let go to drive on" if t.driver.halt else "driver follows your order   %s: stop for a shot   %s: take over" % (["hold B", "left stick"] if view.pad_on else ["hold Space", "WASD"]), 22, OWN.lightened(0.35), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var help: String = "left stick drive   right stick look   RT fire   LT sight   %sB brake   pad left/right: change shell   X others %s   View hit camera   Y leave" % ["RB machine gun   " if w.mg else "", "hold" if view.others_follow else "follow"]
	if not view.pad_on:
		help = "WASD drive   mouse look   left fire   right sight   %sSpace brake   Tab change shell   X others %s   V hit camera   Enter leave" % ["F machine gun   " if w.mg else "", "hold" if view.others_follow else "follow"]
	_text(Vector2(0, size.y - 24 * _k), help, 20, Color("#cfc9b8"), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, 52 * _k), "Hold the ridge: %d s" % maxi(0, ceili(Battle.HOLD_TIME - view.battle.held)) if view.battle.held > 0.0 else "Take the ridge", 28, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
