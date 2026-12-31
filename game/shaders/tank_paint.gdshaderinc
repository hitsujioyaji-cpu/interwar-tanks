// Tank paint: camouflage, wear and markings, worked out from the position on the tank in millimetres.
// Port of the paint shops' materials.js (ft17_paint, panzer1_paint). If the pattern rules change there, change them here too.
// Zones: 0 hull, 1 turret, 2 running gear, 3 tail or fenders, 4 wheels, 5 tracks, 6 gun, 7 springs or tools, 8 silencer, 9 brass plates.
// q = paint space: x to the tank's left, y towards the tail, z up, all in mm, nose near y = 0.
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform sampler3D t_noise : filter_linear, repeat_enable;
uniform sampler2D t_drip : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D t_mark : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int u_kind = 1;
uniform int u_count = 3;
uniform vec3 u_col[4] : source_color;
uniform vec3 u_ink : source_color;
uniform vec3 u_mud : source_color;
uniform vec3 u_flat[16] : source_color; // colour of each zone when it is not camouflaged
uniform float u_use[16];                // 1 = this zone carries the camouflage
uniform vec4 u_share;
uniform vec4 u_shape;
uniform vec3 u_seed;
uniform float u_line;
uniform vec4 w1; // chips rust streaks grime
uniform vec4 w2; // dust mud polish soot
uniform float w3; // fade
uniform vec4 u_mark; // FT-17: sign, serial, number. Panzer I: chequered ring, white deck panel
uniform vec3 u_mark_paint : source_color;
uniform float paint_origin_z; // from <tank>_tank.json
uniform float turret_axis_mm; // where the turret axis is in q.y, for the stains
// where this part sits when the tank is q rest, so its paint does not swim when it turns
instance uniform vec3 rest = vec3(0.0);

varying vec3 v_pos; // tank space, q rest
varying vec3 v_nrm;
varying vec3 v_tan;
varying vec3 v_bin;
varying flat vec3 m0;
varying flat vec3 m1;
varying flat vec3 m2;

const float NOISE_CELLS = 12.0;
vec4 nz(vec3 q, float cell) { return texture(t_noise, q / (cell * NOISE_CELLS)); }
float h1(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
vec3 h3(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }
vec4 lev(vec3 q) { vec4 a = nz(q, u_shape.x) + u_share; return mix(vec4(-1e3), a, step(vec4(.5, 1.5, 2.5, 3.5), vec4(float(u_count)))); }
void top2(vec4 f, out int a, out int b) { a = 0; for (int i = 1; i < 4; i++) if (f[i] > f[a]) a = i; b = a == 0 ? 1 : 0; for (int i = 0; i < 4; i++) if (i != a && f[i] > f[b]) b = i; }

vec3 camo(vec3 q, float qpx) {
	if (u_kind == 0 || u_count < 2) return u_col[0];
	float px = qpx * .6 + .2; vec3 p = vec3(q.xy, q.z / u_shape.y) + u_seed; int a = 0; int b = 0; float d;
	p += nz(q + u_seed, 26.).xyz * min(2.6, u_shape.x * .01);
	if (u_kind == 1) { // patches
		p += nz(p, u_shape.x * .62).xyz * u_shape.x * .1; vec4 f = lev(p); top2(f, a, b); float g = f[a] - f[b]; float e = u_shape.x * .05;
		vec3 G = vec3(0.); for (int k = 0; k < 3; k++) { vec3 o = vec3(0.); o[k] = e; vec4 r = lev(p + o); G[k] = r[a] - r[b] - g; }
		d = g * e / max(length(G), .075);
	} else if (u_kind == 2) { // bands
		float t = dot(p, vec3(.12, .86, .55)) / u_shape.x + nz(p, u_shape.x * .9).x * .3 + 100.; float i = floor(t); float f = t - i; float n = float(u_count);
		a = int(mod(i, n)); b = int(mod(f < .5 ? i - 1. : i + 1., n)); d = min(f, 1. - f) * u_shape.x * .8;
	} else { // splinter
		vec3 u = p / u_shape.x; vec3 c = floor(u); float m = 9.; float s = 9.;
		for (int k = 0; k < 27; k++) { vec3 g = c + vec3(float(k % 3), float((k / 3) % 3), float(k / 9)) - 1.; float D = length(h3(g + 3.) + g - u); int ci = int(h1(g + 11.) * float(u_count) * .9999);
			if (D < m) { if (ci != a) { s = m; b = a; } m = D; a = ci; } else if (D < s && ci != a) { s = D; b = ci; } }
		d = (s - m) * .5 * u_shape.x; if (s > 8.) d = 1e3;
	}
	vec3 c = mix(mix(u_col[a], u_col[b], .5), u_col[a], smoothstep(0., max(u_shape.z, px), d));
	if (u_line > 0.) c = mix(u_ink, c, smoothstep(u_line * .5 - px, u_line * .5 + px, d + nz(q, 34.).w * u_line * .09));
	return c;
}
vec4 mark(vec4 r, vec2 u, float px) { vec2 inside = step(vec2(0.), u) * step(u, vec2(1.)); vec2 t = r.xy + r.zw * clamp(u, 0., 1.); return textureLod(t_mark, vec2(t.x, 1. - t.y), log2(max(px / .5, 1.))) * inside.x * inside.y; }
vec4 stain(vec2 t, float px) { return textureLod(t_drip, vec2(t.x, 1. - t.y), log2(max(px * .4, 1.))); }
// Where signs, stains, soot and tyres sit differs from tank to tank. A tank's own shader defines its name before this file is included.
#ifdef TANK_PANZER1
#include "res://shaders/places/panzer1.gdshaderinc"
#else
#include "res://shaders/places/ft17.gdshaderinc"
#endif
// tank space (Godot) <-> paint space
vec3 to_paint(vec3 v) { return vec3(-v.x, v.z, v.y); }
vec3 from_paint(vec3 v) { return vec3(-v.x, v.z, v.y); }

// varyings can only be set in vertex() itself, so this is a macro
#define PLACE(tan, bin) v_pos = VERTEX + rest; v_nrm = NORMAL; v_tan = tan; v_bin = bin; m0 = MODELVIEW_MATRIX[0].xyz; m1 = MODELVIEW_MATRIX[1].xyz; m2 = MODELVIEW_MATRIX[2].xyz;

// w = distance to the nearest outward edge, to the nearest inward edge, rivet, openness. n_part = surface normal in the part's own space
void paint(vec3 pos, mat3 to_view, int part, vec4 w, vec3 n_part, out vec3 col, out float rough, out float metal, out vec3 n_view, out float ao_out) {
	vec3 q = to_paint(pos) * 1000. + vec3(0., paint_origin_z * 1000., 0.); vec3 n = to_paint(n_part); float px = length(fwidth(q));
	float ao = w.w; float eOut = w.x * 60.; float eIn = w.y * 60.; float riv = w.z; vec3 tilt = vec3(0.); rough = .8; metal = 0.; float hill = clamp(n.z, 0., 1.); float wall = 1. - abs(n.z);
	bool painted = part < 5; vec4 a1 = nz(q, 21.); vec4 a2 = nz(q + 90., 6.); vec4 a3 = nz(q, 150.); vec4 a4 = nz(q, 2.6); float fine = 1. - smoothstep(1.2, 5., px); float mid = 1. - smoothstep(3., 14., px);
	vec3 c = u_use[part] > .5 ? camo(q, px) : u_flat[part];
	if (part == 4 && rubber(q)) { c = vec3(.022, .021, .02) * (1. + .12 * nz(q, 60.).x); painted = false; rough = .88; }
	tilt += (a2.xyz * .02 * mid + a4.xyz * .016 * fine) * (part == 1 ? 2.6 : .8); rough += a1.x * .03; c *= 1. + a3.x * .025 + a2.w * .012;
	if (painted) c = mix(c, mix(vec3(dot(c, vec3(.3, .59, .11))), vec3(.62, .6, .54), .35), w3 * clamp(.34 + .16 * a3.y + .22 * hill, 0., .8));
	vec4 m = marks(q, n, part, px); if (m.a > .002) c = mix(c, m.rgb, m.a * (1. - w3 * .25 * clamp(.5 + a1.y, 0., 1.)));
	vec4 dr = drip(q, n, part, px);
	float corner = exp(-eIn / 7.); c *= 1. - w1.w * clamp(corner * .55 + (1. - ao) * .38 + .1 * a3.z * (1. - ao), 0., .85);
	float rain = clamp(nz(vec3(q.xy, q.z * .055) + 40., 17.).x * .7 + nz(vec3(q.xy, q.z * .09), 6.5).y * .5 - .25 + a3.w * .35, 0., 1.) * smoothstep(.25, .7, wall); c = mix(c, c * vec3(.5, .46, .4), clamp((rain * .75 + dr.g * .8) * w1.z, 0., .8));
	vec3 rustA = vec3(.19, .075, .03); vec3 rustB = vec3(.075, .036, .022); vec3 rust = mix(rustA, rustB, clamp(.5 + a1.z * .5 + a2.y * .25, 0., 1.));
	float e = mix(eOut, min(eOut, 3.5), step(.5, riv)); float reach = w1.x * w1.x * 13. + w1.x * 4.; float edge = reach * (.75 + .55 * a1.x + .45 * a2.x + .3 * a3.y) - e;
	float fl = (a1.w * .8 + a2.z * .55 + a3.x * .5) - mix(3.1, 1.25, w1.x); float chip = max(smoothstep(-.4 - px * .4, .5 + px * .4, edge), smoothstep(0., .12 + px * .02, fl)) * step(.004, w1.x); float deep = max(smoothstep(.6, 1.8 + px, edge), smoothstep(.12, .3, fl)) * chip;
	if (painted) {
		vec3 steel = vec3(.17, .16, .15); vec3 prime = mix(c * .45, vec3(.24, .17, .11), .55); float oxid = clamp(w1.y * 1.25 + a1.z * .25, 0., 1.);
		c = mix(c, prime, chip); c = mix(c, mix(steel, rust, oxid), deep); metal = mix(metal, .75 * (1. - oxid), deep); rough = mix(rough, mix(.42, .9, oxid), deep);
		float st = clamp(dr.r * 1.1 + corner * .5 * clamp(.3 + a1.y, 0., 1.) * wall + exp(-max(-edge, 0.) / 6.) * .3 * step(.05, w1.x), 0., 1.) * w1.y; c = mix(c, rust * 1.25, clamp(st, 0., .82));
		float bare = smoothstep(.35 - w1.y * 1.6, 1.1 - w1.y * 1.6, -1.15 + a3.z * .6 + a1.x * .4 + (1. - ao) * .5) * smoothstep(.55, 1., w1.y); c = mix(c, rust * (1.1 + .35 * a2.x), bare * .9); rough = mix(rough, .92, bare); metal *= 1. - bare;
	} else if (part == 5 || part == 7) { // tracks and springs: bare steel
		rust = mix(rustA, rustB, clamp(.5 + a3.z * .2 + a1.z * .13 + a2.y * .12 + a4.x * .12, 0., 1.)); c = mix(c * (.9 + .05 * a1.x + .05 * a2.x), rust * 1.3, clamp(.12 + w1.y * (.62 + .12 * a3.y + .08 * a1.z + .08 * a2.z), 0., 1.)); metal = .35 * (1. - w1.y); rough = .78;
		if (part == 5) { float up = smoothstep(7. * w2.z + 1.5, .5, e - a1.x * 1.6) + .35 * smoothstep(26., 4., e) * clamp(a1.y + .4, 0., 1.); up = clamp(up * w2.z * 1.15, 0., 1.); c = mix(c, vec3(.42, .405, .38), up); metal = mix(metal, .95, up); rough = mix(rough, .34, up); }
	} else if (part == 6) { metal = .8; rough = .4 + a2.x * .04; c = mix(c, vec3(.33, .32, .31), smoothstep(4. * w1.x + .2, 0., e) * w1.x); c = mix(c, rust, clamp(w1.y * w1.y * (.6 + .4 * a1.x), 0., 1.)); metal *= 1. - w1.y * w1.y; rough = mix(rough, .9, w1.y * w1.y); }
	else if (part == 8) { c = mix(c, rust * 1.5, clamp(.1 + w1.y * .75 + a1.x * .15 * w1.y, 0., 1.)); c = mix(c, vec3(.02), clamp(w2.w * (.35 + .3 * a3.x + .7 * smoothstep(SOOT_RUN.x, SOOT_RUN.y, q.y)), 0., .93)); rough = .92; }
	else if (part == 9) { metal = .85; rough = .42; c = mix(c, c * vec3(.35, .33, .28), w1.w * .7 + .2 * a1.x * w1.w); }
	if (part == 4 && rubbed(q)) { float up = smoothstep(8. * w2.z + 1., .5, e - a1.x) * w2.z; c = mix(c, vec3(.4, .385, .36), up); metal = mix(metal, .95, up); rough = mix(rough, .35, up); }
	if (part == 0 || part == 3) { float s = exp(-length((q - soot_spot(q)) * SOOT_SHAPE) / 170.); c = mix(c, vec3(.018), clamp(s * w2.w * 1.5 + s * a3.x * .2 * w2.w, 0., .88)); }
	float du = w2.x * clamp(.2 + .5 * hill + .16 * a3.y + .12 * a1.x + corner * .3 + .35 * smoothstep(1500., 300., q.z), 0., .9); if (part == 5 || part == 4) du *= .75; c = mix(c, u_mud * (1.05 + .08 * a3.x), du * .85); rough = mix(rough, .95, du); metal *= 1. - du;
	float low = part == 5 || part == 4 ? 430. : part == 2 ? 230. : 0.; float line = mix(-330., MUD_TOP, w2.y) + low; float h = q.z + a3.x * 75. + nz(vec3(q.xy, q.z * .35), 60.).y * 55.; float k = (line - h) / 190.;
	float mud = smoothstep(-.12, .12 + px * .01, k + a1.x * .16 + a2.x * .13 + a4.x * .05 - .25) * step(.004, w2.y);
	float sp = smoothstep(1.75, 1.95, a2.x + a2.w * .35 + a1.y * .5 - (h - line) / 520.) * step(.004, w2.y) * step(q.z, line + 750.); mud = max(mud, sp * .9); if (part == 5) mud *= smoothstep(1., 7., e) * .85 + .1;
	if (mud > .002) { float wet = clamp(k * .32, 0., 1.); vec3 mc = u_mud * mix(1.05, .66, wet) * (1. + .045 * a3.y + .035 * a1.x + .035 * a2.y + .03 * a4.y); c = mix(c, mc, mud * mix(.8, .97, smoothstep(0., 1.2, k))); rough = mix(rough, .97, mud); metal *= 1. - mud; tilt += (a2.xyz * .07 * mid + a1.yzw * .05 + a4.xyz * .05 * fine) * mud; }
	col = max(c, vec3(.004)); rough = clamp(rough, .06, 1.); metal = clamp(metal, 0., 1.);
	n_view = normalize(to_view * normalize(n_part + from_paint(tilt)));
	ao_out = mix(.1, 1., smoothstep(0., .85, ao));
}
