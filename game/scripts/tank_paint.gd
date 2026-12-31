class_name TankPaint
extends RefCounted
## Makes the paint material of one tank from its designs.json (exported from the paint shop).

const NOISE_FILE: String = "res://assets/shared/noise.f32"
const NOISE_SIZE: int = 96
const KINDS: Dictionary = {"plain": 0, "patches": 1, "bands": 2, "splinter": 3}
static var _noise: ImageTexture3D
static var _designs: Dictionary = {}

static func noise() -> ImageTexture3D:
	if _noise == null:
		var raw: PackedByteArray = FileAccess.get_file_as_bytes(NOISE_FILE)
		var layer: int = NOISE_SIZE * NOISE_SIZE * 16
		var images: Array[Image] = []
		for i: int in NOISE_SIZE:
			var im: Image = Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGBAF, raw.slice(i * layer, (i + 1) * layer))
			im.convert(Image.FORMAT_RGBAH)
			images.append(im)
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_RGBAH, NOISE_SIZE, NOISE_SIZE, NOISE_SIZE, false, images)
	return _noise

## Signs and dirt sit in other places on every tank, so a tank may have its own shader: tank_paint_<name>.gdshader.
static func shader(tank: String, original: bool = false) -> Shader:
	var plain: String = "res://shaders/tank_paint%s" % ("_original" if original else "")
	var own: String = "%s_%s.gdshader" % [plain, tank]
	return load(own if ResourceLoader.exists(own) else plain + ".gdshader")

static func designs(folder: String) -> Array:
	return _data(folder)["designs"]

static func _data(folder: String) -> Dictionary:
	if not _designs.has(folder):
		_designs[folder] = JSON.parse_string(FileAccess.get_file_as_string(folder + "/designs.json"))
	return _designs[folder]

## Sets every paint value of design number `index` on `mat`.
static func apply(mat: ShaderMaterial, folder: String, index: int, info: Dictionary) -> void:
	var data: Dictionary = _data(folder)
	var design: Dictionary = data["designs"][index]["design"]
	var c: Dictionary = design["camo"]
	var w: Dictionary = design["wear"]
	var m: Dictionary = design["marks"]
	var cols: PackedColorArray = []
	var share: Vector4 = Vector4.ZERO
	for i: int in 4:
		cols.append(Color(str(c["cols"][mini(i, c["cols"].size() - 1)])))
		share[i] = ((float(c["share"][i]) if i < c["share"].size() else 0.5) - 0.5) * 2.6
	var flat_cols: PackedColorArray = []
	var use: PackedFloat32Array = []
	flat_cols.resize(16)
	use.resize(16)
	flat_cols.fill(Color("#b08d42")) # the paint shop's own colour for parts without a setting: the brass plates
	for part: String in data["parts"]:
		var v: String = str(design["parts"].get(part, "#b08d42"))
		var zone: int = int(data["parts"][part])
		use[zone] = 1.0 if v == "camo" else 0.0
		if v != "camo":
			flat_cols[zone] = Color(v)
	var seed_value: float = float(c["seed"])
	var offset: Vector3 = Vector3.ZERO
	for k: int in 3:
		var x: float = sin(seed_value * 127.1 + (k + 1) * 311.7) * 43758.5453
		offset[k] = (x - floorf(x)) * 9000.0
	var values: Dictionary = {
		"t_noise": noise(), "t_drip": load(folder + "/drip.png"), "t_mark": load("%s/marks_%02d.png" % [folder, index]),
		"u_kind": KINDS[c["kind"]], "u_count": c["cols"].size(), "u_col": cols, "u_ink": Color(str(c["ink"])), "u_mud": Color(str(design["mud"])),
		"u_flat": flat_cols, "u_use": use, "u_share": share, "u_shape": Vector4(c["size"], c["stretch"], c["soft"], 0.0), "u_seed": offset, "u_line": float(c["line"]),
		"w1": Vector4(w["chips"], w["rust"], w["streaks"], w["grime"]), "w2": Vector4(w["dust"], w["mud"], w["polish"], w["soot"]), "w3": float(w["fade"]),
		"u_mark": Vector4(float(m["shape"] != "none" or m["suit"] != "none"), float(m["serial"] != ""), float(m["number"] != ""), 0.0) if m.has("shape") else Vector4(float(m["ring"]), float(m["deck"]), 0.0, 0.0),
		"u_mark_paint": Color(str(m.get("paint", "#e9e6dc"))),
		"paint_origin_z": float(info["paint_origin_z"]), "turret_axis_mm": (float(info["turret"][2]) + float(info["paint_origin_z"])) * 1000.0,
	}
	for key: String in values:
		mat.set_shader_parameter(key, values[key])
