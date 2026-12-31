class_name GunSight
extends Control
## Simple sight: a round view with a cross, marks for the distances in hundreds of metres, and beside it how far the gun can still go up and down.

var weapon: TankWeapon
var camera: Camera3D
var pushing: int = 0 ## you push the gun against its lowest (-1) or highest (1) place
var far: float = 0.0 ## metres to what is under the cross; 0 = open sky
var target: String = "" ## a known enemy near the cross
var wrong_shell: bool = false ## it is men or a gun, and armour-piercing is loaded
var _told: float = 0.0
var _which: int = 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_told = 1.2 if pushing != 0 else _told - delta
	if pushing != 0:
		_which = pushing
	queue_redraw()

func _draw() -> void:
	var mid: Vector2 = size * 0.5
	var r: float = size.y * 0.47
	draw_arc(mid, r + size.x, 0.0, TAU, 128, Color(0.01, 0.01, 0.01), size.x * 2.0, true)
	if weapon == null:
		return
	var ink: Color = Color(0.05, 0.05, 0.05, 0.9)
	var gap: float = 18.0 if target == "" else r * 0.2 # leaves the target free
	draw_line(mid + Vector2(-r, 0), mid + Vector2(-gap, 0), ink, 2.0)
	draw_line(mid + Vector2(gap, 0), mid + Vector2(r, 0), ink, 2.0)
	draw_line(mid + Vector2(0, -r), mid + Vector2(0, -18), ink, 2.0)
	var per_radian: float = size.y * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	var last: float = -INF
	for mark: int in [] if target != "" else [100, 200, 300, 400, 600]: # put this mark on a target at that distance
		var y: float = weapon.gun.drop(mark) / mark * per_radian
		draw_line(mid + Vector2(-10, y), mid + Vector2(10, y), ink, 2.0)
		if y - last < 13.0: # no room for the number
			continue
		last = y
		draw_string(ThemeDB.fallback_font, mid + Vector2(16, y + 5), str(mark / 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	_draw_reach(mid, r)
	_draw_distance(mid, r, per_radian)

## The distance the commander calls, and the place in the sight to put on the target for it.
func _draw_distance(mid: Vector2, r: float, per_radian: float) -> void:
	if far <= 0.0:
		return
	var k: float = maxf(size.y / 1080.0, 0.4)
	var red: Color = Color(0.85, 0.12, 0.05)
	if target != "":
		var y: float = weapon.gun.drop(far) / far * per_radian
		for s: float in [-1.0, 1.0]: # two red points: what lies between them is hit
			draw_colored_polygon(PackedVector2Array([mid + Vector2(s * 26.0 * k, y), mid + Vector2(s * 54.0 * k, y - 7.0 * k), mid + Vector2(s * 54.0 * k, y + 7.0 * k)]), red)
	var lines: PackedStringArray = ["%s%d m" % [target + ", " if target != "" else "", roundi(far / 10.0) * 10]]
	if target != "":
		lines.append("put the red points on it")
	if wrong_shell:
		lines.append("explosive shell is better here: change shell")
	var at: Vector2 = mid + Vector2(0, -r * 0.8)
	for i: int in lines.size():
		var big: int = maxi(roundi((30 if i == 0 else 20) * k), 8)
		var wide: float = ThemeDB.fallback_font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		draw_rect(Rect2(at + Vector2(-wide * 0.5 - 10.0 * k, -big * 0.95), Vector2(wide + 20.0 * k, big * 1.3)), Color(0.05, 0.05, 0.05, 0.7))
		draw_string(ThemeDB.fallback_font, at + Vector2(-wide * 0.5, 0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(0.95, 0.92, 0.82))
		at.y += 38.0 * k

func _draw_reach(mid: Vector2, r: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var k: float = maxf(size.y / 1080.0, 0.4)
	var low: float = weapon.lowest()
	var high: float = weapon.highest()
	var now: float = rad_to_deg(weapon.gun_angle)
	var x: float = mid.x + r + 46.0 * k
	var tall: float = r * 0.9
	var place: Callable = func(deg: float) -> float: return mid.y + tall * 0.5 - inverse_lerp(low, high, deg) * tall
	var pale: Color = Color(0.85, 0.83, 0.74, 0.8)
	var warn: Color = Color(1.0, 0.62, 0.3)
	draw_line(Vector2(x, place.call(low)), Vector2(x, place.call(high)), pale, 2.0 * k)
	for deg: int in range(ceili(low / 5.0) * 5, floori(high / 5.0) * 5 + 1, 5):
		draw_line(Vector2(x, place.call(deg)), Vector2(x + (14.0 if deg == 0 else 7.0) * k, place.call(deg)), pale, 2.0 * k)
	var left_down: float = now - low
	var left_up: float = high - now
	var near: bool = minf(left_down, left_up) < 1.5
	var y: float = place.call(now)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 3.0 * k, y), Vector2(x - 18.0 * k, y - 8.0 * k), Vector2(x - 18.0 * k, y + 8.0 * k)]), warn if near else pale)
	for end: Array in [[high, left_up, -12.0], [low, left_down, 26.0]]:
		draw_string(font, Vector2(x - 14.0 * k, place.call(end[0]) + float(end[2]) * k), "%d°" % roundi(maxf(end[1], 0.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(20 * k), 8), warn if float(end[1]) < 1.5 else pale)
	if _told > 0.0:
		var text: String = "Gun at its lowest: move the tank" if _which < 0 else "Gun at its highest: move the tank"
		var big: int = maxi(roundi(26 * k), 8)
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		var at: Vector2 = mid + Vector2(-wide * 0.5, -r * 0.5)
		draw_rect(Rect2(at + Vector2(-14.0 * k, -28.0 * k), Vector2(wide + 28.0 * k, 40.0 * k)), Color(0.05, 0.05, 0.05, 0.75))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, warn)
