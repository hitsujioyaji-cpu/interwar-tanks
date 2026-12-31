shader_type spatial;
#define TANK_PANZER1
#include "res://shaders/tank_paint.gdshaderinc"
// Only for comparing with the full-detail model, which carries its wear data in the two UV sets.
void vertex() { PLACE(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0)) }
void fragment() {
	float z = UV2.x * 16.0;
	vec3 c; float r; float m; vec3 nv; float a;
	paint(v_pos, mat3(m0, m1, m2), int(z), vec4(UV, step(0.5, fract(z)), UV2.y), normalize(v_nrm), c, r, m, nv, a);
	ALBEDO = c; ROUGHNESS = r; METALLIC = m; NORMAL = nv; AO = a; AO_LIGHT_AFFECT = 0.0;
}
