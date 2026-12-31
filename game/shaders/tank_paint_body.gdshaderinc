// Game tanks: baked normal and wear maps, zone number in the second UV set.
#include "res://shaders/tank_marks.gdshaderinc"
uniform sampler2D t_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D t_wear : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool is_track = false;

void vertex() {
	PLACE(TANGENT, BINORMAL)
	if (is_track) v_pos += INSTANCE_CUSTOM.xyz; // where this link lies when the tank is new: gives each link its own pattern and mud
}
void fragment() {
	vec4 w = texture(t_wear, UV); vec3 t; t.xy = texture(t_normal, UV).xy * 2.0 - 1.0; t.z = sqrt(max(0.0, 1.0 - dot(t.xy, t.xy)));
	vec3 n = normalize(normalize(v_tan) * t.x + normalize(v_bin) * t.y + normalize(v_nrm) * t.z);
	vec3 c; float r; float m; vec3 nv; float a;
	paint(v_pos, mat3(m0, m1, m2), int(UV2.x * 16.0), w, n, c, r, m, nv, a);
	if (u_hits > 0 || u_burnt > 0.0) damage(v_pos, normalize(v_nrm), mat3(m0, m1, m2), c, r, m, nv);
	ALBEDO = c; ROUGHNESS = r; METALLIC = m; NORMAL = nv; AO = a; AO_LIGHT_AFFECT = 0.0;
}
