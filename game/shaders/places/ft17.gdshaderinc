// FT-17: places of signs and dirt, from ft17_paint/web/materials.js.
vec4 marks(vec3 q, vec3 n, int part, float px) {
	vec4 m = vec4(0.); float s = sign(q.x);
	if (part == 0) {
		if (u_mark.x > .5 && n.y > .25 && abs(n.x) > .6 && q.y > 3480.) { float u = dot(vec2(abs(q.x) - 490., q.y - 3490.), vec2(-.4523, .8919)); m = mark(vec4(0., 0., .5, 1.), vec2(s * (u - 292.) / 360. + .5, (q.z - 985.) / 360. + .5), px); }
		if (u_mark.z > .5 && abs(n.x) > .8 && q.y > 1450. && q.y < 2300.) m = mark(vec4(.5, 0., .5, .5), vec2(s * (q.y - 1880.) / 400. + .5, (q.z - 1215.) / 200. + .5), px);
	} else if (part == 2 && u_mark.y > .5 && abs(n.x) > .8 && abs(q.x) > 800.) m = mark(vec4(.5, .5, .5, .5), vec2(s * (q.y - 1480.) / 440. + .5, (q.z - 365.) / 220. + .5), px);
	return m;
}
vec4 drip(vec3 q, vec3 n, int part, float px) { // stains below the real rivets, drawn once into a sheet
	if (part == 1) { float a = atan(q.x, -(q.y - turret_axis_mm)) / 6.2831853 + .5; return stain(vec2(a, 1. - (1040. + (2160. - q.z) * .4) / 2048.), px); }
	if (abs(n.x) > .62) return stain(vec2((q.y + 100.) * .4, 2048. - (part == 2 ? 520. + (1300. - q.z) * .4 : (1650. - q.z) * .4)) / 2048., px);
	if (part == 0 && abs(n.z) < .8) return stain(vec2((q.x + 560.) * .4 + (n.y > 0. ? 512. : 0.), 2048. - (1340. + (2000. - q.z) * .4)) / 2048., px);
	return vec4(0.);
}
const float MUD_TOP = 1000.;
const vec2 SOOT_RUN = vec2(3300., 3640.); // along the silencer
bool rubber(vec3 q) { return false; }
bool rubbed(vec3 q) { return true; } // wheels whose edges the track polishes
vec3 soot_spot(vec3 q) { return vec3(-540., 3690., 1215.); }
const vec3 SOOT_SHAPE = vec3(1., .55, .9);
