// What shells leave behind: every tank keeps a list of its hits, and this draws them on its paint. No meshes, no pictures.
// Places are in metres on the tank at rest, like v_pos, so marks turn with the turret and the gun.
// Kinds: 0 hole, 1 gouge from a bounce, 2 dent, 3 scorch from an explosive shell, 4 rifle bullet.
const int HITS = 32;
uniform int u_hits = 0;
uniform vec4 u_hit_at[HITS];  // place, calibre in metres
uniform vec4 u_hit_out[HITS]; // out of the plate, kind + 10 * piece
uniform vec4 u_hit_way[HITS]; // where the shell was going, own number for the pattern
uniform float u_burnt = 0.0;  // 1 = burnt out
instance uniform int piece = 3; // 0 hull, 1 turret, 2 gun, 3 the rest

void damage(vec3 pos, vec3 n, mat3 to_view, inout vec3 c, inout float rough, inout float metal, inout vec3 n_view) {
	float px = length(fwidth(pos)); vec3 dig = vec3(0.);
	for (int i = 0; i < u_hits; i++) {
		float s = u_hit_at[i].w; vec3 d = pos - u_hit_at[i].xyz; int code = int(u_hit_out[i].w + .5); int kind = code % 10;
		float reach = s * (kind == 3 ? 13. : kind == 1 ? 8. : 5.);
		if (dot(d, d) > reach * reach || code / 10 != piece && !(kind == 3 && piece == 3)) continue;
		vec3 N = u_hit_out[i].xyz; vec3 way = u_hit_way[i].xyz; float seed = u_hit_way[i].w; float facing = dot(n, N);
		vec4 k1 = nz(pos * 1000. + seed, s * 380.); vec4 k2 = nz(pos * 1000. + seed, s * 120.);
		float aa = px / s * .8 + .05; vec3 steel = vec3(.36, .34, .315) * (1. + .25 * k2.y);
		if (kind == 3) {
			float r = length(d) / s + k1.x * 2.2 + nz(pos * 1000. + seed, 110.).x * 3.; float face = smoothstep(-.35, .35, facing);
			float bare = smoothstep(2.6, 1.2, length(d) / s + k1.x * .5 + k2.x * .3) * face; float black = smoothstep(12., 2.5, r) * smoothstep(13., 10., length(d) / s) * face * .92;
			c = mix(c, vec3(.2, .185, .17), bare * .8); rough = mix(rough, .6, bare); metal = mix(metal, .5, bare);
			c = mix(c, vec3(.016, .015, .014), black * (1. - bare * .35)); rough = mix(rough, .95, black); metal *= 1. - black * .8;
			vec3 cell = pos * 1000. / 38. + seed; vec3 mid = floor(cell); float pit = smoothstep(.17 + aa * .1, .1, length(fract(cell) - .25 - .5 * h3(mid))) * step(h1(mid + 5.), .4) * smoothstep(9., 3., r) * face; // splinters c = mix(c, steel * .55, pit); metal = mix(metal, .5, pit);
			continue;
		}
		if (facing < .3 || abs(dot(d, N)) > s * 2.2 + .035) continue;
		vec3 t = way - N * dot(way, N); t = length(t) > .02 ? normalize(t) : normalize(cross(N, vec3(.3, .5, .8))); vec3 b = cross(N, t);
		vec2 u = vec2(dot(d, t), dot(d, b)) / s;
		if (kind == 1) {
			float x = clamp((u.x + 1.) / 6., 0., 1.); float wide = .62 * sqrt(sin(x * 2.6 + .25) * step(-1., u.x) * step(u.x, 6.)) * (1. - x * .45);
			float v = (abs(u.y) + k2.x * .12) / max(wide, .001); float cut = smoothstep(1. + aa / max(wide, .05), 1. - aa / max(wide, .05), v);
			float flake = smoothstep(.45 + aa, -.05 - aa, abs(u.y) - wide - .25 - k1.x * .4) * smoothstep(-1.7, -.9, u.x) * smoothstep(6.8, 5.6, u.x);
			c = mix(c, vec3(.12, .085, .06), flake * .85); rough = mix(rough, .8, flake);
			float streak = .75 + .5 * nz(vec3(u.y * 260., u.x * 12., seed), 22.).x;
			c = mix(c, steel * 1.25 * streak * mix(1.1, .55, smoothstep(.45, 1., v)), cut); metal = mix(metal, .65, cut); rough = mix(rough, .42, cut);
			dig += b * sign(u.y) * v * cut * .9 - t * cut * .25 * (1. - x);
			continue;
		}
		float slant = clamp(-dot(way, N), .45, 1.); vec2 e = vec2(u.x * slant, u.y); float r = length(e) + k2.x * .06 + k1.x * .1; vec3 aside = (t * e.x + b * e.y) / max(length(e), .01);
		if (kind != 4) { float soot = smoothstep(4.4, 1., r + k1.y * .8) * smoothstep(5., 3.6, length(d) / s) * (kind == 0 ? .75 : .45); c = mix(c, vec3(.02, .018, .016), soot); rough = mix(rough, .93, soot); metal *= 1. - soot; }
		float flake = smoothstep(aa, -aa, r - 1.45 - k1.z * .55); c = mix(c, vec3(.15, .1, .07), flake * .9); rough = mix(rough, .82, flake);
		if (kind == 0) {
			float ring = smoothstep(aa, -aa, r - .98 - k2.z * .12); float hole = smoothstep(aa, -aa, r - .6);
			c = mix(c, steel * 1.15, ring); metal = mix(metal, .55, ring); rough = mix(rough, .5, ring); dig += aside * ring * (1. - hole) * 1.1;
			c = mix(c, vec3(.002), hole); metal *= 1. - hole; rough = mix(rough, 1., hole); n_view = mix(n_view, normalize(to_view * N), hole);
		} else {
			float cup = smoothstep(aa, -aa, r - .85); float star = smoothstep(.35, .6, k2.w) * smoothstep(2.1, .8, r);
			c = mix(c, steel, max(cup, star * .7)); metal = mix(metal, .55, cup); rough = mix(rough, .52, cup); dig -= aside * cup * min(r, 1.) * .9;
		}
	}
	if (u_burnt > .001) {
		vec4 a = nz(pos * 1000., 260.); vec4 a2 = nz(pos * 1000. + 70., 47.); vec4 a3 = nz(pos * 1000. + 30., 9.); float top = clamp(n.y, 0., 1.);
		float k = smoothstep(-.25, .3, u_burnt * 1.9 - .95 + a.x * .3 + a2.x * .1 + a3.x * .04); // fire takes the paint in spreading patches, and all of it in the end
		vec3 burnt = mix(vec3(.03, .025, .022), vec3(.085, .042, .024), clamp(.45 + a.y * .45 + a2.y * .25 + a3.y * .12, 0., 1.)); // scale and fresh rust
		burnt = mix(burnt, vec3(.012), clamp(.35 - a.z * .5 + a2.z * .15, 0., .8)); // soot
		burnt = mix(burnt, vec3(.17, .16, .15), clamp(top * .45 + a2.w * .22 + a3.z * .12 - .12, 0., .5)); // ash lies on top
		c = mix(c, burnt * (1. + a3.w * .12), k); rough = mix(rough, .96, k); metal *= 1. - k;
	}
	c = max(c, vec3(.002)); n_view = normalize(n_view + to_view * dig);
}
