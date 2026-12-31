// Panzer I A: places of signs and dirt, from panzer1_paint/web/materials.js.
// Sheet: top row cross, side sign, turret number, front sign; bottom row hull number, flag, roof cross, unit sign.
vec4 cell(float i, vec2 u, float px) { return mark(vec4(mod(i, 4.) * .25, i < 4. ? .5 : 0., .25, .5), u, px); }
vec4 marks(vec3 q, vec3 n, int part, float px) {
	vec4 m = vec4(0.); float s = sign(q.x);
	if (part == 0) {
		if (n.y < -.75 && q.y > 1440. && q.y < 1600. && q.x < 110.) { m = cell(3., vec2((q.x + 250.) / 232. + .5, (q.z - 1265.) / 217. + .5), px); if (m.a < .01) m = cell(7., vec2((q.x + 490.) / 120. + .5, (q.z - 1205.) / 112. + .5), px); }
		if (abs(n.x) > .8 && q.z > 1010. && q.y > 1700. && q.y < 2420.) m = cell(1., vec2(s * (q.y - 2085.) / 232. + .5, (q.z - 1262.) / 217. + .5), px);
		if (n.z > .85 && q.y < 1465.) m = cell(4., vec2((q.x + 330.) / 330. + .5, (q.y - 1290.) / -308. + .5), px);
		if (n.y > .2 && q.y > 2590. && q.y < 2760. && abs(q.x) < 420.) m = cell(4., vec2(-q.x / 220. + .5, (q.z - 1328.) / 130. + .5), px);
		if (n.y > .8 && q.y > 3600.) { m = cell(0., vec2((-q.x + 330.) / 200. + .5, (q.z - 880.) / 200. + .5), px); if (m.a < .01) m = cell(7., vec2((-q.x - 330.) / 130. + .5, (q.z - 880.) / 130. + .5), px); }
		if (u_mark.y > .5 && n.z > .8 && q.y > 2760. && max(abs(q.x) / 250., abs(q.y - 3010.) / 230.) < 1.) m = vec4(u_mark_paint, 1.);
	} else if (part == 1) {
		vec2 r = q.xy - vec2(-214., 1975.);
		if (n.z > .85 && q.z > 1650.) m = cell(6., vec2(r.x / 560. + .5, (r.y - 140.) / -560. + .5), px);
		else if (abs(n.z) < .5) {
			float a = atan(r.y, abs(r.x)); float t = sign(r.x); m = cell(2., vec2(t * (a - .545) * 560. / 250. + .5, (q.z - 1563.) / 240. + .5), px);
			if (m.a < .01 && r.y > 0.) m = cell(5., vec2(-r.x / 200. + .5, (q.z - 1563.) / 200. + .5), px);
			if (u_mark.x > .5 && r.y > -430. && q.z > 1428. && q.z < 1532.) { float k = atan(r.y, r.x) * 560. / 52.; float j = floor((q.z - 1428.) / 52.); if (mod(floor(k) + j, 2.) < .5) m = vec4(u_mark_paint, 1.); }
		}
	}
	return m;
}
vec4 drip(vec3 q, vec3 n, int part, float px) {
	if (part == 1) { float a = atan(q.x + 214., -(q.y - 1975.)) / 6.2831853 + .5; return stain(vec2(a, 1. - (1370. + (1900. - q.z) * .4) / 2048.), px); }
	if (abs(n.x) > .62) return stain(vec2((q.y + 100.) * .35, 2048. - (part == 2 ? 500. + (1050. - q.z) * .35 : (1850. - q.z) * .35)) / 2048., px);
	if (part == 0 && abs(n.z) < .87) return stain(vec2((q.x + 1100.) * .35 + (n.y > 0. ? 1024. : 0.), 2048. - (860. + (1850. - q.z) * .35)) / 2048., px);
	return vec4(0.);
}
const float MUD_TOP = 820.;
const vec2 SOOT_RUN = vec2(2900., 3900.);
float roller(vec2 p) { return min(min(distance(p, vec2(1267., 713.)), distance(p, vec2(1896., 713.))), distance(p, vec2(2529., 713.))); }
bool rubber(vec3 q) { // tyres of road wheels, idler and rollers
	vec2 p = q.yz; float r = min(min(distance(p, vec2(1025., 304.)), distance(p, vec2(1570., 304.))), min(distance(p, vec2(2220., 304.)), distance(p, vec2(2790., 304.)))); float k = roller(p);
	return (r > 219. && r < 275.) || (distance(p, vec2(3505., 351.)) > 269. && q.y > 3180.) || (k > 70. && k < 87.);
}
bool rubbed(vec3 q) { return q.y < 800. && distance(q.yz, vec2(455., 526.)) > 262.; } // only the teeth of the sprocket
vec3 soot_spot(vec3 q) { return vec3(sign(q.x) * 890., 3860., 1100.); }
const vec3 SOOT_SHAPE = vec3(1., .5, .8);
