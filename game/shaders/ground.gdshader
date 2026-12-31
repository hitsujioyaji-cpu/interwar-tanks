shader_type spatial;
// Ground of the battle map: colours painted from above, with fine grain close by.
uniform sampler2D colours : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float size_m = 500.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec3 c = texture(colours, at.xz / size_m + 0.5).rgb;
	float near = texture(grain, at.xz * 0.23).r;
	float wide = texture(grain, at.xz * 0.031).r;
	ALBEDO = c * mix(0.72, 1.28, near * 0.55 + wide * 0.45);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
