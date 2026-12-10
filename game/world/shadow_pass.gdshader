// Shadow-only pass drawn over the unshaded world materials: multiplies what is already on screen by
// shadow_level where the sun's shadow map says a surface is in shadow, and by 1 elsewhere.
// The original keeps its baked lighting and only darkens by shadow maps; there is no N·L term.
shader_type spatial;
render_mode blend_mul, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D alpha_tex : hint_default_white;
uniform bool use_alpha = false;
uniform float shadow_level = 0.25;

void fragment() {
	ALBEDO = vec3(1.0);
	if (use_alpha && texture(alpha_tex, UV).a < 0.5) {
		discard;
	}
}

void light() {
	// Only the sun lights this pass; ATTENUATION is 1 when lit or when shadows are off.
	DIFFUSE_LIGHT += vec3(mix(shadow_level, 1.0, ATTENUATION));
}
